from django.contrib import admin

from .models import Job, JobApplication, JobDay, JobPhoto


class JobDayInline(admin.TabularInline):
    model = JobDay
    extra = 0
    readonly_fields = ("day_index", "commission_amount", "captured")


class JobApplicationInline(admin.TabularInline):
    model = JobApplication
    extra = 0
    readonly_fields = ("worker", "status", "created_at")


@admin.register(Job)
class JobAdmin(admin.ModelAdmin):
    list_display = (
        "id", "title", "hirer", "worker", "status", "days",
        "commission_total", "created_at",
    )
    list_filter = ("status", "category", "city")
    search_fields = ("title", "hirer__user__phone", "worker__user__phone")
    inlines = [JobApplicationInline, JobDayInline]
    readonly_fields = (
        "daily_rate_locked", "commission_rate_locked",
        "commission_per_day", "commission_total",
        "attached_at", "completed_at", "cancelled_at",
    )


@admin.register(JobDay)
class JobDayAdmin(admin.ModelAdmin):
    list_display = (
        "job", "day_index", "status", "commission_amount", "captured",
        "auto_confirm_deadline",
    )
    list_filter = ("status", "captured")


@admin.register(JobPhoto)
class JobPhotoAdmin(admin.ModelAdmin):
    list_display = ("job_day", "uploaded_at", "uploaded_by")
