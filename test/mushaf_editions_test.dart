import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/juz_mapper.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/reader_layout.dart';
import 'package:mushaf_two_page/utils/reader_paging.dart';
import 'package:mushaf_two_page/utils/surah_mapper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);

  test(
    'all downloads have distinct previews, versions and real paths',
    () async {
      const all = MushafEdition.all;
      expect(all.length, 11);
      expect(all.map((e) => e.storagePath).toSet(), hasLength(11));
      expect(all.map((e) => e.preview).toSet(), hasLength(11));
      expect(MushafEdition.of('indopak').id, 'indopak_tajweed');
      expect(MushafEdition.of('madani').version, 2);
      for (final edition in all) {
        expect(edition.storagePath, 'Quran-images/quran_${edition.id}.zip');
        expect(
          (await rootBundle.load(edition.preview)).lengthInBytes,
          greaterThan(1000),
        );
        expect(
          StorageManager.expectedMushafPageCount(edition.id),
          edition.fileCount,
        );
      }
    },
  );

  for (final edition in MushafEdition.all) {
    final id = edition.id;

    test('$id has every ayah in order and the correct page bounds', () {
      final verses = <(int, int)>[];
      for (var p = edition.firstAyahPage; p <= edition.lastAyahPage; p++) {
        final items = PageAyahIndex.ayahsForPage(p, mushaf: id);
        expect(items, isNotEmpty, reason: '$id page $p');
        for (final item in items) {
          final verse = (item.surah, item.ayah);
          if (verses.lastOrNull != verse) verses.add(verse);
        }
      }
      expect(verses, hasLength(6236));
      expect(verses.first, (1, 1));
      expect(verses.last, (114, 6));
      for (var i = 1; i < verses.length; i++) {
        final (s, a) = verses[i - 1];
        if (verses[i] != (s, a + 1) && verses[i] != (s + 1, 1)) {
          fail('Unexpected jump after $s:$a in $id');
        }
      }
      expect(
        PageAyahIndex.printedPage(edition.firstAyahPage, mushaf: id),
        edition.firstPrintedNumber,
      );
      if (!edition.includeCovers) {
        for (var s = 1; s <= 114; s++) {
          expect(
            pageFromSurah(s, id),
            PageAyahIndex.pageOfAyah(s, 1, mushaf: id),
          );
        }
        for (var j = 1; j <= 30; j++) {
          expect(pageFromJuz(j, id), juzDestination(j, 1, id).page);
        }
      }
    });

    test('$id displays every readable file exactly once in each mode', () {
      final paging = ReaderPaging.forEdition(edition, edition.firstPage);
      addTearDown(paging.dispose);
      for (final mode in ReaderPageMode.values) {
        for (final offset in [0, 1]) {
          paging.configure(mode, focusPage: edition.firstPage + offset);
          final pages = [
            for (var i = 0; i < paging.pageCount; i++) ...[
              ?paging.pageAt(i, left: false),
              if (!paging.singlePage) ?paging.pageAt(i, left: true),
            ],
          ];
          expect(pages, [
            for (var p = edition.firstPage; p <= edition.lastPage; p++) p,
          ]);
          expect(
            paging.pagesFor(edition.lastAyahPage),
            contains(edition.lastAyahPage),
          );
          if (mode == ReaderPageMode.spread) {
            expect(paging.pagesFor(edition.firstAyahPage), [
              edition.firstAyahPage,
              edition.firstAyahPage + 1,
            ]);
          }
        }
      }
    });
  }

  test(
    'switching follows the passage, including across the original 851 limit',
    () async {
      SharedPreferences.setMockInitialValues({'CurrentPage1': 842});
      expect(await StorageManager.getCurrentPage(), 842);
      final first = PageAyahIndex.ayahsForPage(842).first;
      await StorageManager.selectMushaf('indopak_classic_11');
      final page = await StorageManager.getCurrentPage();
      expect(page, greaterThan(851));
      expect(
        PageAyahIndex.ayahsForPage(page, mushaf: 'indopak_classic_11'),
        contains(first),
      );
      await StorageManager.saveCurrentPage(1213, maxPage: 1213);
      expect(await StorageManager.getCurrentPage(), 1213);
      await StorageManager.selectMushaf('madani_shamarly_15');
      expect(await StorageManager.getCurrentPage(), 524);
    },
  );
}
