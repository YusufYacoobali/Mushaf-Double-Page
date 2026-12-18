import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/mushaf_picker.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Real filesystem futures need an event-loop turn between fake-async frames.
Future<void> pumpUntil(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 30));
  }
  await tester.pumpAndSettle();
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Settings opens the catalogue and previews without downloading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const Settings(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(MushafPicker), findsNothing);
    await tester.tap(find.text('Pick Mushaf'));
    await tester.pumpAndSettle();
    expect(find.byType(MushafPicker), findsOneWidget);
    expect(find.text('In use'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mushaf-indopak_classic_11')));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    expect(find.text('Download and use · 235 MB'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await StorageManager.getMushaf(), 'indopak_tajweed');

    for (final edition
        in MushafEdition.all
            .where((e) => !e.isMadani)
            .followedBy(MushafEdition.all.where((e) => e.isMadani))) {
      final card = find.byKey(ValueKey('mushaf-${edition.id}'));
      await tester.scrollUntilVisible(
        card,
        190,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.descendant(of: card, matching: find.byType(Image)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.text(edition.name)),
        findsOneWidget,
      );
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'switches offline and saves the position before leaving Settings',
    (tester) async {
      final docs = await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('picker');
        final pages = await Directory(
          '${dir.path}/indopak_classic_11',
        ).create();
        await File('${pages.path}/1.webp').create();
        await File('${pages.path}/1215.webp').create();
        return dir;
      });
      const channel = MethodChannel('plugins.flutter.io/path_provider');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => docs!.path,
      );
      addTearDown(() async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        );
        await tester.runAsync(() => docs!.delete(recursive: true));
      });
      SharedPreferences.setMockInitialValues({
        'indopak_classic_11_version3': 1,
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          home: const Settings(
            readerMushaf: 'indopak_tajweed',
            readerPage: 842,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pick Mushaf'));
      await tester.pumpAndSettle();
      await pumpUntil(tester, find.text('Downloaded'));
      await tester.tap(find.byKey(const ValueKey('mushaf-indopak_classic_11')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use this Mushaf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this Mushaf'));
      await tester.pump();
      await pumpUntil(tester, find.byType(Settings));
      expect(await StorageManager.getMushaf(), 'indopak_classic_11');
      expect(await StorageManager.getCurrentPage(), greaterThan(851));
      expect(find.byType(MushafPicker), findsNothing);
      expect(find.text('Indo-Pak Classic (11 lines)'), findsOneWidget);
    },
  );

  testWidgets('large type, narrow screens and landscape fit the picker', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: const TextScaler.linear(1.6)),
          child: child!,
        ),
        home: const MushafPicker(selected: 'madani'),
      ),
    );
    for (final size in [
      const Size(320, 568),
      const Size(844, 390),
      const Size(1100, 820),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
