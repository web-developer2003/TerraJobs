"""API-level tests for multiple workers per job (GJ2).

These pin the API shape of the LOCKED design
(docs/superpowers/plans/2026-08-multi-worker-jobs.md items 1, 5, 8):

    * `workers_needed` is writable on create and readable on list/detail,
    * job detail exposes `assignments` (every hired worker) and `open_offers`
      (every application currently OFFERED),
    * `?mine=worker` finds a job through ANY of its assignments — not just the
      legacy `Job.worker` mirror,
    * every attached worker is a *party*: address/coords and proof photos are
      visible to worker #2 as much as to worker #1,
    * per-day authorization resolves through the DAY'S OWN assignment, so
      worker A cannot touch worker B's day,
    * the hirer can edit the headcount through `POST /jobs/<pk>/workers-needed/`.
"""
import io
import shutil
import tempfile
from decimal import Decimal

from django.contrib.auth import get_user_model
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import override_settings
from django.urls import reverse
from rest_framework.test import APITestCase

from accounts.models import Category, HirerProfile, Role, WorkerProfile
from jobs import services as job_services
from jobs.models import Job, JobApplication, JobDay, JobPhoto, JobStatus
from wallet import services as wallet_services

User = get_user_model()
D = Decimal

_MW_MEDIA = tempfile.mkdtemp(prefix="terrajobs-mwapi-test-media-")


def _rows(resp):
    data = resp.json()
    return data["results"] if isinstance(data, dict) else data


def _ids(resp):
    return [row["id"] for row in _rows(resp)]


def _jpeg_bytes():
    from PIL import Image
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), (10, 20, 30)).save(buf, format="JPEG")
    return buf.getvalue()


class MultiWorkerAPIBase(APITestCase):
    """Hirer + a factory for funded, verified workers."""

    _SEQ = 0

    def setUp(self):
        self.category = Category.objects.create(name="Cleaning")
        MultiWorkerAPIBase._SEQ += 1
        self._prefix = MultiWorkerAPIBase._SEQ
        self.hirer_user = User.objects.create_user(
            username=f"mwapihirer{self._prefix}",
            phone=f"+9989210{self._prefix:05d}", role=Role.HIRER, password="x",
        )
        self.hirer = HirerProfile.objects.get(user=self.hirer_user)
        self._wc = 0
        self.list_url = reverse("job-list")

    def make_worker(self, daily_rate=150000, top_up=D("500000")):
        self._wc += 1
        user = User.objects.create_user(
            username=f"mwapiworker{self._prefix}_{self._wc}",
            phone=f"+99892{self._prefix:02d}{self._wc:05d}",
            role=Role.WORKER, password="x",
        )
        worker = WorkerProfile.objects.get(user=user)
        worker.daily_rate = D(str(daily_rate))
        worker.save()
        user.myid.mark_verified(pinfl=f"9{self._prefix:04d}{self._wc:08d}")
        wallet_services.top_up(user.wallet, D(str(top_up)))
        return worker

    def post_job(self, *, days=1, workers_needed=1, address="Chilonzor 5-12"):
        job = job_services.post_job(
            hirer=self.hirer, category=self.category, title="Clean flat",
            city="Tashkent", days=days, address=address,
            latitude=D("41.311081"), longitude=D("69.240562"),
            workers_needed=workers_needed,
        )
        return job

    def hire(self, job, worker):
        """apply -> offer -> accept handshake, returns the refreshed job."""
        job_services.apply_to_job(job=job, worker_profile=worker)
        job_services.offer_to_worker(job=job, worker_profile=worker)
        return job_services.accept_offer(job=job, worker_profile=worker)


