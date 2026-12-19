import 'dart:math';

import '../models/quran_audio.dart';
import '../utils/juz_quarters.dart';

/// Each question includes its cue and the ayahs to recite after it.
class QuizPrompt {
  const QuizPrompt({
    required this.surah,
    required this.start,
    required this.following,
  });

  final int surah, start, following;
  int get last => start + following;

  /// Juz of the cue, even when the answer continues into a different Juz.
  int juzNumber({required bool madani}) {
    final divisions = madani ? madaniJuzQuarters : indopakJuzQuarters;
    final index = divisions.lastIndexWhere((quarters) {
      final (s, a) = quarters.first;
      return s < surah || (s == surah && a <= start);
    });
    return index + 1;
  }

  static final _word = RegExp(
    r'[\u0621-\u063a\u0641-\u064a\u0671][^\s\u06dd\u0660-\u0669\u06f0-\u06f90-9]*',
  );

  /// Return an exact opening from the original script. Leave at least one
  /// word to recall and stop before a standalone pause mark.
  String? openingWords(String nextAyah) {
    final words = _word.allMatches(nextAyah).take(3).toList();
    if (words.length < 2) return null;
    final first = words.first;
    final second = words[1];
    final two =
        words.length == 3 &&
        nextAyah.substring(first.end, second.start).trim().isEmpty;
    return nextAyah.substring(first.start, two ? second.end : first.end);
  }
}

/// A continuous selection within one surah. [run] identifies the first Juz
/// of a run of adjacent selected Juz. A whole surah picked alone has no run.
class _Passage {
  const _Passage(this.surah, this.first, this.last, {this.run});

  final int surah, first, last;
  final int? run;
  int get length => last - first + 1;
  int following(int target) => min(target, length - 1);
  int available(int target) => length == 1 ? 0 : length - following(target);
}

class QuizScope {
  QuizScope({
    required Set<int> surahs,
    required Set<int> juz,
    required this.madani,
    required int following,
    required int questions,
  }) : surahs = Set.unmodifiable(surahs.toList()..sort()),
       juz = Set.unmodifiable(juz.toList()..sort()) {
    for (final n in surahs) {
      RangeError.checkValueInInterval(n, 1, quranAyahCounts.length, 'surah');
    }
    for (final n in juz) {
      RangeError.checkValueInInterval(n, 1, _divisions.length, 'juz');
    }
    if (following < 1) throw ArgumentError.value(following, 'following');
    if (questions < 1) throw ArgumentError.value(questions, 'questions');

    _passages = _union();
    neededSurahs = Set.unmodifiable(_passages.map((p) => p.surah));
    verseCount = _passages.fold(0, (n, p) => n + p.length);
    maxFollowing = _passages.fold(0, (n, p) => max(n, p.length - 1));
    this.following = min(following, maxFollowing);
    available = _passages.fold(0, (n, p) => n + p.available(this.following));
    count = min(questions, available);
    hasShorter = _passages.any(
      (p) => p.length > 1 && p.length <= this.following,
    );
  }

  final Set<int> surahs, juz;
  final bool madani;
  List<List<VerseReference>> get _divisions =>
      madani ? madaniJuzQuarters : indopakJuzQuarters;
  late final List<_Passage> _passages;
  late final Set<int> neededSurahs;
  late final int verseCount, maxFollowing, following;
  late final bool hasShorter;

  /// Upper bounds before comparing the cue text for repeated ayahs.
  late final int available, count;

