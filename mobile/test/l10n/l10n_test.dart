// mobile/test/l10n/l10n_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';

Widget _wrap(Locale locale, Widget child) => MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: child,
    );

void main() {
  testWidgets('AppLocalizations resolves uz locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('uz'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx);
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, isNotEmpty);
    expect(l.commonRetry, isNotEmpty);
  });

  testWidgets('AppLocalizations resolves ru locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('ru'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx);
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, 'TerraJobs');
    expect(l.commonCancel, isNotEmpty);
  });

  testWidgets('AppLocalizations resolves en locale', (tester) async {
    late AppLocalizations l;
    await tester.pumpWidget(_wrap(
      const Locale('en'),
      Builder(builder: (ctx) {
        l = AppLocalizations.of(ctx);
        return const SizedBox.shrink();
      }),
    ));
    await tester.pumpAndSettle();
    expect(l.appTitle, 'TerraJobs');
    expect(l.commonSave, isNotEmpty);
    expect(l.commonError, isNotEmpty);
    expect(l.commonLoading, isNotEmpty);
  });
}
