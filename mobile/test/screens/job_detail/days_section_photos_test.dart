import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:terrajobs/l10n/gen/app_localizations.dart';
import 'package:terrajobs/models/job.dart';
import 'package:terrajobs/screens/job_detail/days_section.dart';
import 'package:terrajobs/ui/app_theme.dart';
import 'package:terrajobs/ui/components/network_image_box.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      locale: const Locale('uz'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('DaysSection proof photos', () {
    testWidgets('day WITH photos renders a thumbnail per photo',
        (tester) async {
      final day = JobDay(
        id: 1,
        dayIndex: 1,
        status: 'proof_uploaded',
        commissionAmount: 0,
        captured: true,
        photos: [
          JobPhoto(id: 1, image: 'https://example.test/a.jpg'),
          JobPhoto(id: 2, image: 'https://example.test/b.jpg'),
        ],
      );
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
        proofRequired: false,
      )));
      // Single pump only — Image.network won't resolve in the test
      // environment; we assert widget presence, not pixels, and avoid
      // pumpAndSettle so we don't wait on the (never-completing) real
      // network fetch.
      await tester.pump();
      expect(find.byType(NetworkImageBox), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('day WITHOUT photos renders no thumbnails and does not crash',
        (tester) async {
      final day = JobDay(
        id: 2,
        dayIndex: 1,
        status: 'pending',
        commissionAmount: 0,
        captured: false,
      );
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: true,
        isHirer: false,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
        proofRequired: false,
      )));
      await tester.pump();
      expect(find.byType(NetworkImageBox), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tapping a thumbnail opens the full-screen gallery dialog',
        (tester) async {
      final day = JobDay(
        id: 3,
        dayIndex: 1,
        status: 'confirmed',
        commissionAmount: 0,
        captured: true,
        photos: [
          JobPhoto(id: 1, image: 'https://example.test/a.jpg', caption: 'Done'),
        ],
      );
      await tester.pumpWidget(_wrap(DaysSection(
        days: [day],
        isWorker: false,
        isHirer: true,
        busy: false,
        onUpload: (_) {},
        onMarkDone: (_) {},
        onConfirm: (_) {},
        proofRequired: false,
      )));
      await tester.pump();
      expect(find.byType(NetworkImageBox), findsOneWidget);

      await tester.tap(find.byType(NetworkImageBox));
      await tester.pump();
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);

      // Close it via the close button, back to no dialog.
      await tester.tap(find.byIcon(Icons.close));
      await tester.pump();
      expect(find.byType(Dialog), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
