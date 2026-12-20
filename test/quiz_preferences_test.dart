import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/glass.dart';
import 'package:mushaf_two_page/practice/memorisation_selection.dart';
import 'package:mushaf_two_page/practice/practice_page.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/practice/quiz_preferences.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const edition = 'madani_1441h_15';
  setUpAll(() => PageAyahIndex.ensureLoaded(edition));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'old installs and malformed preferences keep sensible defaults',
    () async {
      const key = 'memorisation.preferences.v1';
      for (final value in [
        null,
        true,
        '{',
        '[]',
        '{"mode":"unknown","questions":0,"following":-2,"listen":"yes"}',
      ]) {
        SharedPreferences.setMockInitialValues({if (value != null) key: value});
        final options = await QuizPreferences.load();
        expect(options.mode, QuizMode.ayahs);
        expect(options.questions, 5);
        expect(options.following, 5);
        expect(options.listen, isFalse);
      }
      SharedPreferences.setMockInitialValues({
        key: '{"mode":"mixed","questions":9,"following":"bad","listen":true}',
      });
      final options = await QuizPreferences.load();
      expect(options.mode, QuizMode.mixed);
      expect(options.questions, 9);
      expect(options.following, 5);
      expect(options.listen, isTrue);
    },
  );

  test('immediate reopen sees the last of several pending changes', () async {
    final writes = [
      for (int n = 1; n <= 15; n++)
        QuizPreferences(
          mode: QuizMode.mixed,
          questions: n,
          following: 16 - n,
          listen: n.isOdd,
        ).save(),
    ];
    final options = await QuizPreferences.load();
    expect(await Future.wait(writes), everyElement(isTrue));
    expect(options.questions, 15);
    expect(options.following, 1);
    expect(options.mode, QuizMode.mixed);
    expect(options.listen, isTrue);
  });

  Future<void> open(WidgetTester t, {bool scans = true}) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: PracticePage(mushaf: edition, scansAvailable: scans),
      ),
    );
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  Future<void> tap(WidgetTester t, Finder item) async {
    if (item.hitTestable().evaluate().isEmpty) {
      await t.ensureVisible(item);
      await t.pumpAndSettle();
    }
    await t.tap(item);
    await t.pumpAndSettle();
  }

  QuizMode mode(WidgetTester t) =>
      QuizMode.values[t
          .widget<GlassSegments>(find.byKey(const ValueKey('practice-mode')))
          .index];

  testWidgets(
    'picker, stepper, mode and Listen survive leaving without starting',
    (t) async {
      final selection = MemorisationSelection(surahs: {2, 36}, juz: {26, 30});
      await selection.save();
      await open(t);
      await tap(t, find.text('Mixed'));
      await tap(t, find.text('Listen to ayah'));
      await tap(t, find.byTooltip('Decrease Next ayahs'));
      await tap(t, find.text('5'));
      await tap(t, find.text('9'));
      await t.tap(find.byTooltip('Increase Questions'));
      await open(t);
      expect(mode(t), QuizMode.mixed);
      expect(find.text('Start 10 questions'), findsOneWidget);
      expect(
        find.textContaining(
          'Listen to one ayah. Recite it and the next 4 ayahs.',
        ),
        findsOneWidget,
      );
      final saved = await MemorisationSelection.load();
      expect(saved.surahs, selection.surahs);
      expect(saved.juz, selection.juz);
      await tap(t, find.text('Read ayah'));
      await open(t);
      expect(find.textContaining('Read one ayah'), findsOneWidget);
    },
  );

  testWidgets(
    'Page turns is silent and survives temporarily unavailable scans',
    (t) async {
      await MemorisationSelection(surahs: {2}).save();
      await open(t);
      await tap(t, find.text('Listen'));
      await tap(t, find.byTooltip('Increase Next ayahs'));
      await tap(t, find.text('Page turns'));
      await open(t);
      expect(mode(t), QuizMode.pageTurns);
      expect(find.textContaining('Listen'), findsNothing);
      expect(find.text('Next ayahs'), findsNothing);

      await open(t, scans: false);
      expect(find.text('Page turns'), findsNothing);
      expect(find.textContaining('Listen to one ayah'), findsOneWidget);
      await tap(t, find.byTooltip('Decrease Questions'));
      await open(t);
      expect(mode(t), QuizMode.pageTurns);
      expect(find.text('Start 4 questions'), findsOneWidget);
      await tap(t, find.text('Ayah recall'));
      expect(
        find.textContaining(
          'Listen to one ayah. Recite it and the next 6 ayahs',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('short selections do not overwrite the requested counts', (
    t,
  ) async {
    await const QuizPreferences(questions: 12, following: 8).save();
    await MemorisationSelection(surahs: {112}).save();
    await open(t);
    expect(find.text('Start 1 question'), findsOneWidget);
    expect(find.textContaining('next 3 ayahs'), findsOneWidget);
    await tap(t, find.text('Listen'));
    await MemorisationSelection(surahs: {2}).save();
    await open(t);
    expect(find.text('Start 12 questions'), findsOneWidget);
    expect(
      find.textContaining('Listen to one ayah. Recite it and the next 8 ayahs'),
      findsOneWidget,
    );
  });
}
