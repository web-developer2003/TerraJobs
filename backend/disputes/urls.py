from django.urls import path

from .views import DisputeListCreateView, DisputeResolveView

urlpatterns = [
    path("disputes/", DisputeListCreateView.as_view(), name="disputes"),
    path("disputes/<int:pk>/resolve/", DisputeResolveView.as_view(),
         name="dispute-resolve"),
]
