import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/practice/memorisation_picker.dart';
import 'package:mushaf_two_page/practice/memorisation_selection.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/practice/practice_round.dart';
import 'package:mushaf_two_page/practice/quiz_context_page.dart';
import 'package:mushaf_two_page/practice/quiz_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/surah_mapper.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Distinct fixture labels across both surahs and ayahs, even if numbers
// are stripped when checking repeated prompts.
String _letters(int n) => String.fromCharCodes([65 + n ~/ 26, 65 + n % 26]);

Map<int, String> fixture(int surah) => {
  for (int i = 1; i <= quranAyahCounts[surah - 1]; i++)
    i: 'Fixture ${_letters(surah)}${_letters(i)}',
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

  void loading() {
    isPlaying = false;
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
  setUpAll(() async {
    await AyahRectIndex.ensureLoaded(mushaf);
    await AyahRectIndex.ensureLoaded('indopak_tajweed');
    await PageAyahIndex.ensureLoaded(mushaf);
    await PageAyahIndex.ensureLoaded('indopak_tajweed');
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // This suite tests setup independently of downloaded files. Real image
    // loading, zoom and reveals are covered in page_bridges_test.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => null,
        );
  });

  Future<void> open(
    WidgetTester tester, {
    bool scans = false,
    String edition = mushaf,
    Set<int> saved = const {},
    _Audio? audio,
    double scale = 1,
    Size size = const Size(390, 844),
    Map<int, String> Function(int) text = fixture,
  }) async {
    if (saved.isNotEmpty) {
      expect(await MemorisationSelection(surahs: saved).save(), isTrue);
    }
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
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => PracticePage(
                    mushaf: edition,
                    scansAvailable: scans,
                    createAudio: () => audio!,
                    loadSurah: (s, {required source}) async => text(s),
                  ),
                ),
              ),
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

  Finder selection() => find.byKey(const ValueKey('practice-selection'));
  PracticeRound round(WidgetTester t) =>
      t.widget<PracticeRound>(find.byType(PracticeRound));

  Future<void> chooseSurah(WidgetTester t, int number, String query) async {
    await t.enterText(find.byType(TextField), query);
    await t.pumpAndSettle();
    await tap(t, find.byKey(ValueKey('surah-$number')));
  }

  testWidgets(
    'save Al-Baqarah, Ya-Sin and Juz 26–30, reopen, and practise only the combined selection',
    (t) async {
      final loaded = <int>[];
      await open(
        t,
        text: (surah) {
          loaded.add(surah);
          return fixture(surah);
        },
      );
      expect(find.text('Page turns'), findsNothing);
      expect(find.text('From'), findsNothing);
      expect(find.text('Through'), findsNothing);
      await tap(t, selection());
      await chooseSurah(t, 2, 'baqarah');
      await chooseSurah(t, 36, 'yaseen');
      await press(t, 'Juz');
      for (int juz = 26; juz <= 30; juz++) {
        await tap(t, find.byKey(ValueKey('juz-$juz')));
      }
      await press(t, 'Save');
      expect(find.byType(MemorisationPicker), findsNothing);
      expect(find.textContaining('Al-Baqarah'), findsOneWidget);
      expect(find.textContaining('Ya-Sin'), findsOneWidget);
      expect(find.textContaining('26–30'), findsOneWidget);
      expect(find.textContaining('2,095'), findsOneWidget);
      expect(find.text('From'), findsNothing);
      expect(find.text('Through'), findsNothing);
      expect(loaded, isEmpty);

      // A cancelled edit must not replace the saved combination.
      await tap(t, selection());
      await tap(t, find.byTooltip('Clear all'));
      await t.pageBack();
      await t.pumpAndSettle();
      await t.pageBack();
      await t.pumpAndSettle();
      await press(t, 'Open');
      expect(find.textContaining('26–30'), findsOneWidget);
      await press(t, 'Start 5 questions');
      final quiz = round(t);
      expect(
        loaded,
        unorderedEquals([2, 36, for (int n = 46; n <= 114; n++) n]),
      );
      expect(quiz.prompts, hasLength(5));
      final picked = quiz.prompts.map((p) => p.surah);
      expect(picked, containsAll([2, 36]));
      expect(picked.any((s) => s >= 46), isTrue);
      expect(picked.every((s) => s == 2 || s == 36 || s >= 46), isTrue);
      for (final prompt in quiz.prompts) {
        final s = prompt.surah;
        final text = quiz.verses[s]![prompt.start]!;
        expect(find.text(text), findsOneWidget);
        expect(
          find.textContaining(surahNameFromNumber(s, mushaf)),
          findsNothing,
        );
        await press(t, 'Reveal ayahs');
        expect(
          find.textContaining(surahNameFromNumber(s, mushaf)),
          findsOneWidget,
        );
        expect(find.text(text), findsOneWidget);
        await press(t, 'Got it');
      }
      expect(find.text('5 of 5'), findsOneWidget);
    },
  );

  testWidgets(
    'Page turns uses saved passages and count without text or audio',
    (t) async {
      final audio = _Audio();
      await open(
        t,
        scans: true,
        audio: audio,
        text: (_) => throw StateError('Page turns must not need ayah text'),
      );
      await press(t, 'Page turns');
      await press(t, 'Choose passages');
      await chooseSurah(t, 2, 'baqarah');
      await press(t, 'Juz');
      await tap(t, find.byKey(const ValueKey('juz-30')));
      await press(t, 'Save');
      expect(find.textContaining('Al-Baqarah'), findsOneWidget);
      expect(find.textContaining('Juz 30'), findsOneWidget);
      expect(find.text('Choose page'), findsNothing);
      expect(find.text('Save for review'), findsNothing);
      expect(find.text('Next ayahs'), findsNothing);
      await tap(t, find.byTooltip('Decrease Questions'));
      expect(find.text('Listen'), findsNothing);
      expect(find.text('Look'), findsNothing);
      expect(find.byIcon(Icons.headphones_rounded), findsNothing);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('Start 4 questions').hitTestable(), findsOneWidget);
      await press(t, 'Start 4 questions');
      final prompts = round(t).prompts;
      expect(prompts, hasLength(4));
      for (final prompt in prompts) {
        expect(prompt.isPageTurn, isTrue);
        expect(prompt.surah == 2 || prompt.surah >= 78, isTrue);
        final first = PageAyahIndex.ayahsForPage(
          prompt.nextPage!,
          mushaf: mushaf,
        ).first;
        expect(prompt.next, (first.surah, first.ayah));
      }
      expect(round(t).audio, isNull);
      expect(round(t).verses, isEmpty);
      expect(audio.played, isEmpty);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Start 4 questions'), findsOneWidget);
      expect(find.text('Next ayahs'), findsNothing);
      expect(audio.closed, isFalse);
    },
  );

  testWidgets('switching from Listen to Page turns never creates audio', (
    t,
  ) async {
    // No audio factory is supplied, so an accidental player creation fails.
    await open(t, scans: true, saved: {2});
    await press(t, 'Listen');
    await press(t, 'Page turns');
    expect(find.text('Listen'), findsNothing);
    expect(find.text('Look'), findsNothing);
    expect(find.textContaining('Listen'), findsNothing);
    await press(t, 'Start 5 questions');
    expect(round(t).audio, isNull);
    await t.pageBack();
    await t.pumpAndSettle();
    await press(t, 'Mixed');
    expect(find.text('Listen to ayah'), findsOneWidget);
    expect(find.textContaining('Listen to one ayah'), findsOneWidget);
    await press(t, 'Read ayah');
    expect(find.textContaining('Read one ayah'), findsOneWidget);
  });

  testWidgets(
    'Mixed requires two questions and preserves recall length across mode changes',
    (t) async {
      await open(t, scans: true, saved: {2, 36});
      final modes = find.byKey(const ValueKey('practice-mode'));
      final modeTarget = t.getCenter(modes);
      await tap(t, find.byTooltip('Decrease Next ayahs'));
      await press(t, 'Page turns');
      // Even with the wider test font the selector stays under the finger.
      expect(t.getRect(modes).contains(modeTarget), isTrue);
      for (int i = 0; i < 4; i++) {
        await tap(t, find.byTooltip('Decrease Questions'));
      }
      expect(find.text('Start 1 question'), findsOneWidget);
      await press(t, 'Mixed');
      expect(find.textContaining('next 4 ayahs'), findsOneWidget);
      expect(find.text('Start 2 questions'), findsOneWidget);
      expect(
        t
            .widget<IconButton>(
              find.ancestor(
                of: find.byTooltip('Decrease Questions'),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await press(t, 'Start 2 questions');
      final prompts = round(t).prompts;
      expect(prompts, hasLength(2));
      expect(prompts.where((q) => q.isPageTurn), hasLength(1));
      expect(prompts.singleWhere((q) => !q.isPageTurn).following, 4);
    },
  );

  testWidgets(
    'a selection within one page offers an edit or a switch to Ayah recall',
    (t) async {
      await open(
        t,
        scans: true,
        saved: {112},
        size: const Size(320, 568),
        scale: 1.8,
      );
      for (final mode in ['Page turns', 'Mixed']) {
        await press(t, mode);
        expect(find.textContaining('No page turns'), findsOneWidget);
        expect(find.textContaining('Start '), findsNothing);
        expect(find.text('Questions'), findsNothing);
      }
      await press(t, 'Change passages');
      expect(find.byType(MemorisationPicker), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await press(t, 'Ayah recall');
      await press(t, 'Start 1 question');
      expect(round(t).prompts.single.isPageTurn, isFalse);
      expect(round(t).prompts.single.surah, 112);
    },
  );

  testWidgets(
    'a one-cue mixed selection recovers by reducing the recall length',
    (t) async {
      await open(t, scans: true, edition: 'indopak_tajweed', saved: {98});
      await press(t, 'Mixed');
      await tap(t, find.byTooltip('Increase Next ayahs'));
      await tap(t, find.byTooltip('Increase Next ayahs'));
      expect(find.textContaining('two different prompts'), findsOneWidget);
      expect(find.text('Questions'), findsNothing);
      await tap(t, find.byTooltip('Decrease Next ayahs'));
      await press(t, 'Start 2 questions');
      final prompts = round(t).prompts;
      expect(prompts.map((q) => q.surah).toSet(), {98});
      expect(prompts.singleWhere((q) => q.isPageTurn).start, 1);
      expect(prompts.singleWhere((q) => !q.isPageTurn).start, 2);
    },
  );

  testWidgets(
    'confirming Clear removes the saved mix, keeping the reader intact',
    (t) async {
      await open(t, saved: {2, 36});
      await tap(t, selection());
      await tap(t, find.byTooltip('Clear all'));
      expect((await MemorisationSelection.load()).surahs, {2, 36});
      await press(t, 'Clear');
      expect(find.text('Choose passages'), findsOneWidget);
      expect((await MemorisationSelection.load()).isEmpty, isTrue);
      expect(find.text('Start 5 questions'), findsNothing);
    },
  );

  test('invalid saved ids cannot escape the selected surahs or Juz', () async {
    const key = 'memorisation.selection.v1';
    SharedPreferences.setMockInitialValues({key: '{'});
    expect((await MemorisationSelection.load()).isEmpty, isTrue);
    SharedPreferences.setMockInitialValues({
      key: '{"surahs":[0,2,2,115,null],"juz":[-1,"5",30,31]}',
    });
    final selection = await MemorisationSelection.load();
    expect(selection.surahs, {2});
    expect(selection.juz, {30});
  });

  testWidgets(
    'a saved whole Quran loads each surah once even with overlapping picks',
    (t) async {
      final all = MemorisationSelection(
        surahs: {2, 36},
        juz: {for (int i = 1; i <= 30; i++) i},
      );
      expect(await all.save(), isTrue);
      final loaded = <int>[];
      await open(
        t,
        text: (s) {
          loaded.add(s);
          return fixture(s);
        },
      );
      expect(find.textContaining('6,236'), findsOneWidget);
      await press(t, 'Start 5 questions');
      expect(loaded, unorderedEquals([for (int n = 1; n <= 114; n++) n]));
      expect(round(t).prompts, hasLength(5));
    },
  );

  testWidgets(
    'short surahs limit counts and still allow a shorter continuation',
    (t) async {
      await open(t);
      await tap(t, selection());
      await chooseSurah(t, 112, '112');
      await press(t, 'Save');
      expect(find.text('Start 1 question'), findsOneWidget);
      await tap(t, find.byTooltip('Decrease Next ayahs'));
      expect(find.text('Start 2 questions'), findsOneWidget);
      await tap(t, find.byTooltip('Decrease Questions'));
      await press(t, 'Start 1 question');
      final prompt = round(t).prompts.single;
      expect(prompt.following, 2);
      expect(prompt.surah, 112);
      expect(prompt.last, lessThanOrEqualTo(4));
    },
  );

  testWidgets(
    'Look keeps the cue visible and retries exactly the missed prompt',
    (t) async {
      await open(t, saved: {67});
      await press(t, 'Start 5 questions');
      final quiz = round(t);
      final first = quiz.prompts.first;
      final verses = quiz.verses[first.surah]!;
      final text = verses[first.start]!;
      expect(find.text(text), findsOneWidget);
      expect(find.text(verses[first.start + 1]!), findsNothing);
      expect(find.text('Hide prompt'), findsNothing);
      expect(find.text('Listen again'), findsNothing);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('Show prompt'), findsNothing);
      expect(find.text(text), findsOneWidget);
      await press(t, 'Reveal ayahs');
      expect(find.text(verses[first.start + 1]!), findsOneWidget);
      await press(t, 'Try later');
      for (int i = 1; i < 5; i++) {
        expect(find.text(verses[quiz.prompts[i].start]!), findsOneWidget);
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
    'Listen replays only the cue on request and stops on early reveal and exit',
    (t) async {
      final audio = _Audio();
      await open(t, saved: {67}, audio: audio);
      await press(t, 'Listen');
      await press(t, 'Start 5 questions');
      final quiz = round(t);
      final first = (67, quiz.prompts.first.start);
      expect(audio.played, [first]);
      expect(find.textContaining('Al-Mulk'), findsNothing);
      expect(find.textContaining('Fixture'), findsNothing);
      expect(find.textContaining('67:'), findsNothing);
      await press(t, 'Listen again');
      expect(audio.played, [first, first]);
      expect(find.textContaining('Fixture'), findsNothing);
      audio.finish(interrupted: true);
      await t.pumpAndSettle();
      await press(t, 'Try again');
      expect(audio.played, [first, first, first]);
      audio.finish();
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(audio.played, [first, first, first]);
      expect(find.text('Try again'), findsNothing);
      expect(find.text('Listen again').hitTestable(), findsOneWidget);
      await press(t, 'Listen again');
      expect(audio.played, [first, first, first, first]);
      expect(audio.isPlaying, isTrue);
      expect(find.textContaining('Fixture'), findsNothing);
      await press(t, 'Reveal ayahs');
      expect(audio.stopped, isTrue);
      expect(audio.isPlaying, isFalse);
      expect(find.text('Listen again'), findsNothing);
      expect(find.text(quiz.verses[first.$1]![first.$2]!), findsOneWidget);
      await press(t, 'Got it');
      expect(audio.played.last, (67, quiz.prompts[1].start));
      expect(find.textContaining('Fixture'), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(audio.stopped, isTrue);
      expect(audio.closed, isTrue);
    },
  );

  testWidgets(
    'Listen hints and reveal stay available during loading and after failure',
    (t) async {
      final audio = _Audio();
      await open(t, saved: {67}, audio: audio);
      await press(t, 'Listen');
      await press(t, 'Start 5 questions');
      final quiz = round(t);
      for (final prompt in quiz.prompts.take(2)) {
        if (prompt == quiz.prompts.first) {
          audio.loading();
          await t.pumpAndSettle();
          expect(find.text('Loading recitation…'), findsOneWidget);
        } else {
          audio.finish(interrupted: true);
          await t.pumpAndSettle();
          expect(find.text('Interrupted'), findsOneWidget);
        }
        await press(t, 'Hint');
        expect(find.text('Juz 29 · Al-Mulk'), findsOneWidget);
        await tap(t, find.byTooltip('Close hint'));
        expect(find.textContaining('Fixture'), findsNothing);
        await press(t, 'Reveal ayahs');
        expect(audio.stopped, isTrue);
        expect(find.text(quiz.verses[67]![prompt.start]!), findsOneWidget);
        await press(t, 'Got it');
      }
      expect(audio.played, [
        for (final prompt in quiz.prompts.take(3)) (67, prompt.start),
      ]);
    },
  );

  testWidgets(
    'Listen and retries distinguish the same ayah number in different surahs',
    (t) async {
      final audio = _Audio();
      await open(t, saved: {108, 110, 112}, audio: audio);
      await press(t, 'Listen');
      await press(t, 'Start 3 questions');
      final quiz = round(t);
      expect(
        quiz.prompts.map((p) => p.surah),
        unorderedEquals([108, 110, 112]),
      );
      final missed = <(int, int)>[];
      for (final prompt in quiz.prompts) {
        final s = prompt.surah;
        expect(prompt.start, 1);
        expect(prompt.last, quranAyahCounts[s - 1]);
        expect(audio.played.last, (s, 1));
        expect(find.textContaining('Fixture'), findsNothing);
        expect(
          find.textContaining(surahNameFromNumber(s, mushaf)),
          findsNothing,
        );
        audio.finish();
        await t.pumpAndSettle();
        await press(t, 'Reveal ayahs');
        expect(find.text(quiz.verses[s]![1]!), findsOneWidget);
        if (s == 110) {
          await press(t, 'Got it');
        } else {
          missed.add((s, 1));
          await press(t, 'Try later');
        }
      }
      expect(audio.played, hasLength(3));
      await press(t, 'Retry 2 questions');
      for (int i = 0; i < 2; i++) {
        final s = audio.played.last.$1;
        expect(find.textContaining('Fixture'), findsNothing);
        audio.finish();
        await t.pumpAndSettle();
        await press(t, 'Reveal ayahs');
        expect(find.text(quiz.verses[s]![1]!), findsOneWidget);
        await press(t, 'Got it');
      }
      expect(audio.played.skip(3), unorderedEquals(missed));
      expect(find.text('2 of 2'), findsOneWidget);
    },
  );

  testWidgets(
    'context keeps the revealed question available even when a scan cannot open',
    (t) async {
      await open(t, saved: {2, 36}, scans: true);
      expect(find.text('Page turns'), findsOneWidget);
      await press(t, 'Start 5 questions');
      final questions = round(t).prompts;
      final first = questions.first;
      await press(t, 'Reveal ayahs');
      await t.scrollUntilVisible(
        find.text('Read in context'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await press(t, 'Read in context');
      final reader = t.widget<QuizContextPage>(find.byType(QuizContextPage));
      expect(
        (reader.mushaf, reader.surah, reader.ayah, reader.page),
        (
          mushaf,
          first.surah,
          first.start,
          PageAyahIndex.pageOfAyah(first.surah, first.start, mushaf: mushaf),
        ),
      );
      expect(find.textContaining('Pick Mushaf'), findsOneWidget);
      await press(t, 'Back to quiz');
      expect(round(t).prompts, same(questions));
      expect(find.textContaining('Question 1 of 5'), findsOneWidget);
      expect(find.text('Got it').hitTestable(), findsOneWidget);
      await press(t, 'Got it');
      expect(find.text('Question 2 of 5'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(PracticePage), findsOneWidget);
      expect(find.text('Start 5 questions'), findsOneWidget);
    },
  );

  testWidgets(
    'large text, narrow screen and rotation retain a long prompt and answers',
    (t) async {
      await open(
        t,
        saved: {67},
        size: const Size(320, 568),
        scale: 1.8,
        text: (s) => fixture(s).map((key, value) => MapEntry(key, value * 20)),
      );
      await press(t, 'Start 5 questions');
      final quiz = round(t);
      final text = quiz.verses[67]![quiz.prompts.first.start]!;
      expect(find.text(text), findsOneWidget);
      t.view.physicalSize = const Size(568, 320);
      await t.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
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
      saved: {67},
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
    await press(t, 'Edit selection');
    expect(find.byType(MemorisationPicker), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.byType(PracticeRound), findsNothing);
    await press(t, 'Start 5 questions');
    await press(t, 'Continue');
    final quiz = round(t);
    expect(quiz.prompts.map((p) => p.start), unorderedEquals([1, 2]));
  });

  testWidgets(
    'a missing answer never produces a partial quiz or starts audio',
    (t) async {
      final audio = _Audio();
      await open(
        t,
        saved: {2, 67},
        audio: audio,
        text: (s) => s == 67 ? (fixture(s)..remove(30)) : fixture(s),
      );
      await press(t, 'Listen');
      await press(t, 'Start 5 questions');
      expect(
        find.textContaining('Could not load these passages'),
        findsOneWidget,
      );
      expect(find.byType(PracticeRound), findsNothing);
      expect(audio.played, isEmpty);
    },
  );
}
