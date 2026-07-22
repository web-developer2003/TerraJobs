from rest_framework import serializers

from accounts.models import Category
from accounts.serializers import (
    CategorySerializer,
    HirerProfileSerializer,
    WorkerProfileSerializer,
)

from .models import Job, JobApplication, JobDay, JobPhoto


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
            "id", "day_index", "date", "status", "commission_amount",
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
            "district", "days", "scheduled_start_date", "status",
            "daily_rate_locked", "estimated_budget", "applications_count",
            "created_at",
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

    class Meta:
        model = Job
        fields = (
            "id", "title", "description", "category", "hirer", "worker",
            "city", "district", "address", "latitude", "longitude", "days",
            "scheduled_start_date", "status", "daily_rate_locked",
            "estimated_budget", "commission_rate_locked", "commission_total",
            "agreed_total_pay",
            "work_days", "cancellation_reason", "created_at", "attached_at",
            "completed_at", "cancelled_at", "my_application",
            "offered_application",
        )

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
        from .models import JobApplication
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
        request = self.context.get("request")
        user = getattr(request, "user", None)
        is_owner = user and instance.hirer.user_id == getattr(user, "id", None)
        is_attached_worker = (
            user and instance.worker_id
            and instance.worker.user_id == getattr(user, "id", None)
        )
        if not (is_owner or is_attached_worker):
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

    class Meta:
        model = Job
        fields = (
            "id", "title", "description", "category_id", "city", "district",
            "address", "latitude", "longitude", "days", "scheduled_start_date",
            "estimated_budget",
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