class WorkersNeededCreateTests(MultiWorkerAPIBase):
    def test_create_with_workers_needed_persists_and_is_returned(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(self.list_url, {
            "title": "Move boxes", "category_id": self.category.pk,
            "city": "Tashkent", "days": 2, "workers_needed": 3,
        }, format="json")
        self.assertEqual(resp.status_code, 201, resp.data)
        self.assertEqual(resp.json()["workers_needed"], 3)

        job = Job.objects.get(pk=resp.json()["id"])
        self.assertEqual(job.workers_needed, 3)

        detail = self.client.get(reverse("job-detail", args=[job.pk]))
        self.assertEqual(detail.json()["workers_needed"], 3)

        listed = self.client.get(self.list_url, {"mine": "hirer"})
        row = [r for r in _rows(listed) if r["id"] == job.pk][0]
        self.assertEqual(row["workers_needed"], 3)

    def test_create_without_workers_needed_defaults_to_one(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(self.list_url, {
            "title": "Solo job", "category_id": self.category.pk,
            "city": "Tashkent", "days": 1,
        }, format="json")
        self.assertEqual(resp.status_code, 201, resp.data)
        self.assertEqual(Job.objects.get(pk=resp.json()["id"]).workers_needed, 1)

    def test_zero_or_negative_workers_needed_is_400(self):
        self.client.force_authenticate(self.hirer_user)
        for bad in (0, -1):
            with self.subTest(workers_needed=bad):
                resp = self.client.post(self.list_url, {
                    "title": "Bad", "category_id": self.category.pk,
                    "city": "Tashkent", "days": 1, "workers_needed": bad,
                }, format="json")
                self.assertEqual(resp.status_code, 400, resp.data)
                self.assertIn("workers_needed", resp.json())


class MineWorkerViaAssignmentsTests(MultiWorkerAPIBase):
    def test_second_assignment_worker_sees_the_job_in_mine_worker(self):
        job = self.post_job(days=1, workers_needed=2)
        worker_a = self.make_worker()
        worker_b = self.make_worker()
        self.hire(job, worker_a)
        job.refresh_from_db()
        self.hire(job, worker_b)
        job.refresh_from_db()

        # The legacy mirror only ever holds the FIRST worker...
        self.assertEqual(job.worker_id, worker_a.pk)
        self.assertEqual(job.status, JobStatus.ATTACHED)

        # ...but the second worker's "my jobs" list must still find it.
        self.client.force_authenticate(worker_b.user)
        resp = self.client.get(self.list_url, {"mine": "worker"})
        self.assertEqual(resp.status_code, 200)
        self.assertIn(job.pk, _ids(resp))

        # ...and the status csv filter still applies.
        scoped = self.client.get(
            self.list_url, {"mine": "worker", "status": "attached"})
        self.assertIn(job.pk, _ids(scoped))
        empty = self.client.get(
            self.list_url, {"mine": "worker", "status": "completed"})
        self.assertNotIn(job.pk, _ids(empty))

    def test_mine_worker_does_not_duplicate_or_leak(self):
        job = self.post_job(days=1, workers_needed=2)
        worker_a = self.make_worker()
        worker_b = self.make_worker()
        self.hire(job, worker_a)
        job.refresh_from_db()
        self.hire(job, worker_b)

        # worker_a is BOTH the legacy mirror and an assignment -> one row only.
        self.client.force_authenticate(worker_a.user)
        resp = self.client.get(self.list_url, {"mine": "worker"})
        self.assertEqual(_ids(resp).count(job.pk), 1)

        outsider = self.make_worker()
        self.client.force_authenticate(outsider.user)
        resp = self.client.get(self.list_url, {"mine": "worker"})
        self.assertNotIn(job.pk, _ids(resp))


class JobDetailMultiWorkerShapeTests(MultiWorkerAPIBase):
    def test_assignments_list_every_hired_worker(self):
        job = self.post_job(days=2, workers_needed=2)
        worker_a = self.make_worker()
        worker_b = self.make_worker()
        self.hire(job, worker_a)
        job.refresh_from_db()
        self.hire(job, worker_b)

        # Confirm one of B's two days so days_confirmed is not trivially 0.
        assignment_b = job.assignments.get(worker=worker_b)
        JobDay.objects.filter(
            assignment=assignment_b, day_index=1,
        ).update(status=JobDay.Status.CONFIRMED)

        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(reverse("job-detail", args=[job.pk]))
        self.assertEqual(resp.status_code, 200)
        body = resp.json()

        rows = {row["worker"]["id"]: row for row in body["assignments"]}
        self.assertEqual(set(rows), {worker_a.pk, worker_b.pk})
        for worker, row in ((worker_a, rows[worker_a.pk]),
                            (worker_b, rows[worker_b.pk])):
            self.assertEqual(row["status"], "attached")
            self.assertEqual(row["days_total"], 2)
            self.assertEqual(row["worker"]["user_id"], worker.user_id)
            self.assertIn("name", row["worker"])
            self.assertIn("rating_avg", row["worker"])
            self.assertIn("id", row)
        self.assertEqual(rows[worker_a.pk]["days_confirmed"], 0)
        self.assertEqual(rows[worker_b.pk]["days_confirmed"], 1)

        # Legacy single-worker mirror is untouched.
        self.assertEqual(body["worker"]["id"], worker_a.pk)

    def test_open_offers_lists_every_offered_application(self):
        job = self.post_job(days=1, workers_needed=3)
        offered_one = self.make_worker()
        offered_two = self.make_worker()
        applied_only = self.make_worker()
        for worker in (offered_one, offered_two, applied_only):
            job_services.apply_to_job(job=job, worker_profile=worker)
        job_services.offer_to_worker(job=job, worker_profile=offered_one)
        job_services.offer_to_worker(job=job, worker_profile=offered_two)

        self.client.force_authenticate(self.hirer_user)
        body = self.client.get(reverse("job-detail", args=[job.pk])).json()

        offers = body["open_offers"]
        self.assertEqual(
            {o["worker_id"] for o in offers},
            {offered_one.pk, offered_two.pk},
        )
        for offer in offers:
            self.assertIn("id", offer)
            self.assertIn("worker_user_id", offer)
            self.assertTrue(offer["worker_name"])

        # Legacy field still returns the FIRST open offer.
        self.assertEqual(body["offered_application"]["worker_id"],
                         offered_one.pk)

    def test_hirer_can_offer_to_several_applicants_through_the_api(self):
        job = self.post_job(days=1, workers_needed=2)
        first = self.make_worker()
        second = self.make_worker()
        for worker in (first, second):
            job_services.apply_to_job(job=job, worker_profile=worker)

        self.client.force_authenticate(self.hirer_user)
        url = reverse("job-offer", args=[job.pk])
        for worker in (first, second):
            resp = self.client.post(
                url, {"worker_id": worker.pk}, format="json")
            self.assertEqual(resp.status_code, 200, resp.data)

        body = self.client.get(reverse("job-detail", args=[job.pk])).json()
        self.assertEqual(
            {o["worker_id"] for o in body["open_offers"]},
            {first.pk, second.pk},
        )

    def test_open_offers_are_hirer_only(self):
        job = self.post_job(days=1, workers_needed=2)
        worker = self.make_worker()
        job_services.apply_to_job(job=job, worker_profile=worker)
        job_services.offer_to_worker(job=job, worker_profile=worker)

        self.client.force_authenticate(worker.user)
        body = self.client.get(reverse("job-detail", args=[job.pk])).json()
        self.assertEqual(body["open_offers"], [])
        # the worker still learns about their OWN offer the usual way
        self.assertEqual(body["my_application"]["status"],
                         JobApplication.Status.OFFERED)


@override_settings(MEDIA_ROOT=_MW_MEDIA)
class EveryAttachedWorkerIsAPartyTests(MultiWorkerAPIBase):
    """Address/coords + proof photos are private to the parties — and worker #2
    is as much a party as worker #1."""

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(_MW_MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.job = self.post_job(days=1, workers_needed=2)
        self.worker_a = self.make_worker()
        self.worker_b = self.make_worker()
        self.hire(self.job, self.worker_a)
        self.job.refresh_from_db()
        self.hire(self.job, self.worker_b)
        self.job.refresh_from_db()
        # B uploads proof on B's OWN day.
        assignment_b = self.job.assignments.get(worker=self.worker_b)
        JobPhoto.objects.create(
            job_day=assignment_b.days.get(day_index=1),
            image=SimpleUploadedFile("p.jpg", b"x", content_type="image/jpeg"),
            uploaded_by=self.worker_b.user,
        )
        self.detail_url = reverse("job-detail", args=[self.job.pk])

    def _photos_in(self, body):
        return [p for d in body.get("work_days", []) for p in d["photos"]]

    def test_second_attached_worker_sees_address_and_photos(self):
        self.client.force_authenticate(self.worker_b.user)
        body = self.client.get(self.detail_url).json()
        self.assertEqual(body["address"], "Chilonzor 5-12")
        self.assertIsNotNone(body["latitude"])
        self.assertIsNotNone(body["longitude"])
        self.assertEqual(len(self._photos_in(body)), 1)

    def test_first_worker_and_hirer_still_see_them(self):
        for user in (self.worker_a.user, self.hirer_user):
            with self.subTest(user=user.username):
                self.client.force_authenticate(user)
                body = self.client.get(self.detail_url).json()
                self.assertEqual(body["address"], "Chilonzor 5-12")
                self.assertEqual(len(self._photos_in(body)), 1)

    def test_non_party_sees_neither(self):
        stranger = self.make_worker()
        self.client.force_authenticate(stranger.user)
        body = self.client.get(self.detail_url).json()
        self.assertEqual(body["address"], "")
        self.assertIsNone(body["latitude"])
        self.assertIsNone(body["longitude"])
        self.assertEqual(self._photos_in(body), [])


@override_settings(MEDIA_ROOT=_MW_MEDIA)
class PerDayAuthorizationTests(MultiWorkerAPIBase):
    """A day belongs to ONE assignment: only that assignment's worker may act."""

    @classmethod
    def tearDownClass(cls):
        super().tearDownClass()
        shutil.rmtree(_MW_MEDIA, ignore_errors=True)

    def setUp(self):
        super().setUp()
        self.job = self.post_job(days=1, workers_needed=2)
        self.worker_a = self.make_worker()
        self.worker_b = self.make_worker()
        self.hire(self.job, self.worker_a)
        self.job.refresh_from_db()
        self.hire(self.job, self.worker_b)
        self.job.refresh_from_db()
        self.job = job_services.start_job(job=self.job)
        self.day_a = self.job.assignments.get(
            worker=self.worker_a).days.get(day_index=1)
        self.day_b = self.job.assignments.get(
            worker=self.worker_b).days.get(day_index=1)

    def _upload(self, user, day):
        self.client.force_authenticate(user)
        upload = SimpleUploadedFile(
            "proof.jpg", _jpeg_bytes(), content_type="image/jpeg")
        return self.client.post(
            reverse("job-day-upload-proof", args=[day.pk]),
            {"images": upload}, format="multipart",
        )

    def test_worker_b_may_upload_proof_on_their_own_day(self):
        resp = self._upload(self.worker_b.user, self.day_b)
        self.assertEqual(resp.status_code, 200, resp.data)
        self.day_b.refresh_from_db()
        self.assertEqual(self.day_b.status, JobDay.Status.PROOF_UPLOADED)

    def test_worker_a_cannot_upload_proof_on_worker_bs_day(self):
        resp = self._upload(self.worker_a.user, self.day_b)
        self.assertEqual(resp.status_code, 403)
        self.day_b.refresh_from_db()
        self.assertEqual(self.day_b.status, JobDay.Status.PENDING)
        self.assertFalse(JobPhoto.objects.filter(job_day=self.day_b).exists())

    def test_worker_a_may_upload_proof_on_their_own_day(self):
        resp = self._upload(self.worker_a.user, self.day_a)
        self.assertEqual(resp.status_code, 200, resp.data)

    def test_mark_done_is_scoped_to_the_days_own_assignment(self):
        from siteconfig.models import AppSettings
        settings_row = AppSettings.load()
        settings_row.proof_required = False
        settings_row.save(update_fields=["proof_required"])

        self.client.force_authenticate(self.worker_a.user)
        resp = self.client.post(
            reverse("job-day-mark-done", args=[self.day_b.pk]))
        self.assertEqual(resp.status_code, 403)

        self.client.force_authenticate(self.worker_b.user)
        resp = self.client.post(
            reverse("job-day-mark-done", args=[self.day_b.pk]))
        self.assertEqual(resp.status_code, 200, resp.data)

    def test_confirm_day_stays_hirer_only(self):
        self._upload(self.worker_b.user, self.day_b)
        url = reverse("job-day-confirm", args=[self.day_b.pk])

        self.client.force_authenticate(self.worker_b.user)
        self.assertEqual(self.client.post(url).status_code, 403)

        self.client.force_authenticate(self.hirer_user)
        self.assertEqual(self.client.post(url).status_code, 200)


class SetWorkersNeededEndpointTests(MultiWorkerAPIBase):
    def url(self, job):
        return reverse("job-workers-needed", args=[job.pk])

    def test_hirer_raises_headcount_while_posted(self):
        job = self.post_job(days=1, workers_needed=1)
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(
            self.url(job), {"workers_needed": 3}, format="json")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertEqual(resp.json()["workers_needed"], 3)
        job.refresh_from_db()
        self.assertEqual(job.workers_needed, 3)
        self.assertEqual(job.status, JobStatus.POSTED)

    def test_raising_headcount_reopens_a_full_job(self):
        job = self.post_job(days=1, workers_needed=1)
        self.hire(job, self.make_worker())
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.ATTACHED)

        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(
            self.url(job), {"workers_needed": 2}, format="json")
        self.assertEqual(resp.status_code, 200, resp.data)
        job.refresh_from_db()
        self.assertEqual(job.status, JobStatus.POSTED)

    def test_non_hirer_gets_403(self):
        job = self.post_job(days=1, workers_needed=1)
        worker = self.make_worker()
        self.client.force_authenticate(worker.user)
        resp = self.client.post(
            self.url(job), {"workers_needed": 5}, format="json")
        self.assertEqual(resp.status_code, 403)
        job.refresh_from_db()
        self.assertEqual(job.workers_needed, 1)

    def test_other_hirer_gets_403(self):
        job = self.post_job(days=1, workers_needed=1)
        other = User.objects.create_user(
            username=f"mwother{self._prefix}", phone=f"+9989299{self._prefix:04d}",
            role=Role.HIRER, password="x",
        )
        self.client.force_authenticate(other)
        resp = self.client.post(
            self.url(job), {"workers_needed": 4}, format="json")
        self.assertEqual(resp.status_code, 403)

    def test_lowering_below_filled_is_400(self):
        job = self.post_job(days=1, workers_needed=2)
        self.hire(job, self.make_worker())
        job.refresh_from_db()
        self.hire(job, self.make_worker())

        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(
            self.url(job), {"workers_needed": 1}, format="json")
        self.assertEqual(resp.status_code, 400, resp.data)
        job.refresh_from_db()
        self.assertEqual(job.workers_needed, 2)

    def test_bad_payload_is_400(self):
        job = self.post_job(days=1, workers_needed=1)
        self.client.force_authenticate(self.hirer_user)
        for payload in ({"workers_needed": 0}, {"workers_needed": "abc"}, {}):
            with self.subTest(payload=payload):
                resp = self.client.post(self.url(job), payload, format="json")
                self.assertEqual(resp.status_code, 400, resp.data)


class StartCancelAllowlistTests(MultiWorkerAPIBase):
    def setUp(self):
        super().setUp()
        self.job = self.post_job(days=1, workers_needed=2)
        self.worker_a = self.make_worker()
        self.worker_b = self.make_worker()
        self.hire(self.job, self.worker_a)
        self.job.refresh_from_db()
        self.hire(self.job, self.worker_b)
        self.job.refresh_from_db()

    def test_second_worker_may_start_the_job(self):
        self.client.force_authenticate(self.worker_b.user)
        resp = self.client.post(reverse("job-start", args=[self.job.pk]))
        self.assertEqual(resp.status_code, 200, resp.data)
        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.IN_PROGRESS)

    def test_a_worker_cannot_cancel_the_whole_job(self):
        """Cancelling wipes out EVERY assignment, so one of five workers could
        otherwise destroy the other four's remaining paid days. A worker only
        gets to `leave` their own assignment; cancel is the hirer's alone."""
        self.client.force_authenticate(self.worker_b.user)
        resp = self.client.post(
            reverse("job-cancel", args=[self.job.pk]),
            {"reason": "sick"}, format="json")
        self.assertEqual(resp.status_code, 403, resp.data)
        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.ATTACHED)
        for assignment in self.job.assignments.all():
            self.assertNotEqual(assignment.status, "cancelled")

    def test_the_hirer_may_still_cancel_the_whole_job(self):
        self.client.force_authenticate(self.hirer_user)
        resp = self.client.post(
            reverse("job-cancel", args=[self.job.pk]),
            {"reason": "changed my mind"}, format="json")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.CANCELLED)

    def test_outsider_still_cannot_start_or_cancel(self):
        outsider = self.make_worker()
        self.client.force_authenticate(outsider.user)
        self.assertEqual(
            self.client.post(reverse("job-start", args=[self.job.pk])).status_code,
            403,
        )
        self.assertEqual(
            self.client.post(reverse("job-cancel", args=[self.job.pk])).status_code,
            403,
        )


