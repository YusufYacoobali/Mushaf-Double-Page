import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/quran_audio.dart' show quranAyahCounts;
import 'package:mushaf_two_page/plan/khatm_page.dart';
import 'package:mushaf_two_page/plan/khatm_plan.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final verses = [
    for (var s = 1; s <= quranAyahCounts.length; s++)
      for (var a = 1; a <= quranAyahCounts[s - 1]; a++) (s, a),
  ];

  for (final madani in [true, false]) {
    test('groups of 2 to 30 cover every ayah exactly once, Madani=$madani', () {
      for (int readers = 2; readers <= 30; readers++) {
        final split = KhatmDivision(portions: readers, madani: madani);
        var offset = 0;
        final lengths = <int>{};
        for (int i = 1; i <= readers; i++) {
          final range = split.portion(i);
          expect(range.first, verses[offset]);
          offset = verses.indexOf(range.last, offset) + 1;
          expect(offset, greaterThan(0));
          lengths.add(split.boundary(i) - split.boundary(i - 1));
        }
        expect(offset, 6236);
        expect(lengths.every((n) => (n - 120 / readers).abs() < 1), isTrue);
      }
    });

    test(
      'all quarter bounds are contiguous and work in every edition, Madani=$madani',
      () async {
        await PageAyahIndex.load();
        var plan = KhatmPlan(days: 120, madani: madani);
        var offset = 0;
        while (!plan.complete) {
          final range = plan.range(plan.dayStart, plan.dayEnd);
          expect(range.first, verses[offset]);
          offset = verses.indexOf(range.last, offset) + 1;
          expect(offset, greaterThan(0));
          for (final (surah, ayah) in [range.first, range.last]) {
            for (final edition in MushafEdition.all) {
              expect(
                PageAyahIndex.pageOfAyah(surah, ayah, mushaf: edition.id),
                isNotNull,
              );
            }
          }
          plan = plan.markRead();
        }
        expect(offset, 6236);
      },
    );

    test(
      'each duration is balanced and includes every quarter once, Madani=$madani',
      () {
        for (final days in [7, 15, 29, 30, 60, 120]) {
          var plan = KhatmPlan(days: days, madani: madani);
          var start = 0;
          for (int day = 1; day <= days; day++) {
            expect(plan.day, day);
            expect(plan.dayStart, start);
            final length = plan.dayEnd - start;
            expect(length, closeTo(KhatmDivision.quarters / days, 1));
            final firstNext = plan.markRead(wholeDay: true);
            start = plan.dayEnd;
            for (var i = 0; i < length; i++) {
              expect(plan.day, day);
              plan = plan.markRead();
            }
            expect(plan.read, firstNext.read);
          }
          expect(plan.complete, isTrue);
          expect(plan.read, 120);
          expect(plan.markRead(), same(plan));
        }
      },
    );
  }

  test('undo remembers partial days after closing the app', () async {
    var plan = const KhatmPlan(days: 30, madani: false);
    plan = plan.markRead().markRead(wholeDay: true);
    expect(await KhatmPlan.save(plan), isTrue);
    final previous = (await KhatmPlan.load())!.undo();
    expect(previous.day, 1);
    expect(previous.range(previous.read, previous.dayEnd).first, (2, 47));
    expect(previous.undo().read, 0);
    expect(await KhatmPage.summary(), 'Day 2 of 30 · Juz 2');
    expect(await KhatmPlan.save(null), isTrue);
    expect(await KhatmPlan.load(), isNull);
  });

  test('corrupt stored ranges never imply completion', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final data in [
      'not JSON',
      '{"days":0,"madani":true,"read":[]}',
      '{"days":30,"madani":true,"read":[120]}',
      '{"days":30,"madani":true,"read":[4,3]}',
      '{"days":30,"madani":false,"read":[0]}',
    ]) {
      await prefs.setString('khatm_plan_v1', data);
      expect(await KhatmPlan.load(), isNull);
    }
  });

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('group ranges copy and open independently of a personal plan', (
    tester,
  ) async {
    const personal = KhatmPlan(days: 30, madani: false);
    await KhatmPlan.save(personal.markRead());
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = call.arguments['text'] as String;
        }
        return null;
      },
    );
    ReadingRange? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Open'),
              onPressed: () async {
                result = await Navigator.push<ReadingRange>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const KhatmPage(mushaf: 'madani_1441h_15'),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tap(tester, find.text('Open'));
    await tap(tester, find.text('Group'));
    expect(find.byTooltip('Undo last checkmark'), findsNothing);
    await tap(tester, find.byTooltip('One more reader'));
    expect(find.text('11 readers'), findsOneWidget);
    await tap(tester, find.byTooltip('One fewer reader'));
    await tap(tester, find.text('Copy all assignments'));
    expect(copied, contains('Madani divisions'));
    expect(copied, contains('Reader 1 · Juz 1–3'));
    expect(copied, contains('1:1 to Aal-E-Imran 3:92'));
    expect(copied, endsWith('114:6'));
    expect(copied, isNot(contains('page')));
    expect(RegExp(r'Reader [0-9]+').allMatches(copied!).length, 10);
    await tap(tester, find.byTooltip('Copy reader 2 assignment'));
    expect(copied, contains('Reader 2 · Juz 4–6'));
    expect(copied, isNot(contains('Reader 1')));
    expect(copied, contains('3:93 to Al-Maidah 5:81'));
    await tap(tester, find.text('Reader 2 · Juz 4–6'));
    expect(result, (first: (3, 93), last: (5, 81)));
    final saved = (await KhatmPlan.load())!;
    expect(saved.madani, isFalse);
    expect(saved.read, 1);
    expect(saved.days, 30);
  });

  testWidgets(
    'resumes the next unread quarter across editions without auto-completing',
    (tester) async {
      ReadingRange? result;
      var mushaf = 'indopak_tajweed';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                child: const Text('Open'),
                onPressed: () async {
                  result = await Navigator.push<ReadingRange>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => KhatmPage(mushaf: mushaf),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Start plan'));
      await tap(tester, find.byTooltip('Mark Juz 1 · Part 1 as read'));
      await tap(tester, find.text('Mark day as read'));
      expect(find.text('DAY 2 OF 30'), findsOneWidget);
      await tap(tester, find.byTooltip('Undo last checkmark'));
      await tap(tester, find.text('Read from 2:47'));
      expect(result, (first: (2, 47), last: (2, 141)));
      mushaf = 'madani_1441h_15';
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Juz 1 · Part 3'));
      expect(result, (first: (2, 79), last: (2, 109)));
      expect((await KhatmPlan.load())!.read, 1);
      await tap(tester, find.text('Open'));
      await tap(tester, find.text('Reset plan'));
      await tap(tester, find.text('Keep plan'));
      expect((await KhatmPlan.load())!.read, 1);
      await tap(tester, find.text('Reset plan'));
      await tap(tester, find.text('Clear plan'));
      expect(await KhatmPlan.load(), isNull);
      expect(find.text('Start plan'), findsOneWidget);
    },
  );

  testWidgets('finish includes An-Nas and the last day can be restored', (
    tester,
  ) async {
    var plan = const KhatmPlan(days: 30, madani: true);
    for (var i = 0; i < 29; i++) {
      plan = plan.markRead(wholeDay: true);
    }
    await KhatmPlan.save(plan);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        home: const KhatmPage(mushaf: 'madani'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('114:6'), findsWidgets);
    await tap(tester, find.text('Mark day as read'));
    expect(find.text('Khatm complete'), findsOneWidget);
    expect(await KhatmPage.summary(), contains('Complete'));
    await tap(tester, find.byTooltip('Undo last checkmark'));
    expect(find.text('Read from 78:1'), findsOneWidget);
  });

  testWidgets(
    'large text on small phones and changing orientation keep a plan intact',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(1.9)),
            child: child!,
          ),
          home: const KhatmPage(mushaf: 'madani'),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Group'));
      await tap(tester, find.byTooltip('One fewer reader'));
      expect(find.text('9 readers'), findsOneWidget);
      await tap(tester, find.text('My plan'));
      await tap(tester, find.text('29 days'));
      await tap(tester, find.text('Start plan'));
      expect(find.text('DAY 1 OF 29'), findsOneWidget);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Mark day as read'));
      expect(find.text('DAY 2 OF 29'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
