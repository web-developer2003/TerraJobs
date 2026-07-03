import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'core/app_keys.dart';
import 'core/token_store.dart';
import 'providers/auth_provider.dart';
import 'providers/jobs_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/notifications_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/wallet_provider.dart';
import 'screens/home_screen.dart';
import 'screens/job_detail_screen.dart';
import 'screens/login_screen.dart';
import 'ui/app_theme.dart';

void main() {
  final tokens = TokenStore();
  final api = ApiClient(tokens);
  // App-lifetime singletons created eagerly so they can be cross-wired.
  final notifications = NotificationsProvider(api);
  final auth = AuthProvider(api, tokens)
    ..beforeLogout = () async {
      // Push unregister + realtime disconnect must run BEFORE the tokens
      // are cleared, while the API calls can still authenticate.
      notifications.stopPolling();
      notifications.disconnectRealtime();
    }
    ..bootstrap();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider(create: (_) => JobsProvider(api)),
        ChangeNotifierProvider(create: (_) => WalletProvider(api)),
        ChangeNotifierProvider<NotificationsProvider>.value(
            value: notifications),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LocaleProvider()),
      ],
      child: const HandsmanApp(),
    ),
  );
}

class HandsmanApp extends StatelessWidget {
  const HandsmanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.watch<ThemeProvider>().mode;
    return MaterialApp(
      title: 'Handsman',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      home: const _Root(),
      // Lets the live-notification banner deep-link into a job from anywhere.
      onGenerateRoute: (settings) {
        if (settings.name == '/job' && settings.arguments is int) {
          return MaterialPageRoute(
            builder: (_) => JobDetailScreen(jobId: settings.arguments as int),
          );
        }
        return null;
      },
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
