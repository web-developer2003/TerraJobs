import uuid

from django.utils import timezone
from rest_framework import filters, generics, status, viewsets
from rest_framework.decorators import action
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework_simplejwt.token_blacklist.models import (
    BlacklistedToken,
    OutstandingToken,
)
from rest_framework_simplejwt.tokens import RefreshToken
from rest_framework_simplejwt.views import TokenObtainPairView

from .email_verification import issue_code
from .models import Category, EmailVerification, Role, User, WorkerProfile
from .permissions import IsWorker
from .serializers import (
    CategorySerializer,
    ChangePasswordSerializer,
    PhoneTokenObtainPairSerializer,
    RegisterSerializer,
    UserSerializer,
    WorkerDetailSerializer,
    WorkerProfileSerializer,
)


class PhoneTokenObtainPairView(TokenObtainPairView):
    serializer_class = PhoneTokenObtainPairSerializer


class RegisterView(generics.CreateAPIView):
    serializer_class = RegisterSerializer
    permission_classes = [AllowAny]

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        user = serializer.save()
        # No tokens yet: the account is inactive until the emailed code is
        # confirmed at /auth/verify-email/.
        return Response(
            {"detail": "Verification code sent", "phone": user.phone},
            status=status.HTTP_201_CREATED,
        )


