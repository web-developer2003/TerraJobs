"""Two-sided reviews. After a job completes, the hirer rates the worker and
the worker rates the hirer. Cached rating_avg/rating_count on each profile are
recomputed whenever a review is saved or deleted."""
from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.db.models import Avg, Count


class Review(models.Model):
    job = models.ForeignKey(
        "jobs.Job", on_delete=models.CASCADE, related_name="reviews"
    )
    author = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="reviews_written",
    )
    subject = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="reviews_received",
    )
    rating = models.PositiveSmallIntegerField(
        validators=[MinValueValidator(1), MaxValueValidator(5)]
    )
    comment = models.TextField(blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        # One review per author->subject per job.
        unique_together = ("job", "author", "subject")
        ordering = ["-created_at"]

    def __str__(self) -> str:
        return f"{self.author} -> {self.subject}: {self.rating}*"


def recompute_rating(user) -> None:
    """Recalculate cached rating stats for whichever profile `user` has."""
    agg = Review.objects.filter(subject=user).aggregate(
        avg=Avg("rating"), count=Count("id")
    )
    avg = round(agg["avg"], 2) if agg["avg"] is not None else 0
    count = agg["count"] or 0

    for attr in ("worker_profile", "hirer_profile"):
        profile = getattr(user, attr, None)
        if profile is not None:
            profile.rating_avg = avg
            profile.rating_count = count
            profile.save(update_fields=["rating_avg", "rating_count"])
