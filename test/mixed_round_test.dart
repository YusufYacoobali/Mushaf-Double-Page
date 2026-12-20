import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/bridges/bridge_scan.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/practice/practice_round.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/practice/quiz_audio.dart';
import 'package:mushaf_two_page/practice/quiz_context_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/reader_highlight_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  late Directory directory;
  File scan(String edition, int file) =>
      File('${directory.path}/$edition/$file.webp');
  setUpAll(() async {
    directory = await Directory.systemTemp.createTemp('mixed-round');
    for (final id in [mushaf, 'indopak_tajweed']) {
      await PageAyahIndex.ensureLoaded(id);
      await AyahRectIndex.ensureLoaded(id);
      await scan(id, 4).parent.create();
    }
    await File('assets/mushaf/welcome_fatihah.png').copy(scan(mushaf, 4).path);
    await File('assets/mushaf/welcome_baqarah.png').copy(scan(mushaf, 5).path);
    await File(
      'assets/mushaf/madani_1441h_15_preview.webp',
    ).copy(scan(mushaf, 6).path);
    // Stand-ins for the file loader. Page references come from the edition map.
    await scan(mushaf, 6).copy(scan(mushaf, 607).path);
    for (final file in [6, 7]) {
      await File(
        'assets/mushaf/indopak_tajweed_preview.webp',
      ).copy(scan('indopak_tajweed', file).path);
    }
  });
  tearDownAll(() => directory.delete(recursive: true));
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
  });
  // Matching start numbers catch accidental reuse of a different surah's text.
  const prompts = [
    QuizPrompt(surah: 2, start: 2, following: 5),
    QuizPrompt(surah: 36, start: 2, following: 3),
    QuizPrompt(surah: 108, start: 2, following: 1),
  ];
  const names = {
    1: 'Al-Fatiha',
    2: 'Al-Baqarah',
    36: 'Ya-Sin',
    55: 'Ar-Rahman',
    108: 'Al-Kawthar',
    114: 'An-Nas',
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
    Set<int> contextPages = const {},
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
              onPressed: () => Navigator.push<void>(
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
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    final context = t.element(find.byType(Scaffold));
    await t.runAsync(() async {
      final pages = {
        ...contextPages,
        for (final turn in questions.where((q) => q.isPageTurn)) ...[
          turn.page!,
          turn.nextPage!,
        ],
      };
      for (final file in pages) {
        await precacheImage(FileImage(scan(edition, file)), context);
      }
    });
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

  testWidgets('Look adapts continuation length per question', (t) async {
    await open(t);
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
      await press(t, 'Got it');
    }
    expect(find.text('3 of 3'), findsOneWidget);
  });

  testWidgets(
    'browsing around an ayah preserves answer scroll, audio and reader position',
    (t) async {
      final audio = _Clip();
      await StorageManager.saveMushaf(mushaf);
      await StorageManager.saveCurrentPage(4);
      const highlight = SavedReaderHighlight(
        mushaf: mushaf,
        page: 4,
        surah: 1,
        ayah: 3,
      );
      await ReaderHighlightPreferences.save(highlight);

      await open(t, audio: audio, contextPages: {4, 5, 6});
      await press(t, 'Reveal ayahs');
      final read = find.text('Read in context');
      await t.scrollUntilVisible(
        read,
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      double offset() => Scrollable.of(t.element(read)).position.pixels;
      final before = offset();
      expect(before, greaterThan(0));
      await press(t, 'Read in context');
      final reader = t.widget<QuizContextPage>(find.byType(QuizContextPage));
      expect(
        (reader.mushaf, reader.surah, reader.ayah, reader.page),
        (mushaf, 2, 2, 5),
      );
      expect(find.text('Page 2'), findsOneWidget);
      final marked = find.byKey(const ValueKey('quiz-context-highlight'));
      expect(marked, findsOneWidget);
      await t.tap(find.byTooltip('Zoom in'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Fit page'), findsOneWidget);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.text('Page 3'), findsOneWidget);
      expect(find.byTooltip('Zoom in'), findsOneWidget);
      expect(marked, findsNothing);

      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(offset(), closeTo(before, 0.01));
      expect(find.textContaining('Question 1 of 3'), findsOneWidget);
      expect(find.text('Got it').hitTestable(), findsOneWidget);
      expect(audio.requests, [(2, 2)]);
      expect(audio.isPlaying, isFalse);
      expect(await StorageManager.getCurrentPage(), 4);
      expect(
        (await ReaderHighlightPreferences.load(mushaf))?.identity,
        highlight.identity,
      );
      await press(t, 'Got it');
      expect(audio.requests, [(2, 2), (36, 2)]);
    },
  );

  testWidgets(
    'context respects hidden highlights and the first and last Quran pages',
    (t) async {
      await StorageManager.saveAyahHighlightingEnabled(false);
      await open(
        t,
        questions: const [
          QuizPrompt(surah: 1, start: 1, following: 1),
          QuizPrompt(surah: 114, start: 1, following: 1),
        ],
        text: const {
          1: {1: 'A', 2: 'B'},
          114: {1: 'C', 2: 'D'},
        },
        contextPages: {4, 607},
      );

      IconButton arrow(String tooltip) => t.widget<IconButton>(
        find.byWidgetPredicate((w) => w is IconButton && w.tooltip == tooltip),
      );
      for (final page in [1, 604]) {
        await press(t, 'Reveal ayahs');
        await press(t, 'Read in context');
        expect(find.text('Page $page'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('quiz-context-highlight')),
          findsNothing,
        );
        expect(arrow('Previous page').onPressed == null, page == 1);
        expect(arrow('Next page').onPressed == null, page == 604);
        await press(t, 'Back to quiz');
        await press(t, 'Got it');
      }
      expect(find.text('2 of 2'), findsOneWidget);
    },
  );

  const firstTurn = QuizPrompt(surah: 1, start: 7, following: 1, page: 4);

  testWidgets(
    'Mixed Listen plays only ayah questions and keeps turn retries silent',
    (t) async {
      final audio = _Clip();
      await open(
        t,
        questions: [prompts.first, firstTurn, prompts[1]],
        audio: audio,
      );
      expect(audio.requests, [(2, 2)]);
      await press(t, 'Reveal ayahs');
      await press(t, 'Got it');

      void checkTurn() {
        expect(audio.isPlaying, isFalse);
        expect(find.text('Page turn'), findsOneWidget);
        expect(find.byType(BridgeScan), findsOneWidget);
        expect(find.byTooltip('Zoom page 1'), findsOneWidget);
        expect(find.byTooltip('Zoom page 2'), findsNothing);
        expect(find.bySemanticsLabel(RegExp('Al-Baqarah|2:1')), findsNothing);
        expect(find.text('Listen again'), findsNothing);
        expect(find.text('Reveal ayahs'), findsNothing);
        expect(find.text('Recite the opening from memory.'), findsOneWidget);
        expect(find.text('Read in context'), findsNothing);
      }

      checkTurn();
      expect(audio.requests, [(2, 2)]);
      await press(t, 'Reveal next page');
      expect(find.byType(BridgeScan), findsNWidgets(2));
      expect(find.byTooltip('Zoom page 2'), findsOneWidget);
      expect(find.text('Read in context'), findsOneWidget);
      expect(find.byType(SelectableText), findsNothing);
      await press(t, 'Try later');
      expect(audio.requests, [(2, 2), (36, 2)]);
      expect(find.text('Listen again'), findsOneWidget);
      await press(t, 'Reveal ayahs');
      await press(t, 'Got it');
      expect(find.text('2 of 3'), findsOneWidget);
      await press(t, 'Retry 1 question');
      checkTurn();
      await press(t, 'Reveal next page');
      await press(t, 'Read in context');
      final reader = t.widget<QuizContextPage>(find.byType(QuizContextPage));
      expect((reader.surah, reader.ayah, reader.page), (2, 1, 5));
      await press(t, 'Back to quiz');
      expect(find.text('Question 1 of 1'), findsOneWidget);
      expect(find.byType(BridgeScan), findsNWidgets(2));
      await press(t, 'Got it');
      expect(find.text('1 of 1'), findsOneWidget);
      expect(audio.requests, [(2, 2), (36, 2)]);
    },
  );

  testWidgets('starting with a turn waits for the first ayah before playing', (
    t,
  ) async {
    final audio = _Clip();
    await open(t, questions: [firstTurn, prompts.first], audio: audio);
    expect(audio.requests, isEmpty);
    await press(t, 'Reveal next page');
    expect(audio.requests, isEmpty);
    await press(t, 'Got it');
    expect(audio.requests, [(2, 2)]);
  });

  testWidgets('a split turn uses only scans and opens the continuation page', (
    t,
  ) async {
    const turn = QuizPrompt(
      surah: 2,
      start: 13,
      following: 1,
      page: 6,
      crossesPage: true,
    );
    await open(
      t,
      edition: 'indopak_tajweed',
      questions: const [turn],
      text: const {},
    );
    expect(find.text('Continue the ayah from memory.'), findsOneWidget);
    expect(find.text('Split ayah · 2:13'), findsOneWidget);
    expect(find.text('Continues 2:13'), findsNothing);
    await press(t, 'Reveal next page');
    expect(find.text('Continues 2:13'), findsOneWidget);
    expect(find.byType(SelectableText), findsNothing);
    final cue = find.byTooltip('Zoom page 6');
    final answer = find.byTooltip('Zoom page 7');
    expect(t.getCenter(cue).dy, lessThan(t.getCenter(answer).dy));
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(t.getCenter(answer).dx, lessThan(t.getCenter(cue).dx));
    final read = find.byTooltip('Read in context');
    expect(read.hitTestable(), findsOneWidget);
    await t.tap(read);
    await t.pumpAndSettle();
    final reader = t.widget<QuizContextPage>(find.byType(QuizContextPage));
    expect(
      (reader.mushaf, reader.surah, reader.ayah, reader.page),
      ('indopak_tajweed', 2, 13, 7),
    );
    expect(find.text('Page 7'), findsOneWidget);
    final marked = find.byKey(const ValueKey('quiz-context-highlight'));
    expect(marked, findsOneWidget);
    await t.tap(find.byTooltip('Previous page'));
    await t.pumpAndSettle();
    expect(find.text('Page 6'), findsOneWidget);
    expect(marked, findsOneWidget);
    t.view.physicalSize = const Size(390, 844);
    await t.pumpAndSettle();
    expect(find.text('Page 6'), findsOneWidget);
    await press(t, 'Back to quiz');
    expect(find.text('Continues 2:13'), findsOneWidget);
    expect(find.byType(BridgeScan), findsNWidgets(2));
    await press(t, 'Got it');
    expect(find.text('1 of 1'), findsOneWidget);
  });

  testWidgets(
    'a short screen with large type can reveal and grade a printed turn',
    (t) async {
      final platform = t.binding.platformDispatcher;
      platform.textScaleFactorTestValue = 2;
      addTearDown(platform.clearTextScaleFactorTestValue);
      await open(t, questions: const [firstTurn], text: const {});
      t.view.physicalSize = const Size(568, 280);
      await t.pumpAndSettle();
      await press(t, 'Reveal next page');
      expect(find.byType(BridgeScan), findsNWidgets(2));
      expect(find.text('Got it').hitTestable(), findsOneWidget);
      await press(t, 'Got it');
      expect(find.text('1 of 1'), findsOneWidget);
      expect(t.takeException(), isNull);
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
      expect(find.bySemanticsLabel(spoilers), findsNothing);
      await press(t, 'Hint');
      if (audio != null) expect(audio.isPlaying, isTrue);
      expect(find.text('Juz $juz · Ya-Sin'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('36:22|$opening|$rest')),
        findsNothing,
      );
      await press(t, second);
      audio?.finish();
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
