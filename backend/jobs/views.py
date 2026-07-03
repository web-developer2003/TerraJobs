from rest_framework import status, viewsets
from rest_framework.decorators import action
from rest_framework.exceptions import PermissionDenied
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsHirer, IsWorker

from . import services
from .exceptions import JobError
from .models import Job, JobApplication, JobDay, JobPhoto, JobStatus
from .serializers import (
    JobApplicationSerializer,
    JobCreateSerializer,
    JobDaySerializer,
    JobDetailSerializer,
    JobListSerializer,
    JobPhotoSerializer,
)


class JobViewSet(viewsets.ModelViewSet):
    permission_classes = [IsAuthenticated]
    # Jobs change state only through the explicit lifecycle actions below
    # (apply/offer/accept/start/cancel/...). Generic PATCH/PUT/DELETE would
    # bypass the money flow, so they are disabled outright — 405 for
    # everyone, including the owner. The @action endpoints all use POST,
    # which stays allowed.
    http_method_names = ["get", "post", "head", "options"]

    def get_serializer_class(self):
        if self.action == "create":
            return JobCreateSerializer
        if self.action == "list":
            return JobListSerializer
        return JobDetailSerializer

    def get_queryset(self):
        qs = Job.objects.select_related(
            "category", "hirer__user", "worker__user"
        ).prefetch_related("work_days", "applications")
        params = self.request.query_params

        mine = params.get("mine")
        if mine == "hirer":
            return qs.filter(hirer__user=self.request.user)
        if mine == "worker":
            return qs.filter(worker__user=self.request.user)

        # Default feed: open postings, newest first, with optional filters.
        if self.action == "list":
            qs = qs.filter(status=JobStatus.POSTED)
            if params.get("category"):
                qs = qs.filter(category_id=params["category"])
            if params.get("city"):
                qs = qs.filter(city__iexact=params["city"])
        return qs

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
        try:
            application = services.apply_to_job(
                job=job, worker_profile=request.user.worker_profile,
                message=request.data.get("message", ""),
            )
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobApplicationSerializer(application).data,
                        status=status.HTTP_201_CREATED)

    # --- hirer actions ----------------------------------------------
    @action(detail=True, methods=["get"], permission_classes=[IsHirer])
    def applications(self, request, pk=None):
        job = self.get_object()
        if job.hirer.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        qs = job.applications.select_related("worker__user")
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
            job = services.attach_worker(
                job=job, worker_profile=worker,
                scheduled_start_date=request.data.get("scheduled_start_date"),
            )
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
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
            application = services.offer_to_worker(job=job, worker_profile=worker)
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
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
            application = services.decline_offer(
                job=job, worker_profile=worker, by_hirer=True,
            )
        except WorkerProfile.DoesNotExist:
            return Response({"detail": "Worker not found."},
                            status=status.HTTP_404_NOT_FOUND)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="accept-offer")
    def accept_offer(self, request, pk=None):
        """Worker accepts a hirer's open offer."""
        job = self.get_object()
        try:
            job = services.accept_offer(
                job=job, worker_profile=request.user.worker_profile,
                scheduled_start_date=request.data.get("scheduled_start_date"),
            )
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"], permission_classes=[IsWorker],
            url_path="decline-offer")
    def decline_offer(self, request, pk=None):
        """Worker declines a hirer's open offer; job stays open for others."""
        job = self.get_object()
        try:
            application = services.decline_offer(
                job=job, worker_profile=request.user.worker_profile,
            )
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobApplicationSerializer(application).data)

    @action(detail=True, methods=["post"])
    def start(self, request, pk=None):
        job = self.get_object()
        if request.user.id not in (
            job.hirer.user_id,
            job.worker.user_id if job.worker_id else None,
        ):
            return Response(status=status.HTTP_403_FORBIDDEN)
        try:
            job = services.start_job(job=job)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobDetailSerializer(job, context={"request": request}).data)

    @action(detail=True, methods=["post"])
    def cancel(self, request, pk=None):
        job = self.get_object()
        allowed = {job.hirer.user_id}
        if job.worker_id:
            allowed.add(job.worker.user_id)
        if request.user.id not in allowed:
            return Response(status=status.HTTP_403_FORBIDDEN)
        try:
            job = services.cancel_job(
                job=job, by_user=request.user,
                reason=request.data.get("reason", ""),
            )
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobDetailSerializer(job, context={"request": request}).data)


def _get_day(pk):
    return JobDay.objects.select_related(
        "job__hirer__user", "job__worker__user"
    ).get(pk=pk)


class UploadProofView(APIView):
    """Worker uploads proof photo(s) for one day of a job."""

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not day.job.worker_id or day.job.worker.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)

        images = request.FILES.getlist("images")
        for f in images:
            JobPhoto.objects.create(
                job_day=day, image=f, uploaded_by=request.user,
                caption=request.data.get("caption", ""),
            )
        try:
            day = services.mark_proof_uploaded(
                job_day=day, with_proof=bool(images),
            )
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobDaySerializer(day).data)


class MarkDayDoneView(APIView):
    """Worker marks one day done *without* a photo (proof is optional)."""

    permission_classes = [IsWorker]

    def post(self, request, pk=None):
        try:
            day = _get_day(pk)
        except JobDay.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        if not day.job.worker_id or day.job.worker.user_id != request.user.id:
            return Response(status=status.HTTP_403_FORBIDDEN)
        try:
            day = services.mark_proof_uploaded(job_day=day, with_proof=False)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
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
        try:
            day = services.confirm_day(job_day=day)
        except JobError as exc:
            return Response({"detail": str(exc)}, status=status.HTTP_400_BAD_REQUEST)
        return Response(JobDaySerializer(day).data)