class LeaveEndpointTests(MultiWorkerAPIBase):
    """`POST /jobs/<pk>/leave/` — a worker walks off their OWN assignment."""

    def setUp(self):
        super().setUp()
        self.job = self.post_job(days=1, workers_needed=3)
        self.worker_a = self.make_worker()
        self.worker_b = self.make_worker()
        self.worker_c = self.make_worker()
        for worker in (self.worker_a, self.worker_b, self.worker_c):
            self.hire(self.job, worker)
            self.job.refresh_from_db()
        self.url = reverse("job-leave", args=[self.job.pk])

    def test_worker_leaves_and_frees_their_slot(self):
        self.client.force_authenticate(self.worker_b.user)
        resp = self.client.post(self.url, {"reason": "sick"}, format="json")
        self.assertEqual(resp.status_code, 200, resp.data)
        self.assertEqual(resp.json()["status"], JobStatus.POSTED)

        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.POSTED)
        live = self.job.assignments.exclude(status="cancelled")
        self.assertEqual(
            set(live.values_list("worker_id", flat=True)),
            {self.worker_a.pk, self.worker_c.pk},
        )
        # The other two keep their reserve.
        for worker in (self.worker_a, self.worker_c):
            wallet = worker.user.wallet
            wallet.refresh_from_db()
            self.assertGreater(wallet.reserved, 0)
        wallet_b = self.worker_b.user.wallet
        wallet_b.refresh_from_db()
        self.assertEqual(wallet_b.reserved, D("0.00"))

    def test_leaving_twice_is_a_clean_400(self):
        self.client.force_authenticate(self.worker_b.user)
        self.assertEqual(self.client.post(self.url).status_code, 200)
        self.assertEqual(self.client.post(self.url).status_code, 400)

    def test_non_party_worker_cannot_leave(self):
        outsider = self.make_worker()
        self.client.force_authenticate(outsider.user)
        resp = self.client.post(self.url)
        self.assertIn(resp.status_code, (400, 403))
        self.job.refresh_from_db()
        self.assertEqual(self.job.status, JobStatus.ATTACHED)

    def test_hirer_cannot_leave(self):
        self.client.force_authenticate(self.hirer_user)
        self.assertEqual(self.client.post(self.url).status_code, 403)


