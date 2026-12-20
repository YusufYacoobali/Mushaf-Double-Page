import 'dart:math';

import '../models/quran_audio.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';

enum QuizMode { ayahs, pageTurns, mixed }

/// Each question includes its cue and the ayahs to recite after it.
class QuizPrompt {
  const QuizPrompt({
    required this.surah,
    required this.start,
    required this.following,
    this.page,
    this.crossesPage = false,
  }) : assert(page == null || following == 1),
       assert(!crossesPage || page != null);

  final int surah, start, following;

  /// File page containing the cue, never the printed label. For a turn
  /// within an ayah, [crossesPage] means the answer starts on this page.
  final int? page;
  final bool crossesPage;
  bool get isPageTurn => page != null;
  int? get nextPage => page == null ? null : page! + 1;
  VerseReference get next => verseAt(1);
  int get last => verseAt(following).$2;

  /// Only a turn can cross a surah boundary, and it has exactly one answer.
  VerseReference verseAt(int index) {
    RangeError.checkValueInInterval(index, 0, following, 'index');
    if (isPageTurn && index == 1 && start == quranAyahCounts[surah - 1]) {
      return (surah + 1, 1);
    }
    return (surah, start + index);
  }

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
  bool canStart(int ayah, int target) => ayah - first < available(target);
}

