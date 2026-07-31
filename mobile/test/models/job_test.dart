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
}