class VerifyEmailView(APIView):
    """Confirm the emailed code -> activate the account and return JWT tokens."""

    permission_classes = [AllowAny]

    def post(self, request):
        phone = request.data.get("phone")
        code = request.data.get("code")
        if not phone or not code:
            return Response(
                {"detail": "phone and code are required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        ev = (
            EmailVerification.objects.select_related("user")
            .filter(user__phone=phone)
            .first()
        )
        if ev is None:
            return Response(
                {"detail": "No pending verification for this phone."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if ev.attempts >= EmailVerification.MAX_ATTEMPTS:
            return Response(
                {"detail": "Too many attempts. Request a new code."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if ev.is_expired():
            return Response(
                {"detail": "Code expired. Request a new code."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if code != ev.code:
            ev.attempts += 1
            ev.save(update_fields=["attempts"])
            return Response(
                {"detail": "Invalid code."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        user = ev.user
        user.is_active = True
        user.is_email_verified = True
        user.save(update_fields=["is_active", "is_email_verified"])
        ev.delete()
        refresh = RefreshToken.for_user(user)
        return Response(
            {
                "refresh": str(refresh),
                "access": str(refresh.access_token),
                "user": UserSerializer(user).data,
            },
            status=status.HTTP_200_OK,
        )


class ResendCodeView(APIView):
    """Re-issue a verification code (60s cooldown between sends)."""

    permission_classes = [AllowAny]

    def post(self, request):
        phone = request.data.get("phone")
        if not phone:
            return Response(
                {"detail": "phone is required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        ev = (
            EmailVerification.objects.select_related("user")
            .filter(user__phone=phone)
            .first()
        )
        if ev is None:
            return Response(
                {"detail": "No pending verification for this phone."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if not ev.can_resend():
            return Response(
                {"detail": "Please wait before requesting another code."},
                status=status.HTTP_429_TOO_MANY_REQUESTS,
            )
        issue_code(ev.user)
        return Response(
            {"detail": "Verification code re-sent."},
            status=status.HTTP_200_OK,
        )


class MeView(generics.RetrieveUpdateAPIView):
    serializer_class = UserSerializer
    permission_classes = [IsAuthenticated]

    def get_object(self):
        return self.request.user


class MyAvatarView(APIView):
    """Upload or clear the current user's profile photo.

    POST: multipart, file field `image` -> sets request.user.avatar.
    DELETE: clears the avatar (file + field).
    Both return the updated UserSerializer, with request context so the
    avatar URL comes back absolute.
    """

    permission_classes = [IsAuthenticated]

    MAX_AVATAR_BYTES = 5 * 1024 * 1024  # 5 MB
    # Pillow format -> the extension we store it under. The keys ARE the
    # allowlist, so the two can never drift apart.
    AVATAR_FORMAT_EXTENSIONS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}
    ALLOWED_AVATAR_FORMATS = frozenset(AVATAR_FORMAT_EXTENSIONS)

    def post(self, request, *args, **kwargs):
        image = request.FILES.get("image")
        if not image:
            return Response(
                {"detail": "image is required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if image.size > self.MAX_AVATAR_BYTES:
            return Response(
                {"detail": "Image too large (max 5 MB)."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        # Decide from the DECODED bytes, never the client-declared content
        # type: mobile pickers routinely upload as application/octet-stream
        # (and a Content-Type header is attacker-controlled anyway). Pillow
        # both proves it's a real raster image and tells us the true format,
        # so an HTML/SVG/script payload can never be stored under media/.
        try:
            from PIL import Image
            image.seek(0)
            probe = Image.open(image)
            fmt = (probe.format or "").upper()
            probe.verify()
            image.seek(0)
        except Exception:
            return Response(
                {"detail": "File is not a valid image."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        if fmt not in self.ALLOWED_AVATAR_FORMATS:
            return Response(
                {"detail": "Unsupported image type; use JPEG, PNG, or WebP."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        user = request.user
        # NEVER reuse the client-supplied filename. Pillow proves the BYTES
        # are a raster image, but the stored name is what the media server
        # types the response on the way out: a PNG/HTML polyglot uploaded as
        # "evil.html" would be served as text/html from our own origin, i.e.
        # stored XSS against every session on that domain. Derive the whole
        # name ourselves from the DETECTED format; the uuid also stops one
        # upload from overwriting another.
        safe_name = "avatar_{}_{}.{}".format(
            user.pk, uuid.uuid4().hex,
            self.AVATAR_FORMAT_EXTENSIONS[fmt],
        )
        # save=False: write the file + set the field, then persist just the
        # one column (avoids clobbering concurrent writes to the user row).
        user.avatar.save(safe_name, image, save=False)
        user.save(update_fields=["avatar"])
        return Response(UserSerializer(user, context={"request": request}).data)

    def delete(self, request, *args, **kwargs):
        user = request.user
        # FieldFile.delete(save=True) removes the stored file, clears the
        # field, and saves the model in one call; it's a no-op if unset.
        user.avatar.delete(save=True)
        return Response(UserSerializer(user, context={"request": request}).data)


class ChangePasswordView(APIView):
    """In-session password change for the authenticated user.

    Verifies the current password, validates the new one against
    AUTH_PASSWORD_VALIDATORS, then updates the hash.

    Session handling: people change their password precisely because they
    think someone else has it, so every OUTSTANDING refresh token for the
    account is blacklisted -- otherwise a stolen refresh token would keep
    minting access tokens for the full REFRESH_TOKEN_LIFETIME (30 days) after
    the change, which defeats the point of changing it. To keep the caller's
    own session seamless we then issue a FRESH pair and return it, so clients
    must store `access`/`refresh` from this response. The access token the
    request arrived with keeps working until it expires (JWTs are stateless);
    that window is bounded by ACCESS_TOKEN_LIFETIME.
    """

    permission_classes = [IsAuthenticated]

    def post(self, request, *args, **kwargs):
        serializer = ChangePasswordSerializer(
            data=request.data, context={"request": request}
        )
        serializer.is_valid(raise_exception=True)
        user = request.user
        if not user.check_password(serializer.validated_data["current_password"]):
            return Response(
                {"detail": "Current password is incorrect."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        user.set_password(serializer.validated_data["new_password"])
        user.save(update_fields=["password"])
        self._revoke_refresh_tokens(user)
        # Minted AFTER the revocation sweep so it isn't blacklisted itself.
        refresh = RefreshToken.for_user(user)
        return Response({
            "detail": "Password changed.",
            "access": str(refresh.access_token),
            "refresh": str(refresh),
        })

    @staticmethod
    def _revoke_refresh_tokens(user):
        """Blacklist every unexpired refresh token issued to `user`.

        Already-expired tokens are skipped: they are rejected on their `exp`
        anyway, and blacklisting them only grows the table.
        """
        outstanding = OutstandingToken.objects.filter(
            user=user, expires_at__gt=timezone.now(),
        )
        for token in outstanding:
            BlacklistedToken.objects.get_or_create(token=token)


class CategoryViewSet(viewsets.ReadOnlyModelViewSet):
    queryset = Category.objects.filter(is_active=True)
    serializer_class = CategorySerializer
    permission_classes = [AllowAny]
    pagination_class = None


class WorkerViewSet(viewsets.ReadOnlyModelViewSet):
    """Browse-and-invite: hirers list/inspect workers, filtered & ranked."""

    serializer_class = WorkerProfileSerializer
    permission_classes = [IsAuthenticated]
    filter_backends = [filters.OrderingFilter, filters.SearchFilter]
    ordering_fields = ["rating_avg", "daily_rate", "jobs_completed"]
    ordering = ["-rating_avg"]
    search_fields = ["user__first_name", "city", "district", "bio"]

    def get_serializer_class(self):
        if self.action == "retrieve":
            return WorkerDetailSerializer
        return WorkerProfileSerializer

    def get_queryset(self):
        qs = (
            WorkerProfile.objects.filter(is_blocked=False)
            .select_related("user")
            .prefetch_related("categories")
        )
        category = self.request.query_params.get("category")
        if category:
            qs = qs.filter(categories__id=category)
        city = self.request.query_params.get("city")
        if city:
            qs = qs.filter(city__iexact=city)
        return qs.distinct()


class MyWorkerProfileView(generics.RetrieveUpdateAPIView):
    """Worker edits their own profile (daily rate, categories, bio, location)."""

    serializer_class = WorkerProfileSerializer
    permission_classes = [IsWorker]

    def get_object(self):
        return self.request.user.worker_profile


class MyIDVerifyView(generics.GenericAPIView):
    """Stub for the myID verification handshake.

    Phase 2 real implementation: redirect the worker to myID's OAuth flow, then
    exchange the returned code for verified identity data here. For now this
    endpoint marks the worker verified so the rest of the flow is testable.
    Replace `_call_myid` with the real provider call before launch.
    """

    permission_classes = [IsWorker]

    def post(self, request, *args, **kwargs):
        code = request.data.get("code", "")
        identity = self._call_myid(code)
        if not identity:
            return Response(
                {"detail": "myID verification failed."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        myid = request.user.myid
        myid.mark_verified(
            pinfl=identity.get("pinfl", ""),
            full_name=identity.get("full_name", ""),
            reference=identity.get("reference", ""),
        )
        return Response({"status": myid.status, "verified_at": myid.verified_at})

    def _call_myid(self, code):
        # TODO(phase 2): real myID OAuth/token exchange using credentials.
        # Returning a stub identity so the worker can be verified in dev.
        return {
            "pinfl": "00000000000000",
            "full_name": self.request.user.get_full_name() or "Verified User",
            "reference": f"dev-{timezone.now().timestamp()}",
        }
