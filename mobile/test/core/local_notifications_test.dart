import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/local_notifications.dart';

/// Records calls instead of touching a platform channel — real plugin
/// method-channel calls throw MissingPluginException in `flutter test`.
class _RecordingPlugin implements FlutterLocalNotificationsPlugin {
  final List<String> calls = [];
  final List<AndroidNotificationChannel> createdChannels = [];
  String? lastChannelId;
  String? lastTitle;
  String? lastBody;
  String? lastPayload;

  @override
  Future<bool?> initialize({
    required InitializationSettings settings,
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    calls.add('initialize');
    return true;
  }

  @override
  Future<void> show({
    required int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails,
    String? payload,
  }) async {
    calls.add('show');
    lastTitle = title;
    lastBody = body;
    lastPayload = payload;
    lastChannelId = notificationDetails?.android?.channelId;
  }

  // Only the members LocalNotifications actually calls need real bodies;
  // everything else in the interface is unused by this wrapper.
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('show() forwards title/body/payload and the requested channel id',
      () async {
    final plugin = _RecordingPlugin();
    final local = LocalNotifications(plugin);
    await local.init();
    await local.show(
      channelId: 'offers',
      title: 'New offer',
      body: 'You got an offer',
      payload: '{"job_id":42}',
    );
    expect(plugin.calls, ['initialize', 'show']);
    expect(plugin.lastChannelId, 'offers');
    expect(plugin.lastTitle, 'New offer');
    expect(plugin.lastBody, 'You got an offer');
    expect(plugin.lastPayload, '{"job_id":42}');
  });

  test('init() is idempotent — a second call does not re-initialize',
      () async {
    final plugin = _RecordingPlugin();
    final local = LocalNotifications(plugin);
    await local.init();
    await local.init();
    expect(plugin.calls.where((c) => c == 'initialize').length, 1);
  });
}
