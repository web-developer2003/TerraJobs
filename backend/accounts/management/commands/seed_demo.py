"""Seed demo data so you can explore the admin and the flow immediately.

    python manage.py seed_demo

Creates job categories, one verified worker (with a funded wallet), one hirer,
and a posted job. Safe to run repeatedly (uses get_or_create).
"""
from decimal import Decimal

from django.core.management.base import BaseCommand

from accounts.models import Category, HirerProfile, Role, User, WorkerProfile
from jobs import services as job_services
from wallet import services as wallet_services

CATEGORIES = [
    ("Cleaning", "Tozalash"),
    ("Moving", "Yuk tashish"),
    ("Repair", "Ta'mirlash"),
    ("Gardening", "Bog'dorchilik"),
    ("Construction", "Qurilish"),
    ("Loading", "Yuk ortish"),
]


class Command(BaseCommand):
    help = "Seed demo categories, users and a job."

    def handle(self, *args, **options):
        cats = {}
        for en, uz in CATEGORIES:
            cat, _ = Category.objects.get_or_create(name=en, defaults={"name_uz": uz})
            cats[en] = cat
        self.stdout.write(self.style.SUCCESS(f"Categories: {len(cats)}"))

        worker_user, created = User.objects.get_or_create(
            username="demo_worker",
            defaults={"phone": "+998901112233", "role": Role.WORKER,
                      "first_name": "Anvar"},
        )
        if created:
            worker_user.set_password("demo12345")
            worker_user.save()
        worker = WorkerProfile.objects.get(user=worker_user)
        worker.daily_rate = Decimal("150000")
        worker.city = "Tashkent"
        worker.save()
        worker.categories.set([cats["Cleaning"], cats["Moving"]])
        worker_user.myid.mark_verified(pinfl="12345678901234", full_name="Anvar A.")
        if worker_user.wallet.total < Decimal("200000"):
            wallet_services.top_up(worker_user.wallet, Decimal("200000"),
                                   note="demo top-up")
        self.stdout.write(self.style.SUCCESS(
            f"Worker {worker_user.phone}: rate {worker.daily_rate}, "
            f"wallet available {worker_user.wallet.available}"
        ))

        hirer_user, created = User.objects.get_or_create(
            username="demo_hirer",
            defaults={"phone": "+998907778899", "role": Role.HIRER,
                      "first_name": "Dilnoza"},
        )
        if created:
            hirer_user.set_password("demo12345")
            hirer_user.save()
        hirer = HirerProfile.objects.get(user=hirer_user)

        if not hirer.jobs.exists():
            job_services.post_job(
                hirer=hirer, category=cats["Cleaning"],
                title="Deep clean 3-room apartment", city="Tashkent",
                district="Yunusobod", days=2,
                description="Two rooms, kitchen and bathroom.",
            )
        self.stdout.write(self.style.SUCCESS(
            f"Hirer {hirer_user.phone}: {hirer.jobs.count()} job(s) posted"
        ))
        self.stdout.write(self.style.WARNING(
            "Create an admin to log in: python manage.py createsuperuser"
        ))
