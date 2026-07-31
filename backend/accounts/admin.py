from django.contrib import admin
from django.contrib.auth.admin import UserAdmin as DjangoUserAdmin

from .models import (
    Category,
    HirerProfile,
    MyIDVerification,
    User,
    WorkerProfile,
)


@admin.register(User)
class UserAdmin(DjangoUserAdmin):
    list_display = ("username", "phone", "role", "is_phone_verified", "is_staff")
    list_filter = ("role", "is_phone_verified", "is_staff")
    search_fields = ("username", "phone", "first_name", "last_name")
    fieldsets = DjangoUserAdmin.fieldsets + (
        ("TerraJobs", {"fields": ("phone", "role", "is_phone_verified")}),
    )


@admin.register(WorkerProfile)
class WorkerProfileAdmin(admin.ModelAdmin):
    list_display = (
        "user", "daily_rate", "rating_avg", "jobs_completed", "is_blocked",
    )
    list_filter = ("is_blocked", "city")
    search_fields = ("user__phone", "user__username")
    filter_horizontal = ("categories",)


@admin.register(HirerProfile)
class HirerProfileAdmin(admin.ModelAdmin):
    list_display = ("user", "jobs_posted", "rating_avg", "is_verified")
    search_fields = ("user__phone", "user__username")


@admin.register(MyIDVerification)
class MyIDVerificationAdmin(admin.ModelAdmin):
    list_display = ("user", "status", "verified_at")
    list_filter = ("status",)
    search_fields = ("user__phone", "pinfl")


@admin.register(Category)
class CategoryAdmin(admin.ModelAdmin):
    list_display = ("name", "is_active")
    list_editable = ("is_active",)
