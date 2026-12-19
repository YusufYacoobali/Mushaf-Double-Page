import 'dart:async';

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
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  const groupKey = 'flutter.group_khatm_v1';
  final host = <String, Object>{};
  Completer<bool>? groupWrite;
  int writes = 0;

  // Keep the real in-memory preference cache so a delayed native failure can
  // be reproduced while disposing and re-opening the group tab.
  setUp(() {
    SharedPreferences.resetStatic();
    host.clear();
    groupWrite = null;
    writes = 0;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'getAll') return host;
      final arguments = call.arguments as Map;
      final key = arguments['key'] as String;
      if (call.method == 'setString') {
        if (key == groupKey) {
          writes++;
          if (groupWrite != null && !await groupWrite!.future) return false;
        }
        host[key] = arguments['value'] as String;
      } else if (call.method == 'remove') {
        host.remove(key);
      } else {
        throw UnsupportedError(call.method);
      }
      return true;
    });
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    SharedPreferences.resetStatic();
  });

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

  test(
    'group confirmations reject impossible counts and invalid readers',
    () async {
      final prefs = await SharedPreferences.getInstance();
      for (final value in [
        '{"readers":1,"madani":true,"checked":[]}',
        '{"readers":31,"madani":true,"checked":[30]}',
        '{"readers":8,"madani":false,"checked":[9]}',
        '{"readers":3,"madani":true,"checked":[1,"2"]}',
        'broken',
      ]) {
        await prefs.setString('group_khatm_v1', value);
        expect(await GroupPlan.load(), isNull);
      }
      const group = GroupPlan(portions: 4, madani: true);
      expect(() => group.toggle(0), throwsRangeError);
      expect(() => group.toggle(5), throwsRangeError);
    },
  );

  testWidgets(
    'a reopened group waits for a rejected write before reading progress',
    (tester) async {
      host[groupKey] = '{"readers":4,"madani":true,"checked":[1]}';
      groupWrite = Completer<bool>();
      await tester.pumpWidget(
        const MaterialApp(home: KhatmPage(mushaf: 'madani')),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Group'));
      await tap(tester, find.byTooltip('Confirm reader 2'));
      expect(writes, 1);
      await tap(tester, find.text('My plan'));
      await tester.tap(find.text('Group'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byTooltip('Undo reader 2 confirmation'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      groupWrite!.complete(false);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Undo reader 1 confirmation'), findsOneWidget);
      expect(find.byTooltip('Confirm reader 2'), findsOneWidget);
      expect((await GroupPlan.load())!.checked, {1});
      groupWrite = null;
      await tap(tester, find.byTooltip('Confirm reader 3'));
      expect((await GroupPlan.load())!.checked, {1, 3});
    },
  );

  testWidgets(
    'damaged group progress needs explicit replacement before new assignments',
    (tester) async {
      const broken = '{"readers":4,"madani":true,"checked":[1,5]}';
      host[groupKey] = broken;
      await tester.pumpWidget(
        const MaterialApp(home: KhatmPage(mushaf: 'indopak_tajweed')),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('Group'));
      expect(find.text('Copy all assignments'), findsNothing);
      expect(find.byTooltip('Confirm reader 1'), findsNothing);
      await tap(tester, find.text('New group reading'));
      await tap(tester, find.text('Keep group'));
      expect(host[groupKey], broken);
      expect(writes, 0);
      await tap(tester, find.text('New group reading'));
      await tap(tester, find.text('Start again'));
      expect(find.text('Copy all assignments'), findsOneWidget);
      expect(writes, 1);
      final group = (await GroupPlan.load())!;
      expect(group.portions, 10);
      expect(group.checked, isEmpty);
      expect(group.madani, isFalse);
    },
  );

  testWidgets(
    'group handoff keeps numbers and divisions, and needs explicit reset',
    (tester) async {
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
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      Future<void> open(String mushaf) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          MaterialApp(
            theme: AppPalette.emerald.toThemeData(),
            home: KhatmPage(mushaf: mushaf),
          ),
        );
        await tester.pumpAndSettle();
        await tap(tester, find.text('Group'));
      }

      await open('madani');
      await tap(tester, find.byTooltip('Confirm reader 2'));
      expect(copied, isNull);
      expect(find.byTooltip('One more reader'), findsNothing);
      tester.view.physicalSize = const Size(844, 390);
      await open('indopak_tajweed');
      expect(find.byTooltip('Undo reader 2 confirmation'), findsOneWidget);
      final beforeCopy = writes;
      await tap(tester, find.text('Copy remaining'));
      expect(writes, beforeCopy);
      expect(copied, contains('Madani divisions'));
      expect(copied, contains('Reader 1 · Juz 1–3'));
      expect(copied, contains('Reader 3 · Juz 7–9'));
      expect(copied, isNot(contains('Reader 2 ·')));
      expect(RegExp(r'Reader [0-9]+').allMatches(copied!).length, 9);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      await tap(tester, find.text('New group reading'));
      await tap(tester, find.text('Keep group'));
      expect((await GroupPlan.load())!.checked, {2});
      await tap(tester, find.text('New group reading'));
      await tap(tester, find.text('Start again'));
      expect((await GroupPlan.load())!.checked, isEmpty);
      expect((await GroupPlan.load())!.madani, isFalse);
      expect(await KhatmPlan.load(), isNull);
    },
  );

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
      await tap(tester, find.byTooltip('Confirm reader 1'));
      expect(find.text('Copy remaining'), findsOneWidget);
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

  testWidgets(
    'a long day keeps the next quarter reachable after rotation and undo',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const KhatmPage(mushaf: 'madani'),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('7 days'));
      await tap(t, find.text('Start plan'));
      for (var i = 0; i < 10; i++) {
        final mark = find.byTooltip(
          'Mark Juz ${i ~/ 4 + 1} · Part ${i % 4 + 1} as read',
        );
        expect(mark.hitTestable(), findsOneWidget);
        await t.tap(mark);
        await t.pumpAndSettle();
        if (i == 5) {
          t.view.physicalSize = const Size(844, 390);
          await t.pumpAndSettle();
        }
      }
      expect((await KhatmPlan.load())!.read, 10);
      expect(find.text('Juz 1 · Part 1'), findsNothing);
      await tap(t, find.text('Show 10 completed parts'));
      expect(find.text('Juz 1 · Part 1'), findsOneWidget);
      await tap(t, find.text('Hide earlier parts'));
      await tap(t, find.text('Show 10 completed parts'));
      await tap(t, find.byTooltip('Mark Juz 3 · Part 3 as read'));
      expect(
        find.byTooltip('Mark Juz 3 · Part 4 as read').hitTestable(),
        findsOneWidget,
      );
      await tap(t, find.byTooltip('Undo last checkmark'));
      await tap(t, find.byTooltip('Undo last checkmark'));
      expect(find.text('Show 9 completed parts'), findsOneWidget);
      expect(
        find.byTooltip('Mark Juz 3 · Part 2 as read').hitTestable(),
        findsOneWidget,
      );
      expect((await KhatmPlan.load())!.read, 9);
    },
  );

  testWidgets(
    'copying one assignment fixes all its ranges until a confirmed reset',
    (t) async {
      String? copied;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = call.arguments['text'] as String;
          }
          return null;
        },
      );
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      Future<void> open(String mushaf) async {
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(
          MaterialApp(
            theme: AppPalette.emerald.toThemeData(),
            home: KhatmPage(mushaf: mushaf),
          ),
        );
        await t.pumpAndSettle();
        await tap(t, find.text('Group'));
      }

      await open('madani');
      await tap(t, find.byTooltip('One more reader'));
      await tap(t, find.byTooltip('Copy reader 2 assignment'));
      final initial = (await GroupPlan.load())!;
      expect(copied, contains('11 readers'));
      expect(initial.assigned, isTrue);
      expect(initial.checked, isEmpty);
      t.view.physicalSize = const Size(844, 390);
      await open('indopak_tajweed');
      expect(find.byTooltip('One more reader'), findsNothing);
      await tap(t, find.byTooltip('Confirm reader 2'));
      await tap(t, find.text('Remaining (10)'));
      expect(find.byTooltip('Undo reader 2 confirmation'), findsNothing);
      await tap(t, find.text('Pin my reading'));
      await tap(
        t,
        find.descendant(
          of: find.byType(PopupMenuItem<int>),
          matching: find.textContaining('Reader 2 ·'),
        ),
      );
      expect(find.text('My reading · Confirmed'), findsOneWidget);
      await tap(t, find.byTooltip('Undo reader 2 confirmation'));
      await open('madani');
      expect(find.text('Open my reading'), findsOneWidget);
      await tap(t, find.text('My reading · 2'));
      await tap(t, find.text('Unpin my reading'));
      expect(find.byTooltip('One more reader'), findsNothing);
      expect((await GroupPlan.load())!.portion(2), initial.portion(2));
      await tap(t, find.text('New group reading'));
      await tap(t, find.text('Start again'));
      expect(find.byTooltip('One more reader'), findsOneWidget);
      expect((await GroupPlan.load())!.assigned, isFalse);
    },
  );
}
