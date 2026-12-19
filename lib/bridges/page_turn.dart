import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../models/mushaf_edition.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import '../utils/preference_write.dart';

/// File pages are the identity of a turn. A verse alone isn't sufficient
/// when a long ayah continues across more than one scan.
class PageTurn {
  PageTurn(this.edition, int filePage)
    : page = filePage.clamp(edition.firstAyahPage, edition.lastAyahPage - 1);

  final MushafEdition edition;
  final int page;
  int get next => page + 1;
  int get printed => edition.printedNumber(page);

  late final ending = PageAyahIndex.ayahsForPage(page, mushaf: edition.id).last;
  late final opening = PageAyahIndex.ayahsForPage(
    next,
    mushaf: edition.id,
  ).first;
  bool get continues => ending == opening;

  /// Fit the viewport to about three printed lines. Merge all overlapping
  /// ayah regions into bands and only use a gap between bands, avoiding wide
  /// gaps that may contain a surah heading. If unsure, show the entire scan.
  double fraction({required bool reveal}) {
    final rects = AyahRectIndex.forPage(
      reveal ? next : page,
      mushaf: edition.id,
    ).expand((r) => r.rects).toList()..sort((a, b) => a.top.compareTo(b.top));
    final lines = <({double top, double bottom})>[];
    for (final rect in rects) {
      if (lines.isEmpty || rect.top > lines.last.bottom) {
        lines.add((top: rect.top, bottom: rect.bottom));
      } else {
        final line = lines.removeLast();
        lines.add((top: line.top, bottom: math.max(line.bottom, rect.bottom)));
      }
    }
    for (final count in [3, 4, 2, 5]) {
      if (count >= lines.length) continue;
      final cut = reveal ? count : lines.length - count;
      final before = lines[cut - 1].bottom;
      final after = lines[cut].top;
      if (after - before > .035) continue;
      final gap = (before + after) / 2;
      return reveal ? gap : 1 - gap;
    }
    return 1;
  }
}

/// Only difficult joins are saved. Reading positions and progress are separate.
class TurnReview {
  TurnReview(this.edition, this._prefs);
  final MushafEdition edition;
  final SharedPreferences _prefs;
  String get _key => 'page_turns.${edition.id}';

  List<int> read() {
    final stored = _prefs.get(_key);
    if (stored is! List) return [];
    final pages = stored.whereType<String>().map(int.tryParse).whereType<int>();
    return pages
        .where((p) => p >= edition.firstAyahPage && p < edition.lastAyahPage)
        .toSet()
        .toList()
      ..sort();
  }

  Future<bool> save(List<int> pages) => writePreference(
    _prefs,
    () => _prefs.setStringList(_key, pages.map((n) => '$n').toList()),
  );
}
