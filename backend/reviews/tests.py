from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.models import JobStatus
from reviews.models import Review

User = get_user_model()


class ReviewCreateTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="rhirer", phone="+998900000120", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="rworker", phone="+998900000121", role=Role.WORKER,
            password="x")
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean",
            city="Tashkent", days=1)
        self.job.worker = self.worker
        self.job.status = JobStatus.COMPLETED
        self.job.save(update_fields=["worker", "status"])
        self.client.force_authenticate(self.hirer_user)

    def _payload(self, rating=5, comment="Great work"):
        return {
            "job": self.job.id,
            "subject": self.worker_user.id,
            "rating": rating,
            "comment": comment,
        }

    def test_hirer_can_review_worker_after_completion(self):
        resp = self.client.post(reverse("reviews"), self._payload())
        self.assertEqual(resp.status_code, 201)
        self.assertEqual(Review.objects.count(), 1)
        self.assertEqual(Review.objects.get().author, self.hirer_user)

    def test_duplicate_review_returns_400_not_500(self):
        first = self.client.post(reverse("reviews"), self._payload())
        self.assertEqual(first.status_code, 201)
        # The (job, author, subject) unique constraint must surface as a clean
        # 400 — not an unhandled IntegrityError 500 (author is read-only so
        # DRF's UniqueTogetherValidator is skipped).
        dup = self.client.post(reverse("reviews"), self._payload())
        self.assertEqual(dup.status_code, 400)
        self.assertEqual(Review.objects.count(), 1)

    def test_cannot_review_before_completion(self):
        self.job.status = JobStatus.IN_PROGRESS
        self.job.save(update_fields=["status"])
        resp = self.client.post(reverse("reviews"), self._payload())
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(Review.objects.count(), 0)

    def test_cannot_review_self(self):
        resp = self.client.post(
            reverse("reviews"),
            {"job": self.job.id, "subject": self.hirer_user.id,
             "rating": 5, "comment": "x"},
        )
        self.assertEqual(resp.status_code, 400)

    def test_review_read_by_subject_and_job(self):
        self.client.post(reverse("reviews"), self._payload())
        resp = self.client.get(
            reverse("reviews"),
            {"subject": self.worker_user.id, "job": self.job.id},
        )
        self.assertEqual(resp.status_code, 200)
        rows = resp.data["results"] if isinstance(resp.data, dict) else resp.data
        self.assertEqual(len(rows), 1)
        self.assertEqual(rows[0]["rating"], 5)


class MultiWorkerReviewTests(APITestCase):
    """GJ3: on a crew job the hirer must be able to review EVERY attached
    worker, and every attached worker must be able to review the hirer."""

    def setUp(self):
        from decimal import Decimal

        from wallet import services as wallet_services

        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="rm-h", phone="+998900000400", role=Role.HIRER,
            password="x")
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)

        def _worker(username, phone):
            user = User.objects.create_user(
                username=username, phone=phone, role=Role.WORKER, password="x")
            profile = WorkerProfile.objects.get(user=user)
            profile.daily_rate = Decimal("100000")
            profile.save(update_fields=["daily_rate"])
            wallet_services.top_up(user.wallet, Decimal("100000"))
            return user, profile

        self.a_user, self.worker_a = _worker("rm-a", "+998900000401")
        self.b_user, self.worker_b = _worker("rm-b", "+998900000402")
        self.c_user, self.worker_c = _worker("rm-c", "+998900000403")

        self.job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Move a piano",
            city="Tashkent", days=1, workers_needed=2)
        for profile in (self.worker_a, self.worker_b):
            self.job = job_services.attach_worker(
                job=self.job, worker_profile=profile)
        self.job.status = JobStatus.COMPLETED
        self.job.save(update_fields=["status"])
        # Job.worker mirrors the FIRST assignment only.
        self.assertEqual(self.job.worker_id, self.worker_a.id)

    def _review(self, author, subject, rating=5):
        self.client.force_authenticate(author)
        return self.client.post(reverse("reviews"), {
            "job": self.job.id, "subject": subject.id,
            "rating": rating, "comment": "ok",
        })

    def test_hirer_can_review_both_workers(self):
        self.assertEqual(self._review(self.hirer_user, self.a_user).status_code,
                         201)
        self.assertEqual(self._review(self.hirer_user, self.b_user).status_code,
                         201)
        self.assertEqual(Review.objects.count(), 2)
        self.assertEqual(
            {r.subject_id for r in Review.objects.all()},
            {self.a_user.id, self.b_user.id},
        )

    def test_second_worker_can_review_the_hirer(self):
        resp = self._review(self.b_user, self.hirer_user)
        self.assertEqual(resp.status_code, 201)

    def test_non_party_cannot_review(self):
        self.assertEqual(
            self._review(self.c_user, self.a_user).status_code, 400)
        self.assertEqual(
            self._review(self.hirer_user, self.c_user).status_code, 400)
        self.assertEqual(Review.objects.count(), 0)

    def test_workers_cannot_review_each_other(self):
        # A review always runs between the hirer and one of their workers.
        resp = self._review(self.a_user, self.b_user)
        self.assertEqual(resp.status_code, 400)
        self.assertEqual(Review.objects.count(), 0)

    def test_still_blocked_before_completion(self):
        self.job.status = JobStatus.IN_PROGRESS
        self.job.save(update_fields=["status"])
        self.assertEqual(
            self._review(self.hirer_user, self.b_user).status_code, 400)
