import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/utils/juz_quarters.dart';

QuizScope _scope({
  Set<int> surahs = const {},
  Set<int> juz = const {},
  bool madani = true,
  int following = 5,
  int questions = 10000,
}) => QuizScope(
  surahs: surahs,
  juz: juz,
  madani: madani,
  following: following,
  questions: questions,
);

Map<int, Map<int, String>> _fixture(QuizScope scope) => {
  for (final s in scope.neededSurahs)
    s: {for (int a = 1; a <= quranAyahCounts[s - 1]; a++) a: 'S$s A$a'},
};

List<QuizPrompt> _draw(QuizScope scope, {int seed = 9}) =>
    scope.prompts(_fixture(scope), random: Random(seed));

List<VerseReference> _starts(QuizScope scope) => [
  for (final p in _draw(scope)) (p.surah, p.start),
];

void main() {
  test('a hint identifies the Juz of the cue in the selected edition', () {
    const cue = QuizPrompt(surah: 36, start: 22, following: 6);
    expect(cue.juzNumber(madani: true), 22);
    expect(cue.juzNumber(madani: false), 23);
    for (final madani in [true, false]) {
      final starts = madani ? madaniJuzQuarters : indopakJuzQuarters;
      for (final (i, quarters) in starts.indexed) {
        final (s, a) = quarters.first;
        final next = QuizPrompt(surah: s, start: a, following: 1);
        expect(next.juzNumber(madani: madani), i + 1);
        if (i == 0) continue;
        final before = QuizPrompt(
          surah: a == 1 ? s - 1 : s,
          start: a == 1 ? quranAyahCounts[s - 2] : a - 1,
          following: 1,
        );
        expect(before.juzNumber(madani: madani), i);
      }
    }
  });

  test(
    'opening hints preserve exact words in both scripts and hide the answer',
    () {
      const cue = QuizPrompt(surah: 55, start: 1, following: 5);
      expect(cue.openingWords('ٱلرَّحْمَـٰنُ'), isNull);
      expect(cue.openingWords('اَلرَّحْمٰنُ ۝١ۙ'), isNull);
      expect(cue.openingWords('عَلَّمَ ٱلْقُرْءَانَ'), 'عَلَّمَ');
      expect(cue.openingWords('عَلَّمَ الْقُرْاٰنَ ۝٢ؕ'), 'عَلَّمَ');
      expect(cue.openingWords('قُلْ هُوَ ٱللَّهُ أَحَدٌ'), 'قُلْ هُوَ');
      expect(cue.openingWords('قُلْ هُوَ اللّٰهُ اَحَدٌ ۝١ۚ'), 'قُلْ هُوَ');
      expect(
        cue.openingWords('۞ إِنَّ ٱللَّهَ لَا يَسْتَحْىِۦٓ'),
        'إِنَّ ٱللَّهَ',
      );
      expect(
        cue.openingWords('بَلَىٰٓ ۚ إِن تَصْبِرُوا۟ وَتَتَّقُوا۟'),
        'بَلَىٰٓ',
      );
      expect(cue.openingWords('۞ ۝١ۚ'), isNull);
    },
  );

  test('empty selection has no questions or required text', () {
    final empty = _scope();
    expect(empty.neededSurahs, isEmpty);
    expect(empty.verseCount, 0);
    expect(empty.available, 0);
    expect(empty.count, 0);
    expect(empty.maxFollowing, 0);
    expect(empty.following, 0);
    expect(empty.hasShorter, isFalse);
    expect(empty.prompts({}), isEmpty);
  });

  test(
    'validate numeric controls and copy selections before computing the union',
    () {
      expect(() => _scope(surahs: {0}), throwsRangeError);
      expect(() => _scope(surahs: {115}), throwsRangeError);
      expect(() => _scope(juz: {0}), throwsRangeError);
      expect(() => _scope(juz: {31}), throwsRangeError);
      expect(() => _scope(following: 0), throwsArgumentError);
      expect(() => _scope(questions: -1), throwsArgumentError);
      final surahs = {2};
      final juz = {30};
      final selection = _scope(surahs: surahs, juz: juz);
      surahs.clear();
      juz.clear();
      expect(selection.surahs, {2});
      expect(selection.juz, {30});
      expect(() => selection.neededSurahs.clear(), throwsUnsupportedError);
      expect(() => selection.surahs.add(3), throwsUnsupportedError);
    },
  );

  test('all 114 whole surahs have bounded and unique questions', () {
    for (var s = 1; s <= quranAyahCounts.length; s++) {
      final n = quranAyahCounts[s - 1];
      final scope = _scope(surahs: {s});
      expect(scope.neededSurahs, {s});
      expect(scope.verseCount, n);
      expect(scope.maxFollowing, n - 1);
      expect(scope.following, min(5, n - 1));
      expect(scope.available, n - scope.following);
      expect(scope.hasShorter, isFalse);
      final prompts = _draw(scope);
      expect(prompts, hasLength(scope.available));
      expect(prompts.map((p) => p.start).toSet(), hasLength(scope.available));
      for (final q in prompts) {
        expect(q.surah, s);
        expect(q.following, scope.following);
        expect(q.start, greaterThan(0));
        expect(q.last, lessThanOrEqualTo(n));
      }
    }
  });

  test(
    'first pass covers Al-Baqarah, Ya-Sin and Juz 26–30, even with just three questions',
    () {
      final scope = _scope(
        surahs: {36, 2},
        juz: {30, 29, 28, 27, 26},
        questions: 3,
      );
      expect(scope.verseCount, 2095);
      expect(scope.available, 1757);
      expect(scope.count, 3);
      expect(scope.hasShorter, isTrue);
      expect(scope.maxFollowing, 285);
      expect(scope.neededSurahs, {2, 36, for (int i = 46; i <= 114; i++) i});
      final verses = _fixture(scope);
      final openings = <int>{};
      for (int seed = 0; seed < 20; seed++) {
        final draw = scope.prompts(verses, random: Random(seed));
        expect(draw, hasLength(3));
        expect(draw.map((q) => q.surah), containsAll([2, 36]));
        expect(draw.singleWhere((q) => q.surah >= 46).last, greaterThan(1));
        openings.add(draw.first.surah);
      }
      expect(openings.length, greaterThan(1));
      expect(
        _starts(scope),
        _starts(
          _scope(surahs: {2, 36}, juz: {26, 27, 28, 29, 30}, questions: 3),
        ),
      );
    },
  );

  test('a run of Juz varies Juz and then surahs before reusing candidates', () {
    final scope = _scope(juz: {26, 27, 28, 29, 30}, questions: 10);
    final draw = _draw(scope);
    int division(QuizPrompt q) =>
        madaniJuzQuarters.lastIndexWhere((part) {
          final (s, a) = part.first;
          return s < q.surah || (s == q.surah && a <= q.start);
        }) +
        1;
    expect(draw.take(5).map(division), unorderedEquals([26, 27, 28, 29, 30]));
    expect(draw.skip(5).map(division), unorderedEquals([26, 27, 28, 29, 30]));
    expect(draw.map((q) => q.surah).toSet(), hasLength(10));
    final separated = _scope(juz: {2, 6, 7, 30}, questions: 3);
    expect(
      _draw(separated).map(division),
      unorderedEquals([2, inInclusiveRange(6, 7), 30]),
    );
  });

  test(
    'overlap does not duplicate prompts or boost the weight of a redundant selection',
    () {
      final partial = _scope(surahs: {2}, juz: {1, 3});
      final prompts = _starts(partial);
      expect(prompts.where((p) => p.$1 == 2), hasLength(281));
      expect(prompts.toSet(), hasLength(partial.available));
      expect(partial.verseCount, 7 + 286 + 92);
      expect(
        _starts(_scope(surahs: {2}, juz: {2})),
        _starts(_scope(surahs: {2})),
      );
      expect(
        _starts(_scope(surahs: {108, 112, 114}, juz: {30})),
        _starts(_scope(juz: {30})),
      );
    },
  );

  test('adjacent Juz join within a surah while gaps remain impassable', () {
    final separated = _scope(juz: {1, 3});
    final joined = _scope(juz: {1, 2, 3});
    final splitStarts = _starts(
      separated,
    ).where((q) => q.$1 == 2).map((q) => q.$2);
    expect(
      splitStarts,
      unorderedEquals([
        for (int a = 1; a <= 136; a++) a,
        for (int a = 253; a <= 281; a++) a,
      ]),
    );
    final starts = _starts(joined).where((q) => q.$1 == 2).map((q) => q.$2);
    expect(starts, unorderedEquals([for (int a = 1; a <= 281; a++) a]));
  });

  test('short passages shorten locally without reducing a longer one', () {
    final scope = _scope(surahs: {108, 113, 2});
    final draw = _draw(scope);
    expect(scope.following, 5);
    expect(scope.hasShorter, isTrue);
    expect(scope.available, 283);
    expect(draw.singleWhere((q) => q.surah == 108).following, 2);
    expect(draw.singleWhere((q) => q.surah == 113).following, 4);
    expect(
      draw.where((q) => q.surah == 2).every((q) => q.following == 5),
      isTrue,
    );
    final single = _scope(juz: {13}, madani: false);
    expect(single.neededSurahs, contains(15));
    expect(_draw(single).any((q) => q.surah == 15), isFalse);
  });

  for (final madani in [true, false]) {
    final divisions = madani ? madaniJuzQuarters : indopakJuzQuarters;
    test('all Juz form a complete disjoint partition for madani=$madani', () {
      final all = [
        for (var s = 1; s <= quranAyahCounts.length; s++)
          for (var a = 1; a <= quranAyahCounts[s - 1]; a++) (s, a),
      ];
      expect(all, hasLength(6236));
      var total = 0;
      for (int j = 1; j <= 30; j++) {
        final from = all.indexOf(divisions[j - 1].first);
        final until = j == 30 ? all.length : all.indexOf(divisions[j].first);
        final selected = all.sublist(from, until).toSet();
        final scope = _scope(juz: {j}, madani: madani, following: 1);
        total += scope.verseCount;
        expect(scope.verseCount, selected.length);
        expect(
          _starts(scope),
          unorderedEquals(
            selected.where((v) => selected.contains((v.$1, v.$2 + 1))),
          ),
        );
      }
      expect(total, 6236);
      final allJuz = _scope(
        juz: {for (int i = 1; i <= 30; i++) i},
        madani: madani,
      );
      expect(allJuz.verseCount, 6236);
      expect(allJuz.available, 5683);
      expect(_starts(allJuz).toSet(), hasLength(5683));
    });
    test(
      'Ya-Sin in Juz 23 starts at the exact printed boundary for madani=$madani',
      () {
        final selected = _scope(juz: {23}, madani: madani);
        final from = madani ? 28 : 22;
        expect(
          _starts(selected).where((q) => q.$1 == 36).map((q) => q.$2),
          unorderedEquals([for (int a = from; a <= 78; a++) a]),
        );
      },
    );
  }

  test(
    'repeated cues are ambiguous across surahs and preserve both original spellings',
    () {
      final scope = _scope(surahs: {3, 8, 55});
      final verses = _fixture(scope);
      verses[3]![182] = 'لَيْسَ بِظَلَّامٍ لِّلْعَبِيدِ';
      verses[8]![51] = 'لَيْسَ بِظَلَّـٰمٍ لِّلْعَبِيدِ';
      verses[55]![13] = 'فَبِاَيِّ اٰلَا࢜ءِ رَبِّكُمَا تُكَذِّبٰنِ ۝١٣';
      verses[55]![16] = 'فَبِاَيِّ اٰلَا࢜ءِ رَبِّكُمَا تُكَذِّبٰنِ ۝١٦';
      verses[55]![18] = 'فَبِاَيِّ اٰلَا࢜ءِ رَبِّكُمَا تُكَذِّبٰنِـ ۝١٨';
      final cues = scope.prompts(verses);
      expect(cues, hasLength(scope.count - 5));
      expect(
        cues.map((q) => (q.surah, q.start)).toSet().intersection({
          (3, 182),
          (8, 51),
          (55, 13),
          (55, 16),
          (55, 18),
        }),
        isEmpty,
      );
      expect(verses[8]![51], 'لَيْسَ بِظَلَّـٰمٍ لِّلْعَبِيدِ');
    },
  );

  test(
    'missing answers fail closed, even when only one question is requested',
    () {
      final scope = _scope(surahs: {67, 108}, questions: 1);
      final verses = _fixture(scope);
      verses[67]!.remove(30);
      expect(() => scope.prompts(verses), throwsStateError);
      verses[67]![30] = ' ';
      expect(() => scope.prompts(verses), throwsStateError);
      verses.remove(67);
      expect(() => scope.prompts(verses), throwsStateError);
    },
  );
}
