"""Accounts: users, worker & hirer profiles, and myID verification.

Roles
-----
A user is either a WORKER (mardikor) or a HIRER. Admins are staff users.
We keep a single custom User and attach a role-specific profile so a phone
number / login is reused if someone is ever both.

myID
----
myID (https://myid.uz) is Uzbekistan's national identity verification
platform. Workers must be myID-verified before they can accept jobs. The
actual myID OAuth/SDK call happens in Phase 2 (the API layer); here we model
the verification *record* and its status so the rest of the system can depend
on it. `MyIDVerification.status == VERIFIED` is the gate.
"""
from datetime import timedelta

from django.contrib.auth.models import AbstractUser
from django.db import models
from django.utils import timezone


class Role(models.TextChoices):
    WORKER = "worker", "Worker"
    HIRER = "hirer", "Hirer"
    ADMIN = "admin", "Admin"


class User(AbstractUser):
    """Custom user keyed by phone number (the primary identifier in UZ)."""

    # We keep `username` from AbstractUser for admin compatibility but log in
    # with phone. Phone is the real unique identifier.
    phone = models.CharField(max_length=20, unique=True)
    role = models.CharField(max_length=10, choices=Role.choices, default=Role.HIRER)
    is_phone_verified = models.BooleanField(default=False)
    is_email_verified = models.BooleanField(default=False)
    # Profile photo, shown to hirers browsing workers and vice versa.
    avatar = models.ImageField(upload_to="avatars/%Y/%m/", null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    REQUIRED_FIELDS = ["phone"]  # still uses `username` as USERNAME_FIELD

    @property
    def is_worker(self) -> bool:
        return self.role == Role.WORKER

    @property
    def is_hirer(self) -> bool:
        return self.role == Role.HIRER

    def __str__(self) -> str:
        return f"{self.get_full_name() or self.username} ({self.role})"


class EmailVerification(models.Model):
    """A pending 6-digit email confirmation code for a not-yet-active account.

    One row per user (created at registration, refreshed on resend). The account
    stays `is_active=False` until the code is confirmed.
    """

    CODE_TTL = timedelta(minutes=10)
    RESEND_COOLDOWN = timedelta(seconds=60)
    MAX_ATTEMPTS = 5

    user = models.OneToOneField(
        User, on_delete=models.CASCADE, related_name="email_verification"
    )
    code = models.CharField(max_length=6)
    created_at = models.DateTimeField(auto_now_add=True)
    expires_at = models.DateTimeField()
    last_sent_at = models.DateTimeField(default=timezone.now)
    attempts = models.PositiveSmallIntegerField(default=0)

    def is_expired(self) -> bool:
        return timezone.now() >= self.expires_at

    def can_resend(self) -> bool:
        return timezone.now() - self.last_sent_at >= self.RESEND_COOLDOWN

    def __str__(self) -> str:
        return f"EmailVerification({self.user.phone})"


class Category(models.Model):
    """A type of work, e.g. cleaning, moving, repair, gardening, construction."""

    name = models.CharField(max_length=80, unique=True)
    name_uz = models.CharField(max_length=80, blank=True)
    name_ru = models.CharField(max_length=80, blank=True)
    icon = models.CharField(max_length=80, blank=True)
    is_active = models.BooleanField(default=True)

    class Meta:
        verbose_name_plural = "categories"
        ordering = ["name"]

    def __str__(self) -> str:
        return self.name


class MyIDStatus(models.TextChoices):
    PENDING = "pending", "Pending"
    VERIFIED = "verified", "Verified"
    FAILED = "failed", "Failed"


class MyIDVerification(models.Model):
    """Record of a user's identity check against myID.

    `pinfl` is the Uzbek personal identification number. We store only what we
    need to prove the check happened; raw documents should NOT be persisted in
    production beyond what compliance requires.
    """

    user = models.OneToOneField(User, on_delete=models.CASCADE, related_name="myid")
    status = models.CharField(
        max_length=10, choices=MyIDStatus.choices, default=MyIDStatus.PENDING
    )
    pinfl = models.CharField("PINFL", max_length=14, blank=True)
    full_name = models.CharField(max_length=255, blank=True)
    birth_date = models.DateField(null=True, blank=True)
    # Opaque reference returned by myID for audit; not the document itself.
    provider_reference = models.CharField(max_length=128, blank=True)
    verified_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    def mark_verified(self, *, pinfl="", full_name="", reference=""):
        self.status = MyIDStatus.VERIFIED
        self.pinfl = pinfl or self.pinfl
        self.full_name = full_name or self.full_name
        self.provider_reference = reference or self.provider_reference
        self.verified_at = timezone.now()
        self.save(update_fields=[
            "status", "pinfl", "full_name", "provider_reference",
            "verified_at",
        ])

    @property
    def is_verified(self) -> bool:
        return self.status == MyIDStatus.VERIFIED

    def __str__(self) -> str:
        return f"myID[{self.status}] for {self.user.phone}"


class WorkerProfile(models.Model):
    """A worker (mardikor): publishes a daily rate, builds a verified history."""

    user = models.OneToOneField(
        User, on_delete=models.CASCADE, related_name="worker_profile"
    )
    # Daily rate in UZS. Minimum job length is one full day, so this is the
    # base unit of pricing and of commission.
    daily_rate = models.DecimalField(max_digits=12, decimal_places=2, default=0)
    categories = models.ManyToManyField(Category, blank=True, related_name="workers")
    bio = models.TextField(blank=True)
    city = models.CharField(max_length=120, blank=True)
    district = models.CharField(max_length=120, blank=True)
    # Cached reputation stats (kept in sync by the reviews app).
    rating_avg = models.DecimalField(max_digits=3, decimal_places=2, default=0)
    rating_count = models.PositiveIntegerField(default=0)
    jobs_completed = models.PositiveIntegerField(default=0)
    # A blocked worker cannot accept new jobs (e.g. failed to upload proof,
    # or insufficient wallet balance). Cleared by admin or by resolving cause.
    is_blocked = models.BooleanField(default=False)
    blocked_reason = models.CharField(max_length=255, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    @property
    def is_myid_verified(self) -> bool:
        myid = getattr(self.user, "myid", None)
        return bool(myid and myid.is_verified)

    def __str__(self) -> str:
        return f"Worker {self.user.phone} @ {self.daily_rate}/day"


class HirerProfile(models.Model):
    """Someone who posts jobs and hires workers."""

    user = models.OneToOneField(
        User, on_delete=models.CASCADE, related_name="hirer_profile"
    )
    city = models.CharField(max_length=120, blank=True)
    district = models.CharField(max_length=120, blank=True)
    rating_avg = models.DecimalField(max_digits=3, decimal_places=2, default=0)
    rating_count = models.PositiveIntegerField(default=0)
    jobs_posted = models.PositiveIntegerField(default=0)
    # Lighter verification than workers, but still recommended for safety.
    is_verified = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)

    def __str__(self) -> str:
        return f"Hirer {self.user.phone}"
