"""Auto-provision the right profile (and wallet for workers) on user creation."""
from django.db.models.signals import post_save
from django.dispatch import receiver

from .models import HirerProfile, MyIDVerification, Role, User, WorkerProfile


@receiver(post_save, sender=User)
def create_profile_for_user(sender, instance: User, created, **kwargs):
    if not created:
        return

    if instance.role == Role.WORKER:
        WorkerProfile.objects.get_or_create(user=instance)
        MyIDVerification.objects.get_or_create(user=instance)
        # Workers need a commission wallet. Imported lazily to avoid a hard
        # import cycle between the accounts and wallet apps.
        from wallet.models import Wallet
        Wallet.objects.get_or_create(user=instance)
    elif instance.role == Role.HIRER:
        HirerProfile.objects.get_or_create(user=instance)
