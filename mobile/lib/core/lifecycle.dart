import 'dart:async';

import 'package:flutter/widgets.dart';

/// Observes app foreground/background transitions.
///
/// * [onPause] — stop background work (polling, sockets).
/// * [onResume] — restart it and refresh stale state.
/// * [resumed] — app-wide broadcast that screens listen to for reloading
///   their data after the app returns to the foreground.
class AppLifecycleManager with WidgetsBindingObserver {
  AppLifecycleManager({required this.onPause, required this.onResume});

  final void Function() onPause;
  final void Function() onResume;

  final _resumed = StreamController<void>.broadcast();

  Stream<void> get resumed => _resumed.stream;

  void start() => WidgetsBinding.instance.addObserver(this);

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _resumed.close();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) onPause();
    if (state == AppLifecycleState.resumed) {
      onResume();
      _resumed.add(null);
    }
  }
}
