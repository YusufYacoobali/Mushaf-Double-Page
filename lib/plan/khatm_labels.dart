import '../utils/juz_quarters.dart';
import '../utils/surah_mapper.dart';

String namedVerse(VerseReference verse, String mushaf) =>
    '${surahNameFromNumber(verse.$1, mushaf)} ${verseRef(verse)}';

String verseRef(VerseReference verse) => '${verse.$1}:${verse.$2}';

String juzLabel(int start, int end) {
  final first = start ~/ 4 + 1;
  final last = (end - 1) ~/ 4 + 1;
  return first == last ? 'Juz $first' : 'Juz $first–$last';
}

String ayahCount(int number) => '$number ${number == 1 ? 'ayah' : 'ayahs'}';

/// Make a split juz explicit, including the precise first and last quarters.
String partLabel(int start, int end) {
  if (start % 4 == 0 && end % 4 == 0) return juzLabel(start, end);
  final first = start ~/ 4 + 1;
  final last = (end - 1) ~/ 4 + 1;
  final firstPart = start % 4 + 1;
  final lastPart = (end - 1) % 4 + 1;
  if (first == last) {
    return 'Juz $first · ${firstPart == lastPart ? 'Part $firstPart' : 'Parts $firstPart–$lastPart'}';
  }
  return 'Juz $first Q$firstPart – $last Q$lastPart';
}
