from django.contrib.auth import authenticate
from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError as DjangoValidationError
from rest_framework import serializers
from rest_framework_simplejwt.serializers import TokenObtainPairSerializer
from rest_framework_simplejwt.tokens import RefreshToken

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


class WorkerHistoryJobSerializer(serializers.Serializer):
    """Compact view of a completed job for the worker's history."""
    id = serializers.IntegerField(read_only=True)
    title = serializers.CharField(read_only=True)
    category = serializers.CharField(source="category.name", read_only=True)
    city = serializers.CharField(read_only=True)
    days = serializers.IntegerField(read_only=True)
    completed_at = serializers.DateTimeField(read_only=True)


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
            .order_by("-completed_at")[:5]
        )
        return WorkerHistoryJobSerializer(qs, many=True).data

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
    worker_profile = WorkerProfileSerializer(read_only=True)
    hirer_profile = HirerProfileSerializer(read_only=True)
    avatar = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = (
            "id", "phone", "role", "first_name", "last_name",
            "is_phone_verified", "avatar", "worker_profile", "hirer_profile",
        )
        read_only_fields = ("is_phone_verified",)

    def get_avatar(self, obj):
        return _avatar_url(obj, self.context)


class RegisterSerializer(serializers.Serializer):
    phone = serializers.CharField(max_length=20)
    password = serializers.CharField(write_only=True, min_length=6)
    role = serializers.ChoiceField(choices=[Role.WORKER, Role.HIRER])
    first_name = serializers.CharField(required=False, allow_blank=True)
    last_name = serializers.CharField(required=False, allow_blank=True)

    def validate_phone(self, value):
        if User.objects.filter(phone=value).exists():
            raise serializers.ValidationError("Phone already registered.")
        return value

    def create(self, validated_data):
        password = validated_data.pop("password")
        phone = validated_data["phone"]
        # We log in by phone; username mirrors phone to satisfy AbstractUser.
        user = User(username=phone, **validated_data)
        user.set_password(password)
        user.save()  # post_save signal provisions profile + wallet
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
