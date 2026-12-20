import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/glass.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('Support stays just below Pick Mushaf when rotated', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final size in [const Size(390, 844), const Size(844, 390)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(home: Settings(onStudyTools: () async {})),
      );
      await tester.pumpAndSettle();
      expect(find.text('Help'), findsNothing);
      expect(find.text('Rate the app').hitTestable(), findsOneWidget);
      expect(
        find.text(
          'Your rating helps others discover the app. Suggestions are always welcome.',
        ),
        findsOneWidget,
      );
      final pick = tester.getCenter(find.text('Pick Mushaf'));
      final support = tester.getCenter(find.text('Support'));
      final rate = tester.getCenter(find.text('Rate the app'));
      final tools = tester.getCenter(find.text('Study tools'));
      expect(pick.dy, lessThan(support.dy));
      expect(support.dy, lessThan(rate.dy));
      expect(rate.dy, lessThan(tools.dy));
      expect(rate.dx, lessThan(size.width / 2));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('Appearance explains three independent switches with no preset', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Settings()));
    await tester.pumpAndSettle();

    void checkControls() {
      expect(find.text('Menus and controls'), findsOneWidget);
      expect(find.text('Light text on dark pages'), findsOneWidget);
      expect(find.text('Outside the printed page'), findsOneWidget);
      expect(find.textContaining('preset'), findsNothing);
      expect(find.textContaining('Custom colours'), findsNothing);
      expect(find.text('Day'), findsNothing);
      expect(find.text('Night'), findsNothing);
      expect(find.text('Study tools'), findsNothing);
      expect(find.byType(GlassPanel), findsWidgets);
      expect(
        find.byKey(const ValueKey('reader-glass-opacity')),
        findsOneWidget,
      );
    }

    checkControls();
    await tap(tester, find.text('Mushaf Dark Mode'));
    expect(await StorageManager.getDarkMode(), isTrue);
    expect(await StorageManager.getAppDarkMode(), isFalse);
    expect(await StorageManager.getReaderWhiteBackground(), isFalse);
    await tap(tester, find.text('White reader background'));
    await tap(tester, find.text('Dark Mode'));
    expect(await StorageManager.getDarkMode(), isTrue);
    expect(await StorageManager.getReaderWhiteBackground(), isTrue);
    expect(await StorageManager.getAppDarkMode(), isTrue);
    expect(AppPalette.of(tester.element(find.text('Settings'))).isDark, isTrue);
    checkControls();
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    await tap(tester, find.text('Dark Mode'));
    expect(await StorageManager.getDarkMode(), isTrue);
    expect(await StorageManager.getReaderWhiteBackground(), isTrue);
    expect(await StorageManager.getAppDarkMode(), isFalse);
    checkControls();
    expect(tester.takeException(), isNull);
  });

  testWidgets('reader opens Study tools once and can return to Settings', (
    tester,
  ) async {
    var visits = 0;
    var destination = Completer<void>();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Settings(
          readerMushaf: 'indopak_tajweed',
          readerPage: 237,
          onStudyTools: () {
            visits++;
            return destination.future;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tools = find.text('Study tools');
    expect(tools, findsOneWidget);
    expect(find.text('Your Quran Journey'), findsOneWidget);
    expect(find.text('Tasbeeh'), findsOneWidget);
    await tap(tester, tools);
    await tap(tester, tools);
    expect(visits, 1);
    destination.complete();
    await tester.pumpAndSettle();
    expect(find.byType(Settings), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    destination = Completer<void>();
    await tap(tester, tools);
    expect(visits, 2);
    destination.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
