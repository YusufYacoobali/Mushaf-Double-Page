import 'dart:math';

import '../models/quran_audio.dart';

/// A question covers the starting ayah and exactly [following] more ayahs.
/// The user's range includes everything they will recite, not only the prompt.
class QuizScope {
  QuizScope({
    required this.surah,
    required this.first,
    required this.last,
    required int following,
    required int questions,
  }) : following = min(following, last - first),
       requested = questions {
    RangeError.checkValueInInterval(surah, 1, quranAyahCounts.length);
    RangeError.checkValueInInterval(first, 1, quranAyahCounts[surah - 1] - 1);
    RangeError.checkValueInInterval(
      last,
      first + 1,
      quranAyahCounts[surah - 1],
    );
    if (following < 1 || questions < 1) throw ArgumentError();
  }

  final int surah, first, last, following, requested;
  int get available => last - first + 1 - following;
  int get count => min(requested, available);

  /// A repeated refrain with two possible continuations is an unfair cue.
  /// Compare letters only, never changing the text rendered for the reader.
  List<int> prompts(Map<int, String> verses, {Random? random}) {
    final signs = RegExp(r'[^\p{L}]|ـ', unicode: true);
    final candidates = <String, int?>{};
    for (int ayah = first; ayah <= last; ayah++) {
      final text = verses[ayah];
      if (text == null || text.trim().isEmpty) {
        throw StateError('Missing ayah');
      }
      if (ayah > last - following) continue;
      final key = text.replaceAll(signs, '');
      candidates[key] = candidates.containsKey(key) ? null : ayah;
    }
    final pool = candidates.values.whereType<int>().toList()..shuffle(random);
    return pool.take(count).toList();
  }
}
