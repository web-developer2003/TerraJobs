"""Phase F / GB1: estimated_budget + feed filters (price/days/search/ordering),
`status` honoring for the mine-lists, and the worker `offered_to_me` list."""
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.urls import reverse
from django.utils import timezone
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.models import Job, JobApplication, JobStatus

User = get_user_model()
D = Decimal


def _results(resp):
    """Unwrap a paginated list response into its results list."""
    body = resp.json()
    return body["results"] if isinstance(body, dict) and "results" in body else body


def _ids(resp):
    return [row["id"] for row in _results(resp)]


class EstimatedBudgetFieldTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="ebhirer", phone="+998900001000", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.list_url = reverse("job-list")

    def test_create_with_estimated_budget_persists_and_is_read_back(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(self.list_url, {
            "title": "Paint fence",
            "category_id": self.category.pk,
            "city": "Tashkent",
            "days": 2,
            "estimated_budget": "350000.00",
        }, format="json")
        self.assertEqual(resp.status_code, 201)
        job = Job.objects.get(pk=resp.json()["id"])
        self.assertEqual(job.estimated_budget, D("350000.00"))

        # present in detail...
        detail = self.client.get(reverse("job-detail", args=[job.pk]))
        self.assertEqual(detail.json()["estimated_budget"], "350000.00")
        # ...and in the list feed
        feed = self.client.get(self.list_url)
        row = next(r for r in _results(feed) if r["id"] == job.pk)
        self.assertEqual(row["estimated_budget"], "350000.00")

    def test_create_without_estimated_budget_is_null_no_error(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(self.list_url, {
            "title": "Move boxes",
            "category_id": self.category.pk,
            "city": "Tashkent",
            "days": 1,
        }, format="json")
        self.assertEqual(resp.status_code, 201)
        job = Job.objects.get(pk=resp.json()["id"])
        self.assertIsNone(job.estimated_budget)
        self.assertIsNone(resp.json()["estimated_budget"])

    def _post(self, **extra):
        self.client.force_authenticate(self.hirer_user)
        payload = {
            "title": "Budget check",
            "category_id": self.category.pk,
            "city": "Tashkent",
            "days": 1,
        }
        payload.update(extra)
        return self.client.post(self.list_url, payload, format="json")

    def test_negative_estimated_budget_is_rejected(self):
        resp = self._post(estimated_budget="-1")
        self.assertEqual(resp.status_code, 400)
        self.assertIn("estimated_budget", resp.json())
        self.assertFalse(Job.objects.filter(title="Budget check").exists())

    def test_zero_estimated_budget_is_accepted(self):
        resp = self._post(estimated_budget="0")
        self.assertEqual(resp.status_code, 201)
        self.assertEqual(
            Job.objects.get(pk=resp.json()["id"]).estimated_budget, D("0.00"))

    def test_normal_estimated_budget_is_accepted(self):
        resp = self._post(estimated_budget="250000.50")
        self.assertEqual(resp.status_code, 201)
        self.assertEqual(
            Job.objects.get(pk=resp.json()["id"]).estimated_budget,
            D("250000.50"))

    def test_absurdly_large_estimated_budget_is_rejected(self):
        # max_digits=12 / decimal_places=2 -> at most 10 integer digits.
        resp = self._post(estimated_budget="99999999999999999")
        self.assertEqual(resp.status_code, 400)
        self.assertIn("estimated_budget", resp.json())

    def test_post_job_service_defaults_budget_to_none(self):
        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="No budget",
            city="Tashkent", days=1,
        )
        self.assertIsNone(job.estimated_budget)


class FeedFilterTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.other_category = Category.objects.create(name="Moving")
        self.hirer_user = User.objects.create_user(
            username="ffhirer", phone="+998900002000", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.browser = User.objects.create_user(
            username="ffbrowser", phone="+998900002001", role=Role.WORKER,
            password="x",
        )
        self.list_url = reverse("job-list")

        # A spread of postings for price/days/search/ordering assertions.
        self.cheap = self._job("Cheap wash", days=1, budget=D("100000"))
        self.mid = self._job("Mid job", days=3, budget=D("300000"))
        self.pricey = self._job("Pricey deep clean", days=5, budget=D("500000"))
        self.no_budget = self._job("Mystery gig", days=2, budget=None)
        self.client.force_authenticate(self.browser)

    def _job(self, title, days, budget, description="", category=None):
        return job_services.post_job(
            hirer=self.hirer, category=category or self.category, title=title,
            description=description, city="Tashkent", days=days,
            estimated_budget=budget,
        )

    # --- price bounds -------------------------------------------------
    def test_min_price_includes_at_or_above_excludes_null(self):
        resp = self.client.get(self.list_url, {"min_price": "300000"})
        ids = _ids(resp)
        self.assertIn(self.mid.pk, ids)
        self.assertIn(self.pricey.pk, ids)
        self.assertNotIn(self.cheap.pk, ids)
        self.assertNotIn(self.no_budget.pk, ids)  # NULL excluded when bounded

    def test_max_price_includes_at_or_below_excludes_null(self):
        resp = self.client.get(self.list_url, {"max_price": "300000"})
        ids = _ids(resp)
        self.assertIn(self.cheap.pk, ids)
        self.assertIn(self.mid.pk, ids)
        self.assertNotIn(self.pricey.pk, ids)
        self.assertNotIn(self.no_budget.pk, ids)

    def test_min_and_max_price_window(self):
        resp = self.client.get(
            self.list_url, {"min_price": "150000", "max_price": "400000"})
        self.assertEqual(set(_ids(resp)), {self.mid.pk})

    def test_no_price_bound_keeps_null_budget_rows(self):
        resp = self.client.get(self.list_url)
        self.assertIn(self.no_budget.pk, _ids(resp))

    # --- days exact ---------------------------------------------------
    def test_days_exact_match(self):
        resp = self.client.get(self.list_url, {"days": "3"})
        self.assertEqual(set(_ids(resp)), {self.mid.pk})

    # --- search -------------------------------------------------------
    def test_search_matches_title(self):
        resp = self.client.get(self.list_url, {"search": "deep clean"})
        self.assertEqual(set(_ids(resp)), {self.pricey.pk})

    def test_search_matches_description(self):
        job = self._job(
            "Ordinary title", days=1, budget=D("120000"),
            description="Needs a locksmith urgently",
        )
        resp = self.client.get(self.list_url, {"search": "locksmith"})
        self.assertEqual(set(_ids(resp)), {job.pk})

    # --- ordering -----------------------------------------------------
    def test_ordering_by_budget_ascending(self):
        # Only the three budgeted rows sort by budget; NULL sorts first in
        # sqlite asc, so just assert the budgeted ones are in ascending order.
        resp = self.client.get(self.list_url, {"ordering": "estimated_budget"})
        ordered = [r["id"] for r in _results(resp)
                   if r["estimated_budget"] is not None]
        self.assertEqual(ordered, [self.cheap.pk, self.mid.pk, self.pricey.pk])

    def test_ordering_by_budget_descending(self):
        resp = self.client.get(self.list_url, {"ordering": "-estimated_budget"})
        ordered = [r["id"] for r in _results(resp)
                   if r["estimated_budget"] is not None]
        self.assertEqual(ordered, [self.pricey.pk, self.mid.pk, self.cheap.pk])

    def test_default_ordering_is_newest_first(self):
        # Pin created_at so -created_at is deterministic.
        now = timezone.now()
        for i, job in enumerate([self.cheap, self.mid, self.pricey,
                                 self.no_budget]):
            Job.objects.filter(pk=job.pk).update(
                created_at=now - timezone.timedelta(minutes=i))
        resp = self.client.get(self.list_url)
        self.assertEqual(
            _ids(resp),
            [self.cheap.pk, self.mid.pk, self.pricey.pk, self.no_budget.pk],
        )

    def test_unknown_ordering_is_ignored(self):
        resp = self.client.get(self.list_url, {"ordering": "id; DROP TABLE"})
        self.assertEqual(resp.status_code, 200)

    # --- defensive parsing -------------------------------------------
    def test_bad_price_and_days_params_are_ignored_not_500(self):
        resp = self.client.get(self.list_url, {
            "min_price": "abc", "max_price": "", "days": "notanint",
        })
        self.assertEqual(resp.status_code, 200)
        # Bad bounds ignored -> all POSTED jobs (incl. null-budget) returned.
        self.assertIn(self.no_budget.pk, _ids(resp))

    def test_non_finite_price_params_are_ignored_not_500(self):
        # Decimal() parses these happily; the DB layer does not.
        for param, value in [
            ("min_price", "nan"), ("min_price", "Infinity"),
            ("min_price", "snan"), ("max_price", "-inf"),
            ("max_price", "NaN"), ("max_price", "-Infinity"),
        ]:
            with self.subTest(param=param, value=value):
                resp = self.client.get(self.list_url, {param: value})
                self.assertEqual(resp.status_code, 200)
                # Filter ignored entirely -> even null-budget rows survive.
                self.assertIn(self.no_budget.pk, _ids(resp))

    def test_absurd_price_bounds_are_clamped_not_500(self):
        # Beyond anything estimated_budget can hold; must not blow up and must
        # keep the filter's meaning.
        resp = self.client.get(self.list_url, {"min_price": "1e999999"})
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(_ids(resp), [])
        resp = self.client.get(self.list_url, {"max_price": "1e30"})
        self.assertEqual(resp.status_code, 200)
        self.assertEqual(
            set(_ids(resp)), {self.cheap.pk, self.mid.pk, self.pricey.pk})

    def test_bad_category_param_is_ignored_not_500(self):
        for value in ["abc", "1.5", "", "9999999999999999999999", "-3"]:
            with self.subTest(value=value):
                resp = self.client.get(self.list_url, {"category": value})
                self.assertEqual(resp.status_code, 200)
                # Unparseable -> filter skipped -> the whole open feed.
                self.assertIn(self.no_budget.pk, _ids(resp))

    def test_valid_category_still_filters(self):
        other = self._job("Other cat", days=1, budget=D("200000"),
                          category=self.other_category)
        resp = self.client.get(self.list_url, {"category": self.other_category.pk})
        self.assertEqual(set(_ids(resp)), {other.pk})

    def test_hostile_city_and_search_params_do_not_500(self):
        for param, value in [
            ("city", "'; DROP TABLE jobs_job;--"), ("city", "%"),
            ("search", "'; DROP TABLE jobs_job;--"), ("search", "%_"),
            ("status", "posted"), ("status", ",,,"),
        ]:
            with self.subTest(param=param, value=value):
                resp = self.client.get(self.list_url, {param: value})
                self.assertEqual(resp.status_code, 200)


class MineStatusFilterTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="mshirer", phone="+998900003000", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="msworker", phone="+998900003001", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.list_url = reverse("job-list")

        # Hirer's jobs across several statuses.
        self.posted = self._job("Posted", JobStatus.POSTED)
        self.attached = self._job("Attached", JobStatus.ATTACHED)
        self.completed = self._job("Completed", JobStatus.COMPLETED)
        self.cancelled = self._job("Cancelled", JobStatus.CANCELLED)

    def _job(self, title, status, worker=None):
        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title=title,
            city="Tashkent", days=1,
        )
        Job.objects.filter(pk=job.pk).update(status=status, worker=worker)
        job.refresh_from_db()
        return job

    def test_mine_hirer_without_status_returns_all(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(self.list_url, {"mine": "hirer"})
        self.assertEqual(
            set(_ids(resp)),
            {self.posted.pk, self.attached.pk, self.completed.pk,
             self.cancelled.pk},
        )

    def test_mine_hirer_with_status_csv_filters(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(
            self.list_url, {"mine": "hirer", "status": "attached,in_progress"})
        self.assertEqual(set(_ids(resp)), {self.attached.pk})

    def test_mine_hirer_status_multiple_matches(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(
            self.list_url,
            {"mine": "hirer", "status": "completed,cancelled"})
        self.assertEqual(
            set(_ids(resp)), {self.completed.pk, self.cancelled.pk})

    def test_mine_worker_with_status_csv_filters(self):
        # Give the worker two jobs in different statuses.
        w_attached = self._job("W attached", JobStatus.ATTACHED,
                               worker=self.worker)
        w_completed = self._job("W completed", JobStatus.COMPLETED,
                               worker=self.worker)
        self.client.force_authenticate(self.worker_user)
        resp = self.client.get(
            self.list_url, {"mine": "worker", "status": "attached"})
        self.assertEqual(set(_ids(resp)), {w_attached.pk})
        # sanity: without status, worker sees both
        resp_all = self.client.get(self.list_url, {"mine": "worker"})
        self.assertEqual(
            set(_ids(resp_all)), {w_attached.pk, w_completed.pk})

    def test_mine_hirer_bogus_status_ignored_returns_all(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(
            self.list_url, {"mine": "hirer", "status": "not_a_status"})
        self.assertEqual(resp.status_code, 200)
        # No valid tokens -> no status filter -> all of the hirer's jobs.
        self.assertEqual(len(_ids(resp)), 4)


class OfferedToMeTests(APITestCase):
    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        self.hirer_user = User.objects.create_user(
            username="othirer", phone="+998900004000", role=Role.HIRER,
            password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self.worker_user = User.objects.create_user(
            username="otworker", phone="+998900004001", role=Role.WORKER,
            password="x",
        )
        self.worker = WorkerProfile.objects.get(user=self.worker_user)
        self.other_worker_user = User.objects.create_user(
            username="otworker2", phone="+998900004002", role=Role.WORKER,
            password="x",
        )
        self.other_worker = WorkerProfile.objects.get(
            user=self.other_worker_user)
        self.list_url = reverse("job-list")

        self.offered = self._job("Offered to me")
        JobApplication.objects.create(
            job=self.offered, worker=self.worker,
            status=JobApplication.Status.OFFERED)

        self.applied = self._job("Only applied")
        JobApplication.objects.create(
            job=self.applied, worker=self.worker,
            status=JobApplication.Status.APPLIED)

        self.others_offer = self._job("Offered to someone else")
        JobApplication.objects.create(
            job=self.others_offer, worker=self.other_worker,
            status=JobApplication.Status.OFFERED)

        # --- stale offers: the OFFERED row survives, the job does not ---
        # cancel_job never touches the applications, so a cancelled job keeps
        # an OFFERED row the worker can no longer accept.
        self.cancelled = self._job("Cancelled after the offer")
        JobApplication.objects.create(
            job=self.cancelled, worker=self.worker,
            status=JobApplication.Status.OFFERED)
        Job.objects.filter(pk=self.cancelled.pk).update(
            status=JobStatus.CANCELLED)

        # Job taken by somebody else while our offer was still open.
        self.taken = self._job("Attached to somebody else")
        JobApplication.objects.create(
            job=self.taken, worker=self.worker,
            status=JobApplication.Status.OFFERED)
        Job.objects.filter(pk=self.taken.pk).update(
            status=JobStatus.ATTACHED, worker=self.other_worker)

        self.finished = self._job("Already completed")
        JobApplication.objects.create(
            job=self.finished, worker=self.worker,
            status=JobApplication.Status.OFFERED)
        Job.objects.filter(pk=self.finished.pk).update(
            status=JobStatus.COMPLETED, worker=self.other_worker)

    def _job(self, title):
        return job_services.post_job(
            hirer=self.hirer, category=self.category, title=title,
            city="Tashkent", days=1,
        )

    def test_offered_to_me_returns_only_my_open_offers(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.get(self.list_url, {"offered_to_me": "1"})
        self.assertEqual(resp.status_code, 200)
        ids = _ids(resp)
        self.assertEqual(set(ids), {self.offered.pk})
        # scoped to me...
        self.assertNotIn(self.others_offer.pk, ids)
        # ...to an *open* offer (not a bare application)...
        self.assertNotIn(self.applied.pk, ids)
        # ...and to a job that is still acceptable. A stale OFFERED row on a
        # cancelled / taken / finished job must not surface in the tab.
        self.assertNotIn(self.cancelled.pk, ids)
        self.assertNotIn(self.taken.pk, ids)
        self.assertNotIn(self.finished.pk, ids)

    def test_stale_offers_shown_by_the_tab_would_be_unacceptable(self):
        """The tab's exclusions match what accept_offer actually allows."""
        self.client.force_authenticate(self.worker_user)
        for job in (self.cancelled, self.taken, self.finished):
            with self.subTest(job=job.title):
                resp = self.client.post(
                    reverse("job-accept-offer", args=[job.pk]), {},
                    format="json")
                self.assertGreaterEqual(resp.status_code, 400)
                self.assertLess(resp.status_code, 500)

    def test_offered_to_me_truthy_values(self):
        self.client.force_authenticate(self.worker_user)
        resp = self.client.get(self.list_url, {"offered_to_me": "true"})
        self.assertEqual(set(_ids(resp)), {self.offered.pk})

    def test_offered_to_me_ignored_for_hirer(self):
        # Hirer is a non-worker: the flag is ignored and they get the normal
        # feed (all POSTED jobs), not the worker's offer list.
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(self.list_url, {"offered_to_me": "1"})
        self.assertEqual(resp.status_code, 200)
        ids = _ids(resp)
        self.assertIn(self.offered.pk, ids)
        self.assertIn(self.applied.pk, ids)
        self.assertIn(self.others_offer.pk, ids)

    def test_offered_to_me_excludes_other_workers_offer(self):
        self.client.force_authenticate(self.other_worker_user)
        resp = self.client.get(self.list_url, {"offered_to_me": "1"})
        self.assertEqual(set(_ids(resp)), {self.others_offer.pk})
