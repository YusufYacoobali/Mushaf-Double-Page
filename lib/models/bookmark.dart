import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';

/// A saved location. Two kinds:
///  - page bookmark: [ayah] is null; identified by [pageNumber].
///  - ayah bookmark: [surahNumber] and [ayah] are set; [pageNumber] is the page
///    the ayah appears on (used for navigation).
class Bookmark {
  final int pageNumber;
  final String mushaf;
  final int? surahNumber;
  final int? ayah;
  final String? surah; // display name
  final String? name; // optional reader-supplied label

  Bookmark({
    required this.pageNumber,
    required this.mushaf,
    this.surahNumber,
    this.ayah,
    String? surah,
    this.name,
  }) : surah =
           surah ??
           (surahNumber != null
               ? surahNameFromNumber(surahNumber, mushaf)
               : surahNameFromPage(pageNumber, mushaf));

  bool get isAyah => ayah != null;

  String get id =>
      isAyah ? '$mushaf:$surahNumber:$ayah' : '$mushaf:p$pageNumber';

  int get printedPage => PageAyahIndex.hasPage(mushaf, pageNumber)
      ? PageAyahIndex.printedPage(pageNumber, mushaf: mushaf)
      : pageNumber;

  String get location =>
      isAyah ? '$surah · $surahNumber:$ayah' : '$surah · Page $printedPage';

  Bookmark renamed(String value) => Bookmark(
    pageNumber: pageNumber,
    mushaf: mushaf,
    surahNumber: surahNumber,
    ayah: ayah,
    surah: surah,
    name: value.trim().isEmpty ? null : value.trim(),
  );

  /// Identity used for de-duplication and removal: ayah bookmarks match on
  /// surah+ayah, page bookmarks match on page.
  bool sameAs(Bookmark other) => isAyah
      ? (other.isAyah && other.surahNumber == surahNumber && other.ayah == ayah)
      : (!other.isAyah && other.pageNumber == pageNumber);

  Map<String, dynamic> toMap() => {
    'pageNumber': pageNumber,
    'surah': surah,
    'mushaf': mushaf,
    if (name != null) 'name': name,
    if (surahNumber != null) 'surahNumber': surahNumber,
    if (ayah != null) 'ayah': ayah,
  };

  factory Bookmark.fromMap(Map<String, dynamic> map) {
    return Bookmark(
      pageNumber: map['pageNumber'],
      mushaf: map['mushaf'] ?? "indopak_tajweed",
      surahNumber: map['surahNumber'],
      ayah: map['ayah'],
      surah: map['surah'],
      name: map['name'] is String ? map['name'] : null,
    );
  }
}
