/// Titles are navigation labels. Complete passages and quoted supplications
/// come from the same bundled Arabic sources as the reader. For each excerpt,
/// [firstWord] is one-based on the first ayah, excluding standalone signs.
/// See docs/quranic-duas-and-parallels.md for boundaries and context.
class QuranDua {
  const QuranDua(this.title, this.surah, this.first, [int? end])
    : last = end ?? first,
      firstWord = 1;
  const QuranDua.excerpt(
    this.title,
    this.surah,
    this.first,
    this.firstWord, [
    int? end,
  ]) : last = end ?? first,
       assert(firstWord > 1);

  final String title;
  final int surah;
  final int first;
  final int last;
  final int firstWord;

  bool get isExcerpt => firstWord > 1;
  String get id => '$surah:$first';
  String get reference => first == last ? id : '$id–$last';

  static final _word = RegExp(r'\S*[\u0621-\u063a\u0641-\u064a\u0671]\S*');

  /// Never reconstruct text from tokens or silently guess when the source
  /// does not match the reviewed boundary. Return an exact suffix, including
  /// all original marks, spaces, pauses and printed Indo-Pak markers.
  String prayerStart(String fullAyah) {
    if (!isExcerpt) return fullAyah;
    final words = _word.allMatches(fullAyah).toList();
    if (words.length >= firstWord) {
      final start = words[firstWord - 1];
      final letters = start[0]!.replaceAll(RegExp(r'[^ء-غف-يٱ]'), '');
      if (id == '21:87'
          ? letters == 'لا'
          : letters == 'رب' || letters == 'ربنا') {
        return fullAyah.substring(start.start);
      }
    }
    throw const FormatException('Unrecognised supplication boundary');
  }
}

enum DuaTopic {
  guidance('Guidance', [
    QuranDua('The straight path', 1, 5, 7),
    QuranDua('Steadfast hearts', 3, 8),
    QuranDua.excerpt('Mercy and right guidance', 18, 10, 7),
    QuranDua.excerpt('Growth in knowledge', 20, 114, 15),
  ]),
  ease('Ease', [
    QuranDua.excerpt('Ease and clarity of speech', 20, 25, 2, 28),
    QuranDua.excerpt('Relief from burdens', 2, 286, 13),
    QuranDua.excerpt('In a time of need', 28, 24, 8),
    QuranDua.excerpt('Patience under pressure', 7, 126, 11),
  ]),
  family('Family', [
    QuranDua.excerpt('Mercy for parents', 17, 24, 8),
    QuranDua.excerpt('Comfort in family life', 25, 74, 3),
    QuranDua.excerpt('Good offspring', 3, 38, 6),
    QuranDua('Prayer across generations', 14, 40, 41),
  ]),
  forgiveness('Forgiveness', [
    QuranDua.excerpt('Turning back after a mistake', 7, 23, 2),
    QuranDua.excerpt('The prayer of Yunus', 21, 87, 15),
    QuranDua.excerpt('Forgiveness and mercy', 23, 118, 2),
    QuranDua.excerpt('A heart free of resentment', 59, 10, 6),
  ]),
  protection('Protection', [
    QuranDua('Refuge from harm', 113, 1, 5),
    QuranDua('Refuge from whispers', 114, 1, 6),
    QuranDua.excerpt('Refuge from devils', 23, 97, 2, 98),
    QuranDua.excerpt('Safety from wrongdoing people', 28, 21, 6),
  ]),
  goodness('Goodness', [
    QuranDua.excerpt('Good in this life and the next', 2, 201, 4),
    QuranDua.excerpt('Gratitude and good deeds', 27, 19, 6),
    QuranDua.excerpt('Acceptance of our efforts', 2, 127, 8),
    QuranDua('Wisdom and righteous company', 26, 83),
  ]);

  const DuaTopic(this.label, this.duas);

  final String label;
  final List<QuranDua> duas;
}
