from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from .models import AppSettings


class AppConfigView(APIView):
    """Read-only app-wide trust config: GET /api/config/.

    Backed by the singleton AppSettings row; safe to call anytime while
    authenticated. `rating_required` is advisory-only for clients;
    `proof_required` is separately enforced server-side in the job day-done
    flow (see jobs.views.MarkDayDoneView).
    """

    permission_classes = [IsAuthenticated]

    def get(self, request):
        settings_row = AppSettings.load()
        return Response({
            "proof_required": settings_row.proof_required,
            "rating_required": settings_row.rating_required,
        })
