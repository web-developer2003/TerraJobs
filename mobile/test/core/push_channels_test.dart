import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/push_channels.dart';

void main() {
  test('chat kinds map to the chat channel', () {
    expect(PushChannels.forKind('chat'), 'chat');
  });

  test(
      'offer-family kinds (incl. application/attached) map to the offers channel',
      () {
    expect(PushChannels.forKind('offer'), 'offers');
    expect(PushChannels.forKind('offer_accepted'), 'offers');
    expect(PushChannels.forKind('offer_declined'), 'offers');
    expect(PushChannels.forKind('offer_rescinded'), 'offers');
    expect(PushChannels.forKind('application'), 'offers');
    expect(PushChannels.forKind('attached'), 'offers');
  });

  test('day-progress kinds map to the job_status channel', () {
    expect(PushChannels.forKind('day_submitted'), 'job_status');
    expect(PushChannels.forKind('day_confirmed'), 'job_status');
  });

  test('unknown or absent kind is unmapped', () {
    expect(PushChannels.forKind('some_future_kind'), isNull);
    expect(PushChannels.forKind(null), isNull);
  });
}
