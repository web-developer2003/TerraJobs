from django.urls import path

from .views import (
    ConversationListView,
    JobConversationView,
    MessageListCreateView,
)

urlpatterns = [
    path("conversations/", ConversationListView.as_view(), name="conversations"),
    path("jobs/<int:job_id>/conversation/", JobConversationView.as_view(),
         name="job-conversation"),
    path("conversations/<int:conversation_id>/messages/",
         MessageListCreateView.as_view(), name="messages"),
]
