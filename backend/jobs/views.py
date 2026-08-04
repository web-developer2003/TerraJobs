import io
import uuid
from decimal import Decimal, InvalidOperation

from django.core.files.base import ContentFile
from django.db.models import Q
from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsHirer, IsWorker
from siteconfig.models import AppSettings

from . import services
from .models import (
    Job,
    JobApplication,
    JobAssignment,
    JobDay,
    JobPhoto,
    JobStatus,
)
from .serializers import (
    JobApplicationSerializer,
    JobCreateSerializer,
    JobDaySerializer,
    JobDetailSerializer,
    JobListSerializer,
    JobPhotoSerializer,
)


def _worker_profile_or_403(request):
    """Fetch the worker profile, raising PermissionDenied if not found.

    Defense-in-depth: guards against users whose role was changed to 'worker'
    after account creation, who would have no WorkerProfile row.
    """
    from accounts.models import WorkerProfile
    try:
        return WorkerProfile.objects.get(user=request.user)
    except WorkerProfile.DoesNotExist:
        raise PermissionDenied("Worker profile not found.")


# --- feed-filter parsing helpers --------------------------------------------
# All parsers are defensive: a bad/blank value yields None so the caller simply
# skips that filter (never a 500 from a malformed query param).

_TRUTHY = {"1", "true", "yes", "on"}

# Largest integer any supported backend will accept in an id column. `int()`
# happily parses bigger values, but handing one to the DB raises OverflowError
# ("Python int too large to convert to SQLite INTEGER") -> 500.
_PK_MAX = 2 ** 63 - 1

# Widest magnitude the estimated_budget column can hold
# (max_digits=12, decimal_places=2 -> 10 integer digits).
_BUDGET_MAX = Decimal("9999999999.99")


def _parse_int(value, *, minimum=None, maximum=None):
    """Parse an int, returning None for anything unusable or out of bounds."""
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return None
    if minimum is not None and parsed < minimum:
        return None
    if maximum is not None and parsed > maximum:
        return None
    return parsed


def _parse_decimal(value):
    try:
        parsed = Decimal(str(value))
    except (TypeError, ValueError, InvalidOperation):
        return None
    # NaN / sNaN / +-Infinity parse cleanly here but are rejected further down
    # by DecimalField.to_python with an unhandled ValidationError -> 500.
    if not parsed.is_finite():
        return None
    # Finite-but-absurd bounds (1e30, 1e999999) are clamped rather than
    # dropped: dropping would flip a "budget >= 1e30" filter into "no filter"
    # and return everything, and passing them through explodes with
    # decimal.InvalidOperation when the backend quantizes the value to the
    # column's precision (every backend except sqlite).
    if parsed > _BUDGET_MAX:
        return _BUDGET_MAX
    if parsed < -_BUDGET_MAX:
        return -_BUDGET_MAX
    return parsed


def _is_truthy(value):
    return value is not None and str(value).strip().lower() in _TRUTHY


# Proof photos we accept, mapped to the extension we store them under.
_PROOF_FORMATS = {"JPEG": "jpg", "PNG": "png", "WEBP": "webp"}
_MAX_PROOF_BYTES = 10 * 1024 * 1024  # 10 MB


def _sanitized_image(uploaded, *, owner_id):
    """Re-encode an upload with ALL metadata dropped, under a safe filename.

    Two reasons this is not optional:

    * Proof photos are surfaced on a worker's public profile so a prospective
      hirer can judge past work. `WorkerHistoryPhotoSerializer` strips the
      latitude/longitude columns — but the JPEG bytes themselves still carried
      GPS EXIF, leaking exactly the location the serializer claims to hide.
      Re-encoding a freshly decoded image without passing `exif=`/`pnginfo=`
      drops every metadata block, GPS included.
    * The client-supplied filename is never trusted: a genuine image named
      ``evil.html`` would otherwise be written under MEDIA_ROOT and served as
      ``text/html`` from the API origin — stored XSS. The stored name is
      derived from the format Pillow actually detected.

    Returns a Django file ready to assign to an ImageField, or None when the
    payload is not a decodable raster in an allowed format (caller rejects).
    """
    from PIL import Image

    if uploaded.size > _MAX_PROOF_BYTES:
        return None
    try:
        uploaded.seek(0)
        img = Image.open(uploaded)
        fmt = (img.format or "").upper()
        if fmt not in _PROOF_FORMATS:
            return None
        img.load()  # decode now: also proves the bytes are a real image
    except Exception:
        return None

    out = io.BytesIO()
    save_kwargs = {}
    if fmt == "JPEG":
        if img.mode not in ("RGB", "L"):
            img = img.convert("RGB")
        save_kwargs = {"quality": 88, "optimize": True}
    img.save(out, format=fmt, **save_kwargs)
    out.seek(0)
    name = f"proof_{owner_id}_{uuid.uuid4().hex}.{_PROOF_FORMATS[fmt]}"
    return ContentFile(out.read(), name=name)


class JobViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    # Jobs change state only through the explicit lifecycle actions below
    # (apply/offer/accept/start/cancel/...). Generic PATCH/PUT/DELETE would
    # bypass the money flow, so they are disabled outright — 405 for
    # everyone, including the owner. The @action endpoints all use POST,
    # which stays allowed.
    http_method_names = ["get", "post", "head", "options"]

    # JobError (and the wallet domain errors) raised by the service layer are
    # translated to 4xx JSON by config.exception_handler — no per-action
    # try/except needed here.

    def get_serializer_class(self):
        if self.action == "create":
            return JobCreateSerializer
        if self.action == "list":
            return JobListSerializer
        return JobDetailSerializer

    # Allow-listed feed orderings. User-supplied `ordering` is matched against
    # this set exactly — never fed raw into order_by. Default (unset / unknown)
    # falls back to the model Meta ordering (-created_at).
    ORDERING_ALLOWLIST = frozenset({
        "-created_at", "created_at",
        "estimated_budget", "-estimated_budget",
        "days", "-days",
    })

    def get_queryset(self):
        qs = Job.objects.select_related(
            "category", "hirer__user", "worker__user"
        ).prefetch_related(
            "work_days", "applications",
            # The crew list (JobDetailSerializer.assignments) and the party
            # gating both walk every assignment -> prefetch the worker+user and
            # each assignment's own day track to keep this O(1) queries.
            "assignments__worker__user", "assignments__days",
        )
        params = self.request.query_params
        user = self.request.user

        # Offers tab (worker-only): jobs where this worker has an open OFFERED
        # application. Ignored for non-workers (falls through to normal feed).
        if _is_truthy(params.get("offered_to_me")) and user.is_worker:
            return qs.filter(
                # Only offers the worker can still act on: accept_offer ->
                # attach_worker refuses anything that is not POSTED, and
                # cancelling a job leaves its OFFERED applications behind, so
                # without this the tab lists dead offers.
                status=JobStatus.POSTED,
                applications__worker__user=user,
                applications__status=JobApplication.Status.OFFERED,
            ).distinct()

        mine = params.get("mine")
        if mine in ("hirer", "worker"):
            if mine == "hirer":
                qs = qs.filter(hirer__user=user)
            else:
                # A worker's jobs are found through their ASSIGNMENTS (a job may
                # hire several workers, and only the first one lands in the
                # legacy `Job.worker` mirror). The mirror is still OR-ed in so
                # pre-JobAssignment rows keep showing up.
                # Cancelled assignments are deliberately NOT excluded: cancel
                # marks every assignment CANCELLED, and the worker's history tab
                # must still list the job it cancelled.
                qs = qs.filter(
                    Q(assignments__worker__user=user) | Q(worker__user=user)
                ).distinct()
            # Honor an optional ?status=<csv> so active/history tabs can scope
            # to specific lifecycle states (absent/empty = all of the user's).
            statuses = self._parse_statuses(params.get("status"))
            if statuses:
                qs = qs.filter(status__in=statuses)
            return qs

        # Default feed: open postings, newest first, with optional filters.
        if self.action == "list":
            qs = qs.filter(status=JobStatus.POSTED)
            # Same defensive parsing as the other feed filters: a non-numeric
            # (or absurd) category id must be ignored, not 500.
            category = _parse_int(
                params.get("category"), minimum=1, maximum=_PK_MAX)
            if category is not None:
                qs = qs.filter(category_id=category)
            if params.get("city"):
                qs = qs.filter(city__iexact=params["city"])

            # Price bounds on estimated_budget. NULL-budget rows compare as
            # NULL (never true), so they are naturally EXCLUDED whenever a
            # bound is supplied — exactly the contracted behavior.
            min_price = _parse_decimal(params.get("min_price"))
            if min_price is not None:
                qs = qs.filter(estimated_budget__gte=min_price)
            max_price = _parse_decimal(params.get("max_price"))
            if max_price is not None:
                qs = qs.filter(estimated_budget__lte=max_price)

            days = _parse_int(params.get("days"))
            if days is not None:
                qs = qs.filter(days=days)

            search = params.get("search")
            if search:
                qs = qs.filter(
                    Q(title__icontains=search)
                    | Q(description__icontains=search)
                )

            ordering = params.get("ordering")
            if ordering in self.ORDERING_ALLOWLIST:
                qs = qs.order_by(ordering)
        return qs

    @staticmethod
    def _parse_statuses(raw):
        """Parse a comma-separated `status` param into valid JobStatus values.

        Unknown tokens are dropped; an empty/blank param yields an empty list
        (caller then applies no status filter).
        """
        if not raw:
            return []
        valid = set(JobStatus.values)
        return [s for s in (t.strip() for t in raw.split(",")) if s in valid]

    def perform_create(self, serializer):
        # Route through the service layer so business side effects (the
        # hirer's jobs_posted counter) actually run. The non-hirer case is
        # already rejected with 403 in create() below.
        # Fetch a fresh profile from the DB to avoid stale cached values on
        # the request.user object (which can carry the pre-request snapshot).
        from accounts.models import HirerProfile
        try:
            hirer = HirerProfile.objects.get(user=self.request.user)
        except HirerProfile.DoesNotExist:
            raise PermissionDenied("Only hirers can post jobs.")
        serializer.instance = services.post_job(
            hirer=hirer,
            **serializer.validated_data,
        )

    def create(self, request, *args, **kwargs):
        if not request.user.is_hirer:
            return Response({"detail": "Only hirers can post jobs."},
                            status=status.HTTP_403_FORBIDDEN)
        return super().create(request, *args, **kwargs)

    # --- worker actions ---------------------------------------------
    @action(detail=True, methods=["post"], permission_classes=[IsWorker])
    def apply(self, request, pk=None):
        job = self.get_object()
        worker_profile = _worker_profile_or_403(request)
        application = services.apply_to_job(
            job=job, worker_profile=worker_profile,
            message=request.data.get("message", ""),
        )
        return Response(JobApplicationSerializer(application).data,
                        status=status.HTTP_201_CREATED)

    # --- hirer actions ----------------------------------------------
    @action(detail=True, methods=["get"], permission_classes=[IsHirer])
    def applications(self, request, pk=None):
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        # Only applications the hirer can still act on. A crew job fills one
        # slot at a time, so returning ACCEPTED/REJECTED/DECLINED rows too put
        # already-hired workers back in the applicants list with a live "Offer"
        # button that 400s on tap. The hired crew is listed separately, by the
        # job detail's `assignments`.
        qs = job.applications.filter(
            status__in=[
                JobApplication.Status.APPLIED,
                JobApplication.Status.OFFERED,
            ],
        ).select_related("worker__user")
        return Response(JobApplicationSerializer(qs, many=True).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer])
    def attach(self, request, pk=None):
        """Hirer directly attaches a worker (legacy / admin path).

        Normal flow now goes through `offer` + worker `accept`; this skips
        the worker confirmation and is kept for backward compatibility.
        """
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        job = services.attach_worker(
            job=job, worker_profile=worker,
            scheduled_start_date=request.data.get("scheduled_start_date"),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer], url_path="offer")
    def offer(self, request, pk=None):
        """Hirer offers the job to a specific worker who applied."""
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        application = services.offer_to_worker(job=job, worker_profile=worker)
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer],
            url_path="rescind-offer")
    def rescind_offer(self, request, pk=None):
        """Hirer takes back an open offer before the worker has responded."""
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        worker_id = request.data.get("worker_id")
        from accounts.models import WorkerProfile
        try:
            worker = WorkerProfile.objects.get(pk=worker_id)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        application = services.decline_offer(
            job=job, worker_profile=worker, by_hirer=True,
        )
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="accept-offer")
    def accept_offer(self, request, pk=None):
        """Worker accepts a hirer's open offer."""
        job = self.get_object()
        worker_profile = _worker_profile_or_403(request)
        job = services.accept_offer(
            job=job, worker_profile=worker_profile,
            scheduled_start_date=request.data.get("scheduled_start_date"),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="decline-offer")
    def decline_offer(self, request, pk=None):
        """Worker declines a hirer's open offer; job stays open for others."""
        job = self.get_object()
        worker_profile = _worker_profile_or_403(request)
        application = services.decline_offer(
            job=job, worker_profile=worker_profile,
        )
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsHirer],
            url_path="workers-needed")
    def workers_needed(self, request, pk=None):
        """Hirer edits how many workers the job needs.

        The rules (only while POSTED/ATTACHED, never below the number already
        hired, raising it reopens a full job) live in the service; JobError
        comes back as a 400 through config.exception_handler.
        """
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        wanted = _parse_int(request.data.get("workers_needed"), minimum=1)
        if wanted is None:
            return Response(
                {"detail": "workers_needed must be a whole number, 1 or more."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        job = services.set_workers_needed(job=job, workers_needed=wanted)
        return Response(
            JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"])
    def start(self, request, pk=None):
        job = self.get_object()
        if request.user.id not in _job_party_user_ids(job):
            return Response(status=status.HTTP_403_FORBIDDEN)
        job = services.start_job(job=job)
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker])
    def leave(self, request, pk=None):
        """A hired worker walks off THEIR OWN assignment.

        The worker-side counterpart to the hirer's `cancel`: it releases only
        this worker's remaining commission, releases only their days and frees
        only their slot. Whether they actually hold a live assignment is
        decided (under a row lock) by the service, which raises JobError -> 400
        for anyone who does not.
        """
        job = self.get_object()
        worker_profile = _worker_profile_or_403(request)
        job = services.leave_job(
            job=job, worker_profile=worker_profile,
            reason=request.data.get("reason", ""),
        )
        return Response(
            JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        """Cancel the WHOLE job — hirer only.

        Cancelling ends every assignment and releases every worker's reserve,
        so a crew member must not be able to fire the rest of the crew: a
        worker leaves via `leave` instead.
        """
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        job = services.cancel_job(
            job=job, by_user=request.user,
            reason=request.data.get("reason", ""),
        )
        return Response(JobDetailSerializer(job, context={"request": request}).data)


def _job_party_user_ids(job):
    """User ids allowed to drive a job: the hirer + EVERY hired worker.

    Reads the assignments (the authoritative crew list) and keeps the legacy
    `Job.worker` mirror in the set so rows predating JobAssignment still work.
    """
    allowed = {job.hirer.user_id}
    if job.worker_id:
        allowed.add(job.worker.user_id)
    allowed.update(
        job.assignments.exclude(
            status=JobAssignment.Status.CANCELLED
        ).values_list("worker__user_id", flat=True)
    )
    return allowed


def _get_day(pk):
    return JobDay.objects.select_related(
        "job__hirer__user", "job__worker__user", "assignment__worker__user"
    ).get(pk=pk)


def _day_belongs_to(day, user):
    """Whether `user` is the worker who owes THIS day's work.

    A day belongs to one assignment, so on a multi-worker job worker A must not
    be able to upload proof (or mark done) on worker B's day. Days created
    before JobAssignment existed have no assignment and fall back to the legacy
    `Job.worker` mirror.
    """
    if day.assignment_id:
        return (
            day.assignment.status != JobAssignment.Status.CANCELLED
            and day.assignment.worker.user_id == user.id
        )
    return bool(day.job.worker_id) and day.job.worker.user_id == user.id


class UploadProofView(APIView):
    """Worker uploads proof photo(s) for one day of a job."""

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not _day_belongs_to(day, request.user):
            return Response(status=status.HTTP_403_FORBIDDEN)

        images = request.FILES.getlist("images")
        # Proof is server-enforced (LOCKED contract #6): an empty upload is a
        # second photo-less completion path, so gate it exactly like
        # MarkDayDoneView — otherwise a worker completes a day with zero proof
        # (and starts the auto-confirm/commission clock) despite proof_required.
        if AppSettings.load().proof_required and not images:
            return Response(
                {"detail": "Proof photo required."},
                status=status.HTTP_400_BAD_REQUEST,
            )
        # Sanitize every file BEFORE writing any of them, so a bad photo in a
        # multi-file upload can't leave a half-recorded day behind.
        sanitized = []
        for f in images:
            safe = _sanitized_image(f, owner_id=request.user.id)
            if safe is None:
                return Response(
                    {"detail": "Proof must be a JPEG, PNG or WebP image "
                               "under 10 MB."},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            sanitized.append(safe)
        for safe in sanitized:
            JobPhoto.objects.create(
                job_day=day, image=safe, uploaded_by=request.user,
                caption=request.data.get("caption", ""),
            )
        day = services.mark_proof_uploaded(
            job_day=day, with_proof=bool(images),
        )
        return Response(JobDaySerializer(day).data)


class MarkDayDoneView(APIView):
    """Worker marks one day done *without* a photo.

    Photo-less completion is only allowed when the admin-configurable
    AppSettings.proof_required is False; otherwise workers must go through
    UploadProofView instead.
    """

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not _day_belongs_to(day, request.user):
            return Response(status=status.HTTP_403_FORBIDDEN)

        if AppSettings.load().proof_required:
            return Response(
                {"detail": "Proof photo required."},
                status=status.HTTP_400_BAD_REQUEST,
            )

        day = services.mark_proof_uploaded(job_day=day, with_proof=False)
        return Response(JobDaySerializer(day).data)


class ConfirmDayView(APIView):
    """Hirer confirms one day's work -> commission captured."""

    permission_classes = [IsHirer]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if day.job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        day = services.confirm_day(job_day=day)
        return Response(JobDaySerializer(day).data)
