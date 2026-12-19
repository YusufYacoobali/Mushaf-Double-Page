import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/adaptive_quran_pages.dart';
import 'package:mushaf_two_page/components/reader_location.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/main.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/pages/study_tools.dart';
import 'package:mushaf_two_page/plan/khatm_plan.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/cache.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/reader_highlight_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Leaf changes keep an active reading end until the next ayah', () {
    final here = StudyTarget.fromCompanion((2, 282, 102), (2, 282));
    expect(here.page, 102);
    expect(here.through, (2, 282));
    expect(StudyTarget.fromCompanion((2, 283, 102), (2, 282)).through, isNull);
  });
  test('Reader margin follows the divisions printed in each edition', () {
    expect(ReaderLocation.division((2, 44), madani: true), (1, 2));
    expect(ReaderLocation.division((2, 44), madani: false), (1, 1));
    expect(ReaderLocation.division((2, 47), madani: false), (1, 2));
    expect(ReaderLocation.division((114, 6), madani: true), (30, 4));
  });
  testWidgets(
    'Settings keeps the selection unless a study destination is chosen',
    (tester) async {
      const mushaf = 'indopak_tajweed';
      const initial = SavedReaderHighlight(
        mushaf: mushaf,
        page: 4,
        surah: 1,
        ayah: 3,
      );
      final dir = (await tester.runAsync(() async {
        final dir = await Directory.systemTemp.createTemp('study-reader');
        final pages = await Directory('${dir.path}/$mushaf').create();
        // Keep the real edition map and hit rectangles. Only stand in for
        // the downloaded images surrounding the origin and destination.
        final image = await File('assets/icon/audio_artwork.png').readAsBytes();
        for (var page = 0; page <= 17; page++) {
          await File('${pages.path}/$page.webp').writeAsBytes(image);
        }
        return dir;
      }))!;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        tester.view.reset();
        messenger.setMockMethodCallHandler(paths, null);
        await tester.runAsync(() => dir.delete(recursive: true));
      });

      SharedPreferences.setMockInitialValues({});
      await StorageManager.saveMushaf(mushaf);
      await StorageManager.saveCurrentPage(initial.page);
      await ReaderHighlightPreferences.save(initial);
      await KhatmPlan.save(const KhatmPlan(days: 30, madani: false).markRead());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const MyPDFViewer(),
        ),
      );
      final settings = find.byTooltip('Settings');
      for (var i = 0; i < 300 && settings.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pumpAndSettle();

      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> openTools() async {
        await tap(settings);
        final screen = tester.widget<Settings>(find.byType(Settings));
        expect(screen.readerPage, initial.page);
        expect(screen.selection, (1, 3));
        await tap(find.text('Study tools'));
        final tools = tester.widget<StudyTools>(find.byType(StudyTools));
        expect(
          (tools.mushaf, tools.scanPage, tools.surah, tools.ayah),
          (mushaf, 4, 1, 3),
        );
      }

      expect(find.byTooltip('Practise this ayah'), findsOneWidget);
      expect(find.byTooltip('Write a reflection'), findsOneWidget);
      final dismiss = find.byTooltip('Dismiss welcome');
      if (dismiss.evaluate().isNotEmpty) await tap(dismiss);
      expect(
        find.descendant(
          of: find.byType(ReaderLocation),
          matching: find.text('Ayah 3'),
        ),
        findsOneWidget,
      );
      Future<void> openMarginJump() async {
        final header = tester.widget<ReaderLocation>(
          find.byType(ReaderLocation),
        );
        await tester.tapAt(tester.getCenter(find.byKey(header.pageKey!)));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('go-to-ayah')), findsOneWidget);
      }

      await openMarginJump();
      expect(
        tester
            .widget<TextField>(find.byKey(const ValueKey('go-to-ayah')))
            .controller!
            .text,
        '3',
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        initial.identity,
      );
      await tap(find.byTooltip('Study tools'));
      expect(find.byType(StudyTools), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Restoring the same edition from Settings replaces the files in
      // place. Even a cached failure must get a fresh stream on return.
      final currentImage = find.descendant(
        of: find.byKey(const ValueKey('quran-page-4')),
        matching: find.byType(Image),
      );
      final oldImage = tester.state(currentImage);
      await tap(settings);
      QuranPageCache.evictDirectory(Directory('${dir.path}/$mushaf'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.state(currentImage), isNot(same(oldImage)));
      expect(await StorageManager.getCurrentPage(), initial.page);

      await openTools();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(Settings), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(MyPDFViewer), findsOneWidget);
      expect(await StorageManager.getCurrentPage(), initial.page);
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        initial.identity,
      );

      await openTools();
      await tap(find.text('Khatm plan'));
      await tap(find.text('Read from 2:47'));
      expect(find.byType(MyPDFViewer), findsOneWidget);
      expect(find.byType(Settings), findsNothing);
      expect(find.byType(StudyTools), findsNothing);
      // The second Indo-Pak quarter starts partway through file 12.
      expect(await StorageManager.getCurrentPage(), 12);
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        '$mushaf:12:2:47',
      );
      AdaptiveQuranPages pages() =>
          tester.widget<AdaptiveQuranPages>(find.byType(AdaptiveQuranPages));
      expect(find.text('Read through 2:141'), findsOneWidget);
      final marker = pages().endMarkerFor!;
      final endPage = PageAyahIndex.pageOfAyah(2, 141, mushaf: mushaf)!;
      expect(marker(endPage), isNotEmpty);
      expect(marker(12), isEmpty);
      await tap(find.byTooltip('Remove end marker'));
      expect(pages().endMarkerFor, isNull);
      expect(await StorageManager.getCurrentPage(), 12);
      expect((await KhatmPlan.load())?.read, 1);
      await openMarginJump();
      await tester.enterText(find.byKey(const ValueKey('go-to-ayah')), '١:٣');
      await tester.pumpAndSettle();
      await tap(find.text('Go'));
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        initial.identity,
      );
      expect(await StorageManager.getCurrentPage(), initial.page);
      expect(tester.takeException(), isNull);
    },
  );
}
