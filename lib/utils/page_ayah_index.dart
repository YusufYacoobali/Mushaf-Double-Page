import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle;

import '../models/mushaf_edition.dart';

/// Maps each physical mushaf page to the ayahs printed on it, so translation /
/// tafseer can be shown page-by-page matching the printed Mushaf.
///
/// Backing data: `assets/arabic-text/*_page_map.json`
///   `{ "<logicalPage>": [[surah, firstAyah, lastAyah], ...], ... }`
/// generated separately for each printed layout. See the matching tools under
/// `tool/` and `tool/cv_work/` for provenance and validation.
///
/// Maps use the actual WebP file numbers, including any front matter. An ayah that
/// straddles a page break is listed on both pages (its words appear on both).
///
class PageAyahIndex {
  PageAyahIndex._();

  /// logicalPage -> list of `[surah, firstAyah, lastAyah]` segments.
  static final Map<String, Map<int, List<List<int>>>> _byMushaf = {};

  /// surah -> earliest logical page on which its ayah 1 appears.
  static final Map<String, Map<int, int>> _surahStartPage = {};

  /// (surah * 1000 + ayah) -> earliest logical page the ayah appears on.
  static final Map<String, Map<int, int>> _ayahPage = {};

  static final Map<String, Map<int, int>> _surahEndPage = {};

  static bool get isReady => _byMushaf.length == MushafEdition.all.length;

  /// Tools can load every edition. The reader only needs the active map.
  static Future<void> load() async {
    for (final edition in MushafEdition.all) {
      await ensureLoaded(edition.id);
    }
  }

  static Future<void> ensureLoaded(String mushaf) async {
    final edition = MushafEdition.find(mushaf);
    if (edition == null || supportsMushaf(mushaf)) return;
    await _loadAsset(edition.mapKey, edition.pageMap);
  }

  static Future<void> _loadAsset(String mushaf, String path) async {
    final raw = await rootBundle.loadString(path);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;

    final map = <int, List<List<int>>>{};
    final surahStart = <int, int>{};
    final surahEnd = <int, int>{};
    final ayahPage = <int, int>{};

    decoded.forEach((pageStr, segs) {
      final page = int.parse(pageStr);
      final segments = <List<int>>[];
      for (final s in segs as List) {
        final seg = [for (final e in s as List) e as int];
        segments.add(seg);
        if (page > (surahEnd[seg[0]] ?? 0)) surahEnd[seg[0]] = page;
        // Record where each surah begins (its ayah-1 segment).
        if (seg[1] == 1) {
          final existing = surahStart[seg[0]];
          if (existing == null || page < existing) surahStart[seg[0]] = page;
        }
        // Record the earliest page each ayah appears on.
        for (var a = seg[1]; a <= seg[2]; a++) {
          final key = seg[0] * 1000 + a;
          final existing = ayahPage[key];
          if (existing == null || page < existing) ayahPage[key] = page;
        }
      }
      map[page] = segments;
    });

    _byMushaf[mushaf] = map;
    _surahStartPage[mushaf] = surahStart;
    _surahEndPage[mushaf] = surahEnd;
    _ayahPage[mushaf] = ayahPage;
  }

  static String _keyFor(String mushaf) =>
      mushaf == 'indopak_tajweed' ? 'indopak' : mushaf;

  /// Whether a page-level ayah map exists for this mushaf at all (regardless of
  /// a specific page). Used to choose page-based vs surah-based translation.
  static bool supportsMushaf(String mushaf) =>
      _byMushaf.containsKey(_keyFor(mushaf));

  /// Whether a page-level ayah map is available for [mushaf] and [logicalPage].
  static bool hasPage(String mushaf, int logicalPage) =>
      supportsMushaf(mushaf) &&
      (_byMushaf[_keyFor(mushaf)]?.containsKey(logicalPage) ?? false);

  /// Raw `[surah, firstAyah, lastAyah]` segments for a page, in reading order.
  static List<List<int>> segmentsForPage(
    int logicalPage, {
    String mushaf = 'indopak_tajweed',
  }) => _byMushaf[_keyFor(mushaf)]?[logicalPage] ?? const [];

  /// A split ayah may belong to more than one physical page.
  static bool containsAyah(
    int page,
    int surah,
    int ayah, {
    required String mushaf,
  }) => segmentsForPage(
    page,
    mushaf: mushaf,
  ).any((s) => s[0] == surah && s[1] <= ayah && ayah <= s[2]);

