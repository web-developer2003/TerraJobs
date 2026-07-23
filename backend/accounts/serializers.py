from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from django.db import IntegrityError, transaction
from django.db.models import Q
from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer
from rest_framework_simplejwt.tokens import RefreshToken

from .email_verification import issue_code
from .models import (
    Category,
    HirerProfile,
    MyIDVerification,
    Role,
    User,
    WorkerProfile,
)


def _avatar_url(user, context):
    """Absolute URL for a user's avatar, or None if unset.

    Shared by UserSerializer and WorkerDetailSerializer so both expose the
    same `avatar` shape. Needs `request` in context to produce an absolute
    (not relative) URL; falls back to the relative media URL otherwise.
    """
    if not user.avatar:
        return None
    request = context.get("request")
    if request is not None:
        return request.build_absolute_uri(user.avatar.url)
    return user.avatar.url


def _photo_url(photo, context):
    """Absolute URL for a job proof photo's image, or None if unset.

    Mirrors `_avatar_url`: needs `request` in context to build an absolute
    URL, falls back to the relative media URL otherwise.
    """
    if not photo.image:
        return None
    request = context.get("request")
    if request is not None:
        return request.build_absolute_uri(photo.image.url)
    return photo.image.url


class CategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Category
        fields = ("id", "name", "name_uz", "name_ru", "icon")


class MyIDSerializer(serializers.ModelSerializer):
    is_verified = serializers.BooleanField(read_only=True)

    class Meta:
        model = MyIDVerification
        fields = ("status", "is_verified", "full_name", "verified_at")
        read_only_fields = fields


class WorkerProfileSerializer(serializers.ModelSerializer):
    categories = CategorySerializer(many=True, read_only=True)
    category_ids = serializers.PrimaryKeyRelatedField(
        queryset=Category.objects.all(), many=True, write_only=True,
        required=False, source="categories",
    )
    is_myid_verified = serializers.BooleanField(read_only=True)
    user_id = serializers.IntegerField(source="user.id", read_only=True)
    phone = serializers.CharField(source="user.phone", read_only=True)
    full_name = serializers.CharField(source="user.get_full_name", read_only=True)

    class Meta:
        model = WorkerProfile
        fields = (
            "id", "user_id", "phone", "full_name", "daily_rate", "categories",
            "category_ids", "bio", "city", "district", "rating_avg",
            "rating_count", "jobs_completed", "is_blocked", "blocked_reason",
            "is_myid_verified",
        )
        read_only_fields = (
            "rating_avg", "rating_count", "jobs_completed", "is_blocked",
            "blocked_reason",
        )


# How many proof photos we surface per past job on the worker's history.
# Enough to judge quality, small enough that a 5-job history stays light.
MAX_PROOF_PHOTOS_PER_JOB = 6


class WorkerHistoryPhotoSerializer(serializers.Serializer):
    """A past job's proof photo as shown on a worker's public history.

    Deliberately NARROWER than jobs.JobPhotoSerializer. On the job detail
    endpoint proof photos are private to the two parties; here we widen
    visibility on purpose so a prospective hirer can judge past work — but we
    expose only the picture and when it was taken. `latitude`/`longitude`
    (geotags) and `caption` are omitted: where a previous customer lives is
    nobody else's business, and captions can leak job specifics.
    """

    id = serializers.IntegerField(read_only=True)
    image = serializers.SerializerMethodField()
    taken_at = serializers.DateTimeField(read_only=True)

    def get_image(self, obj):
        return _photo_url(obj, self.context)


class WorkerHistoryJobSerializer(serializers.Serializer):
    """Compact view of a completed job for the worker's history."""
    id = serializers.IntegerField(read_only=True)
    title = serializers.CharField(read_only=True)
    category = serializers.CharField(source="category.name", read_only=True)
    city = serializers.CharField(read_only=True)
    days = serializers.IntegerField(read_only=True)
    completed_at = serializers.DateTimeField(read_only=True)
    proof_photos = serializers.SerializerMethodField()

    def get_proof_photos(self, obj):
        """Proof photos across all of this job's days, newest first.

        Reads only from prefetched relations (`work_days` -> `photos`), so the
        caller controls the query count; see WorkerDetailSerializer.
        """
        photos = [
            photo
            for day in obj.work_days.all()
            for photo in day.photos.all()
        ]
        # taken_at is client-supplied and optional; fall back to upload time so
        # the ordering key is never None. id breaks ties deterministically.
        photos.sort(
            key=lambda p: (p.taken_at or p.uploaded_at, p.id), reverse=True,
        )
        return WorkerHistoryPhotoSerializer(
            photos[:MAX_PROOF_PHOTOS_PER_JOB], many=True, context=self.context,
        ).data


