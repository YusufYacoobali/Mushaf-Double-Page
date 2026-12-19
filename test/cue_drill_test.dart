import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/practice/cue_drill.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/practice/practice_progress.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const verses = {
    13: '۞ أَ بَ',
    14: 'تَ ثَ',
    15: 'جَ حَ',
    16: 'أَ بَ ۚ',
    17: 'خَ دَ',
  };
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'a full passage yields at most five distinct joins, spread throughout',
    () {
      final passage = {for (var i = 1; i <= 286; i++) i: 'sample $i'};
      for (var last = 1; last <= 286; last++) {
        final cues = continuationCues(
          first: 1,
          last: last,
          verses: passage,
          random: Random(last),
        );
        final joins = last - 1;
        final count = min(5, joins);
        expect(cues, hasLength(count));
        final targets = cues.keys.toList()..sort();
        for (var i = 0; i < count; i++) {
          final target = targets[i];
          expect(
            target,
            inInclusiveRange(
              2 + i * joins ~/ count,
              1 + (i + 1) * joins ~/ count,
            ),
          );
          expect(cues[target]!.last, target - 1);
          expect(cues[target]!.first, greaterThanOrEqualTo(1));
        }
      }
    },
  );

  test('refrains gain context only within range, or an explicit reference', () {
    final cues = continuationCues(first: 13, last: 17, verses: verses);
    expect(cues[14], (first: 13, last: 13, showReference: true));
    expect(cues[17], (first: 15, last: 16, showReference: false));
    expect(cues[15], (first: 14, last: 14, showReference: false));
    final narrow = continuationCues(first: 16, last: 17, verses: verses);
    expect(narrow[17], (first: 16, last: 16, showReference: true));
  });

  Widget app({double scale = 1}) => MaterialApp(
    theme: AppPalette.emerald.toThemeData(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: PracticePage(
      surah: 55,
      ayah: 13,
      mushaf: 'madani',
      loadSurah: (s, {required source}) async => verses,
    ),
  );
  Future<void> tap(WidgetTester tester, String label) async {
    final item = find.text(label);
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets(
    'a cue round preserves the linear bookmark and retries only misses',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      const saved = PracticeProgress(
        passage: (surah: 2, first: 10, last: 14, current: 11),
        review: {
          55: {20},
          2: {11},
        },
      );
      await saved.save();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tap(tester, 'Continue from a cue');
      final targets = <int>[];
      for (var i = 0; i < 4; i++) {
        expect(find.text('Ar-Rahman · Cue ${i + 1} of 4'), findsOneWidget);
        final cue = verses.keys.lastWhere(
          (a) => find.text(verses[a]!).evaluate().isNotEmpty,
        );
        final target = cue + 1;
        targets.add(target);
        expect(find.text(verses[target]!), findsNothing);
        expect(find.text('Ar-Rahman · 55:$target'), findsNothing);
        if (i == 0) {
          await tap(tester, 'First word');
          tester.view.physicalSize = const Size(844, 390);
          await tester.pumpAndSettle();
          expect(find.text(verses[target]!.split(' ').first), findsOneWidget);
          expect(find.text(verses[target]!), findsNothing);
          await tap(tester, 'Back to cue');
          expect(find.text(verses[cue]!), findsOneWidget);
        }
        await tap(tester, 'Reveal next ayah');
        expect(find.text(verses[target]!), findsOneWidget);
        expect(find.text('Ar-Rahman · 55:$target'), findsOneWidget);
        await tap(tester, i < 2 ? 'Again' : 'Remembered');
      }
      expect(targets, unorderedEquals([14, 15, 16, 17]));
      expect(find.text('2 of 4 remembered this round'), findsOneWidget);
      expect((await PracticeProgress.load()).review[55], {
        20,
        ...targets.take(2),
      });
      await tap(tester, 'Retry 2 cues');
      for (final target in targets.take(2).toList().reversed) {
        await tap(tester, 'Reveal next ayah');
        expect(find.text('Ar-Rahman · 55:$target'), findsOneWidget);
        await tap(tester, 'Remembered');
      }
      expect(find.text('2 of 2 remembered this round'), findsOneWidget);
      expect(find.text('Review 1 ayah'), findsOneWidget);
      final result = await PracticeProgress.load();
      expect(result.review, saved.review);
      expect(result.passage, saved.passage);
    },
  );

  testWidgets(
    'large text, rotation and a one-ayah range never create an invalid cue',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(scale: 1.7));
      await tester.pumpAndSettle();
      await tap(tester, 'From');
      await tap(tester, '15');
      await tap(tester, 'Through');
      await tap(tester, '15');
      expect(
        tester
            .widget<ListTile>(
              find.widgetWithText(ListTile, 'Continue from a cue'),
            )
            .enabled,
        isFalse,
      );
      await tap(tester, 'Through');
      await tap(tester, '17');
      await tap(tester, 'Continue from a cue');
      await tap(tester, 'First word');
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      await tap(tester, 'Reveal next ayah');
      await tap(tester, 'Remembered');
      expect(find.text('Ar-Rahman · Cue 2 of 2'), findsOneWidget);
    },
  );

  testWidgets('large surah grid opens on the selected ayah after rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: const PracticePage(surah: 2, ayah: 285, mushaf: 'madani'),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'From');
    expect(find.text('285').hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.text('285').hitTestable(), findsOneWidget);
    await tap(tester, '286');
    expect(find.text('Ayah 286'), findsNWidgets(2));
  });

  testWidgets('an ordinary round can retry a missed ayah without restarting', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap(tester, 'Start practice');
    for (final ayah in verses.keys) {
      await tap(tester, 'Reveal ayah');
      await tap(tester, ayah == 16 ? 'Again' : 'Remembered');
    }
    expect(find.text('4 of 5 remembered this round'), findsOneWidget);
    await tap(tester, 'Retry 1 ayah');
    expect(find.text('Ar-Rahman · 55:16'), findsOneWidget);
    await tap(tester, 'Reveal ayah');
    await tap(tester, 'Remembered');
    expect(find.text('1 of 1 remembered this round'), findsOneWidget);
    expect(find.text('Continue to 55:18–22'), findsOneWidget);
    final progress = await PracticeProgress.load();
    expect(progress.passage, isNull);
    expect(progress.review, isEmpty);
  });
}
