from django.urls import path

from .views import (
    ConversationListView,
    ConversationUnreadCountView,
    JobConversationView,
    MessageListCreateView,
)

urlpatterns = [
    path("conversations/", ConversationListView.as_view(), name="conversations"),
    path("conversations/unread-count/", ConversationUnreadCountView.as_view(),
         name="conversations-unread-count"),
    path("jobs/<int:job_id>/conversation/", JobConversationView.as_view(),
         name="job-conversation"),
    path("conversations/<int:conversation_id>/messages/",
         MessageListCreateView.as_view(), name="messages"),
]
