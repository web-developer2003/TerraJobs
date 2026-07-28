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
