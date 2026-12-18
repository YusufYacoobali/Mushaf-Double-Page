import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset, Rect;
import 'package:flutter/painting.dart' show EdgeInsets;
import 'package:flutter/services.dart' show rootBundle;

import '../models/mushaf_edition.dart';

/// A single ayah's highlight regions on a page, as rectangles in normalised
/// page coordinates (0..1 of the page image, left/top/right/bottom).
class AyahRegion {
  final int surah;
  final int ayah;
  final List<Rect> rects;
  const AyahRegion(this.surah, this.ayah, this.rects);
}

/// Per-page ayah hit-test regions and highlight rectangles, derived separately
/// from each supported printed mushaf (see tool/cv_work).
class AyahRectIndex {
  AyahRectIndex._();

  static final Map<String, Map<int, List<AyahRegion>>> _byMushaf = {};
  static final Map<String, Map<int, double>> _ratios = {};

  /// Some scans are wider to retain a marginal symbol or a section label.
  static double? pageAspectRatio(String mushaf, int page) =>
      _ratios[_keyFor(mushaf)]?[page];

  static final _margins = <String, Map<int, EdgeInsets>>{};

  /// Fractions of the full scan, measured outside the ordinary printed frame.
  static EdgeInsets portraitMargins(String mushaf, int page) =>
      _margins[_keyFor(mushaf)]?[page] ?? EdgeInsets.zero;

  // Compare in units of image height. A fixed percentage of the *width*
  // would shrink the type on the very pages carrying a marginal mark.
  static Map<int, EdgeInsets> _measureMargins(
    Map<int, List<AyahRegion>> pages,
    Map<int, double> ratios,
  ) {
    final frames = <int, ({double left, double right, double body})>{};
    for (final entry in pages.entries) {
      final ratio = ratios[entry.key];
      if (ratio == null || ratio <= 0) continue;
      var left = 1.0, right = 1.0;
      for (final region in entry.value) {
        for (final rect in region.rects) {
          left = math.min(left, rect.left);
          right = math.min(right, 1.0 - rect.right);
        }
      }
      if (left + right >= 1) continue;
      frames[entry.key] = (
        left: left * ratio,
        right: right * ratio,
        body: (1.0 - left - right) * ratio,
      );
    }
    if (frames.length < 20) return const {};
    // Learn each edition's narrow page width and normal border separately.
    // Median page width includes the symbols in some Indo-Pak editions.
    final widths = ratios.values.toList()..sort();
    final bodies = frames.values.map((f) => f.body).toList()..sort();
    final borders = frames.values.map((f) => math.min(f.left, f.right)).toList()
      ..sort();
    final width = widths[widths.length ~/ 10];
    final body = bodies[bodies.length ~/ 2];
    final border = borders[borders.length ~/ 2];
    final margins = <int, EdgeInsets>{};
    for (final entry in frames.entries) {
      final f = entry.value;
      final ratio = ratios[entry.key]!;
      final extra = ratio - width;
      // Skip tiny scan variations, covers, decorated openings and short pages.
      if (extra < width * .035 || (f.body - body).abs() > body * .05) continue;
      final left = math.max(0.0, f.left - border);
      final right = math.max(0.0, f.right - border);
      if (left + right < width * .03) continue;
      final fraction = math.min(1.0, extra / (left + right)) / ratio;
      // A few pixels of scan drift on the opposite side are not a mark.
      double inset(double side) => side * fraction < .015 ? 0 : side * fraction;
      margins[entry.key] = EdgeInsets.only(
        left: inset(left),
        right: inset(right),
      );
    }
    return margins;
  }

  static bool get isReady => _byMushaf.length == MushafEdition.all.length;

  /// For whole-catalogue validation. The reader loads just the active edition.
  static Future<void> load() async {
    for (final edition in MushafEdition.all) {
      await ensureLoaded(edition.id);
    }
  }

  static Future<void> ensureLoaded(String mushaf) async {
    final edition = MushafEdition.find(mushaf);
    if (edition == null || supportsMushaf(mushaf)) return;
    _byMushaf[edition.mapKey] = await _loadAsset(edition);
  }

