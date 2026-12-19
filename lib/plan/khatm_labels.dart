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
