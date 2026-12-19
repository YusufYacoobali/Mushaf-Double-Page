import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/plan/khatm_checkpoint.dart';
import 'package:mushaf_two_page/plan/khatm_page.dart';
import 'package:mushaf_two_page/plan/khatm_plan.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const first = KhatmPlan(days: 30, madani: true);
  setUp(() => SharedPreferences.setMockInitialValues({}));
  test(
    'exact ayah checkpoints cover surah transitions, days, and final undo',
    () async {
      final afterOpening = first.markThrough((1, 7));
      expect(afterOpening.remaining!.first, (2, 1));
      expect(afterOpening.read, 0);
      expect(afterOpening.undo().remaining!.first, (1, 1));
      final partial = afterOpening.markThrough((2, 60));
      expect(partial.remaining!.first, (2, 61));
      expect(partial.remainingToday, 81);
      expect(partial.remainingPart, 14);
      expect(partial.read, 1);
      expect(partial.canMark((2, 142)), isFalse);
      expect(partial.canMark((2, 60)), isFalse);
      expect(partial.canMark((1, 8)), isFalse);
      expect(partial.markRead().remaining!.first, (2, 75));
      final second = partial.markThrough((2, 141));
      expect(second.day, 2);
      expect(second.remaining!.first, (2, 142));
      await KhatmPlan.save(second);
      expect((await KhatmPlan.load())!.undo().remaining!.first, (2, 61));
      var last = const KhatmPlan(days: 7, madani: false);
      while (last.day < last.days) {
        last = last.markRead(wholeDay: true);
      }
      final complete = last.markThrough((114, 5)).markThrough((114, 6));
      expect(complete.complete, isTrue);
      expect(complete.readAyahs, 6236);
      expect(complete.undo().remaining!.first, (114, 6));
      expect(complete.undo().remainingToday, 1);
      expect(complete.canMark((114, 6)), isFalse);
    },
  );

  test(
    'legacy checkpoints stay undoable and stale writes never replace progress',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'khatm_plan_v1',
        '{"days":30,"madani":true,"read":[1,4]}',
      );
      final previous = (await KhatmPlan.load())!;
      expect(previous.undo().remaining!.first, (2, 44));
      final a = KhatmPlan.replace(previous, previous.markThrough((2, 150)));
      final b = KhatmPlan.replace(previous, previous.undo());
      await expectLater(b, throwsA(isA<StalePlan>()));
      expect(await a, isTrue);
      final changed = (await KhatmPlan.load())!;
      expect(changed.remaining!.first, (2, 151));
      expect(changed.undo().undo().remaining!.first, (2, 44));
      await KhatmPlan.save(changed);
      await expectLater(
        KhatmPlan.replace(changed, null),
        throwsA(isA<StalePlan>()),
      );
    },
  );
  test('malformed records never count impossible amounts', () async {
    final prefs = await SharedPreferences.getInstance();
    for (final data in ['[0]', '[149]', '[4,3]', '[7,7]', '[6236]', '["1"]']) {
      await prefs.setString(
        'khatm_plan_v1',
        '{"days":30,"madani":true,"through":$data}',
      );
      await expectLater(
        KhatmPlan.load(throwOnInvalid: true),
        throwsFormatException,
      );
    }
  });

  test('repair cannot erase another session’s replacement plan', () async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('khatm_plan_v1', '{');
    await expectLater(
      KhatmPlan.load(throwOnInvalid: true),
      throwsFormatException,
    );
    await KhatmPlan.save(first.markRead());
    await expectLater(KhatmPlan.clearUnreadable(), throwsA(isA<StalePlan>()));
    expect((await KhatmPlan.load())!.readAyahs, 50);
  });

  test('every day and part hand off to the next verse in both conventions', () {
    for (final madani in [false, true]) {
      for (final days in [7, 15, 29, 30, 60, 120]) {
        var plan = KhatmPlan(days: days, madani: madani);
        for (var q = 0; q < 120; q++) {
          final part = plan.range(q, q + 1);
          expect(plan.remaining!.first, part.first);
          expect(plan.remainingPart, ayahsIn(part));
          expect(plan.remainingToday, ayahsIn(plan.remaining!));
          final partial = plan.markThrough(part.first);
          expect(partial.readAyahs, plan.readAyahs + 1);
          expect(partial.undo().remaining, plan.remaining);
          plan = plan.markThrough(part.last);
          expect(plan.read, q + 1);
        }
        expect(plan.complete, isTrue);
        expect(plan.remaining, isNull);
        expect(plan.readAyahs, 6236);
      }
    }
  });

  test(
    'my group pin survives checkmarks without changing other assignments',
    () async {
      await const GroupPlan(portions: 11, madani: true).pin(6).toggle(3).save();
      final group = (await GroupPlan.load())!;
      expect(group.mine, 6);
      expect(group.checked, {3});
      expect(group.pin(null).mine, isNull);
      expect(() => group.pin(12), throwsRangeError);
    },
  );

  Future<void> press(WidgetTester t, Finder finder) async {
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets(
    'reader shortcut confirms inclusive bounds and refuses stale or past verses',
    (t) async {
      await KhatmPlan.save(first.markRead());
      await t.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                KhatmCheckpoint(verse: (2, 60)),
                KhatmCheckpoint(verse: (2, 142)),
                KhatmCheckpoint(verse: (2, 43)),
              ],
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(find.textContaining('Mark read through'), findsOneWidget);
      await press(t, find.text('Mark read through 2:60'));
      expect(find.textContaining('from 2:44 through 2:60'), findsOneWidget);
      expect(find.textContaining('Resume at 2:61'), findsOneWidget);
      expect(find.textContaining('81 ayahs left today'), findsOneWidget);
      await press(t, find.text('Cancel'));
      expect((await KhatmPlan.load())!.remaining!.first, (2, 44));
      await press(t, find.text('Mark read through 2:60'));
      await KhatmPlan.save(first.markThrough((2, 70)));
      await press(t, find.text('Mark as read'));
      expect(find.textContaining('Your plan changed'), findsOneWidget);
      expect((await KhatmPlan.load())!.remaining!.first, (2, 71));
    },
  );

  testWidgets('reader confirms one ayah and resumes at the next', (t) async {
    await KhatmPlan.save(first);
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: KhatmCheckpoint(verse: (1, 1))),
      ),
    );
    await t.pumpAndSettle();
    await press(t, find.text('Mark read through 1:1'));
    expect(find.textContaining('Only 1:1'), findsOneWidget);
    await press(t, find.text('Mark as read'));
    expect(find.text('Saved · Resume at 1:2'), findsOneWidget);
    expect((await KhatmPlan.load())!.remaining!.first, (1, 2));
  });

  testWidgets(
    'personal plan confirms a partial first quarter and undo on a narrow phone',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(320, 568);
      addTearDown(t.view.reset);
      await KhatmPlan.save(first);
      await t.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const KhatmPage(mushaf: 'madani', currentAyah: (1, 7)),
        ),
      );
      await t.pumpAndSettle();
      await press(t, find.text('Mark read through 1:7'));
      await press(t, find.text('Mark as read'));
      expect(find.text('Read from 2:1'), findsOneWidget);
      await press(t, find.byTooltip('Undo last checkmark'));
      expect(find.text('Read from 1:1'), findsOneWidget);
    },
  );
}
