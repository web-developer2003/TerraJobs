"""Tests for the ``since_id`` delta-recovery branch on ``NotificationListView``
(Task C14). A missing/non-integer/non-positive ``since_id`` must fall through
to today's unchanged DRF-paginated shape — Task C15 replaces that fallback
path later; this module touches ONLY the ``since_id`` branch.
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
        # falls through to the existing DRF-paginated shape
        self.assertIn("results", resp.data)

    def test_since_id_caps_at_200_and_flags_has_more(self):
        Notification.objects.filter(user=self.user).delete()
        base = Notification.objects.create(user=self.user, title="base", body="b")
        for i in range(205):
            Notification.objects.create(user=self.user, title=f"x{i}", body="b")
        resp = self.client.get(reverse("notifications"), {"since_id": base.id})
        self.assertEqual(len(resp.data["results"]), 200)
        self.assertTrue(resp.data["has_more"])

    def test_missing_since_id_falls_through_to_paginated_shape(self):
        resp = self.client.get(reverse("notifications"))
        self.assertEqual(resp.status_code, 200)
        self.assertIn("count", resp.data)
        self.assertIn("results", resp.data)
        self.assertNotIn("has_more", resp.data)

    def test_non_positive_since_id_is_ignored_not_400(self):
        resp = self.client.get(reverse("notifications"), {"since_id": "-1"})
        self.assertEqual(resp.status_code, 200)
        self.assertIn("count", resp.data)
        self.assertNotIn("has_more", resp.data)

        resp = self.client.get(reverse("notifications"), {"since_id": "0"})
        self.assertEqual(resp.status_code, 200)
        self.assertIn("count", resp.data)
        self.assertNotIn("has_more", resp.data)
