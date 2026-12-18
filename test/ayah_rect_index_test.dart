import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('switching editions keeps each set of regions separate', () async {
    const id = 'indopak_classic_16';
    await AyahRectIndex.ensureLoaded(id);
    expect(AyahRectIndex.supportsMushaf(id), isTrue);
    expect(AyahRectIndex.forPage(3, mushaf: id), hasLength(7));
    await AyahRectIndex.ensureLoaded('madani_shamarly_15');
    expect(AyahRectIndex.forPage(3, mushaf: 'madani_shamarly_15'), isEmpty);
    expect(
      AyahRectIndex.forPage(4, mushaf: 'madani_shamarly_15'),
      hasLength(7),
    );
    expect(AyahRectIndex.forPage(3, mushaf: id), hasLength(7));
  });

  test(
    'each new print matches the page map and measured verse endings',
    () async {
      final landmarks =
          jsonDecode(
                File('tool/cv_work/variant_markers.json').readAsStringSync(),
              )
              as Map<String, dynamic>;
      final variants = MushafEdition.all.where((e) => !e.includeCovers);
      expect(landmarks.keys, unorderedEquals(variants.map((e) => e.id)));
      for (final edition in variants) {
        final id = edition.id;
        await PageAyahIndex.ensureLoaded(id);
        await AyahRectIndex.ensureLoaded(id);
        final seen = <(int, int)>{};
        for (var p = edition.firstPage; p <= edition.lastPage; p++) {
          final ratio = AyahRectIndex.pageAspectRatio(id, p);
          if (ratio == null || ratio < 0.5 || ratio > 0.8) {
            fail('Invalid scan ratio $ratio for $id page $p');
          }
          final expected = PageAyahIndex.ayahsForPage(p, mushaf: id);
          final regions = AyahRectIndex.forPage(p, mushaf: id);
          expect(regions.length, expected.length, reason: '$id page $p');
          for (var j = 0; j < regions.length; j++) {
            final region = regions[j];
            final key = (surah: region.surah, ayah: region.ayah);
            if (key != expected[j] || region.rects.isEmpty) {
              fail('$id page $p expected ${expected[j]}, found $key');
            }
            seen.add((region.surah, region.ayah));
            for (final r in region.rects) {
              final hit = AyahRectIndex.hitTest(
                p,
                r.center.dx,
                r.center.dy,
                mushaf: id,
              );
              if (hit != key ||
                  r.isEmpty ||
                  r.left < 0 ||
                  r.top < 0 ||
                  r.right > 1 ||
                  r.bottom > 1) {
                fail('$id page $p invalid $key rectangle $r, hit $hit');
              }
            }
          }
        }
        expect(seen, hasLength(6236), reason: id);

        // These coordinates come from the scans, independently of the boxes.
        // Only the page where a split verse ends contains its number.
        final pages = landmarks[id]['pages'] as List;
        expect(pages.length, edition.lastPage - edition.firstPage - 1);
        for (final page in pages) {
          final p = page[0] as int;
          final points = (page[5] as List).cast<int>();
          final expected = PageAyahIndex.ayahsForPage(p, mushaf: id);
          final next = PageAyahIndex.ayahsForPage(p + 1, mushaf: id);
          final split = next.firstOrNull == expected.last;
          expect(
            points.length,
            (expected.length - (split ? 1 : 0)) * 2,
            reason: '$id page $p',
          );
          for (var j = 0; j < points.length; j += 2) {
            final hit = AyahRectIndex.hitTest(
              p,
              points[j] / (page[1] as int),
              points[j + 1] / (page[2] as int),
              mushaf: id,
            );
            if (hit != expected[j ~/ 2]) {
              fail('$id page $p marker ${j ~/ 2} hit $hit');
            }
          }
        }
      }
    },
  );

  test(
    'surah titles, Bismillah panels and appendices do not select a verse',
    () async {
      await AyahRectIndex.load();
      for (final (id, p, x, y) in [
        ('indopak_classic_16', 292, .5, .05),
        ('indopak_classic_16', 292, .5, .13),
        ('madani_tajweed_15', 535, .5, .07),
        ('madani_shamarly_15', 524, .5, .15),
        ('indopak_classic_11', 1213, .5, .8),
        ('indopak_tajweed_15', 611, .5, .82),
      ]) {
        expect(
          AyahRectIndex.hitTest(p, x, y, mushaf: id),
          isNull,
          reason: '$id $p',
        );
      }
    },
  );

  test('AyahRectIndex loads and hit-tests ayah regions', () async {
    await AyahRectIndex.load();

    expect(AyahRectIndex.isReady, true);
    expect(AyahRectIndex.supportsMushaf('indopak_tajweed'), true);
    expect(AyahRectIndex.supportsMushaf('madani'), true);

    final regions = AyahRectIndex.forPage(5); // Al-Baqarah 2:1-4
    expect(regions, isNotEmpty);

    final first = regions.first;
    expect(first.rects, isNotEmpty);

    // The centre of a region's rectangle hit-tests to that ayah.
    final r = first.rects.first;
    final cx = (r.left + r.right) / 2;
    final cy = (r.top + r.bottom) / 2;
    final hit = AyahRectIndex.hitTest(5, cx, cy);
    expect(hit, isNotNull);
    expect(hit!.surah, first.surah);
    expect(hit.ayah, first.ayah);

    // A finger just above the tightly traced ink still resolves to the ayah.
    final nearTopEdge = AyahRectIndex.hitTest(5, cx, r.top - (5 / 1058));
    expect(nearTopEdge, isNotNull);
    expect(nearTopEdge!.surah, first.surah);
    expect(nearTopEdge.ayah, first.ayah);

    // Immediately left of this ending circle is the next ayah in RTL reading
    // order. It must not be swallowed by the previous highlight/hit region.
    final afterEndingCircle = AyahRectIndex.hitTest(5, r.left - (5 / 721), cy);
    expect(afterEndingCircle, isNotNull);
    expect(afterEndingCircle!.ayah, isNot(first.ayah));

    expect(AyahRectIndex.rectsFor(5, first.surah, first.ayah), isNotEmpty);

    // A point off the page hits nothing.
    expect(AyahRectIndex.hitTest(5, -0.5, -0.5), isNull);

    // Every rect is within the normalised page bounds.
    for (final region in regions) {
      for (final rect in region.rects) {
        expect(rect.left >= 0 && rect.right <= 1, true);
        expect(rect.top >= 0 && rect.bottom <= 1, true);
      }
    }
  });

  test('Madani regions use the same precise hit-test path', () async {
    await AyahRectIndex.load();

    final regions = AyahRectIndex.forPage(6, mushaf: 'madani');
    expect(regions, isNotEmpty);
    final region = regions.first;
    final rect = region.rects.first;
    final hit = AyahRectIndex.hitTest(
      6,
      (rect.left + rect.right) / 2,
      (rect.top + rect.bottom) / 2,
      mushaf: 'madani',
    );
    expect(hit, (surah: region.surah, ayah: region.ayah));
  });

  test(
    'an ayah crossing a page break has highlight regions on both pages',
    () async {
      await AyahRectIndex.load();

      // Al-Ma'un 105:2 begins on logical page 846 and finishes on 847.
      expect(AyahRectIndex.rectsFor(846, 105, 2), isNotEmpty);
      expect(AyahRectIndex.rectsFor(847, 105, 2), isNotEmpty);
    },
  );

  test('AyahRectIndex covers every Indo-Pak page-mapped ayah', () async {
    await PageAyahIndex.load();
    await AyahRectIndex.load();

    var ayahCount = 0;
    for (
      var page = PageAyahIndex.firstContentPage;
      page <= PageAyahIndex.lastContentPage;
      page++
    ) {
      for (final ayah in PageAyahIndex.ayahsForPage(page)) {
        ayahCount++;
        final rects = AyahRectIndex.rectsFor(page, ayah.surah, ayah.ayah);
        expect(
          rects,
          isNotEmpty,
          reason: 'Missing rects for ${ayah.surah}:${ayah.ayah} on page $page',
        );

        for (final rect in rects) {
          expect(rect.width > 0, true);
          expect(rect.height > 0, true);
          expect(rect.left >= 0 && rect.right <= 1, true);
          expect(rect.top >= 0 && rect.bottom <= 1, true);
        }
      }
    }

    expect(ayahCount, greaterThan(6200));
  });

  test('AyahRectIndex covers every Madani page-mapped ayah', () async {
    await PageAyahIndex.load();
    await AyahRectIndex.load();

    var ayahCount = 0;
    for (var page = 4; page <= 607; page++) {
      for (final ayah in PageAyahIndex.ayahsForPage(page, mushaf: 'madani')) {
        ayahCount++;
        final rects = AyahRectIndex.rectsFor(
          page,
          ayah.surah,
          ayah.ayah,
          mushaf: 'madani',
        );
        expect(
          rects,
          isNotEmpty,
          reason:
              'Missing Madani rects for ${ayah.surah}:${ayah.ayah} on $page',
        );
        for (final rect in rects) {
          expect(rect.width, greaterThan(0));
          expect(rect.height, greaterThan(0));
          expect(rect.left >= 0 && rect.right <= 1, true);
          expect(rect.top >= 0 && rect.bottom <= 1, true);
        }
      }
    }
    expect(ayahCount, 6236);
  });

  test('different ayahs never paint over one another', () async {
    await AyahRectIndex.load();

    for (final edition in MushafEdition.all) {
      final mushaf = edition.id;
      for (
        var page = edition.firstAyahPage;
        page <= edition.lastAyahPage;
        page++
      ) {
        final regions = AyahRectIndex.forPage(page, mushaf: mushaf);
        for (var first = 0; first < regions.length; first++) {
          for (var second = first + 1; second < regions.length; second++) {
            for (final a in regions[first].rects) {
              for (final b in regions[second].rects) {
                if (a.overlaps(b)) {
                  fail(
                    'Overlapping $mushaf ayahs on page $page: '
                    '${regions[first].surah}:${regions[first].ayah} and '
                    '${regions[second].surah}:${regions[second].ayah}',
                  );
                }
              }
            }
          }
        }
      }
    }
  });

  test('special opening pages stay inside their Quran text frame', () async {
    await AyahRectIndex.load();

    for (final page in [4, 5]) {
      for (final region in AyahRectIndex.forPage(page)) {
        for (final rect in region.rects) {
          expect(rect.left, greaterThanOrEqualTo(85 / 721));
          expect(rect.right, lessThanOrEqualTo(635 / 721));
        }
      }
    }

    for (final region in AyahRectIndex.forPage(4, mushaf: 'madani')) {
      for (final rect in region.rects) {
        expect(rect.left, greaterThanOrEqualTo(200 / 2096));
        expect(rect.right, lessThanOrEqualTo(1500 / 2096));
      }
    }
    for (final region in AyahRectIndex.forPage(5, mushaf: 'madani')) {
      for (final rect in region.rects) {
        expect(rect.left, greaterThanOrEqualTo(570 / 2096));
        expect(rect.right, lessThanOrEqualTo(1900 / 2096));
      }
    }
  });
}
