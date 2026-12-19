import 'package:uuid/uuid.dart';

import '../utils/page_ayah_index.dart';
import 'bookmark.dart';

enum PositionColour { teal, blue, violet, rose, orange, gold }

/// A manual marker follows an ayah across editions. Its original leaf stays
/// intact when another edition is opened or the marker's name changes.
class ReadingPosition {
  ReadingPosition({
    String? id,
    required this.name,
    required this.colour,
    required this.origin,
  }) : assert(origin.isAyah),
       id = id ?? const Uuid().v4();

  final String id;
  final String name;
  final PositionColour colour;
  final Bookmark origin;

  /// Covers and appendices have no transferable ayah. Only trust selections
  /// still on the focused page, including a continuation on the second leaf.
  static Bookmark? anchor({
    required String mushaf,
    required int page,
    int? surah,
    int? ayah,
  }) {
    final segments = PageAyahIndex.segmentsForPage(page, mushaf: mushaf);
    if (segments.isEmpty) return null;
    final selected =
        surah != null &&
        ayah != null &&
        PageAyahIndex.containsAyah(page, surah, ayah, mushaf: mushaf);
    return Bookmark(
      pageNumber: page,
      mushaf: mushaf,
      surahNumber: selected ? surah : segments.first[0],
      ayah: selected ? ayah : segments.first[1],
    );
  }

  Bookmark resolve(String mushaf) {
    final s = origin.surahNumber!, a = origin.ayah!;
    final page =
        mushaf == origin.mushaf &&
            PageAyahIndex.containsAyah(origin.pageNumber, s, a, mushaf: mushaf)
        ? origin.pageNumber
        : PageAyahIndex.pageOfAyah(s, a, mushaf: mushaf)!;
    return Bookmark(pageNumber: page, mushaf: mushaf, surahNumber: s, ayah: a);
  }

  Map<String, dynamic> toMap() => {
    ...origin.toMap(),
    'id': id,
    'label': name,
    'colour': colour.name,
  };
}
