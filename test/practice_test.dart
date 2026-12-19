import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/practice/ayah_grid.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/practice/practice_round.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/practice/quiz_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Opaque, distinct fixture labels. These are not the text of any ayah.
Map<int, String> fixture(int surah) => {
  for (int i = 1; i <= quranAyahCounts[surah - 1]; i++)
    i: 'Fixture ${String.fromCharCode(65 + i ~/ 26)}${String.fromCharCode(65 + i % 26)}',
};

class _Audio extends QuizAudio {
  final played = <(int, int)>[];
  bool stopped = false;
  bool closed = false;
  @override
  bool isPlaying = false;
  @override
  bool completed = false;
  @override
  String? error;

  @override
  Future<void> play(int surah, int ayah) async {
    played.add((surah, ayah));
    isPlaying = true;
    completed = false;
    stopped = false;
    error = null;
    notifyListeners();
  }

  void finish({bool interrupted = false}) {
    isPlaying = false;
    completed = !interrupted;
    if (interrupted) error = 'Interrupted';
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    stopped = true;
    completed = isPlaying = false;
    notifyListeners();
  }

  @override
  void dispose() {
    closed = true;
    super.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const mushaf = 'madani_1441h_15';
  setUpAll(() => PageAyahIndex.ensureLoaded(mushaf));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('all 114 surahs give unique shuffled questions inside the passage', () {
    final random = Random(71);
    for (int surah = 1; surah <= quranAyahCounts.length; surah++) {
      final last = quranAyahCounts[surah - 1];
      final verses = fixture(surah);
      for (final first in {1, last - 1, max(1, last - 7)}) {
        final scope = QuizScope(
          surah: surah,
          first: first,
          last: last,
          following: 5,
          questions: 5,
        );
        final prompts = scope.prompts(verses, random: random);
        expect(scope.following, min(5, last - first));
        expect(
          prompts.toSet(),
          hasLength(min(5, last - first + 1 - scope.following)),
        );
        for (final start in prompts) {
          expect(start, greaterThanOrEqualTo(first));
          expect(start + scope.following, lessThanOrEqualTo(last));
        }
      }
    }
    final scope = QuizScope(
      surah: 2,
      first: 55,
      last: 88,
      following: 2,
      questions: 32,
    );
    final prompts = scope.prompts(fixture(2), random: random);
    expect(prompts, unorderedEquals([for (int n = 55; n <= 86; n++) n]));
    expect(prompts, isNot(orderedEquals([...prompts]..sort())));
    expect(
      () =>
          QuizScope(surah: 108, first: 1, last: 4, following: 2, questions: 1),
      throwsRangeError,
    );
    expect(
      () =>
          QuizScope(surah: 108, first: 2, last: 2, following: 2, questions: 1),
      throwsRangeError,
    );
  });

  test(
    'exclude both ambiguous prompts, keep source intact, reject missing answers',
    () {
      final scope = QuizScope(
        surah: 55,
        first: 13,
        last: 17,
        following: 1,
        questions: 4,
      );
      final verses = fixture(55)
        ..[13] = 'same'
        ..[16] = 'sa\u0640me\u0651';
      expect(scope.prompts(verses), unorderedEquals([14, 15]));
      expect(verses[16], 'sa\u0640me\u0651');
      verses.remove(17);
      expect(() => scope.prompts(verses), throwsStateError);
    },
  );

  Future<void> open(
    WidgetTester tester, {
    bool scans = false,
    _Audio? audio,
    double scale = 1,
    Size size = const Size(390, 844),
    ValueChanged<(int, int, int)?>? onResult,
    Map<int, String> Function(int) text = fixture,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await Navigator.push<(int, int, int)>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PracticePage(
                      mushaf: mushaf,
                      scansAvailable: scans,
                      createAudio: () => audio!,
                      loadSurah: (s, {required source}) async => text(s),
                    ),
                  ),
                );
                onResult?.call(result);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    if (target.hitTestable().evaluate().isEmpty) {
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
    }
    await tester.tap(target);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Future<void> press(WidgetTester t, String label) => tap(t, find.text(label));
  Future<void> pick(WidgetTester t, String label, int value) async {
    await press(t, label);
    await tap(
      t,
      find.descendant(of: find.byType(AyahGrid), matching: find.text('$value')),
    );
  }

  testWidgets(
    'scope and counts are independent, short ranges shorten and reset predictably',
    (t) async {
      await open(t);
      expect(find.text('Page turns'), findsNothing);
      await press(t, 'Surah');
      await press(t, 'Al-Qalam');
      expect(find.text('Ayah 52'), findsOneWidget);
      await pick(t, 'Through', 50);
      await pick(t, 'From', 4);
      await press(t, 'Use whole surah');
      expect(find.text('Ayah 52'), findsOneWidget);
      await pick(t, 'Through', 4);
      expect(find.text('Start 1 question'), findsOneWidget);
      await tap(t, find.byTooltip('Decrease Next ayahs'));
      expect(find.text('Start 2 questions'), findsOneWidget);
      await tap(t, find.byTooltip('Decrease Questions'));
      await press(t, 'Start 1 question');
      final quiz = t.widget<PracticeRound>(find.byType(PracticeRound));
      expect(quiz.scope.following, 2);
      expect(quiz.scope.surah, 68);
      expect(quiz.scope.last, 4);
    },
  );

  testWidgets(
    'look mode shows only one ayah, hides, reveals and retries exactly the missed prompt',
    (t) async {
      await open(t);
      await press(t, 'Start 5 questions');
      final quiz = t.widget<PracticeRound>(find.byType(PracticeRound));
      final first = quiz.prompts.first;
      final text = quiz.verses[first]!;
      expect(find.text(text), findsOneWidget);
      expect(find.text(quiz.verses[first + 1]!), findsNothing);
      await press(t, 'Hide prompt');
      expect(find.text(text), findsNothing);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text(text), findsNothing);
      await press(t, 'Show prompt');
      expect(find.text(text), findsOneWidget);
      await press(t, 'Reveal ayahs');
      expect(find.text(quiz.verses[first + 1]!), findsOneWidget);
      await press(t, 'Try later');
      for (int i = 1; i < 5; i++) {
        expect(find.text(quiz.verses[quiz.prompts[i]]!), findsOneWidget);
        await press(t, 'Reveal ayahs');
        await press(t, 'Got it');
      }
      expect(find.text('4 of 5'), findsOneWidget);
      await press(t, 'Retry 1 question');
      expect(find.text(text), findsOneWidget);
      await press(t, 'Reveal ayahs');
      await press(t, 'Got it');
      expect(find.text('1 of 1'), findsOneWidget);
      await press(t, 'Finish');
      expect(find.text('Start 5 questions'), findsOneWidget);
    },
  );

