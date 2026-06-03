from django.utils import timezone
from rest_framework import generics, status
from rest_framework.exceptions import ValidationError
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from accounts.permissions import IsAdminRole
from jobs.models import JobStatus

from .models import Dispute
from .serializers import DisputeSerializer


class DisputeListCreateView(generics.ListCreateAPIView):
    serializer_class = DisputeSerializer
    permission_classes = [IsAuthenticated]

    def get_queryset(self):
        user = self.request.user
        if user.is_staff:
            return Dispute.objects.all()
        # A party sees disputes on their own jobs.
        return Dispute.objects.filter(
            job__hirer__user=user
        ) | Dispute.objects.filter(job__worker__user=user)

    def perform_create(self, serializer):
        job = serializer.validated_data["job"]
        user = self.request.user
        party_ids = {job.hirer.user_id}
        if job.worker_id:
            party_ids.add(job.worker.user_id)
        if user.id not in party_ids:
            raise ValidationError("Only a party of the job can open a dispute.")
        dispute = serializer.save(opened_by=user)
        # Opening a dispute pauses the job (and its auto-confirm).
        job.status = JobStatus.DISPUTED
        job.save(update_fields=["status"])
        return dispute


class DisputeResolveView(APIView):
    """Admin arbitration: review chat + proof, then resolve."""

    permission_classes = [IsAdminRole]

    def post(self, request, pk=None):
        try:
            dispute = Dispute.objects.select_related("job").get(pk=pk)
        except Dispute.DoesNotExist:
            return Response(status=status.HTTP_404_NOT_FOUND)
        outcome = request.data.get("status")
        valid = {
            Dispute.Status.RESOLVED_FOR_WORKER,
            Dispute.Status.RESOLVED_FOR_HIRER,
            Dispute.Status.REJECTED,
        }
        if outcome not in valid:
            return Response({"detail": f"status must be one of {sorted(valid)}"},
                            status=status.HTTP_400_BAD_REQUEST)
        dispute.status = outcome
        dispute.resolution = request.data.get("resolution", "")
        dispute.resolved_by = request.user
        dispute.resolved_at = timezone.now()
        dispute.save(update_fields=["status", "resolution", "resolved_by",
                                    "resolved_at"])
        # NOTE: the admin then manually confirms/cancels affected job days via
        # jobs.services depending on the outcome.
        return Response(DisputeSerializer(dispute).data)
