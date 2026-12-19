import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/practice/practice_round.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/practice/quiz_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';

class _Clip extends QuizAudio {
  final requests = <(int, int)>[];

  @override
  bool completed = false;

  @override
  bool isPlaying = false;

  @override
  Future<void> play(int surah, int ayah) async {
    requests.add((surah, ayah));
    completed = false;
    isPlaying = true;
    notifyListeners();
  }

  void finish() {
    completed = true;
    isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> stop() async {
    completed = false;
    isPlaying = false;
    notifyListeners();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const mushaf = 'madani_1441h_15';
  setUpAll(() => PageAyahIndex.ensureLoaded(mushaf));
  // Matching start numbers catch accidental reuse of a different surah's text.
  const prompts = [
    QuizPrompt(surah: 2, start: 2, following: 5),
    QuizPrompt(surah: 36, start: 2, following: 3),
    QuizPrompt(surah: 108, start: 2, following: 1),
  ];
  const names = {
    2: 'Al-Baqarah',
    36: 'Ya-Sin',
    55: 'Ar-Rahman',
    108: 'Al-Kawthar',
  };
  const verses = {
    2: {2: 'A', 3: 'B', 4: 'C', 5: 'D', 6: 'E', 7: 'F'},
    36: {2: 'G', 3: 'H', 4: 'I', 5: 'J'},
    108: {2: 'K', 3: 'L'},
  };

  Future<void> press(WidgetTester t, String label) async {
    await t.tap(find.text(label));
    await t.pumpAndSettle();
  }

  Future<void> open(
    WidgetTester t, {
    _Clip? audio,
    String script = 'uthmani',
    String edition = mushaf,
    bool scansAvailable = true,
    List<QuizPrompt> questions = prompts,
    Map<int, Map<int, String>> text = verses,
    ValueChanged<(int, int, int)?>? onResult,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await Navigator.push<(int, int, int)>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PracticeRound(
                      prompts: questions,
                      verses: text,
                      surahName: (n) => names[n]!,
                      script: script,
                      fontSize: 'Large',
                      audio: audio,
                      mushaf: edition,
                      scansAvailable: scansAvailable,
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
    await press(t, 'Open');
  }

  testWidgets(
    'mixed Listen keeps surah and reference hidden, including retries',
    (t) async {
      final audio = _Clip();
      await open(t, audio: audio);
      final played = <(int, int)>[];
      for (final (index, q) in [...prompts, prompts[1]].indexed) {
        if (index == 3) {
          await press(t, 'Retry 1 question');
        }
        played.add((q.surah, q.start));
        expect(audio.requests, played);
        expect(find.text('Memorisation'), findsOneWidget);
        expect(find.text(verses[q.surah]![q.start]!), findsNothing);
        final giveaway = RegExp('Al-Baqarah|Ya-Sin|Al-Kawthar|2:2|36:2|108:2');
        expect(find.bySemanticsLabel(giveaway), findsNothing);
        audio.finish();
        await t.pumpAndSettle();
        t.view.physicalSize = index.isEven
            ? const Size(844, 390)
            : const Size(390, 844);
        await t.pumpAndSettle();
        expect(audio.requests, played);
        expect(find.bySemanticsLabel(giveaway), findsNothing);
        await press(t, 'Reveal ayahs');
        expect(find.text(names[q.surah]!), findsOneWidget);
        expect(find.textContaining('${q.surah}:2–${q.last}'), findsOneWidget);
        expect(find.text(verses[q.surah]![q.start]!), findsOneWidget);
        await press(t, index == 1 ? 'Try later' : 'Got it');
      }
      expect(find.text('1 of 1'), findsOneWidget);
      expect(audio.requests, [(2, 2), (36, 2), (108, 2), (36, 2)]);
    },
  );

  testWidgets(
    'Look adapts continuation length per question and opens the current leaf',
    (t) async {
      (int, int, int)? result;
      await open(t, onResult: (value) => result = value);
      for (final q in prompts) {
        final words = verses[q.surah]!;
        final next = q.following == 1
            ? 'the next ayah'
            : 'the next ${q.following} ayahs';
        expect(
          find.text('Recite this ayah and $next from memory.'),
          findsOneWidget,
        );
        expect(find.text(words[2]!), findsOneWidget);
        expect(find.text(words[3]!), findsNothing);
        expect(find.text(names[q.surah]!), findsNothing);
        await press(t, 'Reveal ayahs');
        expect(find.text(words[3]!), findsOneWidget);
        if (q != prompts.last) await press(t, 'Got it');
      }
      await press(t, 'Read in context');
      expect(result, (
        108,
        2,
        PageAyahIndex.pageOfAyah(108, 2, mushaf: mushaf),
      ));
    },
  );

  // 36:22 starts Juz 23 in Indo-Pak but is still in Juz 22 in Madani.
  // Keep the Arabic script fixed so only the edition determines the answer.
  for (final (mode, edition, juz) in [
    ('Look', mushaf, 22),
    ('Listen', 'indopak_tajweed', 23),
  ]) {
    testWidgets('$mode hints are staged, survive rotation and reset on close', (
      t,
    ) async {
      const opening = 'ءَأَتَّخِذُ مِن';
      const rest = 'دُونِهِۦٓ ءَالِهَةً';
      final audio = mode == 'Listen' ? _Clip() : null;
      await open(
        t,
        audio: audio,
        edition: edition,
        scansAvailable: false,
        questions: const [QuizPrompt(surah: 36, start: 22, following: 1)],
        text: const {
          36: {
            22: 'وَمَا لِىَ لَآ أَعْبُدُ ٱلَّذِى فَطَرَنِى وَإِلَيْهِ تُرْجَعُونَ',
            23: '$opening $rest إِن يُرِدْنِ ٱلرَّحْمَـٰنُ بِضُرٍّ لَّا تُغْنِ عَنِّى شَفَـٰعَتُهُمْ شَيْـًٔا وَلَا يُنقِذُونِ',
          },
        },
      );
      const second = 'Start of next ayah';
      final spoilers = RegExp('Juz |Ya-Sin|36:22|$opening|$rest');
      if (audio != null) {
        await press(t, 'Hint');
        expect(find.text(second), findsNothing);
        audio.finish();
        await t.pumpAndSettle();
      }
      expect(find.bySemanticsLabel(spoilers), findsNothing);
      await press(t, 'Hint');
      expect(find.text('Juz $juz · Ya-Sin'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('36:22|$opening|$rest')),
        findsNothing,
      );
      await press(t, second);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text(opening), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('36:22|$rest')), findsNothing);
      await t.tap(find.byTooltip('Close hint'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(spoilers), findsNothing);
      await press(t, 'Hint');
      expect(find.text(second), findsOneWidget);
      expect(find.text(opening), findsNothing);
      if (audio != null) expect(audio.requests, [(36, 22)]);
    });
  }

  testWidgets('the second hint never gives away a one-word ayah', (t) async {
    const answer = 'مُدْهَآمَّتَانِ';
    await open(
      t,
      questions: const [QuizPrompt(surah: 55, start: 63, following: 1)],
      text: const {
        55: {63: 'فَبِأَىِّ ءَالَآءِ رَبِّكُمَا تُكَذِّبَانِ', 64: answer},
      },
    );
    await press(t, 'Hint');
    await press(t, 'Start of next ayah');
    expect(find.text('The next ayah is one word.'), findsOneWidget);
    expect(find.text(answer), findsNothing);
    expect(find.bySemanticsLabel(RegExp(answer)), findsNothing);
  });

  testWidgets('Look removes Indo-Pak numbers and controls only from the cue', (
    t,
  ) async {
    // A synthetic phrase exercises both end marks and stops, including the
    // internal numbering convention used in Al-Fatiha by this edition.
    const source = 'كَلِمَةٌ\u202e٦\u08e2ۙ كَلِمَةٌ \u06dd١٢٣ؕ';
    const cue = 'كَلِمَةٌۙ كَلِمَةٌ ؕ';
    const next = 'كَلِمَةٌ \u06dd١٢٤';
    await open(
      t,
      script: 'indopak',
      questions: const [QuizPrompt(surah: 2, start: 123, following: 1)],
      text: const {
        2: {123: source, 124: next},
      },
    );
    expect(find.text(cue), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'[\u0660-\u0669]')), findsNothing);
    await press(t, 'Hide prompt');
    expect(find.text(cue), findsNothing);
    await press(t, 'Show prompt');
    expect(find.text(cue), findsOneWidget);
    await press(t, 'Reveal ayahs');
    expect(find.text(source), findsOneWidget);
    expect(find.text(next), findsOneWidget);
  });
  testWidgets(
    'short landscape with large text still exposes the full answer and actions',
    (t) async {
      final platform = t.binding.platformDispatcher;
      platform.textScaleFactorTestValue = 2;
      addTearDown(platform.clearTextScaleFactorTestValue);
      await open(t);
      t.view.physicalSize = const Size(568, 280);
      await t.pumpAndSettle();
      expect(find.text('Reveal ayahs').hitTestable(), findsOneWidget);
      await press(t, 'Reveal ayahs');
      expect(find.text('Try later').hitTestable(), findsOneWidget);
      expect(t.getSize(find.byType(ListView)).height, greaterThan(47));
      await t.scrollUntilVisible(
        find.text('Read in context'),
        260,
        scrollable: find.byType(Scrollable).first,
      );
      await press(t, 'Got it');
      expect(find.text('Question 2 of 3'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
}
