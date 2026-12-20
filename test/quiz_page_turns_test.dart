import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';

QuizScope _scope({
  String mushaf = 'madani_1441h_15',
  QuizMode mode = QuizMode.pageTurns,
  Set<int> surahs = const {},
  Set<int> juz = const {},
  int questions = 10000,
  int following = 5,
}) => QuizScope(
  mushaf: mushaf,
  madani: MushafEdition.of(mushaf).isMadani,
  mode: mode,
  surahs: surahs,
  juz: juz,
  questions: questions,
  following: following,
);

Map<int, Map<int, String>> _text(QuizScope scope) => {
  for (final s in scope.neededSurahs)
    s: {for (var a = 1; a <= quranAyahCounts[s - 1]; a++) a: 'S$s A$a'},
};

List<QuizPrompt> _draw(QuizScope scope, [int seed = 4]) =>
    scope.prompts(_text(scope), random: Random(seed));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);

  for (final edition in MushafEdition.all) {
    test(
      'every eligible physical turn in ${edition.id} uses the right opening',
      () {
        final scope = _scope(
          mushaf: edition.id,
          juz: {for (var j = 1; j <= 30; j++) j},
        );
        final prompts = _draw(scope);
        final pages = {
          for (var p = edition.firstAyahPage; p < edition.lastAyahPage; p++)
            // Only 2:282 appears on this page and it continues, so there
            // is no previous cue here that would keep the answer hidden.
            if (edition.id != 'indopak_classic_11' || p != 101) p,
        };
        expect(scope.availableTurns, pages.length);
        expect(scope.turnCount, pages.length);
        expect(prompts.map((p) => p.page), unorderedEquals(pages));
        expect(
          prompts.map((p) => p.verseAt(0)).toSet(),
          hasLength(pages.length),
        );
        for (final prompt in prompts) {
          final from = PageAyahIndex.ayahsForPage(
            prompt.page!,
            mushaf: edition.id,
          );
          final opening = PageAyahIndex.ayahsForPage(
            prompt.page! + 1,
            mushaf: edition.id,
          ).first;
          final split = from.last == opening;
          final cue = from[from.length - (split ? 2 : 1)];
          if (prompt.nextPage != prompt.page! + 1 ||
              prompt.crossesPage != split ||
              prompt.verseAt(0) != (cue.surah, cue.ayah) ||
              prompt.next != (opening.surah, opening.ayah) ||
              prompt.following != 1 ||
              prompt.last != opening.ayah) {
            fail('Incorrect turn on file ${prompt.page}: $cue to $opening');
          }
        }
      },
    );
  }

  test('cross-surah and cross-Juz answers require both sides selected', () {
    Set<int> pages(QuizScope scope) => _draw(scope).map((p) => p.page!).toSet();
    expect(pages(_scope(surahs: {1})), isEmpty);
    expect(pages(_scope(surahs: {2})), isNot(contains(4)));
    final first = _draw(_scope(surahs: {1, 2})).singleWhere((q) => q.page == 4);
    expect(first.verseAt(0), (1, 7));
    expect(first.next, (2, 1));
    expect(first.crossesPage, isFalse);
    expect(() => first.verseAt(2), throwsRangeError);
    expect(pages(_scope(juz: {1, 3})), isNot(contains(24)));
    expect(pages(_scope(juz: {2})), isNot(contains(24)));
    expect(pages(_scope(juz: {1, 2})), contains(24));
    expect(pages(_scope(juz: {1}, surahs: {2})), pages(_scope(surahs: {1, 2})));
  });

  test('a split turn gives only the previous complete ayah as cue', () {
    final scope = _scope(mushaf: 'indopak_tajweed', surahs: {2});
    final turn = _draw(scope).singleWhere((q) => q.page == 6);
    expect(turn.crossesPage, isTrue);
    expect(turn.verseAt(0), (2, 12));
    expect(turn.next, (2, 13));
    expect(turn.nextPage, 7);
    final text = _text(scope);
    text[2]!.remove(13);
    expect(() => scope.prompts(text), throwsStateError);
  });

  test('mixed rounds balance eligible types without duplicate starts', () {
    for (final requests in [1, 2, 5, 10, 10000]) {
      final scope = _scope(
        surahs: {2, 36, 112},
        juz: {26, 27, 28, 29, 30},
        mode: QuizMode.mixed,
        questions: requests,
      );
      expect(scope.count, min(max(2, requests), scope.available));
      final prompts = _draw(scope);
      expect(prompts, hasLength(scope.count));
      expect(prompts.where((p) => p.isPageTurn), hasLength(scope.turnCount));
      expect(prompts.map((p) => p.verseAt(0)).toSet(), hasLength(scope.count));
      expect(prompts.first.isPageTurn, !prompts[1].isPageTurn);
      expect(
        prompts.map((p) => (p.verseAt(0), p.page)),
        _draw(scope).map((p) => (p.verseAt(0), p.page)),
      );
    }
  });

  test('sparse mixed selections reserve a distinct start for each type', () {
    final scope = _scope(
      mushaf: 'indopak_tajweed',
      surahs: {65},
      following: 11,
      mode: QuizMode.mixed,
    );
    expect(scope.availableAyahs, 1);
    expect(scope.availableTurns, 3);
    expect(scope.count, 3);
    for (var seed = 0; seed < 12; seed++) {
      final prompts = _draw(scope, seed);
      expect(prompts.singleWhere((p) => !p.isPageTurn).start, 1);
      expect(
        prompts.where((p) => p.isPageTurn).map((p) => p.start),
        unorderedEquals([5, 10]),
      );
    }
    final onlyOne = _scope(
      mushaf: 'indopak_tajweed',
      surahs: {99},
      following: 7,
      mode: QuizMode.mixed,
    );
    expect(onlyOne.availableTurns, 1);
    expect(onlyOne.availableAyahs, 1);
    expect(onlyOne.count, 0);
    expect(_draw(onlyOne), isEmpty);
  });

  test('identical wording cannot give ambiguous cues or a one-mode mix', () {
    final scope = _scope(surahs: {2}, mode: QuizMode.mixed);
    final turns = _draw(_scope(surahs: {2}));
    final words = _text(scope);
    for (final turn in turns) {
      words[2]![turn.start] = 'لَا رَيْبَ';
    }
    expect(scope.prompts(words), isEmpty);
    final single = turns.first;
    words[2]![single.start] = 'وَهُدًى';
    final mixed = scope.prompts(words, random: Random(2));
    expect(mixed.where((p) => p.isPageTurn).single.start, single.start);
    expect(mixed.map((p) => p.start).toSet().length, mixed.length);
    expect(mixed.where((p) => words[2]![p.start] == 'لَا رَيْبَ'), isEmpty);
  });
}
