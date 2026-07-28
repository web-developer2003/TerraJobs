from django.urls import path

from .views import (
    MarkNotificationsReadView,
    MarkOneNotificationReadView,
    NotificationListView,
    NotificationSettingsView,
    NotificationUnreadCountView,
    RegisterDeviceView,
    UnregisterDeviceView,
)

urlpatterns = [
    path("devices/register/", RegisterDeviceView.as_view(), name="device-register"),
    path("devices/unregister/", UnregisterDeviceView.as_view(), name="device-unregister"),
    path("notifications/", NotificationListView.as_view(), name="notifications"),
    path("notifications/unread-count/", NotificationUnreadCountView.as_view(),
         name="notifications-unread-count"),
    path("notifications/read-all/", MarkNotificationsReadView.as_view(),
         name="notifications-read-all"),
    path("notifications/<int:pk>/read/", MarkOneNotificationReadView.as_view(),
         name="notification-read"),
    path("me/notification-settings/", NotificationSettingsView.as_view(),
         name="notification-settings"),
]