  static Future<Map<int, List<AyahRegion>>> _loadAsset(
    MushafEdition edition,
  ) async {
    final raw = await rootBundle.loadString(edition.ayahRegions);
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final ratios = decoded.remove('_ratios') as Map<String, dynamic>?;
    if (ratios != null) {
      _ratios[edition.mapKey] = ratios.map(
        (page, value) => MapEntry(int.parse(page), (value as num).toDouble()),
      );
    }
    final map = <int, List<AyahRegion>>{};
    decoded.forEach((pageStr, rows) {
      final regions = <AyahRegion>[];
      for (final row in rows as List) {
        final r = (row as List).cast<num>();
        final surah = r[0].toInt();
        final ayah = r[1].toInt();
        final rects = <Rect>[];
        for (var i = 2; i + 3 < r.length; i += 4) {
          rects.add(
            Rect.fromLTRB(
              r[i] / 1000,
              r[i + 1] / 1000,
              r[i + 2] / 1000,
              r[i + 3] / 1000,
            ),
          );
        }
        regions.add(AyahRegion(surah, ayah, rects));
      }
      map[int.parse(pageStr)] = regions;
    });
    final sizes = _ratios[edition.mapKey];
    if (sizes != null) {
      _margins[edition.mapKey] = _measureMargins(map, sizes);
    }
    return map;
  }

  static String _keyFor(String mushaf) =>
      mushaf == 'indopak_tajweed' ? 'indopak' : mushaf;

  static bool supportsMushaf(String mushaf) =>
      _byMushaf.containsKey(_keyFor(mushaf));

  static List<AyahRegion> forPage(
    int logicalPage, {
    String mushaf = 'indopak_tajweed',
  }) => _byMushaf[_keyFor(mushaf)]?[logicalPage] ?? const [];

  /// The ayah whose region contains the normalised point (nx, ny), or null.
  static ({int surah, int ayah})? hitTest(
    int logicalPage,
    double nx,
    double ny, {
    String mushaf = 'indopak_tajweed',
  }) {
    final point = Offset(nx, ny);
    ({int surah, int ayah, double area})? best;

    for (final region in forPage(logicalPage, mushaf: mushaf)) {
      for (final rect in region.rects) {
        if (rect.contains(point)) {
          final area = rect.width * rect.height;
          if (best == null || area < best.area) {
            best = (surah: region.surah, ayah: region.ayah, area: area);
          }
        }
      }
    }

    if (best != null) return (surah: best.surah, ayah: best.ayah);

    // The geometry follows the visible ink closely. Give fingers a small,
    // page-relative margin so a tap on a vowel mark or in the narrow gap
    // between connected glyphs still selects the intended ayah. Exact hits
    // above always win; for a near hit, choose the closest rectangle.
    final edition = MushafEdition.find(mushaf);
    if (edition == null) return null;
    final horizontalSlop = edition.isMadani ? 25 / 2096 : 10 / 721;
    final verticalSlop = edition.isMadani ? 34 / 3008 : 12 / 1058;
    final ratio = pageAspectRatio(mushaf, logicalPage) ?? edition.aspectRatio;
    ({int surah, int ayah, double distance})? nearest;
    for (final region in forPage(logicalPage, mushaf: mushaf)) {
      for (final rect in region.rects) {
        final dx = nx < rect.left
            ? rect.left - nx
            : nx > rect.right
            ? nx - rect.right
            : 0.0;
        final dy = ny < rect.top
            ? rect.top - ny
            : ny > rect.bottom
            ? ny - rect.bottom
            : 0.0;
        if (dx > horizontalSlop || dy > verticalSlop) continue;

        // Express both distances in page heights for this printed layout.
        final scaledX = dx * ratio;
        final distance = scaledX * scaledX + dy * dy;
        if (nearest == null || distance < nearest.distance) {
          nearest = (
            surah: region.surah,
            ayah: region.ayah,
            distance: distance,
          );
        }
      }
    }

    if (nearest == null) return null;
    return (surah: nearest.surah, ayah: nearest.ayah);
  }

  /// Highlight rectangles (normalised) for a specific ayah on a page.
  static List<Rect> rectsFor(
    int logicalPage,
    int surah,
    int ayah, {
    String mushaf = 'indopak_tajweed',
  }) {
    for (final region in forPage(logicalPage, mushaf: mushaf)) {
      if (region.surah == surah && region.ayah == ayah) return region.rects;
    }
    return const [];
  }
}
