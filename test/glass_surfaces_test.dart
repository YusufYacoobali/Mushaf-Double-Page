import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/glass.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('only floating surfaces blur and high contrast disables blur', (
    tester,
  ) async {
    for (final highContrast in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          home: MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: const GlassBackground(
              child: Column(
                children: [
                  GlassPanel(child: Text('List item')),
                  GlassPanel(floating: true, child: Text('Controls')),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(BackdropFilter), highContrast ? findsNothing : findsOneWidget);
    }
  });

  testWidgets('dark mode applies to Settings and the picker immediately', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const Settings(),
      ),
    );
    await tester.pumpAndSettle();
    bool dark(String label) => AppPalette.of(tester.element(find.text(label))).isDark;
    expect(dark('Dark Mode'), isFalse);
    await tester.ensureVisible(find.text('Dark Mode'));
    await tester.tap(find.text('Dark Mode'));
    await tester.pumpAndSettle();
    expect(dark('Dark Mode'), isTrue);
    final fit = find.text('Fit text in portrait');
    await tester.ensureVisible(fit);
    await tester.pumpAndSettle();
    expect(await StorageManager.getFitPortraitText(), isTrue);
    await tester.tap(fit);
    await tester.pumpAndSettle();
    expect(await StorageManager.getFitPortraitText(), isFalse);
    await tester.ensureVisible(find.text('Pick Mushaf'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pick Mushaf'));
    await tester.pumpAndSettle();
    expect(dark('Pick Mushaf'), isTrue);
    expect(tester.takeException(), isNull);
  });
}
