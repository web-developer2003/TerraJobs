"""Root URL configuration for TerraJobs.

All REST endpoints live under /api/. Websocket routes are defined in
chat/routing.py and wired in config/asgi.py.
"""
from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.urls import include, path

urlpatterns = [
    path("admin/", admin.site.urls),
    path("api/", include("accounts.urls")),
    path("api/", include("wallet.urls")),
    path("api/", include("jobs.urls")),
    path("api/", include("reviews.urls")),
    path("api/", include("chat.urls")),
    path("api/", include("disputes.urls")),
    path("api/", include("notifications.urls")),
    path("api/", include("siteconfig.urls")),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
