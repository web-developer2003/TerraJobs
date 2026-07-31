import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/app_keys.dart';
import 'core/lifecycle.dart';
import 'core/push.dart';
import 'core/token_store.dart';
import 'firebase_options.dart';
import 'providers/auth_provider.dart';
import 'providers/chat_unread_provider.dart';
import 'providers/config_provider.dart';
import 'providers/jobs_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/notifications_provider.dart';
import 'providers/reviews_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/wallet_provider.dart';
import 'screens/chat_screen.dart';
import 'screens/home_screen.dart';
import 'screens/job_detail_screen.dart';
import 'screens/login_screen.dart';
import 'ui/app_theme.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'l10n/gen/app_localizations.dart';

Future<void> main() async {
  // Platform channels (secure storage in AuthProvider.bootstrap) are used
  // before runApp, so the binding must exist first.
  WidgetsFlutterBinding.ensureInitialized();
  // Must run before runApp so a killed-app FCM data message can still be
  // caught by the background isolate. Wrapped in try/catch so a device
  // without Play Services (or a misconfigured Firebase project) never
  // blocks app boot — PushService.start() degrades the same way.
  if (!kIsWeb) {
    try {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    } catch (e) {
      if (kDebugMode) debugPrint('[Push] Firebase bootstrap failed: $e');
    }
  }
  final tokens = TokenStore();
  final api = ApiClient(tokens);
  // App-lifetime singletons created eagerly so they can be cross-wired.
  final notifications = NotificationsProvider(api);
  // Task G2: both of these react to live frames on the user socket — the
  // chat badge/inbox to `chat_message`, the job lists to job notifications —
  // instead of waiting for a poll or a pull-to-refresh.
  final chatUnread = ChatUnreadProvider(api)
    ..bindRealtime(notifications.events);
  final jobs = JobsProvider(api)..bindRealtime(notifications.events);
  final config = ConfigProvider(api);
  final auth = AuthProvider(api, tokens)
    ..beforeLogout = () async {
      // Push unregister + realtime disconnect must run BEFORE the tokens
      // are cleared, while the API calls can still authenticate.
      notifications.stopPolling();
      chatUnread.stopPolling();
      notifications.disconnectRealtime();
    }
    ..bootstrap();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<JobsProvider>.value(value: jobs),
        ChangeNotifierProvider(create: (_) => WalletProvider(api)),
        ChangeNotifierProvider<NotificationsProvider>.value(
            value: notifications),
        ChangeNotifierProvider<ChatUnreadProvider>.value(value: chatUnread),
        ChangeNotifierProvider<ConfigProvider>.value(value: config),
        ChangeNotifierProvider(create: (_) => ReviewsProvider(api)),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: const TerraJobsApp(),
    ),
  );
}

class TerraJobsApp extends StatefulWidget {
  const TerraJobsApp({super.key});

  @override
  State<TerraJobsApp> createState() => _TerraJobsAppState();
}

class _TerraJobsAppState extends State<TerraJobsApp> {
  late final AppLifecycleManager _lifecycle;
  late final AuthProvider _auth;
  late final NotificationsProvider _notifications;
  late final ChatUnreadProvider _chatUnread;
  late final ConfigProvider _config;
  bool _realtimeStarted = false;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthProvider>();
    _notifications = context.read<NotificationsProvider>();
    _chatUnread = context.read<ChatUnreadProvider>();
    _config = context.read<ConfigProvider>();
    _lifecycle = AppLifecycleManager(onPause: _onPause, onResume: _onResume)
      ..start();
    _auth.addListener(_syncRealtimeToAuth);
    _syncRealtimeToAuth();
  }

  /// Realtime + polling follow the auth state (this replaces the old
  /// bootstrap inside HomeScreen.build).
  void _syncRealtimeToAuth() {
    final authed = _auth.isAuthenticated;
    if (authed && !_realtimeStarted) {
      _realtimeStarted = true;
      _notifications.connectRealtime();
      _notifications.startPolling();
      _chatUnread.startPolling();
      _config.refresh(); // fire-and-forget: advisory, tolerates failure
    } else if (!authed && _realtimeStarted) {
      _realtimeStarted = false;
      _notifications.stopPolling();
      _chatUnread.stopPolling();
      _notifications.pauseRealtime(); // full teardown ran in beforeLogout
    }
  }

  void _onPause() {
    if (!_realtimeStarted) return;
    _notifications.stopPolling();
    _chatUnread.stopPolling();
    _notifications.pauseRealtime();
  }

  void _onResume() {
    if (!_realtimeStarted) return;
    _notifications.connectRealtime();
    _notifications.startPolling(); // startPolling() refreshes unread now
    _chatUnread.startPolling();
  }

  @override
  void dispose() {
    _auth.removeListener(_syncRealtimeToAuth);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().mode;
    final lang = context.watch<LocaleProvider>().lang;
    final locale = Locale(lang);
    return Provider<AppLifecycleManager>.value(
      value: _lifecycle,
      child: MaterialApp(
        onGenerateTitle: (ctx) => AppLocalizations.of(ctx).appTitle,
        debugShowCheckedModeBanner: false,
        navigatorKey: navigatorKey,
        scaffoldMessengerKey: scaffoldMessengerKey,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        // ── Localizations ────────────────────────────────────────────────
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        // Uz-first: if the device has uz it wins; otherwise prefer ru over en.
        localeListResolutionCallback: (deviceLocales, supported) {
          // supportedLocales is generated alphabetically (en first), so the
          // uz-default must be explicit, not supported.first.
          const uz = Locale('uz');
          if (deviceLocales == null) return uz;
          for (final pref in ['uz', 'ru', 'en']) {
            if (deviceLocales.any((l) => l.languageCode == pref)) {
              return supported.firstWhere(
                (s) => s.languageCode == pref,
                orElse: () => uz,
              );
            }
          }
          return uz;
        },
        // ─────────────────────────────────────────────────────────────────
        home: const _Root(),
        // Lets the live-notification banner deep-link into a job from anywhere.
        onGenerateRoute: (settings) {
          if (settings.name == '/job' && settings.arguments is int) {
            return MaterialPageRoute(
              builder: (_) => JobDetailScreen(jobId: settings.arguments as int),
            );
          }
          if (settings.name == '/chat' && settings.arguments is ChatRouteArgs) {
            final args = settings.arguments as ChatRouteArgs;
            return MaterialPageRoute(
              builder: (_) =>
                  ChatScreen(jobId: args.jobId, conversationId: args.conversationId),
            );
          }
          return null;
        },
      ),
    );
  }
}

class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    if (auth.loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return auth.isAuthenticated ? const HomeScreen() : const LoginScreen();
  }
}
