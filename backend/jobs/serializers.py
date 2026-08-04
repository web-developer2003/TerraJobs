from rest_framework import serializers

from accounts.models import Category
from accounts.serializers import (
    CategorySerializer,
    HirerProfileSerializer,
    WorkerProfileSerializer,
    _avatar_url,
)

from .models import Job, JobApplication, JobAssignment, JobDay, JobPhoto


class JobPhotoSerializer(serializers.ModelSerializer):
    class Meta:
        model = JobPhoto
        fields = ("id", "image", "caption", "latitude", "longitude",
                  "taken_at", "uploaded_at")
        read_only_fields = ("uploaded_at",)


class JobDaySerializer(serializers.ModelSerializer):
    photos = JobPhotoSerializer(many=True, read_only=True)

    class Meta:
        model = JobDay
        fields = (
            # `assignment` is what lets a client split a crew job's work_days
            # into one track per hired worker — a 2-worker × 2-day job returns
            # four days, and without this id they are indistinguishable.
            "id", "assignment", "day_index", "date", "status",
            "commission_amount",
            "captured", "proof_uploaded_at", "auto_confirm_deadline",
            "confirmed_at", "confirmed_automatically", "photos",
        )
        read_only_fields = fields


class JobApplicationSerializer(serializers.ModelSerializer):
    worker = WorkerProfileSerializer(read_only=True)

    class Meta:
        model = JobApplication
        fields = ("id", "job", "worker", "message", "status", "created_at")
        read_only_fields = ("status", "created_at", "worker", "job")


class AssignmentWorkerSerializer(serializers.Serializer):
    """The few worker fields a job's crew list needs.

    Deliberately narrower than WorkerProfileSerializer: a job detail may now
    carry N workers, and the crew list only has to name them and show how well
    they are rated.
    """

    id = serializers.IntegerField(read_only=True)
    user_id = serializers.IntegerField(read_only=True)
    name = serializers.SerializerMethodField()
    avatar = serializers.SerializerMethodField()
    rating_avg = serializers.DecimalField(
        max_digits=3, decimal_places=2, read_only=True,
    )

    def get_name(self, obj):
        return obj.user.get_full_name() or obj.user.phone

    def get_avatar(self, obj):
        return _avatar_url(obj.user, self.context)


class JobAssignmentSerializer(serializers.ModelSerializer):
    """One hired worker on a job, with their own day-track progress."""

    worker = AssignmentWorkerSerializer(read_only=True)
    days_total = serializers.SerializerMethodField()
    days_confirmed = serializers.SerializerMethodField()

    class Meta:
        model = JobAssignment
        fields = ("id", "worker", "status", "days_total", "days_confirmed")
        read_only_fields = fields

    # Both counts iterate the prefetched `days` in Python (see JobViewSet's
    # prefetch_related) rather than issuing a COUNT per assignment.
    def get_days_total(self, obj):
        return len(obj.days.all())

    def get_days_confirmed(self, obj):
        return sum(
            1 for day in obj.days.all()
            if day.status == JobDay.Status.CONFIRMED
        )


class JobListSerializer(serializers.ModelSerializer):
    """Public feed view — precise address intentionally omitted."""

    category = CategorySerializer(read_only=True)
    hirer = HirerProfileSerializer(read_only=True)
    applications_count = serializers.IntegerField(
        source="applications.count", read_only=True
    )

    class Meta:
        model = Job
        fields = (
            "id", "title", "description", "category", "hirer", "city",
            "district", "days", "workers_needed", "scheduled_start_date",
            "status", "daily_rate_locked", "estimated_budget",
            "applications_count", "created_at",
        )


