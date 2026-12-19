import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation/translation_ayah_row.dart';
import 'package:mushaf_two_page/components/translation_modal.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/pages/study_tools.dart';
import 'package:mushaf_two_page/pages/welcome.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'offline text reader loads its own map, navigates and resumes independently of scans',
    (t) async {
      const id = MushafEdition.replacementId;
      const other = 'indopak_tajweed';
      SharedPreferences.setMockInitialValues({
        'mushaf': other,
        'CurrentPage1_$other': 127,
        'CurrentPage1_$id': 349,
        'tafseer_selected': <String>[],
      });
      final dir = await t.runAsync(
        () => Directory.systemTemp.createTemp('text-reader'),
      );
      addTearDown(() => dir!.delete(recursive: true));

      // Stub only the native SQLite and path channels. All translations and
      // page boundaries are loaded from the bundled files with no scans.
      databaseFactory = databaseFactorySqflitePlugin;
      const paths = MethodChannel('plugins.flutter.io/path_provider');
      const sqlite = MethodChannel('com.tekartik.sqflite');
      final messenger = binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(paths, (_) async => dir!.path);
      messenger.setMockMethodCallHandler(sqlite, (call) async {
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method == 'query') {
          final surah = call.arguments['arguments'].first as int;
          return {
            'columns': ['ayah', 'text'],
            'rows': [
              for (var i = 1; i <= quranAyahCounts[surah - 1]; i++)
                [i, 'Fixture $surah:$i'],
            ],
          };
        }
        return null;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(paths, null);
        messenger.setMockMethodCallHandler(sqlite, null);
      });
      await t.runAsync(() async {
        await (FontLoader('Inter')..addFont(
              rootBundle.load('assets/fonts/Inter-VariableFont_opsz,wght.ttf'),
            ))
            .load();
        await TranslationManager.load();
        for (final surah in [1, 2, 3, 112, 113, 114]) {
          await ArabicTextManager.getSurah(surah);
        }
      });
      expect(PageAyahIndex.supportsMushaf(id), isFalse);
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);

      Future<void> open() async {
        final button = find.text('Read without downloading');
        await t.ensureVisible(button);
        await t.pumpAndSettle();
        await t.tap(button);
        // Give rootBundle time to read the page map during the first launch.
        for (
          var i = 0;
          i < 150 && find.byType(TranslationAyahRow).evaluate().isEmpty;
          i++
        ) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await t.pump(const Duration(milliseconds: 40));
        }
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        final modal = t.widget<TranslationModal>(find.byType(TranslationModal));
        expect(modal.textOnly, isTrue);
        expect(modal.mushaf, id);
      }

      Future<void> page(int surah, int ayah) async {
        final key = find.byKey(ValueKey((surah, ayah)));
        await t.scrollUntilVisible(
          key,
          120,
          scrollable: find.byType(Scrollable).first,
        );
        await t.pumpAndSettle();
        final row = t.widget<TranslationAyahRow>(key);
        expect(row.canBookmark, isFalse);
        expect(row.onOpenMushaf, isNull);
        expect(find.text('Fixture $surah:$ayah'), findsOneWidget);
        final verse = TranslationManager.getSurah(surah)[ayah]!;
        expect(find.text(verse), findsOneWidget);
        expect(t.takeException(), isNull);
      }

      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(2)),
            child: child!,
          ),
          home: WelcomePage(
            onContinue: () => fail('The picker should not open'),
          ),
        ),
      );
      await t.pumpAndSettle();
      await open();
      expect(PageAyahIndex.supportsMushaf(id), isTrue);
      await page(1, 1);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      await page(2, 1);

      await t.tap(find.byIcon(Icons.grid_view_rounded));
      await t.pumpAndSettle();
      final tools = t.widget<StudyTools>(find.byType(StudyTools));
      expect((tools.surah, tools.ayah), (2, 1));
      expect(tools.scanPage, isNull);
      await t.ensureVisible(find.text('Quranic duas'));
      await t.pumpAndSettle();
      expect(find.text('Memorisation'), findsOneWidget);
      expect(find.text('Reflections'), findsOneWidget);
      expect(find.text('Page turns'), findsNothing);
      final preferences = await SharedPreferences.getInstance();
      final readingPlace = preferences.getString('text_reader_location_v2');
      expect(readingPlace, isNotNull);
      await t.ensureVisible(find.text('Follow a lesson'));
      await t.pumpAndSettle();
      await t.tap(find.text('Follow a lesson'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Open 2:1 in text reader'), findsOneWidget);
      await t.tap(find.byTooltip('Next ayah'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Open 2:2 in text reader'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(preferences.getString('text_reader_location_v2'), readingPlace);
      await t.pageBack();
      await t.pumpAndSettle();

      await t.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await t.pumpAndSettle();
      final third = find.widgetWithText(ListTile, 'Aal-E-Imran');
      await t.ensureVisible(third);
      await t.pumpAndSettle();
      await t.tap(third);
      await t.pumpAndSettle();
      await page(3, 1);
      expect(
        t
            .widget<TranslationAyahRow>(find.byKey(const ValueKey((3, 1))))
            .isFocused,
        isTrue,
      );
      await t.pageBack();
      await t.pumpAndSettle();
      await open();
      await page(3, 1);

      // An-Nas begins in the middle of the final page. A tool returning a
      // verse should open that exact ayah rather than the page's first surah.
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
      await tap(find.byTooltip('Go to ayah or page'));
      await t.enterText(find.byKey(const ValueKey('go-to-ayah')), '٢:٤');
      await t.pumpAndSettle();
      await tap(find.text('Go'));
      expect(find.text('2:4').hitTestable(), findsOneWidget);
      expect(await StorageManager.getCurrentPage(), 127);

      await tap(find.byIcon(Icons.grid_view_rounded));
      await tap(find.text('Quranic duas'));
      await tap(find.text('Topics'));
      await tap(find.text('Protection'));
      await tap(find.text('Refuge from whispers'));
      await tap(find.text('Read in context'));
      expect(find.text('114:1').hitTestable(), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'An-Nas'), findsOneWidget);
      expect(
        t
            .widget<TranslationAyahRow>(find.byKey(const ValueKey((114, 1))))
            .isFocused,
        isTrue,
      );
      await page(114, 1);
      await t.pageBack();
      await t.pumpAndSettle();
      await open();
      expect(find.text('114:1').hitTestable(), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'An-Nas'), findsOneWidget);
      expect(
        t
            .widget<TranslationAyahRow>(find.byKey(const ValueKey((114, 1))))
            .isFocused,
        isTrue,
      );
      expect(
        t
            .widget<IconButton>(
              find.widgetWithIcon(IconButton, Icons.chevron_left_rounded),
            )
            .onPressed,
        isNull,
      );
      // The reference pin sets a new position within the same page.
      await page(114, 2);
      // Browsing a later ayah, studying it, and adjusting display settings
      // must not silently move the pin or use the previous ayah.
      final pinned = preferences.getString('text_reader_location_v2');
      await tap(find.byTooltip('Study tools'));
      final browsing = t.widget<StudyTools>(find.byType(StudyTools));
      expect((browsing.surah, browsing.ayah), (114, 2));
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(find.byTooltip('Go to ayah or printed page'));
      expect(
        t
            .widget<TextField>(find.byKey(const ValueKey('go-to-ayah')))
            .controller!
            .text,
        '2',
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await tap(find.byTooltip('Translation settings'));
      await tap(find.text('Large'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(preferences.getString('font_size'), 'Large');
      expect(preferences.getString('text_reader_location_v2'), pinned);
      expect(find.byTooltip('Resume from 114:2').hitTestable(), findsOneWidget);
      await tap(find.byTooltip('Resume from 114:2'));
      expect(find.text('Reading position saved at 114:2'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await open();
      expect(find.text('114:2').hitTestable(), findsOneWidget);
      expect(
        t
            .widget<TranslationAyahRow>(find.byKey(const ValueKey((114, 2))))
            .isFocused,
        isTrue,
      );
      expect(await StorageManager.getMushaf(), other);
      expect(await StorageManager.getCurrentPage(), 127);
      expect(await StorageManager.saved1441Page(), 349);
      expect(await StorageManager.needsWelcome(returning: false), isTrue);
      expect(dir!.listSync().whereType<Directory>(), isEmpty);

      final savedPin = preferences.getString('text_reader_location_v2');
      final chapter = find.byTooltip('Collapse An-Nas');
      await t.scrollUntilVisible(
        chapter,
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await tap(chapter);
      await tap(find.byTooltip('Translation settings'));
      await tap(find.text('Medium'));
      await tap(find.text('Done'));
      expect(preferences.getString('text_reader_location_v2'), savedPin);

      // A printed-page reader can look up a verse and return to the same
      // portion. Following another verse beyond its end drops the marker.
      await t.pageBack();
      await t.pumpAndSettle();
      for (final number in [1, 4]) {
        final destination = TranslationModal.show(
          t.element(find.byType(WelcomePage)),
          logicalPage: PageAyahIndex.pageOfAyah(1, number, mushaf: id)!,
          mushaf: id,
          focusSurah: 1,
          focusAyah: number,
          through: (1, 3),
        );
        await t.pumpAndSettle();
        await tap(find.byTooltip('Open 1:$number in Mushaf'));
        final target = (await destination)!;
        expect((target.surah, target.ayah), (1, number));
        expect(target.through, number == 1 ? (1, 3) : null);
      }

      // One translation covers both visible leaves of a split ayah. A
      // bookmark or a return to print must use the one the reader selected.
      const eleven = 'indopak_classic_11';
      await t.runAsync(() => PageAyahIndex.ensureLoaded(eleven));
      t.view.physicalSize = const Size(844, 390);
      int? bookmarked;
      var attempts = 0;
      final selected = TranslationModal.show(
        t.element(find.byType(WelcomePage)),
        logicalPage: 100,
        pagesPerView: 2,
        mushaf: eleven,
        focusSurah: 2,
        focusAyah: 282,
        focusPage: 101,
        onToggleAyahBookmark: (_, _, page, add) async {
          expect(add, isTrue);
          if (++attempts == 1) return false;
          bookmarked = page;
          return true;
        },
      );
      await t.pumpAndSettle();
      await tap(find.byTooltip('Bookmark 2:282'));
      expect(bookmarked, isNull);
      await tap(find.byTooltip('Bookmark 2:282'));
      expect(find.byTooltip('Remove bookmark for 2:282'), findsOneWidget);
      expect(bookmarked, 101);
      await tap(find.byTooltip('Study tools'));
      expect(t.widget<StudyTools>(find.byType(StudyTools)).scanPage, 101);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(find.byTooltip('Open 2:282 in Mushaf'));
      expect((await selected)!.page, 101);
    },
  );
}
