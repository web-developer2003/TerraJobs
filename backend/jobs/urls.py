from django.urls import include, path
from rest_framework.routers import DefaultRouter

from .views import (
    ConfirmDayView,
    JobViewSet,
    MarkDayDoneView,
    UploadProofView,
)

router = DefaultRouter()
router.register("jobs", JobViewSet, basename="job")

urlpatterns = [
    path("", include(router.urls)),
    path("job-days/<int:pk>/upload-proof/", UploadProofView.as_view(),
         name="job-day-upload-proof"),
    path("job-days/<int:pk>/mark-done/", MarkDayDoneView.as_view(),
         name="job-day-mark-done"),
    path("job-days/<int:pk>/confirm/", ConfirmDayView.as_view(),
         name="job-day-confirm"),
]