class ApplicationsListTests(MultiWorkerAPIBase):
    """The applicants list is a to-do list for the hirer: already-hired (or
    rejected/declined) applications must not come back with a live "Offer"
    button that 400s on tap."""

    def test_only_open_applications_are_returned(self):
        job = self.post_job(days=1, workers_needed=3)
        hired = self.make_worker()
        applied = self.make_worker()
        offered = self.make_worker()
        self.hire(job, hired)
        job.refresh_from_db()
        for worker in (applied, offered):
            job_services.apply_to_job(job=job, worker_profile=worker)
        job_services.offer_to_worker(job=job, worker_profile=offered)

        self.client.force_authenticate(self.hirer_user)
        resp = self.client.get(reverse("job-applications", args=[job.pk]))
        self.assertEqual(resp.status_code, 200, resp.data)
        rows = resp.json()
        self.assertEqual(
            {row["worker"]["id"] for row in rows},
            {applied.pk, offered.pk},
        )
        self.assertEqual(
            {row["status"] for row in rows},
            {JobApplication.Status.APPLIED, JobApplication.Status.OFFERED},
        )


class CrewRosterPrivacyTests(MultiWorkerAPIBase):
    """The crew roster names every hired worker (name, avatar, rating); like
    the address and `open_offers` it belongs to the parties only."""

    def setUp(self):
        super().setUp()
        self.job = self.post_job(days=1, workers_needed=2)
        self.worker_a = self.make_worker()
        self.worker_b = self.make_worker()
        self.hire(self.job, self.worker_a)
        self.job.refresh_from_db()
        self.hire(self.job, self.worker_b)
        self.job.refresh_from_db()
        self.detail_url = reverse("job-detail", args=[self.job.pk])

    def test_non_party_sees_no_roster(self):
        stranger = self.make_worker()
        self.client.force_authenticate(stranger.user)
        body = self.client.get(self.detail_url).json()
        self.assertEqual(body["assignments"], [])

    def test_parties_still_see_the_full_roster(self):
        for user in (self.hirer_user, self.worker_a.user, self.worker_b.user):
            with self.subTest(user=user.username):
                self.client.force_authenticate(user)
                body = self.client.get(self.detail_url).json()
                self.assertEqual(
                    {row["worker"]["id"] for row in body["assignments"]},
                    {self.worker_a.pk, self.worker_b.pk},
                )
