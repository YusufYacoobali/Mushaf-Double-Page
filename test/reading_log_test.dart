import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart' show quranAyahCounts;
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/pages/study_tools.dart';
import 'package:mushaf_two_page/progress/journey_store.dart';
import 'package:mushaf_two_page/progress/progress_page.dart';
import 'package:mushaf_two_page/progress/reading_log.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final day = DateTime.utc(2024, 2, 29);

  test('canonical ranges include both bounds and stop after the last ayah', () {
    final all = Passage(day, (1, 1), (114, 6));
    expect(all.length, 6236);
    expect(all.next, isNull);
    for (var s = 1; s < 114; s++) {
      final end = (s, quranAyahCounts[s - 1]);
      expect(Passage(day, end, end).next, (s + 1, 1));
      expect(Passage(day, end, (s + 1, 1)).length, 2);
    }
    for (final ref in [(0, 1), (1, 8), (2, 287), (3, 0), (114, 7), (115, 1)]) {
      expect(() => Passage(day, ref, ref), throwsFormatException);
    }
    expect(() => Passage(day, (2, 1), (1, 7)), throwsFormatException);
  });

  test(
    'overlaps, repeated readings, date corrections and exact removal',
    () async {
      final nextDay = DateTime.utc(2024, 3, 1);
      final leading = Passage(DateTime(2024, 2, 29, 23, 59), (1, 6), (2, 5));
      expect(leading.day, day);
      final trailing = Passage(nextDay, (2, 4), (2, 7));
      var log = await ReadingLog.load();
      log = await log.save(trailing);
      log = await log.save(leading);
      log = await log.save(leading);
      log = await log.save(Passage(day, (2, 3), (2, 4)));
      expect(log.latest(nextDay), same(trailing));
      expect(log.latest(day)!.next, (2, 5));
      expect(readingTotals(log.entries), (unique: 9, rereads: 11));
      log = await ReadingLog.load();
      expect(log.entries, hasLength(4));
      log = await log.save(null, replacing: log.entries[2]);
      log = await log.save(
        Passage(nextDay, (3, 4), (3, 5)),
        replacing: log.entries.last,
      );
      expect(readingTotals(log.entries), (unique: 11, rereads: 2));
      expect((await ReadingLog.load()).latest(nextDay)!.next, (3, 6));
      expect((await JourneyStore.load()).activeDays, 0);
    },
  );

  test('reject stale writes and preserve unreadable log data', () async {
    final stale = await ReadingLog.load();
    final entry = Passage(day, (1, 2), (1, 3));
    await stale.save(entry);
    await expectLater(stale.save(entry), throwsStateError);
    expect((await ReadingLog.load()).entries.length, 1);
    for (final value in [
      'bad',
      '{}',
      '[[2023,2,29,1,1,1,5]]',
      '[[2024,2,29,2,4,2,3]]',
      5,
    ]) {
      SharedPreferences.setMockInitialValues({ReadingLog.key: value});
      await expectLater(ReadingLog.load(), throwsFormatException);
      await JourneyStore.recordPages(4);
      expect(
        (await SharedPreferences.getInstance()).get(ReadingLog.key),
        value,
      );
      expect((await JourneyStore.load()).pagesOpened, 4);
    }
  });

  testWidgets(
    'explicit logging, day details, edit, remove and resume across a surah boundary',
    (tester) async {
      (int, int)? returned;
      await JourneyStore.recordPages(4);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open journey'),
                onPressed: () async {
                  returned = await Navigator.push<(int, int)>(
                    context,
                    MaterialPageRoute(builder: (_) => const ProgressPage()),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tap(tester, find.text('Open journey'));
      expect((await ReadingLog.load()).entries, isEmpty);
      await tap(tester, find.text('Log a passage'));
      await tap(tester, find.text('Cancel'));
      expect((await ReadingLog.load()).entries, isEmpty);
      await tap(tester, find.text('Log a passage'));
      await tap(tester, find.text('Save passage'));
      expect(find.text('Continue at Al-Fatiha 1:2'), findsOneWidget);
      final today = Passage.civilDate(DateTime.now());
      expect((await ReadingLog.load()).entries.single.day, today);
      await tap(
        tester,
        find.bySemanticsLabel(RegExp('Today, Passages logged')),
      );
      expect(find.text('Al-Fatiha 1:1'), findsOneWidget);
      await tap(tester, find.byTooltip('Edit Al-Fatiha 1:1'));
      await tap(tester, find.text('Through end of surah'));
      await tap(tester, find.text('Save passage'));
      expect(find.text('7 distinct ayahs'), findsOneWidget);
      await tap(tester, find.text('Log a passage'));
      await tap(tester, find.text('Save passage'));
      expect((await ReadingLog.load()).entries.last.first, (2, 1));
      await tap(tester, find.byTooltip('All logged passages'));
      await tap(tester, find.byTooltip('Edit Al-Baqarah 2:1'));
      await tap(tester, find.byTooltip('Remove passage'));
      await tap(tester, find.text('Cancel'));
      expect((await ReadingLog.load()).entries.length, 2);
      await tap(tester, find.byTooltip('Remove passage'));
      await tap(tester, find.text('Remove'));
      expect((await ReadingLog.load()).entries.length, 1);
      await tap(tester, find.text('Continue at Al-Baqarah 2:1'));
      expect(returned, (2, 1));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Back first cancels removal, then returns to the same day in history',
    (tester) async {
      final today = DateTime.now();
      await (await ReadingLog.load()).save(Passage(today, (2, 1), (2, 5)));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const ProgressPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('All logged passages'));
      await tap(tester, find.byTooltip('Edit Al-Baqarah 2:1–5'));
      await tap(tester, find.text('Last ayah'));
      await tap(
        tester,
        find.descendant(of: find.byType(Dialog), matching: find.text('7')),
      );
      await tap(tester, find.byTooltip('Remove passage'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Edit passage'), findsOneWidget);
      expect(find.text('7 ayahs'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('All logged passages'), findsOneWidget);
      expect(find.byTooltip('Edit Al-Baqarah 2:1–5'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect((await ReadingLog.load()).entries.single.last, (2, 5));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'long history builds visible rows and Back restores a scrolled entry',
    (tester) async {
      final today = DateTime.now();
      var log = await ReadingLog.load();
      for (int i = 1; i <= 75; i++) {
        log = await log.save(Passage(today, (2, i), (2, i)));
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const ProgressPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('All logged passages'));
      final edit = find.byTooltip('Edit Al-Baqarah 2:38');
      expect(edit, findsNothing);
      await tester.scrollUntilVisible(
        edit,
        300,
        scrollable: find.descendant(
          of: find.byType(BottomSheet),
          matching: find.byType(Scrollable),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, edit);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(edit.hitTestable(), findsOneWidget);
      expect((await ReadingLog.load()).entries, hasLength(75));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'rotation changes range layout without losing an unsaved endpoint',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const ProgressPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Log a passage'));
      await tap(tester, find.text('Through end of surah'));
      final first = find.text('From surah');
      final last = find.text('Through surah');
      expect(tester.getCenter(first).dy, lessThan(tester.getCenter(last).dy));
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(tester.getCenter(first).dx, lessThan(tester.getCenter(last).dx));
      expect(find.text('7 ayahs'), findsOneWidget);
      expect((await ReadingLog.load()).entries, isEmpty);
      await tap(tester, find.text('Save passage'));
      final row = (await ReadingLog.load()).entries.single;
      expect(row.first, (1, 1));
      expect(row.last, (1, 7));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('large text editor survives rotation and backdating', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final now = DateTime.now();
    final then = DateTime(now.year, now.month - 1, 10);
    await (await ReadingLog.load()).save(Passage(then, (2, 280), (2, 284)));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        home: const ProgressPage(),
        builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(
            ctx,
          ).copyWith(textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Previous month'));
    await tap(tester, find.bySemanticsLabel(RegExp(', Passages logged')));
    await tap(
      tester,
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('Log a passage'),
      ),
    );
    await tap(tester, find.text('Last ayah'));
    tester.view.physicalSize = const Size(568, 320);
    await tester.pumpAndSettle();
    await tap(tester, find.text('286'));
    await tap(tester, find.text('Save passage'));
    final last = (await ReadingLog.load()).entries.last;
    expect(last.day, Passage.civilDate(then));
    expect(last.first, (2, 285));
    expect(last.last, (2, 286));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Settings passes exact continuation and saved passage start to the reader',
    (tester) async {
      final today = DateTime.now();
      await (await ReadingLog.load()).save(Passage(today, (2, 285), (2, 286)));
      StudyTarget? returned;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: Builder(
            builder: (ctx) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  returned = await Navigator.push<StudyTarget>(
                    ctx,
                    MaterialPageRoute(builder: (_) => const Settings()),
                  );
                },
                child: const Text('Settings from reader'),
              ),
            ),
          ),
        ),
      );
      for (final resume in [true, false]) {
        await tap(tester, find.text('Settings from reader'));
        await tap(tester, find.text('Your Quran Journey'));
        if (resume) {
          await tap(tester, find.textContaining('Continue at'));
        } else {
          await tap(tester, find.byTooltip('All logged passages'));
          await tap(tester, find.text('Al-Baqarah 2:285–286'));
        }
        expect((returned!.surah, returned!.ayah), resume ? (3, 1) : (2, 285));
        expect(returned!.page, isNull);
        expect(returned!.through, isNull);
        expect(find.byType(Settings), findsNothing);
      }
    },
  );

  testWidgets(
    'range chooser allows different surahs, validates the end and opens the date picker',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const ProgressPage(),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Log a passage'));
      await tap(tester, find.byIcon(Icons.calendar_today_outlined).last);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tap(
        tester,
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('OK'),
        ),
      );
      await tap(tester, find.text('Through surah'));
      await tap(tester, find.text('Al-Baqarah').last);
      await tap(tester, find.text('Last ayah'));
      await tap(tester, find.text('4').last);
      expect(find.text('11 ayahs'), findsOneWidget);
      await tap(tester, find.text('Save passage'));
      final row = (await ReadingLog.load()).entries.single;
      expect(row.first, (1, 1));
      expect(row.last, (2, 4));
    },
  );
}
