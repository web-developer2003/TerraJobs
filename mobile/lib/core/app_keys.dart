import 'package:flutter/material.dart';

/// App-global keys, set on [MaterialApp], so non-widget code (providers, the
/// realtime service) can show snackbars or navigate without a BuildContext.
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
