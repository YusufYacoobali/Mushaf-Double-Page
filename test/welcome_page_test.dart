import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/pages/welcome.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

void main() {
  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(844, 390),
    const Size(1024, 768),
    const Size(600, 610),
  ]) {
    testWidgets('welcome stays usable at $size and honours reduced motion', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = size;
      addTearDown(t.view.reset);
      var taps = 0;
      for (final reduced in [false, true]) {
        await t.pumpWidget(
          MaterialApp(
            theme: AppPalette.forTheme(appDark: reduced).toThemeData(),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                disableAnimations: reduced,
                textScaler: TextScaler.linear(reduced ? 2 : 1),
              ),
              child: WelcomePage(
                key: ValueKey(reduced),
                onContinue: () => taps++,
              ),
            ),
          ),
        );
        await t.pump(const Duration(milliseconds: 350));
        final heading = find
            .ancestor(
              of: find.text('Welcome'),
              matching: find.byType(FadeTransition),
            )
            .first;
        final opacity = t.widget<FadeTransition>(heading).opacity.value;
        if (reduced) {
          expect(opacity, 1);
        } else {
          expect(opacity, lessThan(1));
        }
        await t.pumpAndSettle();
        final next = find.byKey(const ValueKey('welcome-continue'));
        await t.ensureVisible(next);
        await t.pumpAndSettle();
        await t.tap(next);
        expect(t.takeException(), isNull);
      }
      expect(taps, 2);
    });
  }
}
