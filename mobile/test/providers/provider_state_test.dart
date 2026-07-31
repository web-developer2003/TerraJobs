import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/api_client.dart';
import 'package:terrajobs/models/notification.dart';
import 'package:terrajobs/providers/jobs_provider.dart';
import 'package:terrajobs/providers/wallet_provider.dart';

import '../helpers/test_stubs.dart';

/// ApiClient stub whose every GET fails — exercises the error paths.
class _ThrowingApi extends ApiClient {
  _ThrowingApi() : super(FakeTokenStore());

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async =>
      throw const ServerException('boom', statusCode: 500);
}

/// Wallet loads fine; only the ledger endpoint blows up.
class _LedgerThrowingApi extends ApiClient {
  _LedgerThrowingApi() : super(FakeTokenStore());

  @override
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) async {
    if (path == '/wallet/ledger/') {
      throw const ServerException('ledger boom', statusCode: 500);
    }
    return {
      'available': '100',
      'reserved': '0',
      'total': '100',
      'meets_minimum': true,
    };
  }
}

void main() {
  group('JobsProvider per-list state', () {
    test('loadFeed failure: spinner off, error recorded, no throw', () async {
      final jobs = JobsProvider(_ThrowingApi());
      await jobs.loadFeed(); // must complete normally
      expect(jobs.feedLoading, isFalse);
      expect(jobs.feedError, 'boom');
      expect(jobs.feed, isEmpty);
    });

    test('loadMyJobs failure: spinner off, error recorded, no throw',
        () async {
      final jobs = JobsProvider(_ThrowingApi());
      await jobs.loadMyJobs('hirer');
      expect(jobs.myJobsLoading, isFalse);
      expect(jobs.myJobsError, 'boom');
      expect(jobs.myJobs, isEmpty);
    });

    // Issue 2: category is REQUIRED on PostJob, so a swallowed fetch failure
    // used to leave the picker empty with no way to recover. loadCategories
    // now mirrors loadFeed/loadMyJobs: spinner off, error recorded, no throw.
    test('loadCategories failure: spinner off, error recorded, no throw',
        () async {
      final jobs = JobsProvider(_ThrowingApi());
      await jobs.loadCategories();
      expect(jobs.categoriesLoading, isFalse);
      expect(jobs.categoriesError, 'boom');
      expect(jobs.categories, isEmpty);
    });

    test('errors clear on the next attempt', () async {
      final jobs = JobsProvider(_ThrowingApi());
      await jobs.loadFeed();
      expect(jobs.feedError, 'boom');
      // A second call resets the error before fetching.
      final future = jobs.loadFeed();
      expect(jobs.feedError, isNull);
      expect(jobs.feedLoading, isTrue);
      await future;
    });
  });

  group('WalletProvider state', () {
    test('load failure: wallet stays null (no fake zero), error set',
        () async {
      final wp = WalletProvider(_ThrowingApi());
      await wp.load();
      expect(wp.loading, isFalse);
      expect(wp.error, 'boom');
      expect(wp.wallet, isNull);
    });

    test(
        'ledger failure: ledgerError set, wallet error untouched, '
        'wallet data preserved', () async {
      final wp = WalletProvider(_LedgerThrowingApi());
      await wp.load();
      expect(wp.wallet, isNotNull);
      expect(wp.error, isNull);

      await wp.loadLedger(); // must complete normally — no throw
      expect(wp.ledgerLoading, isFalse);
      expect(wp.ledgerError, 'ledger boom');
      expect(wp.error, isNull,
          reason: 'a ledger failure must not pollute the wallet error');
      expect(wp.wallet?.available, 100);
      expect(wp.ledger, isEmpty);
    });

    test('ledgerError clears at the start of the next attempt', () async {
      final wp = WalletProvider(_LedgerThrowingApi());
      await wp.loadLedger();
      expect(wp.ledgerError, 'ledger boom');

      final future = wp.loadLedger();
      expect(wp.ledgerError, isNull);
      expect(wp.ledgerLoading, isTrue);
      await future;
    });
  });

  group('AppNotification.copyWith', () {
    test('preserves every field and sets readAt', () {
      final created = DateTime(2026, 7, 1, 12);
      final n = AppNotification(
        id: 7,
        title: 'Offer',
        body: 'You got an offer',
        data: const {'type': 'offer', 'job_id': 3},
        createdAt: created,
      );
      final readAt = DateTime(2026, 7, 2, 9);
      final read = n.copyWith(readAt: readAt);
      expect(read.id, 7);
      expect(read.title, 'Offer');
      expect(read.body, 'You got an offer');
      expect(read.data, {'type': 'offer', 'job_id': 3});
      expect(read.createdAt, created);
      expect(read.readAt, readAt);
      expect(read.isRead, isTrue);
      expect(n.readAt, isNull, reason: 'copyWith must not mutate');
    });
  });
}
