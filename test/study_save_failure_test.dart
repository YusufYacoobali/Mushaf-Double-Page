import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/bridges/page_turn.dart';
import 'package:mushaf_two_page/duas/duas_page.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/plan/khatm_plan.dart';
import 'package:mushaf_two_page/practice/practice_progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger = binding.defaultBinaryMessenger;

  // Exercise the real SharedPreferences cache. Only the host write fails.
  setUp(() {
    SharedPreferences.resetStatic();
    messenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'getAll' => {
          'flutter.${PracticeProgress.storageKey}':
              '{"passage":[2,1,2,2],"review":[[2,2]]}',
          'flutter.quran_duas.favourite.1:5': true,
          'flutter.khatm_plan_v1': '{"days":30,"madani":true,"read":[1]}',
          'flutter.page_turns.indopak_tajweed': <String>['8'],
        },
        'setString' || 'setBool' || 'setStringList' => false,
        'remove' => throw PlatformException(code: 'unavailable'),
        _ => throw UnsupportedError(call.method),
      };
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    SharedPreferences.resetStatic();
  });

  test(
    'failed final assessment preserves the passage and review entry',
    () async {
      final progress = await PracticeProgress.load();
      final finished = progress.assess(
        surah: 2,
        ayah: 2,
        again: false,
        reviewing: false,
      );
      expect(await finished.save(), isFalse);
      final reopened = await PracticeProgress.load();
      expect(reopened.passage, (surah: 2, first: 1, last: 2, current: 2));
      expect(reopened.review[2], {2});
    },
  );

  test('rejected writes keep the saved reading and page turns', () async {
    final before = (await KhatmPlan.load())!;
    expect(await KhatmPlan.save(before.markRead()), isFalse);
    expect((await KhatmPlan.load())!.read, 1);
    await expectLater(KhatmPlan.save(null), throwsA(isA<PlatformException>()));
    expect((await KhatmPlan.load())!.read, 1);
    final review = TurnReview(
      MushafEdition.of('indopak_tajweed'),
      await SharedPreferences.getInstance(),
    );
    expect(await review.save([10]), isFalse);
    expect(review.read(), [8]);
  });

  testWidgets(
    'failed removal and addition leave dua favourites unchanged on reopen',
    (t) async {
      const page = MaterialApp(home: DuasPage(mushaf: 'madani'));
      final saved = find.byTooltip('Remove The straight path from favourites');
      final absent = find.byTooltip('Add Steadfast hearts to favourites');
      await t.pumpWidget(page);
      await t.pumpAndSettle();
      for (final button in [saved, absent]) {
        await t.tap(button);
        await t.pumpAndSettle();
        expect(
          find.textContaining('Could not update favourites'),
          findsOneWidget,
        );
        await t.pumpWidget(const SizedBox.shrink());
        await t.pumpWidget(page);
        await t.pumpAndSettle();
        expect(saved, findsOneWidget);
        expect(absent, findsOneWidget);
      }
    },
  );
}
