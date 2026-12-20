import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/main.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/reader_geometry_probe.dart';

import 'fixtures/mushaf_files.dart';
import 'fixtures/rejected_preferences.dart';

void main() {
  const pageKey = 'CurrentPage1_indopak_tajweed';
  final android = TargetPlatformVariant.only(TargetPlatform.android);
  late RejectingPreferences store;
  setUp(() {
    store = RejectingPreferences({pageKey: 4})..install();
  });

  testWidgets('Settings only applies Dark Mode after a successful save', (
    tester,
  ) async {
    store.rejected.add('app_dark_mode');
    await tester.pumpWidget(const MaterialApp(home: Settings()));
    await tester.pumpAndSettle();
    final row = find.text('Dark Mode');
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Could not save that setting.'), findsOneWidget);
    expect(AppPalette.of(tester.element(row)).isDark, isFalse);
    expect(await StorageManager.getAppDarkMode(), isFalse);

    store.rejected.clear();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(AppPalette.of(tester.element(row)).isDark, isTrue);
    expect(await StorageManager.getAppDarkMode(), isTrue);
  }, variant: android);

  Future<void> openReader(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    final documents = Directory.systemTemp.createTempSync('reader-save');
    final pages = Directory('${documents.path}/indopak_tajweed')..createSync();
    for (var i = 1; i <= 10; i++) {
      File('${pages.path}/$i.webp').writeAsBytesSync(webpPixel);
    }
    const channel = MethodChannel('plugins.flutter.io/path_provider');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (_) async => documents.path);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      messenger.setMockMethodCallHandler(channel, null);
      tester.view.reset();
      documents.deleteSync(recursive: true);
    });
    await tester.pumpWidget(const MaterialApp(home: MyPDFViewer()));
    for (
      var i = 0;
      i < 300 && find.byType(ReaderGeometryProbe).evaluate().isEmpty;
      i++
    ) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump(const Duration(milliseconds: 16));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('Page turns continue through a failed save and recovery', (
    tester,
  ) async {
    store.rejected.add(pageKey);
    await openReader(tester);
    Future<void> turn(int expected) async {
      await tester.dragFrom(const Offset(20, 450), const Offset(310, 0));
      await tester.pumpAndSettle();
      final reader = tester.widget<ReaderGeometryProbe>(
        find.byType(ReaderGeometryProbe),
      );
      expect(reader.focusedPage, expected);
    }

    await turn(5);
    final warning = find.text('Could not save your reading position.');
    expect(warning, findsOneWidget);
    await turn(6);
    expect(await StorageManager.getCurrentPage(), 4);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(
      warning,
      findsNothing,
      reason: 'Rapid page turns should not queue warnings',
    );
    store.rejected.clear();
    await turn(7);
    expect(await StorageManager.getCurrentPage(), 7);
    expect(warning, findsNothing);
  }, variant: android);

  testWidgets('Zoom works even when its preference cannot be saved', (
    tester,
  ) async {
    store.rejected.add('quran_single_page_scale');
    await openReader(tester);
    await tester.tap(find.byTooltip('Page size'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save your zoom.'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(await StorageManager.getPageScalePortrait(), .70);
  }, variant: android);
}
