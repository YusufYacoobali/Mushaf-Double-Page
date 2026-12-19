/// Topic names and titles are navigation labels. The reading view always
/// displays complete ayahs from the same sources used in Study.
class QuranDua {
  const QuranDua(this.title, this.surah, this.first, [int? end])
    : last = end ?? first;

  final String title;
  final int surah;
  final int first;
  final int last;

  String get id => '$surah:$first';
  String get reference => first == last ? id : '$id–$last';
}

enum DuaTopic {
  guidance('Guidance', [
    QuranDua('The straight path', 1, 5, 7),
    QuranDua('Steadfast hearts', 3, 8),
    QuranDua('Guidance in a difficult decision', 18, 10),
    QuranDua('Growth in knowledge', 20, 114),
  ]),
  ease('Ease', [
    QuranDua('Ease and clarity of speech', 20, 25, 28),
    QuranDua('Mercy in adversity', 21, 83),
    QuranDua('In a time of need', 28, 24),
    QuranDua('Patience under pressure', 7, 126),
  ]),
  family('Family', [
    QuranDua('Mercy for parents', 17, 24),
    QuranDua('Comfort in family life', 25, 74),
    QuranDua('Good offspring', 3, 38),
    QuranDua('Prayer across generations', 14, 40, 41),
  ]),
  forgiveness('Forgiveness', [
    QuranDua('Turning back after a mistake', 7, 23),
    QuranDua('The prayer of Yunus', 21, 87),
    QuranDua('Forgiveness and mercy', 23, 118),
    QuranDua('A heart free of resentment', 59, 10),
  ]),
  protection('Protection', [
    QuranDua('Refuge from harm', 113, 1, 5),
    QuranDua('Refuge from whispers', 114, 1, 6),
    QuranDua('Protection from temptation', 23, 97, 98),
    QuranDua('Relief from burdens', 2, 286),
  ]),
  goodness('Goodness', [
    QuranDua('Good in this life and the next', 2, 201),
    QuranDua('Gratitude and good deeds', 27, 19),
    QuranDua('Acceptance of our efforts', 2, 127, 128),
    QuranDua('A home in Paradise', 66, 11),
  ]);

  const DuaTopic(this.label, this.duas);

  final String label;
  final List<QuranDua> duas;
}
