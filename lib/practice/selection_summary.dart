import '../utils/surah_mapper.dart';

/// Reflect the user's actual picks. One selection may cover another, but
/// removing the larger one should never silently clear the smaller one.
String selectionSummary(String mushaf, Set<int> surahs, Set<int> juz) {
  final parts = <String>[];
  if (surahs.length > 3) {
    parts.add('${surahs.length} surahs');
  } else {
    for (final s in surahs.toList()..sort()) {
      parts.add(surahNameFromNumber(s, mushaf));
    }
  }

  if (juz.isNotEmpty) {
    final numbers = juz.toList()..sort();
    final ranges = <String>[];
    for (var i = 0; i < numbers.length; i++) {
      final first = numbers[i];
      while (i + 1 < numbers.length && numbers[i + 1] == numbers[i] + 1) {
        i++;
      }
      ranges.add(first == numbers[i] ? '$first' : '$first–${numbers[i]}');
    }
    parts.add(
      ranges.length <= 3 ? 'Juz ${ranges.join(', ')}' : '${juz.length} Juz',
    );
  }
  return parts.join(' · ');
}
