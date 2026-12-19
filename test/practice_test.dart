import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/practice/practice_progress.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('hint boundaries keep marks and do not count ornamental tokens', () {
    const text = '۞ أَ  بَ ۚ تَ ۝٣';
    expect(wordEnds(text).map((i) => text.substring(0, i)), [
      '۞ أَ',
      '۞ أَ  بَ ۚ',
      text,
    ]);
    expect(wordEnds('أَ ۝١'), hasLength(1));
  });

  test(
    'resume and revision are independent, persisted and deduplicated',
    () async {
      const start = PracticeProgress(
        passage: (surah: 2, first: 285, last: 286, current: 285),
      );
      final progress = start
          .assess(surah: 2, ayah: 285, again: true, reviewing: false)
          .assess(surah: 2, ayah: 285, again: true, reviewing: true)
          .assess(surah: 1, ayah: 7, again: true, reviewing: true);
      expect(await progress.save(), isTrue);
      final restored = await PracticeProgress.load();
      expect(restored.passage, (surah: 2, first: 285, last: 286, current: 286));
      expect(restored.review, {
        1: {7},
        2: {285},
      });
      final finished = restored
          .assess(surah: 2, ayah: 285, again: false, reviewing: true)
          .assess(surah: 2, ayah: 286, again: false, reviewing: false);
      await finished.save();
      expect((await PracticeProgress.load()).passage, isNull);
      expect((await PracticeProgress.load()).review, {
        1: {7},
      });
    },
  );

  test('invalid stored references cannot open a wrong surah or ayah', () async {
    SharedPreferences.setMockInitialValues({
      PracticeProgress.storageKey: jsonEncode({
        'passage': [114, 1, 7, 1],
        'review': [
          [0, 0],
          [1, 8],
          [114, 6],
          15,
          [115, 2],
        ],
      }),
    });
    final progress = await PracticeProgress.load();
    expect(progress.passage, isNull);
    expect(progress.review, {
      114: {6},
    });
    SharedPreferences.setMockInitialValues({PracticeProgress.storageKey: '{'});
    expect((await PracticeProgress.load()).review, isEmpty);
  });

  const sample = '۞ أَ  بَ ۚ تَ ۝٣';
  Widget app({double scale = 1, bool missing = false}) {
    return MaterialApp(
      theme: AppPalette.blackDark.toThemeData(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: PracticePage(
        surah: 114,
        ayah: 5,
        mushaf: 'madani',
        loadSurah: (surah, {required source}) async {
          expect(surah, 114);
          return {5: sample, if (!missing) 6: 'ثَ'};
        },
      ),
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final item = find.text(label);
    await tester.ensureVisible(item);
    await tester.pumpAndSettle();
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('recall, hide, rate, resume, and review only missed ayahs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'arabic_script': 'indopak'});
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Ayah 5'), findsOneWidget);
    expect(find.text('Ayah 6'), findsOneWidget);
    await tap(tester, 'Start practice');
    expect(find.text(sample), findsNothing);
    expect(find.text('Again'), findsNothing);
    await tap(tester, 'First word');
    expect(find.text('۞ أَ'), findsOneWidget);
    await tap(tester, 'Next word');
    expect(find.text('۞ أَ  بَ ۚ'), findsOneWidget);
    await tap(tester, 'Reveal ayah');
    final text = tester.widget<Text>(find.text(sample));
    expect(text.style!.fontFamily, 'IndoPak');
    expect(text.textDirection, TextDirection.rtl);
    await tap(tester, 'Hide ayah');
    expect(find.text(sample), findsNothing);
    await tap(tester, 'Reveal ayah');
    await tap(tester, 'Again');
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.text('First word'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap(tester, 'Resume practice');
    expect(find.text('2 of 2'), findsOneWidget);
    await tap(tester, 'Reveal ayah');
    expect(find.text('ثَ'), findsOneWidget);
    await tap(tester, 'Remembered');
    expect(find.textContaining('From earlier practice'), findsOneWidget);
    await tap(tester, 'Review 1 ayah');
    expect(find.text('1 of 1'), findsOneWidget);
    await tap(tester, 'Reveal ayah');
    expect(find.text(sample), findsOneWidget);
    await tap(tester, 'Remembered');
    await tap(tester, 'Done');
    expect(find.text('Resume practice'), findsNothing);
    expect((await PracticeProgress.load()).review, isEmpty);
  });

  testWidgets('an incomplete Arabic source never replaces a saved passage', (
    tester,
  ) async {
    const saved = PracticeProgress(
      passage: (surah: 2, first: 1, last: 10, current: 4),
    );
    await saved.save();
    await tester.pumpWidget(app(missing: true));
    await tester.pumpAndSettle();
    await tap(tester, 'Start practice');
    await tap(tester, 'Start');
    expect(find.textContaining('Could not load'), findsOneWidget);
    expect((await PracticeProgress.load()).passage, saved.passage);
  });

  testWidgets('landscape keeps actions reachable while a long ayah scrolls', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(812, 375);
    addTearDown(tester.view.reset);
    final long = List.filled(100, sample).join(' ');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: PracticePage(
          surah: 1,
          ayah: 7,
          mushaf: 'indopak',
          loadSurah: (_, {required source}) async => {7: long},
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Start practice');
    expect(find.text('Reveal ayah').hitTestable(), findsOneWidget);
    await tap(tester, 'Reveal ayah');
    expect(find.text(long), findsOneWidget);
    final start = tester.getTopLeft(find.text(long)).dy;
    await tap(tester, 'More below');
    expect(tester.getTopLeft(find.text(long)).dy, lessThan(start));
    expect(find.text('Remembered').hitTestable(), findsOneWidget);
    await tester.dragFrom(const Offset(200, 230), const Offset(0, -150));
    await tester.pumpAndSettle();
    expect(find.text('Again').hitTestable(), findsOneWidget);
  });

  testWidgets(
    'rapid hints stop before the last word and stay in view on short screens',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(428, 292);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app(scale: 1.6));
      await tester.pumpAndSettle();
      await tap(tester, 'Start practice');
      await tap(tester, 'First word');
      expect(find.text('۞ أَ').hitTestable(), findsOneWidget);
      final action = tester
          .widget<TextButton>(
            find.ancestor(
              of: find.text('Next word'),
              matching: find.byType(TextButton),
            ),
          )
          .onPressed!;
      for (var i = 0; i < 5; i++) {
        action();
      }
      await tester.pumpAndSettle();
      expect(find.text('۞ أَ  بَ ۚ').hitTestable(), findsOneWidget);
      expect(find.text(sample), findsNothing);
      expect(find.text('Next word'), findsNothing);
    },
  );

  testWidgets(
    'narrow screen and large text can select and finish a single ayah',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(app(scale: 2));
      await tester.pumpAndSettle();
      await tap(tester, 'From');
      final sixth = find.descendant(
        of: find.byType(Dialog),
        matching: find.text('Ayah 6'),
      );
      await tester.ensureVisible(sixth);
      await tester.pumpAndSettle();
      await tester.tap(sixth);
      await tester.pumpAndSettle();
      await tap(tester, 'Start practice');
      expect(find.text('1 of 1'), findsOneWidget);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      await tap(tester, 'Reveal ayah');
      await tap(tester, 'Again');
      await tap(tester, 'Done');
      expect((await PracticeProgress.load()).review, {
        114: {6},
      });
    },
  );

  test('following passage uses the full range even after resuming', () {
    const resumed = (surah: 2, first: 276, current: 280, last: 280);
    final next = followingPassage(resumed)!;
    expect(next, (surah: 2, first: 281, current: 281, last: 285));
    final finalRange = followingPassage(next)!;
    expect(finalRange, (surah: 2, first: 286, current: 286, last: 286));
    expect(followingPassage(finalRange), isNull);
  });

  testWidgets('previous cue survives rotation and the next round is saved', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: PracticePage(
          surah: 1,
          ayah: 2,
          mushaf: 'madani',
          loadSurah: (_, {required source}) async => {
            for (var i = 1; i <= 7; i++) i: 'fixture $i',
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'Start practice');
    await tap(tester, 'Previous ayah');
    expect(find.text('fixture 1'), findsOneWidget);
    expect(find.text('fixture 2'), findsNothing);
    tester.view.physicalSize = const Size(740, 360);
    await tester.pumpAndSettle();
    expect(find.text('fixture 1'), findsOneWidget);
    for (var i = 2; i <= 6; i++) {
      await tap(tester, 'Reveal ayah');
      expect(find.text('fixture ${i - 1}'), findsNothing);
      expect(find.text('fixture $i'), findsOneWidget);
      await tap(tester, 'Remembered');
    }
    await tap(tester, 'Continue to 1:7');
    expect((await PracticeProgress.load()).passage, (
      surah: 1,
      first: 7,
      last: 7,
      current: 7,
    ));
    expect(find.text('fixture 7'), findsNothing);
    await tap(tester, 'Reveal ayah');
    expect(find.text('fixture 7'), findsOneWidget);
    await tap(tester, 'Remembered');
    expect(find.textContaining('Continue to'), findsNothing);
    expect((await PracticeProgress.load()).passage, isNull);
    await tap(tester, 'Done');
    expect(find.text('Ayah 7'), findsNWidgets(2));
    expect(find.text('Ayah 2'), findsNothing);
  });

  testWidgets('a word hint and its controls stay put through rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tap(tester, 'Start practice');
    final reveal = find.text('Reveal ayah').hitTestable();
    final before = tester.getCenter(reveal);
    await tap(tester, 'First word');
    expect(tester.getCenter(reveal), before);
    expect(find.text(sample), findsNothing);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.text('۞ أَ').hitTestable(), findsOneWidget);
    await tap(tester, 'Next word');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('۞ أَ  بَ ۚ'), findsOneWidget);
    expect(tester.getCenter(reveal), before);
    await tap(tester, 'Hide hint');
    expect(find.text('First word'), findsOneWidget);
    expect(tester.getCenter(reveal), before);
  });

  testWidgets('the passage count follows changes to the last ayah', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('2 ayahs'), findsOneWidget);
    await tap(tester, 'Through');
    final first = find.text('Ayah 5').last;
    await tester.ensureVisible(first);
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('1 ayah'), findsOneWidget);
    expect(find.text('Choose at least two ayahs.'), findsOneWidget);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('1 ayah'), findsOneWidget);
    await tap(tester, 'Start practice');
    expect(find.text('1 of 1'), findsOneWidget);
  });
}
