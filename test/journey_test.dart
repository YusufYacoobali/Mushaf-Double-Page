import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mushaf_two_page/progress/journey_store.dart';
import 'package:mushaf_two_page/progress/journey_tracking.dart';
import 'package:mushaf_two_page/progress/reading_progress_store.dart';
import 'package:mushaf_two_page/progress/progress_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test('unreadable totals survive background activity unchanged', () async {
    for (final value in [
      'bad',
      '[]',
      '{"days":"broken"}',
      '{"pages":"one"}',
      3,
    ]) {
      SharedPreferences.setMockInitialValues({JourneyStore.storageKey: value});
      await JourneyStore.recordPages(1);
      await JourneyStore.recordTime(app: 12);
      expect(await ReadingProgressStore.recordReadingActivity(), isNull);
      await expectLater(JourneyStore.load(), throwsFormatException);
      expect(
        (await SharedPreferences.getInstance()).get(JourneyStore.storageKey),
        value,
      );
    }
  });

  testWidgets('an unreadable Journey offers retry without resetting history', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({JourneyStore.storageKey: 'broken'});
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const ProgressPage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(JourneyStore.storageKey), 'broken');
    await prefs.setString(JourneyStore.storageKey, '{"pages":87}');
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('87'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets(
    'the current calendar follows midnight and resume without moving a past month',
    (tester) async {
      var now = DateTime(2026, 12, 31, 23, 59, 30);
      await JourneyStore.recordDay(now: now);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: ProgressPage(now: () => now),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      now = DateTime(2027, 1, 1);
      await tester.pump(const Duration(seconds: 30));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      now = DateTime(2027, 2, 1);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await tester.ensureVisible(find.text('Today'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('February 2027'), findsOneWidget);
    },
  );

  test('calendar uses exact civil days and rejects rollover dates', () async {
    SharedPreferences.setMockInitialValues({
      JourneyStore.storageKey: jsonEncode({
        'days': [
          '2023-2-29',
          '2024-02-29',
          '2024-2-29',
          '2024-3-1',
          'bad',
          null,
        ],
      }),
    });
    final stats = await JourneyStore.load();
    expect(stats.activeDays, 2);
    expect(stats.activityDates, {
      DateTime.utc(2024, 2, 29),
      DateTime.utc(2024, 3, 1),
    });
  });
  testWidgets(
    'month history survives rotation without deriving dates from streaks',
    (tester) async {
      final now = DateTime.now();
      final previous = DateTime(now.year, now.month - 1);
      SharedPreferences.setMockInitialValues({'reading_streak': 27});
      await JourneyStore.recordDay(
        now: DateTime(previous.year, previous.month, 2),
      );
      await JourneyStore.recordDay(
        now: DateTime(previous.year, previous.month, 23),
      );
      await JourneyStore.recordDay(now: now);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.8)),
            child: child!,
          ),
          home: const ProgressPage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 active day'), findsOneWidget);
      IconButton button(String label) => tester.widget(
        find.widgetWithIcon(
          IconButton,
          label == 'Next month'
              ? Icons.chevron_right_rounded
              : Icons.chevron_left_rounded,
        ),
      );
      expect(button('Next month').onPressed, isNull);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('2 active days'), findsOneWidget);
      expect(button('Previous month').onPressed, isNull);
      expect(
        find.bySemanticsLabel(RegExp('Active dates, 2, 23')),
        findsOneWidget,
      );
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(find.text('2 active days'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('1 active day'), findsOneWidget);
      await tester.tap(find.byTooltip('About these numbers'));
      await tester.pumpAndSettle();
      expect(find.textContaining('90%'), findsOneWidget);
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  test('concurrent activity persists every event and distinct reach', () async {
    await Future.wait([
      for (var i = 0; i < 25; i++) JourneyStore.recordPages(2),
      for (var i = 0; i < 10; i++) JourneyStore.recordListen('112:1'),
      JourneyStore.recordListen('113:1'),
      JourneyStore.recordTranslation(),
      JourneyStore.recordTime(reading: 60, listening: 90),
      JourneyStore.recordDay(now: DateTime(2026, 9, 14), streak: 4),
      JourneyStore.recordDay(now: DateTime(2026, 9, 14), streak: 4),
      JourneyStore.recordDay(now: DateTime(2026, 9, 17), streak: 1),
    ]);
    final stats = await JourneyStore.load();
    expect(stats.pagesOpened, 50);
    expect(stats.ayahsListened, 11);
    expect(stats.uniqueAyahs, 2);
    expect(stats.surahsListened, 2);
    expect(stats.translationsRead, 1);
    expect(stats.activeDays, 2);
    expect(stats.bestStreak, 4);
    expect(stats.readingSeconds, 60);
    expect(stats.listeningSeconds, 90);
    expect(stats.since, isNotNull);
  });
  test(
    'old streak is retained as best without inventing historical totals',
    () async {
      SharedPreferences.setMockInitialValues({
        'reading_streak': 9,
        'reading_last_active': '2026-9-10',
      });
      final current = await ReadingProgressStore.load(
        now: DateTime(2026, 9, 14),
      );
      final stats = await JourneyStore.load();
      expect(current.streak, 0);
      expect(stats.bestStreak, 9);
      expect(stats.pagesOpened, 0);
      expect(stats.activeDays, 0);
      expect(stats.since, isNull);
      await ReadingProgressStore.recordReadingActivity(
        now: DateTime(2026, 9, 14),
      );
      expect((await JourneyStore.load()).bestStreak, 9);
    },
  );
  test(
    'rotation and rebuilds do not inflate visits; returning to a page counts',
    () {
      final tracker = PageVisitTracker();
      expect(tracker.show(['madani:1']), 1);
      expect(tracker.show(['madani:1']), 0);
      expect(tracker.show(['madani:1', 'madani:2']), 1);
      expect(tracker.show(['madani:2']), 0);
      expect(tracker.show(['madani:3']), 1);
      expect(tracker.show(['madani:2']), 1);
      expect(tracker.show(['indopak:2']), 1);
    },
  );
  test(
    'listens count actual playback, repeats and time but reject seeks and pauses',
    () {
      final listens = <String>[];
      var seconds = 0;
      final tracker = ListeningTracker(
        onListen: listens.add,
        onSeconds: (s) => seconds += s,
      );
      void sample(int ms, {bool playing = true, String id = 'a'}) =>
          tracker.sample(
            occurrence: id,
            verse: '112:1',
            position: Duration(milliseconds: ms),
            duration: const Duration(seconds: 10),
            playing: playing,
          );
      sample(0);
      sample(9500); // A seek is not nine seconds of listening.
      expect(listens, isEmpty);
      sample(0);
      for (var i = 1; i <= 5; i++) {
        sample(i * 1000);
      }
      sample(5000, playing: false);
      sample(5000, playing: false);
      sample(5000);
      for (var i = 6; i <= 10; i++) {
        sample(i * 1000);
      }
      expect(listens, ['112:1']);
      sample(
        10000,
      ); // Duplicate position/completion does not duplicate the listen.
      sample(0, id: 'b'); // Same-ayah loop is a distinct logical occurrence.
      for (var i = 1; i <= 10; i++) {
        sample(i * 1000, id: 'b');
      }
      sample(0, id: 'c'); // Next occurrence.
      sample(1000, id: 'c');
      tracker.reset();
      expect(listens, ['112:1', '112:1']);
      expect(seconds, 21);
    },
  );
  test(
    'recovery rewinds do not duplicate listens and introductions only add time',
    () {
      final listens = <String>[];
      var seconds = 0;
      final tracker = ListeningTracker(
        onListen: listens.add,
        onSeconds: (s) => seconds += s,
      );
      void play(String occurrence, {bool intro = false}) {
        for (var second = 0; second <= 10; second++) {
          tracker.sample(
            occurrence: occurrence,
            verse: '112:1',
            position: Duration(seconds: second),
            duration: const Duration(seconds: 10),
            playing: true,
            countVerse: !intro,
          );
        }
      }

      play('a');
      play('a'); // Same logical occurrence, e.g. decoder recovery.
      expect(listens, ['112:1']);
      play('intro', intro: true);
      tracker.flush();
      expect(listens, ['112:1']);
      expect(seconds, 30);
      play('b');
      expect(listens, ['112:1', '112:1']);
    },
  );
  testWidgets(
    'translation exposure excludes offscreen text and deduplicates a visit',
    (tester) async {
      final seen = <String>{};
      final scroll = ScrollController();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 1200),
                  TranslationExposure(
                    verse: '2:7',
                    seen: seen,
                    child: const SizedBox(
                      height: 80,
                      child: Text('Translation'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 3));
      expect((await JourneyStore.load()).translationsRead, 0);
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect((await JourneyStore.load()).translationsRead, 0);
      await tester.pump(const Duration(seconds: 1));
      expect((await JourneyStore.load()).translationsRead, 1);
      await tester.pump(const Duration(seconds: 5));
      expect((await JourneyStore.load()).translationsRead, 1);
      await tester.pumpWidget(const SizedBox.shrink());
      scroll.dispose();
    },
  );
  testWidgets('reader time excludes covered routes and flushes on disposal', (
    tester,
  ) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(
          body: ReaderActivity(pages: ['madani:1'], child: Text('Reader')),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 5));
    navigator.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('Settings')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 20));
    var stats = await JourneyStore.load();
    expect(stats.readingSeconds, 5);
    expect(stats.pagesOpened, 1);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpWidget(const SizedBox.shrink());
    stats = await JourneyStore.load();
    expect(stats.readingSeconds, inInclusiveRange(8, 9));
    expect(stats.pagesOpened, 1);
  });

  for (final size in [
    const Size(390, 844),
    const Size(844, 390),
    const Size(320, 568),
  ]) {
    for (final dark in [false, true]) {
      testWidgets('Journey stats layout fits $size dark=$dark', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final today = DateTime.now();
        SharedPreferences.setMockInitialValues({
          'reading_streak': 7,
          'reading_last_active': '${today.year}-${today.month}-${today.day}',
          JourneyStore.storageKey: jsonEncode({
            'pages': 1284,
            'listens': 368,
            'translations': 142,
            'readingSeconds': 18060,
            'appSeconds': 23000,
            'listeningSeconds': 9040,
            'days': List.generate(24, (i) => '$i'),
            'surahs': ['1', '2', '3', '4', '5'],
            'ayahs': List.generate(186, (i) => '2:$i'),
            'bestStreak': 12,
            'since': '2026-08-22',
          }),
        });
        await tester.runAsync(() async {
          await (FontLoader('Inter')..addFont(
                rootBundle.load(
                  'assets/fonts/Inter-VariableFont_opsz,wght.ttf',
                ),
              ))
              .load();
          await (FontLoader('MaterialIcons')
                ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
              .load();
        });
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: (dark ? AppPalette.blackDark : AppPalette.emerald)
                .toThemeData(),
            home: RepaintBoundary(key: key, child: const ProgressPage()),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Your Quran Journey'), findsOneWidget);
        expect(find.text('Current streak'), findsOneWidget);
        expect(find.text('Best streak'), findsOneWidget);
        expect(find.text('1,284'), findsOneWidget);
        expect(tester.takeException(), isNull);
        if (const bool.fromEnvironment('READER_PREVIEWS')) {
          await tester.runAsync(() async {
            final image =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final file = File(
              'build/reader-previews/journey-${size.width.toInt()}-${dark ? 'dark' : 'ivory'}.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(data!.buffer.asUint8List());
            image.dispose();
          });
        }
        await tester.ensureVisible(find.text('Total app time'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
