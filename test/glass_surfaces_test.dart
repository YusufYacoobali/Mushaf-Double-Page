import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/glass.dart';
import 'package:mushaf_two_page/components/glass_optics.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('only floating surfaces blur, and all panels keep their rim', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            GlassPanel(child: Text('List item')),
            GlassPanel(floating: true, child: Text('Controls')),
          ],
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    expect(find.byType(GlassRim), findsNWidgets(2));
  });

  for (final dark in [false, true]) {
    testWidgets(
      'iOS Settings keeps glass and background when contrast changes (dark=$dark)',
      (tester) async {
        SharedPreferences.setMockInitialValues({'app_dark_mode': dark});
        final platform = tester.platformDispatcher;
        addTearDown(platform.clearAccessibilityFeaturesTestValue);
        await tester.pumpWidget(const MaterialApp(home: Settings()));
        await tester.pumpAndSettle();

        final settings = find.text('Pick Mushaf');
        AppPalette palette() => AppPalette.of(tester.element(settings));
        final original = palette();
        final filters = find.byType(BackdropFilter).evaluate().length;
        final rims = find.byType(GlassRim).evaluate().length;
        expect(filters, greaterThan(0));
        expect(rims, greaterThan(0));

        // The background must still be painted, independently of the panels.
        final background = find.descendant(
          of: find.byType(GlassBackground),
          matching: find.byWidgetPredicate(
            (w) => w is RepaintBoundary && w.child is CustomPaint,
          ),
        );
        expect(background, findsWidgets);
        for (final features in const [
          FakeAccessibilityFeatures(highContrast: true),
          FakeAccessibilityFeatures(accessibleNavigation: true),
          FakeAccessibilityFeatures(
            highContrast: true,
            accessibleNavigation: true,
            disableAnimations: true,
          ),
          FakeAccessibilityFeatures(),
        ]) {
          platform.accessibilityFeaturesTestValue = features;
          await tester.pumpAndSettle();
          expect(background, findsWidgets);
          expect(find.byType(BackdropFilter), findsNWidgets(filters));
          expect(find.byType(GlassRim), findsNWidgets(rims));
          expect(palette().surface, original.surface);
          if (features.highContrast) {
            expect(palette().text, dark ? Colors.white : Colors.black);
            expect(palette().surfaceMuted, isNot(original.surfaceMuted));
          } else {
            expect(palette().text, original.text);
          }
        }
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );
  }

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
    bool dark(String label) =>
        AppPalette.of(tester.element(find.text(label))).isDark;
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