class WorkerReviewSerializer(serializers.Serializer):
    """Compact review the worker received."""
    id = serializers.IntegerField(read_only=True)
    rating = serializers.IntegerField(read_only=True)
    comment = serializers.CharField(read_only=True)
    author_name = serializers.SerializerMethodField()
    job_title = serializers.CharField(source="job.title", read_only=True)
    created_at = serializers.DateTimeField(read_only=True)

    def get_author_name(self, obj):
        return obj.author.get_full_name() or obj.author.phone


class WorkerDetailSerializer(WorkerProfileSerializer):
    """Extended worker view: profile + recent completed jobs + recent reviews."""

    avatar = serializers.SerializerMethodField()
    recent_jobs = serializers.SerializerMethodField()
    recent_reviews = serializers.SerializerMethodField()

    class Meta(WorkerProfileSerializer.Meta):
        fields = WorkerProfileSerializer.Meta.fields + (
            "avatar", "recent_jobs", "recent_reviews",
        )

    def get_avatar(self, obj):
        return _avatar_url(obj.user, self.context)

    def get_recent_jobs(self, obj):
        from jobs.models import Job, JobStatus
        qs = (
            Job.objects.filter(worker=obj, status=JobStatus.COMPLETED)
            .select_related("category")
            # Proof photos are surfaced per job (see WorkerHistoryJobSerializer);
            # prefetching days + photos keeps this at a constant 3 queries no
            # matter how many past jobs or photos are involved.
            .prefetch_related("work_days__photos")
            .order_by("-completed_at")[:5]
        )
        return WorkerHistoryJobSerializer(
            qs, many=True, context=self.context,
        ).data

    def get_recent_reviews(self, obj):
        from reviews.models import Review
        qs = (
            Review.objects.filter(subject=obj.user)
            .select_related("author", "job")
            .order_by("-created_at")[:5]
        )
        return WorkerReviewSerializer(qs, many=True).data


class HirerProfileSerializer(serializers.ModelSerializer):
    phone = serializers.CharField(source="user.phone", read_only=True)
    full_name = serializers.CharField(source="user.get_full_name", read_only=True)

    class Meta:
        model = HirerProfile
        fields = (
            "id", "phone", "full_name", "city", "district", "rating_avg",
            "rating_count", "jobs_posted", "is_verified",
        )
        read_only_fields = ("rating_avg", "rating_count", "jobs_posted",
                            "is_verified")


class UserSerializer(serializers.ModelSerializer):
    """The `/api/me/` representation, also embedded in login/register replies.

    Writable surface is deliberately tiny: `first_name`, `last_name` (profile
    edit) and `phone` (change-phone flow). Everything else is server-owned.

    `role` in particular MUST NOT be client-writable: it drives the IsWorker /
    IsHirer permissions and which profile a user gets, so a writable role means
    any account can promote itself into the other side of the marketplace with
    a one-line PATCH. It is set once, at registration.
    """

    worker_profile = WorkerProfileSerializer(read_only=True)
    hirer_profile = HirerProfileSerializer(read_only=True)
    # Read-only by construction (SerializerMethodField); avatar bytes are only
    # accepted through MyAvatarView, which validates and renames the upload.
    avatar = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = (
            "id", "phone", "role", "first_name", "last_name",
            "is_phone_verified", "avatar", "worker_profile", "hirer_profile",
        )
        # NB: `avatar` is intentionally absent -- it is a declared
        # SerializerMethodField and therefore already read-only.
        read_only_fields = ("id", "role", "is_phone_verified")

    def get_avatar(self, obj):
        return _avatar_url(obj, self.context)

    def validate_phone(self, value):
        """Reject a phone that is already spoken for -- as 400, never 500.

        `phone` carries DRF's UniqueValidator for free, but `username` is a
        SECOND unique column holding the same number. A row whose username
        still points at a released number (legacy data, written before we kept
        the two in sync) would collide on the UPDATE and surface as an
        IntegrityError -> 500. Check both columns up front instead.
        """
        qs = User.objects.filter(Q(phone=value) | Q(username=value))
        if self.instance is not None:
            qs = qs.exclude(pk=self.instance.pk)
        if qs.exists():
            raise serializers.ValidationError("Phone already registered.")
        return value

    def update(self, instance, validated_data):
        """Keep `username` in lockstep with `phone`.

        `username` is the USERNAME_FIELD `authenticate()` resolves, and it is
        unique. Letting it keep the OLD number after a phone change means (a)
        the old number still logs into the account and (b) the released number
        can never be registered again. Both are written in one save().
        """
        phone = validated_data.get("phone")
        if phone is not None and phone != instance.username:
            validated_data["username"] = phone
        try:
            with transaction.atomic():
                return super().update(instance, validated_data)
        except IntegrityError:
            # Lost a race with a concurrent registration/phone change.
            raise serializers.ValidationError(
                {"phone": ["Phone already registered."]}
            )


class RegisterSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=20)
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True, min_length=6)
    role = serializers.ChoiceField(choices=[Role.WORKER, Role.HIRER])
    first_name = serializers.CharField(required=False, allow_blank=True)
    last_name = serializers.CharField(required=False, allow_blank=True)

    def validate(self, attrs):
        phone = attrs["phone"]
        email = attrs["email"]
        # `username` mirrors phone (both unique). An *active* account owning the
        # phone is a hard error; an inactive, unverified one (an abandoned
        # registration) is reused below instead of colliding.
        existing = User.objects.filter(Q(phone=phone) | Q(username=phone)).first()
        if existing is not None and existing.is_active:
            raise serializers.ValidationError({"phone": "Phone already registered."})
        # Email must be unique across every *other* account.
        if User.objects.filter(email__iexact=email).exclude(phone=phone).exists():
            raise serializers.ValidationError({"email": "Email already registered."})
        attrs["_existing"] = existing
        return attrs

    def create(self, validated_data):
        existing = validated_data.pop("_existing", None)
        password = validated_data.pop("password")
        phone = validated_data["phone"]
        if existing is not None:
            # Abandoned, unverified registration -> refresh it in place.
            for field in ("email", "role", "first_name", "last_name"):
                if field in validated_data:
                    setattr(existing, field, validated_data[field])
            existing.set_password(password)
            existing.is_active = False
            existing.save()
            user = existing
        else:
            # We log in by phone; username mirrors phone to satisfy AbstractUser.
            # Account stays inactive until the emailed code is confirmed.
            user = User(username=phone, is_active=False, **validated_data)
            user.set_password(password)
            user.save()  # post_save signal provisions profile + wallet
        issue_code(user)
        return user


class ChangePasswordSerializer(serializers.Serializer):
    """In-session password change: current + new password.

    Field presence/blankness is enforced by CharField (required, non-blank),
    so missing/blank inputs return 400 before we ever touch the DB. The new
    password is run through Django's AUTH_PASSWORD_VALIDATORS; the current
    password is verified in the view (which owns `request.user`).
    """

    current_password = serializers.CharField(write_only=True)
    new_password = serializers.CharField(write_only=True)

    def validate_new_password(self, value):
        user = self.context["request"].user
        try:
            validate_password(value, user=user)
        except DjangoValidationError as exc:
            raise serializers.ValidationError(list(exc.messages))
        return value


class PhoneTokenObtainPairSerializer(TokenObtainPairSerializer):
    """Authenticate with phone + password instead of username."""

    username_field = "phone"

    def __init__(self, *args, **kwargs):
        super().__init__(*args, **kwargs)
        self.fields["phone"] = serializers.CharField()
        self.fields.pop("username", None)

    def validate(self, attrs):
        phone = attrs.get("phone")
        password = attrs.get("password")
        user = authenticate(
            request=self.context.get("request"),
            username=phone, password=password,
        )
        # `authenticate` uses USERNAME_FIELD (username), which equals phone.
        if user is None:
            try:
                u = User.objects.get(phone=phone)
                user = authenticate(
                    request=self.context.get("request"),
                    username=u.username, password=password,
                )
            except User.DoesNotExist:
                user = None
        if user is None:
            raise serializers.ValidationError("Invalid phone or password.")

        refresh = RefreshToken.for_user(user)
        return {
            "refresh": str(refresh),
            "access": str(refresh.access_token),
            "user": UserSerializer(user).data,
        }
