import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/glass.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/reader_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'gold actions and translucent reader glass keep day and night contrast',
    () {
      double contrast(Color ink, Color background) {
        final a = Color.alphaBlend(ink, background).computeLuminance() + .05;
        final b = background.computeLuminance() + .05;
        return a > b ? a / b : b / a;
      }

      for (final (p, gold) in [
        (AppPalette.emerald, const Color(0xFF80643B)),
        (AppPalette.blackDark, const Color(0xFFC2A574)),
      ]) {
        expect(p.accent, gold);
        expect(contrast(p.onAccent, p.accent), greaterThanOrEqualTo(4.5));
        final glass = glassDecoration(
          p,
          floating: true,
          readerOpacity: ReaderGlass.defaultOpacity,
        );
        for (final stop in glass.gradient!.colors) {
          expect(stop.a, lessThan(1));
          for (final page in [Colors.white, Colors.black]) {
            expect(
              contrast(p.text, Color.alphaBlend(stop, page)),
              greaterThanOrEqualTo(4.5),
            );
          }
        }
      }
    },
  );

  for (final size in [const Size(360, 780), const Size(844, 390)]) {
    testWidgets(
      'Settings adjusts the reader glass live and remembers it at $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        SharedPreferences.setMockInitialValues({'liquid_glass': false});
        await tester.pumpWidget(const MaterialApp(home: Settings()));
        await tester.pumpAndSettle();
        final slider = find.byKey(const ValueKey('reader-glass-opacity'));
        final preview = find.byKey(const ValueKey('reader-glass-preview'));
        double opacity() {
          final decoration =
              tester
                      .widget<DecoratedBox>(
                        find
                            .descendant(
                              of: preview,
                              matching: find.byType(DecoratedBox),
                            )
                            .first,
                      )
                      .decoration
                  as BoxDecoration;
          return decoration.gradient!.colors[1].a;
        }

        expect(find.text('Reader glass opacity'), findsOneWidget);
        expect(find.text('More transparent'), findsOneWidget);
        expect(find.text('Opaque'), findsOneWidget);
        await tester.ensureVisible(slider);
        await tester.pumpAndSettle();
        expect(opacity(), closeTo(.65, .001));
        await tester.tapAt(
          tester.getCenter(slider) +
              Offset(tester.getSize(slider).width * .24, 0),
        );
        await tester.pumpAndSettle();
        final selected = opacity();
        expect(selected, inExclusiveRange(.65, 1.0));
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getDouble(ReaderGlass.key), closeTo(selected, .001));
        expect(prefs.getBool('liquid_glass'), false);
        final platform = tester.platformDispatcher;
        addTearDown(platform.clearAccessibilityFeaturesTestValue);
        platform.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(highContrast: true);
        await tester.pumpAndSettle();
        expect(opacity(), closeTo(.65, .001));
        expect(slider, findsOneWidget);
        await tester.ensureVisible(slider);
        await tester.pumpAndSettle();
        await tester.tap(slider);
        await tester.pumpAndSettle();
        final adjustedContrast = opacity();
        expect(adjustedContrast, inExclusiveRange(.45, 1.0));
        expect(prefs.getDouble(ReaderGlass.key), closeTo(selected, .001));
        await prefs.reload();
        await ReaderGlass.load();
        await tester.pumpAndSettle();
        expect(opacity(), adjustedContrast);
        final reset = find.byTooltip('Reset reader glass opacity');
        await tester.ensureVisible(reset);
        await tester.pumpAndSettle();
        await tester.tap(reset);
        await tester.pumpAndSettle();
        expect(opacity(), closeTo(.65, .001));
        platform.clearAccessibilityFeaturesTestValue();
        await tester.pumpAndSettle();
        expect(opacity(), selected);
        await tester.pumpWidget(const SizedBox.shrink());
        await prefs.reload();
        await tester.pumpWidget(const MaterialApp(home: Settings()));
        await tester.pumpAndSettle();
        expect(opacity(), selected);
      },
    );
  }

  test(
    'out-of-range or old preferences cannot make controls invisible',
    () async {
      for (final (saved, expected) in [(false, .65), (-1, .45), (1.5, 1.0)]) {
        SharedPreferences.setMockInitialValues({ReaderGlass.key: saved});
        await ReaderGlass.load();
        expect(ReaderGlass.opacity.value, expected);
      }
      for (final palette in [AppPalette.emerald, AppPalette.blackDark]) {
        final original = glassDecoration(palette, floating: true);
        final tinted = glassDecoration(
          palette,
          floating: true,
          readerOpacity: .6,
        );
        final opaque = glassDecoration(
          palette,
          floating: true,
          readerOpacity: 1,
        );
        expect(
          tinted.gradient!.colors[1].a,
          greaterThan(original.gradient!.colors[1].a),
        );
        expect(opaque.gradient!.colors.every((c) => c.a == 1), isTrue);
      }
    },
  );
}
