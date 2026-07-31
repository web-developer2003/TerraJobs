import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';

void main() {
  testWidgets('onGenerateTitle returns appTitle for uz locale', (tester) async {
    String? generatedTitle;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateTitle: (ctx) {
        generatedTitle = AppLocalizations.of(ctx).appTitle;
        return generatedTitle!;
      },
      home: const SizedBox.shrink(),
    ));
    await tester.pumpAndSettle();
    expect(generatedTitle, 'TerraJobs');
  });

  testWidgets('onGenerateTitle returns appTitle for ru locale', (tester) async {
    String? generatedTitle;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ru'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateTitle: (ctx) {
        generatedTitle = AppLocalizations.of(ctx).appTitle;
        return generatedTitle!;
      },
      home: const SizedBox.shrink(),
    ));
    await tester.pumpAndSettle();
    expect(generatedTitle, 'TerraJobs');
  });
}
