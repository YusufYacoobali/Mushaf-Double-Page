import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/nav_bar_icon.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Settings always uses glass even when an old style preference is saved',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'app_dark_mode': true,
        'liquid_glass': false,
      });
      await tester.pumpWidget(const MaterialApp(home: Settings()));
      await tester.pumpAndSettle();
      final darkMode = find.text('Dark Mode');
      await tester.ensureVisible(darkMode);
      await tester.pumpAndSettle();
      expect(find.text('Classic Gold'), findsNothing);
      expect(find.text('Liquid Glass'), findsNothing);
      expect(AppPalette.of(tester.element(darkMode)).isDark, isTrue);
      expect(find.byType(BackdropFilter), findsWidgets);
      await tester.tap(darkMode);
      await tester.pumpAndSettle();
      expect(AppPalette.of(tester.element(darkMode)).isDark, isFalse);
      expect(await StorageManager.getDarkMode(), isFalse);
      expect(find.byType(BackdropFilter), findsWidgets);
    },
  );

  for (final direction in TextDirection.values) {
    testWidgets(
      'sliding the reader lens only opens the released destination ($direction)',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final visits = <IconData>[];
        const icons = [
          Icons.headphones_rounded,
          Icons.manage_search_rounded,
          Icons.menu_book_outlined,
          Icons.bookmarks_rounded,
          Icons.settings,
        ];
        const palette = AppPalette.emerald;
        await tester.pumpWidget(
          MaterialApp(
            home: Directionality(
              textDirection: direction,
              child: Material(
                child: Center(
                  child: SizedBox(
                    width: 224,
                    height: 48,
                    child: ReaderTabs(
                      palette: palette,
                      actions: [
                        for (final icon in icons)
                          barIcon(
                            icon: icon,
                            compact: false,
                            palette: palette,
                            onPressed: () => visits.add(icon),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final start = tester.getCenter(find.byTooltip('Quran'));
        final end = tester.getCenter(find.byTooltip('Settings'));
        final drag = await tester.startGesture(start);
        await drag.moveTo(Offset.lerp(start, end, .5)!);
        await tester.pump();
        await drag.moveTo(end);
        await tester.pump();
        expect(visits, isEmpty);
        await drag.up();
        await tester.pumpAndSettle();
        expect(visits, [Icons.settings]);
        final cancelled = await tester.startGesture(start);
        await cancelled.moveTo(end);
        await cancelled.moveTo(end - const Offset(0, 110));
        await cancelled.up();
        await tester.pumpAndSettle();
        expect(visits, [Icons.settings]);
        final interrupted = await tester.startGesture(start);
        await interrupted.moveTo(Offset.lerp(start, end, .5)!);
        await interrupted.moveTo(end);
        await tester.pump();
        final lens = find.descendant(
          of: find.byType(ReaderTabs),
          matching: find.byType(AnimatedPositionedDirectional),
        );
        expect(tester.getCenter(lens).dx, closeTo(end.dx, .1));
        await interrupted.cancel();
        await tester.pumpAndSettle();
        expect(tester.getCenter(lens).dx, closeTo(start.dx, .1));
        expect(visits, [Icons.settings]);
        await tester.tap(find.byTooltip('Audio'));
        await tester.pumpAndSettle();
        expect(visits, [Icons.settings, Icons.headphones_rounded]);
      },
    );
  }

  test(
    'glass shader bends the edge of a ramp and preserves the centre',
    () async {
      // Provide the uniforms normally bound by Impeller to also exercise
      // the fragment program when running tests with the Skia backend.
      const rect = Rect.fromLTWH(0, 0, 128, 48);
      Future<ui.Image> draw(ui.Shader shader) async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawRect(rect, Paint()..shader = shader);
        final picture = recorder.endRecording();
        final result = await picture.toImage(128, 48);
        picture.dispose();
        addTearDown(result.dispose);
        return result;
      }

      final ramp = ui.Gradient.linear(Offset.zero, const Offset(128, 0), [
        Colors.black,
        Colors.white,
      ]);
      addTearDown(ramp.dispose);
      final input = await draw(ramp);
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      );
      final shader = program.fragmentShader()
        ..setFloat(0, 128)
        ..setFloat(1, 48)
        ..setFloat(2, 24)
        ..setFloat(3, 1)
        ..setImageSampler(0, input);
      addTearDown(shader.dispose);
      final output = await draw(shader);
      final bytes = (await output.toByteData())!;
      int red(int x) => bytes.getUint8((24 * 128 + x) * 4);
      expect(red(1), greaterThan(12));
      expect(red(64), closeTo(128, 3));
      expect(red(126), lessThan(244));
    },
  );
}
