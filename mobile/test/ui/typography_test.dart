import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Manrope variable font is bundled and non-trivial (>100KB)', () async {
    final data = await rootBundle.load('assets/fonts/Manrope.ttf');
    expect(data.lengthInBytes, greaterThan(100 * 1024));
  });

  test('ThemeData built with the Manrope family reports it on textTheme', () {
    final theme = ThemeData(fontFamily: 'Manrope');
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Manrope');
    expect(theme.textTheme.titleLarge?.fontFamily, 'Manrope');
  });
}
