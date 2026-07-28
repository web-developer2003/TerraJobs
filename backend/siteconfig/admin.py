from django.contrib import admin

from .models import AppSettings


@admin.register(AppSettings)
class AppSettingsAdmin(admin.ModelAdmin):
    """Admin for the AppSettings singleton — only the pk=1 row is editable.

    Adding/deleting rows is disabled outright so the table can never hold
    more than the one singleton row.
    """

    list_display = ("proof_required", "rating_required")

    def has_add_permission(self, request):
        # Block creating extra rows once the singleton already exists.
        return not AppSettings.objects.exists()

    def has_delete_permission(self, request, obj=None):
        return False