  testWidgets(
    'one hidden clip, retry only on error, rotate without replay, stop on exit',
    (t) async {
      final audio = _Audio();
      await open(t, audio: audio);
      await press(t, 'Listen');
      await press(t, 'Start 5 questions');
      final quiz = t.widget<PracticeRound>(find.byType(PracticeRound));
      final first = (67, quiz.prompts.first);
      expect(audio.played, [first]);
      expect(find.textContaining('Fixture'), findsNothing);
      expect(find.textContaining('67:'), findsNothing);
      await press(t, 'Reveal ayahs');
      expect(find.textContaining('Fixture'), findsNothing);
      audio.finish(interrupted: true);
      await t.pumpAndSettle();
      await press(t, 'Try again');
      expect(audio.played, [first, first]);
      audio.finish();
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(audio.played, [first, first]);
      expect(find.text('Try again'), findsNothing);
      expect(find.textContaining('Fixture'), findsNothing);
      await press(t, 'Reveal ayahs');
      expect(find.text(quiz.verses[first.$2]!), findsOneWidget);
      await press(t, 'Got it');
      expect(audio.played.last, (67, quiz.prompts[1]));
      expect(find.textContaining('Fixture'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(audio.stopped, isTrue);
      expect(audio.closed, isTrue);
    },
  );

  testWidgets(
    'context returns the exact file page through setup, only with scans',
    (t) async {
      (int, int, int)? result;
      await open(t, scans: true, onResult: (r) => result = r);
      expect(find.text('Page turns'), findsOneWidget);
      await press(t, 'Start 5 questions');
      final first = t
          .widget<PracticeRound>(find.byType(PracticeRound))
          .prompts
          .first;
      await press(t, 'Reveal ayahs');
      await t.scrollUntilVisible(
        find.text('Read in context'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await press(t, 'Read in context');
      expect(result, (
        67,
        first,
        PageAyahIndex.pageOfAyah(67, first, mushaf: mushaf),
      ));
      expect(find.text('Open'), findsOneWidget);
    },
  );

  testWidgets(
    'large text, narrow screen and rotation retain a long prompt and answers',
    (t) async {
      await open(
        t,
        size: const Size(320, 568),
        scale: 1.8,
        text: (s) => fixture(s).map((key, value) => MapEntry(key, value * 20)),
      );
      await press(t, 'Start 5 questions');
      await press(t, 'Hide prompt');
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      await press(t, 'Reveal ayahs');
      expect(find.byType(SelectableText), findsWidgets);
      await press(t, 'Got it');
      expect(find.text('Question 2 of 5'), findsOneWidget);
    },
  );

  testWidgets('repeated cues require consent before shortening a round', (
    t,
  ) async {
    await open(
      t,
      text: (s) {
        final words = fixture(s);
        for (int n = 3; n <= 25; n++) {
          words[n] = 'Repeated';
        }
        return words;
      },
    );
    await press(t, 'Start 5 questions');
    expect(find.text('Repeated ayahs'), findsOneWidget);
    await press(t, 'Change range');
    expect(find.byType(PracticeRound), findsNothing);
    await press(t, 'Start 5 questions');
    await press(t, 'Continue');
    final quiz = t.widget<PracticeRound>(find.byType(PracticeRound));
    expect(quiz.prompts, unorderedEquals([1, 2]));
  });

  testWidgets(
    'a missing answer never produces a partial quiz or starts audio',
    (t) async {
      final audio = _Audio();
      await open(t, audio: audio, text: (s) => fixture(s)..remove(30));
      await press(t, 'Listen');
      await press(t, 'Start 5 questions');
      expect(
        find.textContaining('Could not load this passage'),
        findsOneWidget,
      );
      expect(find.byType(PracticeRound), findsNothing);
      expect(audio.played, isEmpty);
    },
  );
}
