from django.apps import AppConfig


class ReviewsConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "reviews"

    def ready(self):
        from django.db.models.signals import post_delete, post_save

        from .models import Review, recompute_rating

        def _update(sender, instance, **kwargs):
            recompute_rating(instance.subject)

        post_save.connect(_update, sender=Review, dispatch_uid="review_saved")
        post_delete.connect(_update, sender=Review, dispatch_uid="review_deleted")
