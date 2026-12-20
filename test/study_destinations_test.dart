import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/reader_location.dart';
import 'package:mushaf_two_page/components/tasbeeh_counter.dart';
import 'package:mushaf_two_page/components/translation/mushaf_companion.dart';
import 'package:mushaf_two_page/components/translation_modal.dart';
import 'package:mushaf_two_page/duas/duas_page.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/main.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/pages/study_tools.dart';
import 'package:mushaf_two_page/parallels/parallel_index.dart';
import 'package:mushaf_two_page/practice/ayah_grid.dart';
import 'package:mushaf_two_page/practice/memorisation_selection.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/reader_highlight_preferences.dart';
import 'package:mushaf_two_page/utils/reader_layout.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('Reader margin follows the divisions printed in each edition', () {
    expect(ReaderLocation.division((2, 44), madani: true), (1, 2));
    expect(ReaderLocation.division((2, 44), madani: false), (1, 1));
    expect(ReaderLocation.division((2, 47), madani: false), (1, 2));
    expect(ReaderLocation.division((114, 6), madani: true), (30, 4));
  });
  testWidgets('Reader heading stays inside the free top margin', (
    tester,
  ) async {
    const id = MushafEdition.replacementId;
    final edition = MushafEdition.of(id);
    await tester.runAsync(() => PageAyahIndex.ensureLoaded(id));
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<void> show(
      double scale, {
      bool landscape = false,
      bool white = false,
    }) async {
      final size = landscape ? const Size(844, 390) : const Size(390, 844);
      tester.view.physicalSize = size;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              children: [
                ReaderLocation(
                  layout: ReaderLayout.resolve(
                    size: size,
                    padding: const EdgeInsets.only(top: 48),
                  ),
                  scale: scale,
                  edition: edition,
                  page: edition.firstAyahPage,
                  onWhite: white,
                ),
              ],
            ),
          ),
        ),
      );
    }

    for (final white in [false, true]) {
      await show(.70, white: white);
      expect(find.text('Juz 1'), findsOneWidget);
      expect(find.text('1'), findsNothing);
      expect(
        find.bySemanticsLabel('Al-Fatiha, Ayahs 1–7, Juz 1, quarter 1'),
        findsOneWidget,
      );
      final ornament = find.descendant(
        of: find.byType(ReaderLocation),
        matching: find.byType(CustomPaint),
      );
      expect(tester.getSize(ornament), const Size(90, 58));
      expect(tester.getCenter(ornament).dx, 195);
      expect(find.text('Ayahs 1–7'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Al-Fatiha')).dy,
        greaterThanOrEqualTo(48),
      );
      expect(
        tester.getBottomLeft(find.text('Quarter 1 of 4')).dy,
        lessThan(844 * .15),
      );
      expect(find.byType(InkWell), findsNothing);
      await show(.95, white: white);
      expect(find.text('Juz 1'), findsNothing);
      await show(.70, white: white, landscape: true);
      expect(find.text('Juz 1'), findsNothing);
    }
  });
  testWidgets('all four study tools fit landscape and stack for large text', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    addTearDown(tester.view.reset);
    final platform = tester.binding.platformDispatcher;
    addTearDown(platform.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        home: const StudyTools(mushaf: MushafEdition.replacementId),
      ),
    );
    await tester.pumpAndSettle();
    for (final title in [
      'Mushaf & meaning',
      'Memorisation',
      'Quranic duas',
      'Tasbeeh',
    ]) {
      expect(find.text(title).hitTestable(), findsOneWidget);
    }
    platform.textScaleFactorTestValue = 2;
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Tasbeeh'), 200);
    await tester.pumpAndSettle();
    expect(find.text('Tasbeeh').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Study labels whole-surah groups with their actual printed span',
    (tester) async {
      const id = 'indopak_tajweed';
      SharedPreferences.setMockInitialValues({
        'show_arabic': false,
        'tafseer_selected': <String>[],
      });
      await tester.runAsync(() async {
        await PageAyahIndex.ensureLoaded(id);
        await TranslationManager.load();
        await ParallelIndex.load();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        const MaterialApp(home: TranslationModal(logicalPage: 5, mushaf: id)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Page 5 of 850'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Al-Baqarah').last);
      await tester.pumpAndSettle();
      expect(find.text('Ayahs 1–20 of 286'), findsOneWidget);
      // Ayah 20 starts on 7 but finishes on the following page.
      expect(find.text('Pages 5–8'), findsOneWidget);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(find.text('Pages 5–8'), findsOneWidget);
    },
  );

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
        for (final page in [for (var i = 0; i <= 17; i++) i, 842, 843]) {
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

      SharedPreferences.setMockInitialValues({
        'show_arabic': false,
        'tafseer_selected': <String>[],
      });
      await tester.runAsync(() async {
        await TranslationManager.load();
        await ParallelIndex.load();
      });
      await StorageManager.saveMushaf(mushaf);
      await StorageManager.saveCurrentPage(initial.page);
      await ReaderHighlightPreferences.save(initial);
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
        // Visiting several tools can outlast the reader dock's hide timer.
        final expand = find.byTooltip('Open navigation');
        if (expand.evaluate().isNotEmpty) await tap(expand);
        await tap(settings);
        final screen = tester.widget<Settings>(find.byType(Settings));
        expect(screen.readerPage, initial.page);
        await tap(find.text('Study tools'));
        final tools = tester.widget<StudyTools>(find.byType(StudyTools));
        expect(tools.mushaf, mushaf);
        expect(find.text('Memorisation'), findsOneWidget);
        expect(find.text('Quranic duas'), findsOneWidget);
        expect(find.text('Tasbeeh'), findsOneWidget);
        expect(find.text('Mushaf & meaning'), findsOneWidget);
        expect(find.text('Page turns'), findsNothing);
        expect(find.text('Reflections'), findsNothing);
      }

      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      expect(find.byTooltip('Practise this ayah'), findsNothing);
      expect(find.byTooltip('Write a reflection'), findsNothing);
      final dismiss = find.byTooltip('Dismiss welcome');
      if (dismiss.evaluate().isNotEmpty) await tap(dismiss);
      expect(
        find.descendant(
          of: find.byType(ReaderLocation),
          matching: find.text('Ayah 3'),
        ),
        findsOneWidget,
      );

      await tap(find.byTooltip('Study'));
      expect(find.byType(TranslationModal), findsOneWidget);
      expect(find.byTooltip('Open 1:3 in Mushaf'), findsOneWidget);
      expect(find.byTooltip('Practise from 1:3'), findsNothing);
      expect(find.byTooltip('Reflect on 1:3'), findsNothing);
      await tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      expect(find.text('Select Surah'), findsOneWidget);
      expect(find.text('Go to'), findsNothing);
      await back();
      await tap(find.text('Tools'));
      await tap(find.text('Tasbeeh'));
      await tap(find.bySemanticsLabel('Count dhikr'));
      String count() =>
          tester.widget<TasbeehCounter>(find.byType(TasbeehCounter)).value;
      expect(count(), '00001');
      await back();
      await tap(find.text('Memorisation'));
      expect(find.byType(PracticePage), findsOneWidget);
      expect(find.text('Choose passages'), findsOneWidget);
      expect(find.textContaining('Al-Mulk'), findsNothing);
      expect(find.text('Page turns'), findsOneWidget);
      await back();
      await tap(find.text('Quranic duas'));
      expect(find.byType(DuasPage), findsOneWidget);
      await back();
      await back();
      expect(find.byType(TranslationModal), findsOneWidget);
      await back();

      await openTools();
      // Surah 98 has a single turn at file 842 in this edition. Check the
      // entire trip from Settings while the reader remains on Al-Fatihah.
      await MemorisationSelection(surahs: {98}).save();
      final toolsContext = tester.element(find.byType(StudyTools));
      await tester.runAsync(() async {
        for (final page in [842, 843]) {
          await precacheImage(
            FileImage(File('${dir.path}/$mushaf/$page.webp')),
            toolsContext,
          );
        }
      });
      await tap(find.text('Memorisation'));
      await tap(find.text('Page turns'));
      await tap(find.text('Start 1 question'));
      await tap(find.text('Reveal next page'));
      await tap(find.text('Read in context'));
      expect(find.text('Page 843'), findsOneWidget);
      await back();
      expect(find.text('Question 1 of 1'), findsOneWidget);
      await tap(find.text('Got it'));
      await tap(find.text('Finish'));
      expect(find.byType(PracticePage), findsOneWidget);
      await back();
      expect(find.byType(StudyTools), findsOneWidget);
      await tap(find.text('Tasbeeh'));
      expect(count(), '00001');
      await tap(find.bySemanticsLabel('Count dhikr'));
      await back();
      await back();
      expect(find.byType(Settings), findsOneWidget);
      await tap(find.text('Tasbeeh'));
      expect(count(), '00002');
      await back();
      await back();
      expect(await StorageManager.getCurrentPage(), initial.page);
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        initial.identity,
      );

      await openTools();
      await tap(find.text('Mushaf & meaning'));
      expect(find.text('Choose a surah'), findsOneWidget);
      final destination = PageAyahIndex.pageOfAyah(2, 7, mushaf: mushaf)!;
      final chooser = tester.element(find.text('Choose a surah'));
      await tester.runAsync(
        () => precacheImage(
          FileImage(File('${dir.path}/$mushaf/$destination.webp')),
          chooser,
        ),
      );
      await tap(find.text('Al-Baqarah'));
      await tap(
        find.descendant(of: find.byType(AyahGrid), matching: find.text('7')),
      );
      final companion = tester.widget<MushafCompanion>(
        find.byType(MushafCompanion),
      );
      expect(companion.verse, (2, 7));
      expect(await StorageManager.getCurrentPage(), initial.page);
      await tap(find.byTooltip('Open 2:7 in Mushaf'));
      expect(find.byType(MyPDFViewer), findsOneWidget);
      expect(find.byType(Settings), findsNothing);
      expect(find.byType(StudyTools), findsNothing);
      expect(await StorageManager.getCurrentPage(), companion.page);
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        '$mushaf:${companion.page}:2:7',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