  List<_Passage> _union() {
    final passages = <_Passage>[];
    final whole = {...surahs};
    for (final start in juz) {
      if (juz.contains(start - 1)) continue;
      var end = start;
      while (juz.contains(end + 1)) {
        end++;
      }
      final (from, first) = _divisions[start - 1].first;
      // An exclusive end also handles a Juz starting at ayah 1.
      final (until, next) = end == _divisions.length
          ? (quranAyahCounts.length + 1, 1)
          : _divisions[end].first;
      for (var s = from; s <= until && s <= quranAyahCounts.length; s++) {
        final length = quranAyahCounts[s - 1];
        final lo = s == from ? first : 1;
        final hi = s == until ? next - 1 : length;
        if (hi < lo) continue;
        if (lo == 1 && hi == length) {
          // Picking a surah already inside a Juz must not boost its weight.
          whole.remove(s);
        } else if (whole.contains(s)) {
          // A whole surah supersedes partial selections at either end.
          continue;
        }
        passages.add(_Passage(s, lo, hi, run: start));
      }
    }
    for (final s in whole) {
      passages.add(_Passage(s, 1, quranAyahCounts[s - 1]));
    }
    return passages;
  }

  // Compare only base letters from the two Quran scripts, ignoring pause
  // signs, printed numbers and vowel marks. Scan once even for all 6,236
  // ayahs. The original text remains untouched for display and recitation.
  static String _cueKey(String text) {
    final key = StringBuffer();
    for (var i = 0; i < text.length; i++) {
      final c = text.codeUnitAt(i);
      if ((c >= 0x621 && c <= 0x63a) ||
          (c >= 0x641 && c <= 0x64a) ||
          (c >= 0x30 && c <= 0x39) ||
          (c >= 0x41 && c <= 0x5a) ||
          (c >= 0x61 && c <= 0x7a)) {
        key.writeCharCode(c);
      } else if (c == 0x671 ||
          (c == 0x670 && i > 0 && text.codeUnitAt(i - 1) == 0x640)) {
        // Alif wasla and alif over tatweel (3:182 and 8:51).
        key.writeCharCode(0x627);
      }
    }
    return key.toString();
  }

  List<QuizPrompt> prompts(
    Map<int, Map<int, String>> verses, {
    Random? random,
  }) {
    // The learner may hear only the cue. A repeated prompt is ambiguous
    // even when its other continuation belongs to a different surah.
    final candidates = <String, (_Passage, QuizPrompt)?>{};
    for (final p in _passages) {
      final text = verses[p.surah];
      final after = p.following(following);
      for (int a = p.first; a <= p.last; a++) {
        final verse = text?[a];
        if (verse == null || verse.trim().isEmpty) {
          throw StateError('Missing ayah');
        }
        if (after == 0 || a + after > p.last) continue;
        final key = _cueKey(verse);
        if (key.isEmpty) throw StateError('Empty cue');
        candidates[key] = candidates.containsKey(key)
            ? null
            : (p, QuizPrompt(surah: p.surah, start: a, following: after));
      }
    }

    // Draw across the user's picks, then across Juz within a range, then
    // across surahs within each Juz. Each cue belongs to one bucket only.
    final groups = <int, Map<int, Map<int, List<QuizPrompt>>>>{};
    for (final item in candidates.values.nonNulls) {
      final (passage, cue) = item;
      final group = passage.run ?? -cue.surah;
      final part = passage.run == null ? 0 : cue.juzNumber(madani: madani);
      final parts = groups.putIfAbsent(group, () => {});
      final chapters = parts.putIfAbsent(part, () => {});
      chapters.putIfAbsent(cue.surah, () => []).add(cue);
    }

    final rng = random ?? Random();
    return _mix([
      for (final group in groups.values)
        _mix([
          for (final part in group.values)
            _mix([for (final list in part.values) list..shuffle(rng)], rng),
        ], rng),
    ], rng).take(count).toList();
  }

  /// Give every nonempty group a turn before repeating any of them.
  static Iterable<QuizPrompt> _mix(
    List<Iterable<QuizPrompt>> groups,
    Random random,
  ) sync* {
    final active = [for (final group in groups) group.iterator];
    while (active.isNotEmpty) {
      active.shuffle(random);
      for (var i = active.length - 1; i >= 0; i--) {
        if (active[i].moveNext()) {
          yield active[i].current;
        } else {
          active.removeAt(i);
        }
      }
    }
  }
}
