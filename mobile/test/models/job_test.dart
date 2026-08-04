import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/models/job.dart';

void main() {
  group('JobPhoto.fromJson', () {
    test('parses id, absolute image url, caption, taken_at', () {
      final photo = JobPhoto.fromJson({
        'id': 7,
        'image': 'https://cdn.terrajobs.uz/media/proof/day1.jpg',
        'caption': 'Tiled the bathroom floor',
        'taken_at': '2026-07-08T10:15:00Z',
      });
      expect(photo.id, 7);
      expect(photo.image, 'https://cdn.terrajobs.uz/media/proof/day1.jpg');
      expect(photo.caption, 'Tiled the bathroom floor');
      expect(photo.takenAt, '2026-07-08T10:15:00Z');
    });

    test('caption and taken_at are nullable', () {
      final photo = JobPhoto.fromJson({
        'id': 8,
        'image': 'https://cdn.terrajobs.uz/media/proof/day2.jpg',
      });
      expect(photo.caption, isNull);
      expect(photo.takenAt, isNull);
    });
  });

  group('JobDay.fromJson photos', () {
    test('parses a list of photos into JobPhoto objects', () {
      final day = JobDay.fromJson({
        'id': 1,
        'day_index': 1,
        'status': 'proof_uploaded',
        'commission_amount': '15000',
        'captured': true,
        'photos': [
          {
            'id': 1,
            'image': 'https://cdn.terrajobs.uz/media/proof/a.jpg',
            'caption': 'Before',
            'taken_at': '2026-07-08T09:00:00Z',
          },
          {
            'id': 2,
            'image': 'https://cdn.terrajobs.uz/media/proof/b.jpg',
            'caption': null,
            'taken_at': '2026-07-08T09:05:00Z',
          },
        ],
      });
      expect(day.photos, hasLength(2));
      expect(day.photos[0].id, 1);
      expect(day.photos[0].image, 'https://cdn.terrajobs.uz/media/proof/a.jpg');
      expect(day.photos[0].caption, 'Before');
      expect(day.photos[1].caption, isNull);
    });

    test('absent photos key parses to an empty list (back-compatible)', () {
      final day = JobDay.fromJson({
        'id': 2,
        'day_index': 1,
        'status': 'pending',
        'commission_amount': '0',
        'captured': false,
      });
      expect(day.photos, isEmpty);
    });

    test('empty photos list parses to an empty list', () {
      final day = JobDay.fromJson({
        'id': 3,
        'day_index': 1,
        'status': 'pending',
        'commission_amount': '0',
        'captured': false,
        'photos': [],
      });
      expect(day.photos, isEmpty);
    });

    test('JobDay constructor defaults photos to empty list', () {
      final day = JobDay(
        id: 4,
        dayIndex: 1,
        status: 'pending',
        commissionAmount: 0,
        captured: false,
      );
      expect(day.photos, isEmpty);
    });
  });

  group('Job.fromJson estimated_budget', () {
    Map<String, dynamic> base() => {
          'id': 1,
          'title': 'Fix sink',
          'description': '',
          'city': 'Tashkent',
          'district': '',
          'days': 2,
          'status': 'posted',
        };

    test('parses a present numeric estimated_budget to a double', () {
      final job = Job.fromJson(base()..['estimated_budget'] = '250000.00');
      expect(job.estimatedBudget, 250000.0);
    });

    test('parses a raw-number estimated_budget to a double', () {
      final job = Job.fromJson(base()..['estimated_budget'] = 180000);
      expect(job.estimatedBudget, 180000.0);
    });

    test('absent estimated_budget parses to null', () {
      final job = Job.fromJson(base());
      expect(job.estimatedBudget, isNull);
    });

    test('null estimated_budget parses to null', () {
      final job = Job.fromJson(base()..['estimated_budget'] = null);
      expect(job.estimatedBudget, isNull);
    });
  });

  // ── GJ4: multi-worker crew ────────────────────────────────────────────
  group('Job.fromJson multi-worker (workers_needed / assignments / offers)',
      () {
    Map<String, dynamic> base() => {
          'id': 1,
          'title': 'Paint the fence',
          'description': '',
          'city': 'Tashkent',
          'district': '',
          'days': 2,
          'status': 'posted',
        };

    Map<String, dynamic> assignment(int id, String name, int userId,
            {int total = 2, int confirmed = 0, String status = 'attached'}) =>
        {
          'id': id,
          'worker': {
            'id': id * 10,
            'user_id': userId,
            'name': name,
            'avatar': null,
            'rating_avg': '4.50',
          },
          'status': status,
          'days_total': total,
          'days_confirmed': confirmed,
        };

    test('parses workers_needed, assignments and open_offers', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = 3
        ..['assignments'] = [
          assignment(1, 'Ali', 11, confirmed: 1),
          assignment(2, 'Vali', 12, status: 'in_progress'),
        ]
        ..['open_offers'] = [
          {
            'id': 7,
            'worker_id': 30,
            'worker_user_id': 13,
            'worker_name': 'Sardor',
          },
        ]);

      expect(job.workersNeeded, 3);
      expect(job.assignments, hasLength(2));
      expect(job.assignments.first.id, 1);
      expect(job.assignments.first.workerName, 'Ali');
      expect(job.assignments.first.worker!.userId, 11);
      expect(job.assignments.first.worker!.ratingAvg, 4.5);
      expect(job.assignments.first.daysTotal, 2);
      expect(job.assignments.first.daysConfirmed, 1);
      expect(job.assignments[1].status, 'in_progress');

      expect(job.openOffers, hasLength(1));
      expect(job.openOffers.single.id, 7);
      expect(job.openOffers.single.workerId, 30);
      expect(job.openOffers.single.workerUserId, 13);
      expect(job.openOffers.single.workerName, 'Sardor');
    });

    test('missing keys are back-compatible: 1 / [] / [] and no crash', () {
      final job = Job.fromJson(base());
      expect(job.workersNeeded, 1);
      expect(job.assignments, isEmpty);
      expect(job.openOffers, isEmpty);
      expect(job.isCrewJob, isFalse);
      expect(job.filledCount, 0);
      expect(job.slotsRemaining, 1);
    });

    test('slotsRemaining never goes negative when overfilled', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = 1
        ..['assignments'] = [
          assignment(1, 'Ali', 11),
          assignment(2, 'Vali', 12),
          assignment(3, 'Bek', 13),
        ]);
      expect(job.filledCount, 3);
      expect(job.slotsRemaining, 0);
      expect(job.isOpenForHiring, isTrue, reason: 'still POSTED');
    });

    test('terminal statuses close the job for hiring and headcount edits', () {
      for (final status in ['completed', 'cancelled', 'expired']) {
        // Cancelled while POSTED: no assignments, so slotsRemaining is still
        // 1 — the terminal guard is the ONLY thing closing it.
        final job = Job.fromJson(base()
          ..['status'] = status
          ..['workers_needed'] = 3);
        expect(job.isTerminal, isTrue, reason: status);
        expect(job.slotsRemaining, 3, reason: status);
        expect(job.isOpenForHiring, isFalse, reason: status);
        expect(job.canEditHeadcount, isFalse, reason: status);
      }
    });

    test('a live job stays open for hiring / headcount edits', () {
      final posted = Job.fromJson(base()..['workers_needed'] = 2);
      expect(posted.isTerminal, isFalse);
      expect(posted.isOpenForHiring, isTrue);
      expect(posted.canEditHeadcount, isTrue);

      // ATTACHED = every slot filled. Hiring is closed, but the headcount can
      // still be RAISED — that is the reopen path.
      final full = Job.fromJson(base()
        ..['status'] = 'attached'
        ..['workers_needed'] = 2
        ..['assignments'] = [assignment(1, 'Ali', 11), assignment(2, 'V', 12)]);
      expect(full.slotsRemaining, 0);
      expect(full.isOpenForHiring, isFalse);
      expect(full.canEditHeadcount, isTrue);

      // A crew job that started with a slot still open keeps its applicants.
      final partial = Job.fromJson(base()
        ..['status'] = 'in_progress'
        ..['workers_needed'] = 3
        ..['assignments'] = [assignment(1, 'Ali', 11)]);
      expect(partial.isOpenForHiring, isTrue);
      expect(partial.canEditHeadcount, isFalse);
    });

    test('null assignments/open_offers parse to empty lists', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = null
        ..['assignments'] = null
        ..['open_offers'] = null);
      expect(job.workersNeeded, 1);
      expect(job.assignments, isEmpty);
      expect(job.openOffers, isEmpty);
    });

    test('filledCount / slotsRemaining / isCrewJob track the crew', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = 3
        ..['assignments'] = [assignment(1, 'Ali', 11), assignment(2, 'V', 12)]);
      expect(job.filledCount, 2);
      expect(job.slotsRemaining, 1);
      expect(job.isCrewJob, isTrue);
    });

    test('slotsRemaining never goes negative (over-filled job)', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = 1
        ..['assignments'] = [assignment(1, 'Ali', 11), assignment(2, 'V', 12)]);
      expect(job.slotsRemaining, 0);
    });

    test('legacy single worker still counts as one filled slot', () {
      final job = Job.fromJson(base()
        ..['workers_needed'] = 2
        ..['worker'] = {
          'id': 5,
          'user_id': 50,
          'full_name': 'Legacy',
          'phone': '+998900000000',
          'rating_avg': 4.0,
          'rating_count': 1,
          'jobs_completed': 2,
          'daily_rate': 100000,
          'is_myid_verified': false,
          'is_blocked': false,
        });
      expect(job.assignments, isEmpty);
      expect(job.filledCount, 1);
      expect(job.slotsRemaining, 1);
    });

    test('effectiveOpenOffers falls back to legacy offered_application', () {
      final job = Job.fromJson(base()
        ..['offered_application'] = {
          'id': 3,
          'worker_id': 9,
          'worker_user_id': 90,
          'worker_name': 'Legacy offer',
        });
      expect(job.openOffers, isEmpty);
      expect(job.effectiveOpenOffers, hasLength(1));
      expect(job.effectiveOpenOffers.single.workerId, 9);
      expect(job.effectiveOpenOffers.single.workerName, 'Legacy offer');
    });

    test('open_offers wins over the legacy offered_application', () {
      final job = Job.fromJson(base()
        ..['offered_application'] = {'id': 3, 'worker_id': 9}
        ..['open_offers'] = [
          {'id': 4, 'worker_id': 10, 'worker_name': 'A'},
          {'id': 5, 'worker_id': 11, 'worker_name': 'B'},
        ]);
      expect(job.effectiveOpenOffers.map((o) => o.workerId), [10, 11]);
    });

    test('JobDay parses its owning assignment id (null when absent)', () {
      final owned = JobDay.fromJson({
        'id': 1,
        'day_index': 1,
        'status': 'pending',
        'commission_amount': '0',
        'captured': false,
        'assignment': 42,
      });
      expect(owned.assignmentId, 42);

      final legacy = JobDay.fromJson({
        'id': 2,
        'day_index': 1,
        'status': 'pending',
        'commission_amount': '0',
        'captured': false,
      });
      expect(legacy.assignmentId, isNull);
    });
  });
}
