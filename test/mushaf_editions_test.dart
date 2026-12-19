import 'package:flutter/services.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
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
    'Classic and 1441H have the same 604 page boundaries and 6236 ayah anchors',
    () async {
      const classic = MushafEdition.classicId;
      const next = MushafEdition.replacementId;
      await AyahRectIndex.ensureLoaded(classic);
      await AyahRectIndex.ensureLoaded(next);
      var count = 0;
      for (var page = 4; page <= 607; page++) {
        final verses = PageAyahIndex.ayahsForPage(page, mushaf: classic);
        expect(
          PageAyahIndex.segmentsForPage(page, mushaf: next),
          PageAyahIndex.segmentsForPage(page, mushaf: classic),
          reason: 'file $page',
        );
        for (final edition in [classic, next]) {
          expect(
            AyahRectIndex.forPage(
              page,
              mushaf: edition,
            ).map((r) => (surah: r.surah, ayah: r.ayah)),
            verses,
            reason: '$edition file $page',
          );
        }
        expect(
          PageAyahIndex.correspondingPage(page, from: classic, to: next),
          page,
        );
        count += verses.length;
      }
      expect(count, 6236);
      expect(MushafEdition.all.where((e) => e.legacy).single.id, classic);
      expect(MushafEdition.sameMadaniPage(classic, next, 608), isFalse);
    },
  );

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

    test('$id preserves every printed side from either focused leaf', () {
      // Source PDF file pages, including front matter. The opening ornament
      // and outer margin put Al-Fatihah on the right even in prints numbered 2.
      const fatihaFiles = {
        'indopak_tajweed': 4,
        'madani': 4,
        'indopak_classic_11': 10,
        'indopak_classic_13': 1,
        'indopak_classic_15': 2,
        'indopak_classic_16': 3,
        'indopak_tajweed_15': 2,
        'indopak_tajweed_16': 6,
        'madani_1441h_15': 4,
        'madani_tajweed_15': 10,
        'madani_shamarly_15': 4,
      };
      final fatiha = fatihaFiles[id]!;
      expect(PageAyahIndex.pageOfAyah(1, 1, mushaf: id), fatiha);
      final paging = ReaderPaging.forEdition(edition, edition.firstPage);
      addTearDown(paging.dispose);
      for (final mode in ReaderPageMode.values) {
        for (final offset in [0, 1]) {
          paging.configure(mode, focusPage: fatiha + offset);
          expect(paging.focusedPage, fatiha + offset);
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
          if (!paging.singlePage) {
            expect(paging.visiblePages, [fatiha, fatiha + 1]);
            for (final page in pages) {
              final left = (page - fatiha).isOdd;
              final actual = paging.pageAt(paging.indexFor(page), left: left);
              if (actual != page) fail('$id $mode wrong side for file $page');
            }
          }
        }
      }
    });
  }

  test(
    'Madani 1441H page 300 survives repeated switches and restarts',
    () async {
      const madani = 'madani_1441h_15';
      const indoPak = 'indopak_tajweed';
      SharedPreferences.setMockInitialValues({'mushaf': madani});
      await StorageManager.saveCurrentPage(300);
      for (var i = 0; i < 3; i++) {
        await StorageManager.selectMushaf(indoPak, source: madani, page: 300);
        expect(await StorageManager.getCurrentPage(), 415);
        await StorageManager.saveCurrentPage(415);
        await (await SharedPreferences.getInstance()).reload();
        await StorageManager.selectMushaf(madani);
        expect(await StorageManager.getCurrentPage(), 300);
      }
      await StorageManager.selectMushaf(indoPak);
      await StorageManager.saveCurrentPage(416);
      await StorageManager.saveCurrentPage(415);
      await StorageManager.selectMushaf(madani);
      // Turning away and back establishes a new starting point at 18:26.
      expect(await StorageManager.getCurrentPage(), 299);
    },
  );

  test(
    'all edition pairs return to the exact file, including split ayahs and covers',
    () async {
      for (final origin in MushafEdition.all) {
        final id = origin.id;
        final split = [
          for (var i = origin.firstAyahPage + 1; i <= origin.lastAyahPage; i++)
            if (PageAyahIndex.ayahsForPage(i, mushaf: id).first ==
                PageAyahIndex.ayahsForPage(i - 1, mushaf: id).last)
              i,
        ].firstOrNull;
        for (final page in {
          origin.firstPage,
          origin.lastPage,
          ?split,
          origin.firstAyahPage + 160,
        }) {
          SharedPreferences.setMockInitialValues({'mushaf': id});
          await StorageManager.saveCurrentPage(page);
          for (final target in MushafEdition.all.where((e) => e != origin)) {
            await StorageManager.selectMushaf(target.id);
            expect(
              await StorageManager.getCurrentPage(),
              PageAyahIndex.correspondingPage(page, from: id, to: target.id),
            );
          }
          await StorageManager.selectMushaf(id);
          expect(
            await StorageManager.getCurrentPage(),
            page,
            reason: '$id page $page',
          );
        }
      }
    },
  );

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
