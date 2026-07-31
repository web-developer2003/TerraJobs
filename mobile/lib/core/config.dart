import 'package:flutter/foundation.dart'
    show kIsWeb, kReleaseMode, defaultTargetPlatform, TargetPlatform;

/// App-wide configuration.
class AppConfig {
  /// Optional explicit override via `--dart-define=API_BASE=https://api.terrajobs.uz`.
  static const String _explicit =
      String.fromEnvironment('API_BASE', defaultValue: '');

  /// Backend base URL, chosen at runtime based on the host platform.
  ///
  /// - Web (Chrome): 127.0.0.1
  /// - macOS / Linux / Windows desktop: 127.0.0.1
  /// - iOS Simulator: 127.0.0.1
  /// - Android Emulator: 10.0.2.2  (its alias for the host machine)
  /// - Physical device: pass `--dart-define=API_BASE=http://<your-LAN-IP>:8000`
  ///
  /// RELEASE builds refuse to fall back to a localhost developer URL:
  /// building without `--dart-define=API_BASE=...` throws [StateError] at
  /// the first access. (This branch is compile-time dead in debug/profile
  /// and under `flutter test`, where kReleaseMode is false — see
  /// test/core/config_test.dart for the debug-passthrough coverage.)
  static String get apiBase {
    if (_explicit.isNotEmpty) return _explicit;
    if (kReleaseMode) {
      throw StateError('API_BASE is required for release builds');
    }
    if (kIsWeb) return 'http://127.0.0.1:8000';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static String get apiUrl => '$apiBase/api';

  /// Websocket base (ws:// or wss://).
  static String get wsBase => apiBase.replaceFirst('http', 'ws');

  static const String currency = 'UZS';
}