class JobDetailSerializer(serializers.ModelSerializer):
    category = CategorySerializer(read_only=True)
    hirer = HirerProfileSerializer(read_only=True)
    worker = WorkerProfileSerializer(read_only=True)
    work_days = JobDaySerializer(many=True, read_only=True)
    agreed_total_pay = serializers.DecimalField(
        max_digits=14, decimal_places=2, read_only=True, allow_null=True
    )
    my_application = serializers.SerializerMethodField()
    offered_application = serializers.SerializerMethodField()
    assignments = serializers.SerializerMethodField()
    open_offers = serializers.SerializerMethodField()

    class Meta:
        model = Job
        fields = (
            "id", "title", "description", "category", "hirer", "worker",
            "city", "district", "address", "latitude", "longitude", "days",
            "workers_needed", "assignments", "open_offers",
            "scheduled_start_date", "status", "daily_rate_locked",
            "estimated_budget", "commission_rate_locked", "commission_total",
            "agreed_total_pay",
            "work_days", "cancellation_reason", "created_at", "attached_at",
            "completed_at", "cancelled_at", "my_application",
            "offered_application",
        )

    def _is_party(self, obj):
        """The hirer who posted the job, or any worker currently hired on it.

        Parties see the private half of a job (exact address/coords, proof
        photos, the crew roster); everyone else sees the public posting.
        """
        request = self.context.get("request")
        user_id = getattr(getattr(request, "user", None), "id", None)
        if not user_id:
            return False
        if obj.hirer.user_id == user_id:
            return True
        # EVERY attached worker is a party, not just the legacy `Job.worker`
        # mirror: on a multi-worker job the second/third hire needs the address
        # (and sees the crew's proof) exactly like the first one does.
        if any(
            a.worker.user_id == user_id
            and a.status != JobAssignment.Status.CANCELLED
            for a in obj.assignments.all()
        ):
            return True
        return bool(obj.worker_id) and obj.worker.user_id == user_id

    def get_assignments(self, obj):
        """Every worker currently hired on this job (cancelled ones dropped).

        This is the authoritative crew list; the single `worker` field above is
        the legacy mirror of the FIRST assignment and is kept only until the
        mobile client migrates (GJ4).

        Party-only, gated exactly like `address` and `open_offers`: the roster
        names each hired worker (name, avatar, rating), which is nobody's
        business but the hirer's and the crew's. Non-parties get an empty list.
        """
        if not self._is_party(obj):
            return []
        active = [
            a for a in obj.assignments.all()
            if a.status != JobAssignment.Status.CANCELLED
        ]
        return JobAssignmentSerializer(
            active, many=True, context=self.context,
        ).data

    def get_open_offers(self, obj):
        """For hirers: every application that currently has an open offer.

        A multi-worker job may have several offers out at once. Hirer-only for
        the same reason `offered_application` is: who else was offered the job
        is nobody's business but the hirer's (a worker learns about their own
        offer through `my_application`).
        """
        request = self.context.get("request")
        user = getattr(request, "user", None)
        if not user or obj.hirer.user_id != getattr(user, "id", None):
            return []
        apps = obj.applications.filter(
            status=JobApplication.Status.OFFERED,
        ).select_related("worker__user")
        return [
            {
                "id": app.id,
                "worker_id": app.worker_id,
                "worker_user_id": app.worker.user_id,
                "worker_name": (
                    app.worker.user.get_full_name() or app.worker.user.phone
                ),
            }
            for app in apps
        ]

    def get_my_application(self, obj):
        """For workers: returns their own application on this job, if any."""
        request = self.context.get("request")
        user = getattr(request, "user", None)
        worker_profile = getattr(user, "worker_profile", None) if user else None
        if not worker_profile:
            return None
        app = obj.applications.filter(worker=worker_profile).first()
        if app is None:
            return None
        return {"id": app.id, "status": app.status}

    def get_offered_application(self, obj):
        """For hirers: returns which application (if any) currently has an open offer."""
        request = self.context.get("request")
        user = getattr(request, "user", None)
        if not user or obj.hirer.user_id != user.id:
            return None
        app = obj.applications.filter(
            status=JobApplication.Status.OFFERED,
        ).select_related("worker__user").first()
        if app is None:
            return None
        return {
            "id": app.id,
            "status": app.status,
            "worker_id": app.worker_id,
            "worker_user_id": app.worker.user_id,
            "worker_name": app.worker.user.get_full_name() or app.worker.user.phone,
        }

    def to_representation(self, instance):
        data = super().to_representation(instance)
        # Hide exact address/coords until a worker is attached, and only show
        # to the hirer owner or the attached worker.
        if not self._is_party(instance):
            data["address"] = ""
            data["latitude"] = None
            data["longitude"] = None
            # Proof photos (and their geotags) are private to the two parties —
            # a non-party browsing the job must not see the worker's photos or
            # where they were taken.
            for day in data.get("work_days", []):
                day["photos"] = []
        return data


class JobCreateSerializer(serializers.ModelSerializer):
    category_id = serializers.PrimaryKeyRelatedField(
        queryset=Category.objects.all(), source="category",
    )
    # How many workers the job needs. Optional (a job is single-worker unless
    # asked otherwise); `min_value` turns 0/-1 into a 400 rather than a 500 on
    # the PositiveSmallInteger column.
    workers_needed = serializers.IntegerField(
        required=False, default=1, min_value=1,
    )

    class Meta:
        model = Job
        fields = (
            "id", "title", "description", "category_id", "city", "district",
            "address", "latitude", "longitude", "days", "workers_needed",
            "scheduled_start_date", "estimated_budget",
        )

    def validate_days(self, value):
        if value < 1:
            raise serializers.ValidationError("A job must be at least one day.")
        return value

    def validate_estimated_budget(self, value):
        """Budget is money the hirer expects to pay — never negative.

        Zero stays legal (a hirer may genuinely mean "free / favour"), and the
        upper bound is already enforced by the model field's
        max_digits=12/decimal_places=2, which DRF mirrors onto this field.
        """
        if value is not None and value < 0:
            raise serializers.ValidationError(
                "Estimated budget cannot be negative.")
        return value
