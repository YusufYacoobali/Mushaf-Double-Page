import 'dart:math';

import '../parallels/parallel_index.dart';

/// The cue contains complete ayahs. The target is always [last] + 1.
/// Display strings are read separately, verbatim, from the chosen script.
typedef RecitationCue = ({int first, int last, bool showReference});

/// Sample one join from each stretch of a passage. The returned map is in
/// round order, so the UI can retain the same questions through a rotation.
Map<int, RecitationCue> continuationCues({
  required int first,
  required int last,
  required Map<int, String> verses,
  Random? random,
}) {
  if (first >= last) return {};
  final rng = random ?? Random();
  final joins = last - first;
  final count = min(5, joins);
  final targets = <int>[];
  for (int i = 0; i < count; i++) {
    final start = i * joins ~/ count;
    final end = (i + 1) * joins ~/ count;
    targets.add(first + 1 + start + rng.nextInt(end - start));
  }

  // Compare across the whole surah, so even a refrain at the beginning of
  // the selected range is recognised. Ignore recitation and pause marks in
  // comparisons only. A cue never crosses the user's chosen boundaries.
  final letters = RegExp(r'[^\p{L}]', unicode: true);
  final keys = {
    for (final entry in verses.entries)
      entry.key: ComparedText.fold(entry.value).replaceAll(letters, ''),
  };
  RecitationCue cue(int target) {
    final end = target - 1;
    final others = keys.keys
        .where((a) => a != end && keys[a] == keys[end])
        .toList();
    // Include up to two earlier ayahs to disambiguate e.g. Ar-Rahman.
    // If still ambiguous, identify the cue explicitly instead of guessing.
    var start = end;
    while (others.isNotEmpty && start > first && end - start < 2) {
      start--;
      final distance = end - start;
      others.removeWhere((a) => keys[a - distance] != keys[start]);
    }
    final ambiguous = others.isNotEmpty;
    return (
      first: ambiguous ? end : start,
      last: end,
      showReference: ambiguous,
    );
  }

  return {
    for (final target in shuffledStarts(targets, random: rng))
      target: cue(target),
  };
}

List<int> shuffledStarts(
  List<int> targets, {
  Random? random,
  bool retry = false,
}) {
  final result = List<int>.of(targets)..shuffle(random);
  if (retry && result.length > 1 && result.first == targets.first) {
    result.add(result.removeAt(0));
  }
  return result;
}
