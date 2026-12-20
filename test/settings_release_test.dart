import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/ios_release.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('mushaf_two_page/device');
  const source = String.fromEnvironment(
    'IOS_RELEASE',
    defaultValue: '2.0.0+37',
  );

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      'one iOS version footer below both Settings columns on ${platform.name}',
      (tester) async {
        final calls = <String>[];
        messenger.setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return '2.1.0+104';
        });
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final values = (platform == TargetPlatform.iOS ? '2.1.0+104' : source)
            .split('+');
        final footer = find.byKey(const ValueKey('settings-version'));

        for (final size in [const Size(390, 844), const Size(844, 390)]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(const MaterialApp(home: Settings()));
          await tester.pumpAndSettle();
          await tester.ensureVisible(footer);
          await tester.pumpAndSettle();
          final label = tester.widget<Text>(footer);
          expect(label.data, 'Version ${values.first} (${values.last})');
          expect(
            label.semanticsLabel,
            'Version ${values.first}, build ${values.last}',
          );
          expect(label.textAlign, TextAlign.center);
          expect(tester.getCenter(footer).dx, closeTo(size.width / 2, 1));
          final y = tester.getTopLeft(footer).dy;
          for (final last in [
            find.text('Open controls with arrow only'),
            find.byKey(const ValueKey('reader-glass-preview')),
          ]) {
            expect(y, greaterThan(tester.getBottomLeft(last).dy));
          }
          expect(
            tester.getBottomLeft(footer).dy,
            lessThanOrEqualTo(size.height),
          );
          expect(tester.takeException(), isNull);
        }
        expect(
          calls,
          platform == TargetPlatform.iOS ? ['iosRelease'] : isEmpty,
        );
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets(
    'Settings remains usable while iOS is still returning the version',
    (tester) async {
      final response = Completer<String>();
      messenger.setMockMethodCallHandler(channel, (_) => response.future);
      await tester.pumpWidget(const MaterialApp(home: Settings()));
      await tester.pumpAndSettle();
      expect(find.text('Pick Mushaf'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('settings-version')), findsNothing);

      response.complete('2.1.0+107');
      await tester.pumpAndSettle();
      expect(find.text('Version 2.1.0 (107)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );

  test(
    'unavailable or invalid iOS bundle metadata falls back to the release',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      Future<void> check() async {
        final release = await IosRelease.load();
        expect('${release.version}+${release.build}', source);
      }

      await check();
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      await check();
      messenger.setMockMethodCallHandler(channel, (_) async => 'invalid');
      await check();
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => throw PlatformException(code: 'missing'),
      );
      await check();
    },
  );
}
