from django.contrib import admin

from .models import Review


@admin.register(Review)
class ReviewAdmin(admin.ModelAdmin):
    list_display = ("created_at", "job", "author", "subject", "rating")
    list_filter = ("rating",)
    search_fields = ("author__phone", "subject__phone")
