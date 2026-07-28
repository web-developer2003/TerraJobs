from django.db import models


class AppSettings(models.Model):
    """Singleton row holding admin-configurable, app-wide trust settings.

    Only one row ever exists (pk=1). Use `AppSettings.load()` to fetch it
    (creating it with defaults on first access) instead of querying directly.
    """

    proof_required = models.BooleanField(
        default=True,
        help_text="If true, workers must upload a proof photo to mark a "
                   "work day done; the photo-less day-done path is rejected.",
    )
    rating_required = models.BooleanField(
        default=True,
        help_text="Advisory only — not server-enforced. Clients should make "
                   "the post-completion rating prompt mandatory when true.",
    )

    class Meta:
        verbose_name = "App settings"
        verbose_name_plural = "App settings"

    def save(self, *args, **kwargs):
        self.pk = 1
        super().save(*args, **kwargs)

    def delete(self, *args, **kwargs):
        # Singleton row must never be deleted.
        pass

    @classmethod
    def load(cls):
        obj, _ = cls.objects.get_or_create(pk=1)
        return obj

    def __str__(self):
        return (
            f"App settings (proof_required={self.proof_required}, "
            f"rating_required={self.rating_required})"
        )
