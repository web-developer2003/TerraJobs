import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/notification_dedup.dart';

void main() {
  setUp(NotificationDedup.resetForTest);

  test('first claim of an id succeeds', () {
    expect(NotificationDedup.claim('7'), isTrue);
  });

  test('repeat claim of the same id fails — single surface per event', () {
    expect(NotificationDedup.claim('7'), isTrue);
    expect(NotificationDedup.claim('7'), isFalse);
  });

  test('different ids are independent', () {
    expect(NotificationDedup.claim('7'), isTrue);
    expect(NotificationDedup.claim('8'), isTrue);
  });

  test('a null id is always claimable (cannot be deduped)', () {
    expect(NotificationDedup.claim(null), isTrue);
    expect(NotificationDedup.claim(null), isTrue);
  });
}