class QuizScope {
  QuizScope({
    required Set<int> surahs,
    required Set<int> juz,
    required this.madani,
    required int following,
    required int questions,
    this.mode = QuizMode.ayahs,
    String? mushaf,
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
    availableAyahs = _passages.fold(
      0,
      (n, p) => n + p.available(this.following),
    );
    if (mode != QuizMode.ayahs) {
      if (mushaf == null || !PageAyahIndex.supportsMushaf(mushaf)) {
        throw StateError(
          'Load the active Mushaf page map before preparing turns.',
        );
      }
      _findTurns(mushaf);
    }
    available = switch (mode) {
      QuizMode.ayahs => availableAyahs,
      QuizMode.pageTurns => availableTurns,
      QuizMode.mixed => _mixedCapacity(availableAyahs, availableTurns, _shared),
    };
    count = min(
      mode == QuizMode.mixed ? max(2, questions) : questions,
      available,
    );
    hasShorter = _passages.any(
      (p) => p.length > 1 && p.length <= this.following,
    );
  }

  final Set<int> surahs, juz;
  final bool madani;
  final QuizMode mode;
  List<List<VerseReference>> get _divisions =>
      madani ? madaniJuzQuarters : indopakJuzQuarters;
  late final List<_Passage> _passages;
  late final Set<int> neededSurahs;
  late final int verseCount, maxFollowing, following;
  late final bool hasShorter;

  /// Upper bounds before comparing the cue text for repeated ayahs.
  late final int available, count, availableAyahs;
  final _turns = <VerseReference, QuizPrompt>{};
  int _shared = 0;
  int get availableTurns => _turns.length;
  int get turnCount => switch (mode) {
    QuizMode.ayahs => 0,
    QuizMode.pageTurns => count,
    QuizMode.mixed => _turnQuota(count, availableAyahs, availableTurns),
  };

  static int _mixedCapacity(int ayahs, int turns, int shared) {
    final unique = ayahs + turns - shared;
    return ayahs > 0 && turns > 0 && unique > 1 ? unique : 0;
  }

  static int _turnQuota(int total, int ayahs, int turns) =>
      min(turns, max(total ~/ 2, total - ayahs));

  void _findTurns(String mushaf) {
    if (_passages.isEmpty) return;
    final selected = {
      for (final p in _passages)
        for (var a = p.first; a <= p.last; a++) (p.surah, a): p,
    };
    final end = PageAyahIndex.lastContentPageFor(mushaf);
    for (
      var page = PageAyahIndex.firstContentPageFor(mushaf);
      page < end;
      page++
    ) {
      final first = PageAyahIndex.segmentsForPage(
        page + 1,
        mushaf: mushaf,
      ).first;
      final s = first[0], a = first[1];
      if (!selected.containsKey((s, a))) continue;
      // Most Indo-Pak turns fall inside a verse. The full verse is the
      // answer, never the cue, so playing the cue cannot give it away.
      final cue = a > 1 ? (s, a - 1) : (s - 1, quranAyahCounts[s - 2]);
      final passage = selected[cue];
      if (passage == null ||
          !PageAyahIndex.containsAyah(page, cue.$1, cue.$2, mushaf: mushaf)) {
        // Includes a page consisting only of 2:282 in Classic 11 lines.
        continue;
      }
      _turns[cue] = QuizPrompt(
        surah: cue.$1,
        start: cue.$2,
        following: 1,
        page: page,
        crossesPage: PageAyahIndex.containsAyah(page, s, a, mushaf: mushaf),
      );
      if (passage.canStart(cue.$2, following)) _shared++;
    }
  }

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
    final candidates = <String, (_Passage, int)?>{};
    for (final p in _passages) {
      final text = verses[p.surah];
      for (int a = p.first; a <= p.last; a++) {
        final verse = text?[a];
        if (verse == null || verse.trim().isEmpty) {
          throw StateError('Missing ayah');
        }
        if ((mode == QuizMode.pageTurns || !p.canStart(a, following)) &&
            !_turns.containsKey((p.surah, a))) {
          continue;
        }
        final key = _cueKey(verse);
        if (key.isEmpty) throw StateError('Empty cue');
        candidates[key] = candidates.containsKey(key) ? null : (p, a);
      }
    }

    final ayahs = <VerseReference, (_Passage, QuizPrompt)>{};
    final turns = <(_Passage, QuizPrompt)>[];
    var shared = 0;
    for (final (p, a) in candidates.values.nonNulls) {
      final ref = (p.surah, a);
      if (mode != QuizMode.pageTurns && p.canStart(a, following)) {
        ayahs[ref] = (
          p,
          QuizPrompt(
            surah: p.surah,
            start: a,
            following: p.following(following),
          ),
        );
      }
      final turn = _turns[ref];
      if (turn != null) {
        turns.add((p, turn));
        if (ayahs.containsKey(ref)) shared++;
      }
    }

    final rng = random ?? Random();
    if (mode != QuizMode.mixed) {
      return _ordered(
        mode == QuizMode.ayahs ? ayahs.values : turns,
        rng,
      ).take(count).toList();
    }

    final total = min(
      count,
      _mixedCapacity(ayahs.length, turns.length, shared),
    );
    if (total == 0) return [];
    final quota = _turnQuota(total, ayahs.length, turns.length);
    final regular = total - quota;
    final chosen = <QuizPrompt>[];
    for (final turn in _ordered(turns, rng)) {
      final ref = (turn.surah, turn.start);
      // A turn and a regular prompt can start from the same ayah. Reserve
      // enough unique starts for the remainder, even near the quiz limit.
      if (ayahs.length == regular && ayahs.containsKey(ref)) continue;
      ayahs.remove(ref);
      chosen.add(turn);
      if (chosen.length == quota) break;
    }
    return _mix([
      chosen,
      _ordered(ayahs.values, rng).take(regular),
    ], rng).toList();
  }

  Iterable<QuizPrompt> _ordered(
    Iterable<(_Passage, QuizPrompt)> candidates,
    Random rng,
  ) {
    // Draw across the user's picks, then across Juz within a range, then
    // across surahs within each Juz. Each cue belongs to one bucket only.
    final groups = <int, Map<int, Map<int, List<QuizPrompt>>>>{};
    for (final (passage, cue) in candidates) {
      final group = passage.run ?? -cue.surah;
      final part = passage.run == null ? 0 : cue.juzNumber(madani: madani);
      final parts = groups.putIfAbsent(group, () => {});
      final chapters = parts.putIfAbsent(part, () => {});
      chapters.putIfAbsent(cue.surah, () => []).add(cue);
    }

    return _mix([
      for (final group in groups.values)
        _mix([
          for (final part in group.values)
            _mix([for (final list in part.values) list..shuffle(rng)], rng),
        ], rng),
    ], rng);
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
