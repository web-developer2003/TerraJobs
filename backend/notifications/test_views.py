"""Tests for ``NotificationListView``: the ``since_id`` delta-recovery branch
(Task C14) and cursor pagination + server-authoritative unread (Task C15). A
missing/non-integer/non-positive ``since_id`` falls through to the cursor
pagination envelope (``{"results": [...], "has_more": <bool>}``) rather than
the old DRF-paginated shape.
"""
from django.contrib.auth import get_user_model
from django.urls import reverse
from rest_framework.test import APITestCase

from notifications.models import Notification

User = get_user_model()


class SinceIdDeltaTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="delta1", phone="+998900000094", role="worker",
            password="x")
        self.client.force_authenticate(self.user)
        self.notes = [
            Notification.objects.create(user=self.user, title=f"N{i}", body="b")
            for i in range(5)
        ]  # ids ascending N0..N4

    def test_since_id_returns_only_newer_ids_newest_first(self):
        cutoff = self.notes[1].id  # N0, N1 already seen
        resp = self.client.get(reverse("notifications"), {"since_id": cutoff})
        self.assertEqual(resp.status_code, 200)
        ids = [n["id"] for n in resp.data["results"]]
        expected = [n.id for n in reversed(self.notes[2:])]  # N4,N3,N2
        self.assertEqual(ids, expected)
        self.assertFalse(resp.data["has_more"])

    def test_since_id_excludes_other_users_notifications(self):
        other = User.objects.create_user(
            username="delta2", phone="+998900000095", role="worker",
            password="x")
        Notification.objects.create(user=other, title="Other", body="b")
        resp = self.client.get(
            reverse("notifications"), {"since_id": self.notes[0].id})
        ids = {n["id"] for n in resp.data["results"]}
        self.assertNotIn(
            Notification.objects.get(user=other).id, ids)

    def test_invalid_since_id_is_ignored_not_400(self):
        resp = self.client.get(reverse("notifications"), {"since_id": "abc"})
        self.assertEqual(resp.status_code, 200)
        # falls through to the cursor pagination envelope
        self.assertIn("results", resp.data)
        self.assertIn("has_more", resp.data)

    def test_since_id_caps_at_200_and_flags_has_more(self):
        Notification.objects.filter(user=self.user).delete()
        base = Notification.objects.create(user=self.user, title="base", body="b")
        for i in range(205):
            Notification.objects.create(user=self.user, title=f"x{i}", body="b")
        resp = self.client.get(reverse("notifications"), {"since_id": base.id})
        self.assertEqual(len(resp.data["results"]), 200)
        self.assertTrue(resp.data["has_more"])

    def test_since_id_wins_when_before_id_also_present(self):
        cutoff = self.notes[1].id  # N0, N1 already seen
        before = self.notes[3].id
        resp = self.client.get(
            reverse("notifications"),
            {"since_id": cutoff, "before_id": before},
        )
        self.assertEqual(resp.status_code, 200)
        ids = [n["id"] for n in resp.data["results"]]
        expected = [n.id for n in reversed(self.notes[2:])]  # N4,N3,N2
        self.assertEqual(ids, expected)

    def test_missing_since_id_falls_through_to_cursor_envelope(self):
        resp = self.client.get(reverse("notifications"))
        self.assertEqual(resp.status_code, 200)
        self.assertNotIn("count", resp.data)
        self.assertIn("results", resp.data)
        self.assertIn("has_more", resp.data)

    def test_non_positive_since_id_is_ignored_not_400(self):
        resp = self.client.get(reverse("notifications"), {"since_id": "-1"})
        self.assertEqual(resp.status_code, 200)
        self.assertNotIn("count", resp.data)
        self.assertIn("has_more", resp.data)

        resp = self.client.get(reverse("notifications"), {"since_id": "0"})
        self.assertEqual(resp.status_code, 200)
        self.assertNotIn("count", resp.data)
        self.assertIn("has_more", resp.data)


class CursorPaginationTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="cursor1", phone="+998900000096", role="worker",
            password="x")
        self.client.force_authenticate(self.user)
        self.notes = [
            Notification.objects.create(user=self.user, title=f"N{i}", body="b")
            for i in range(25)
        ]  # ids ascending N0..N24

    def test_base_call_returns_newest_page_size_newest_first(self):
        resp = self.client.get(reverse("notifications"))
        ids = [n["id"] for n in resp.data["results"]]
        expected = [n.id for n in reversed(self.notes[-20:])]
        self.assertEqual(ids, expected)
        self.assertTrue(resp.data["has_more"])

    def test_before_id_returns_older_page_and_has_more_false_at_end(self):
        cursor = self.notes[5].id  # N5 -> want N0..N4 (5 rows)
        resp = self.client.get(reverse("notifications"), {"before_id": cursor})
        ids = [n["id"] for n in resp.data["results"]]
        expected = [n.id for n in reversed(self.notes[:5])]
        self.assertEqual(ids, expected)
        self.assertFalse(resp.data["has_more"])

    def test_before_id_scoped_to_request_user(self):
        other = User.objects.create_user(
            username="cursor2", phone="+998900000098", role="worker",
            password="x")
        Notification.objects.create(user=other, title="Other", body="b")
        cursor = self.notes[-1].id + 1000
        resp = self.client.get(reverse("notifications"), {"before_id": cursor})
        ids = {n["id"] for n in resp.data["results"]}
        self.assertNotIn(
            Notification.objects.get(user=other).id, ids)


class MarkReadUnreadFieldTests(APITestCase):
    def setUp(self):
        self.user = User.objects.create_user(
            username="markread1", phone="+998900000097", role="worker",
            password="x")
        self.client.force_authenticate(self.user)
        self.n1 = Notification.objects.create(user=self.user, title="A", body="a")
        self.n2 = Notification.objects.create(user=self.user, title="B", body="b")

    def test_mark_one_read_response_includes_fresh_unread(self):
        resp = self.client.post(
            reverse("notification-read", args=[self.n1.id]))
        self.assertEqual(resp.data["unread"], 1)

    def test_mark_all_read_response_includes_zero_unread(self):
        resp = self.client.post(reverse("notifications-read-all"))
        self.assertEqual(resp.data, {"status": "ok", "unread": 0})
