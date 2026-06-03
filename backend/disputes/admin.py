from django.contrib import admin

from .models import Dispute


@admin.register(Dispute)
class DisputeAdmin(admin.ModelAdmin):
    list_display = ("id", "job", "opened_by", "status", "created_at", "resolved_at")
    list_filter = ("status",)
    search_fields = ("job__title", "opened_by__phone")