  /// Flat list of every ayah on a page, in reading order.
  static List<({int surah, int ayah})> ayahsForPage(
    int logicalPage, {
    String mushaf = 'indopak_tajweed',
  }) => ayahsForPages([logicalPage], mushaf: mushaf);

  /// Merged `[surah, firstAyah, lastAyah]` segments across several pages (e.g. a
  /// landscape two-page spread), in reading order. An ayah that straddles a page
  /// break is collapsed into a single segment so it is not shown twice.
  static List<List<int>> segmentsForPages(
    Iterable<int> logicalPages, {
    String mushaf = 'indopak_tajweed',
  }) {
    final bySurah = <int, List<int>>{};
    final order = <int>[];
    for (final p in logicalPages) {
      for (final seg in segmentsForPage(p, mushaf: mushaf)) {
        final s = seg[0];
        final existing = bySurah[s];
        if (existing == null) {
          bySurah[s] = [seg[1], seg[2]];
          order.add(s);
        } else {
          if (seg[1] < existing[0]) existing[0] = seg[1];
          if (seg[2] > existing[1]) existing[1] = seg[2];
        }
      }
    }
    return [
      for (final s in order) [s, bySurah[s]![0], bySurah[s]![1]],
    ];
  }

  /// Flat list of every ayah across several pages, de-duplicated and in order.
  static List<({int surah, int ayah})> ayahsForPages(
    Iterable<int> logicalPages, {
    String mushaf = 'indopak_tajweed',
  }) {
    final out = <({int surah, int ayah})>[];
    for (final seg in segmentsForPages(logicalPages, mushaf: mushaf)) {
      for (var a = seg[1]; a <= seg[2]; a++) {
        out.add((surah: seg[0], ayah: a));
      }
    }
    return out;
  }

  /// Distinct surahs appearing on a page, in reading order.
  static List<int> surahsOnPage(
    int logicalPage, {
    String mushaf = 'indopak_tajweed',
  }) {
    final seen = <int>[];
    for (final seg in segmentsForPage(logicalPage, mushaf: mushaf)) {
      if (!seen.contains(seg[0])) seen.add(seg[0]);
    }
    return seen;
  }

  /// The logical page on which [surah] begins, or null if unknown.
  static int? pageForSurah(int surah, {String mushaf = 'indopak_tajweed'}) =>
      _surahStartPage[_keyFor(mushaf)]?[surah];

  static int? lastPageForSurah(int surah, {required String mushaf}) =>
      _surahEndPage[_keyFor(mushaf)]?[surah];

  /// Follow the same passage when switching between unrelated layouts.
  static int correspondingPage(
    int page, {
    required String from,
    required String to,
  }) {
    final source = MushafEdition.of(from);
    final target = MushafEdition.of(to);
    if (source == target) return page.clamp(target.firstPage, target.lastPage);
    if (MushafEdition.sameMadaniPage(from, to, page)) return page;
    if (page < source.firstAyahPage) return target.firstAyahPage;
    if (page > source.lastAyahPage) return target.lastAyahPage;
    final anchor = segmentsForPage(page, mushaf: from).first;
    return pageOfAyah(anchor[0], anchor[1], mushaf: to)!;
  }

  /// The logical page a specific ayah appears on, or null if unknown.
  static int? pageOfAyah(
    int surah,
    int ayah, {
    String mushaf = 'indopak_tajweed',
  }) => _ayahPage[_keyFor(mushaf)]?[surah * 1000 + ayah];

  static int firstContentPageFor(String mushaf) =>
      MushafEdition.find(mushaf)?.firstAyahPage ?? 4;

  static int lastContentPageFor(String mushaf) =>
      MushafEdition.find(mushaf)?.lastAyahPage ?? 850;

  static int totalPrintedPagesFor(String mushaf) =>
      lastContentPageFor(mushaf) - firstContentPageFor(mushaf) + 1;

  static int get firstContentPage => firstContentPageFor('indopak');
  static int get lastContentPage => lastContentPageFor('indopak');
  static int get totalPrintedPages => totalPrintedPagesFor('indopak');

  static int printedPage(
    int logicalPage, {
    String mushaf = 'indopak_tajweed',
  }) => MushafEdition.of(mushaf).printedNumber(logicalPage);

  static int lastPrintedNumber(String mushaf) =>
      printedPage(lastContentPageFor(mushaf), mushaf: mushaf);
}
