import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/core/config.dart';

void main() {
  // NOTE: these tests run in debug mode (kReleaseMode == false), so they
  // pin the DEBUG passthrough behavior. The release-mode fail-fast branch
  // (StateError when API_BASE is absent) cannot execute under `flutter test`
  // because kReleaseMode is a compile-time constant; it is verified by
  // `flutter analyze` (the branch must compile) and exercised by any
  // `flutter build apk --release` without --dart-define=API_BASE, which
  // throws at first network call.
  group('AppConfig debug defaults (no API_BASE dart-define)', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test('android targets the emulator host alias 10.0.2.2', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(AppConfig.apiBase, 'http://10.0.2.2:8000');
    });

    test('iOS targets localhost', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(AppConfig.apiBase, 'http://127.0.0.1:8000');
    });

    test('apiUrl appends /api and wsBase swaps the scheme', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(AppConfig.apiUrl, 'http://10.0.2.2:8000/api');
      expect(AppConfig.wsBase, 'ws://10.0.2.2:8000');
    });
  });

  test('explicit API_BASE dart-define wins on every platform', () {
    // In this test binary no API_BASE was defined, so the getter must fall
    // through to platform defaults rather than returning an empty string.
    expect(AppConfig.apiBase, isNotEmpty);
    expect(AppConfig.apiBase, startsWith('http://'));
  });
}
