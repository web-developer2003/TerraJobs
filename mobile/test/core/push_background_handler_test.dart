import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/push.dart';

/// [setupFirebaseCoreMocks]'s stock [MockFirebaseApp] hardcodes every
/// `initializeApp` response to a placeholder apiKey (`123`) regardless of
/// what was requested, AND `initializeCore()` hands back a canned
/// `[DEFAULT]` app up front. Our handler always calls
/// `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`
/// with the REAL project's options — `MethodChannelFirebase.initializeApp`
/// does a soft "do these options roughly match the app that now exists"
/// check on every default-app init (even a first-ever one, since it
/// re-reads the just-created entry) and throws `core/duplicate-app` the
/// moment the apiKey differs. So this mock (a) starts with no apps
/// (`initializeCore` → `[]`, matching a real device before any native or
/// Dart-side init) and (b) echoes back whatever options were passed to
/// `initializeApp`, so the soft-match check always passes — the same
/// outcome a real successful init has.
class _EchoingCoreMock extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async => [];

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions initializeAppRequest,
  ) async {
    return CoreInitializeResponse(
      name: appName,
      options: initializeAppRequest,
      pluginConstants: {},
    );
  }
}

/// Smoke test for the top-level [firebaseMessagingBackgroundHandler]
/// (C1 carried follow-up, closed here). It runs in its own background
/// isolate in production — no widget tree, no [navigatorKey], no Provider
/// context — so this only proves it completes without throwing for the
/// message shapes it actually receives, using the standard mocked
/// `firebase_core` method-channel pattern (Pigeon host API mock, the same
/// helper the FlutterFire plugins' own test suites use) so
/// `Firebase.initializeApp` succeeds without a real platform channel.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    TestFirebaseCoreHostApi.setUp(_EchoingCoreMock());
  });

  test('completes without throwing for a data-only, channel-mapped message',
      () async {
    // Local-notification display underneath (LocalNotifications.show) hits
    // the real flutter_local_notifications plugin channel, which isn't
    // mocked here and isn't meant to be — LocalNotifications.init/show both
    // swallow platform-channel failures (MissingPluginException in
    // `flutter test`) internally, so this only proves the handler itself
    // never lets that escape.
    await expectLater(
      firebaseMessagingBackgroundHandler(const RemoteMessage(
        data: {
          'type': 'offer',
          'notification_id': '5',
          'job_id': '5',
        },
      )),
      completes,
    );
  });

  test('completes without throwing for an unmapped kind (no channel)',
      () async {
    await expectLater(
      firebaseMessagingBackgroundHandler(const RemoteMessage(
        data: {'type': 'some_future_kind'},
      )),
      completes,
    );
  });

  test(
      'a message that already carries a notification block is left to the '
      'OS and completes without throwing', () async {
    await expectLater(
      firebaseMessagingBackgroundHandler(const RemoteMessage(
        notification: RemoteNotification(title: 'Offer', body: 'Body'),
        data: {'type': 'offer'},
      )),
      completes,
    );
  });
}
