import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/practice/memorisation_picker.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

void main() {
  Future<void> open(
    WidgetTester t, {
    Set<int> surahs = const {},
    Set<int> juz = const {},
    void Function((Set<int>, Set<int>)?)? onResult,
    Size size = const Size(390, 844),
    double scale = 1,
    bool dark = false,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: (dark ? AppPalette.blackDark : AppPalette.emerald).toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await Navigator.push<(Set<int>, Set<int>)>(
                  ctx,
                  MaterialPageRoute(
                    builder: (_) => MemorisationPicker(
                      mushaf: 'madani_1441h_15',
                      surahs: surahs,
                      juz: juz,
                    ),
                  ),
                );
                onResult?.call(result);
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  testWidgets(
    'search supports aliases, numbers in both scripts and English names',
    (t) async {
      await open(t);
      for (final entry in {
        'Ya-Seen': 36,
        'yaseen': 36,
        '٣٦': 36,
        '۳۶': 36,
        '36': 36,
        'baqarah': 2,
        'The Cow': 2,
        'The Opening': 1,
      }.entries) {
        await t.enterText(find.byType(TextField), entry.key);
        await t.pumpAndSettle();
        expect(
          find.byKey(ValueKey('surah-${entry.value}')),
          findsOneWidget,
          reason: entry.key,
        );
      }
      await t.enterText(find.byType(TextField), '115');
      await t.pumpAndSettle();
      expect(find.text('No matching surahs'), findsOneWidget);
      await tap(t, find.byTooltip('Clear search'));
      expect(find.text('Al-Baqarah'), findsOneWidget);
    },
  );

  testWidgets('selections survive tabs and rotate before saving as one draft', (
    t,
  ) async {
    (Set<int>, Set<int>)? result;
    await open(t, onResult: (v) => result = v);
    expect(t.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);
    await tap(t, find.byKey(const ValueKey('surah-2')));
    await t.enterText(find.byType(TextField), 'Yaseen');
    await t.pumpAndSettle();
    await tap(t, find.byKey(const ValueKey('surah-36')));
    await tap(t, find.text('Juz'));
    for (int n = 26; n <= 30; n++) {
      await tap(t, find.byKey(ValueKey('juz-$n')));
    }
    final summary = find.text('Al-Baqarah · Ya-Sin · Juz 26–30');
    expect(summary, findsOneWidget);
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(summary, findsOneWidget);
    await tap(t, find.text('Surahs'));
    expect(find.text('Ya-Sin'), findsOneWidget);
    expect(find.text('Yaseen'), findsOneWidget);
    await tap(t, find.text('Save'));
    expect(result?.$1, {2, 36});
    expect(result?.$2, {26, 27, 28, 29, 30});
    expect(t.takeException(), isNull);
  });

  testWidgets('clear or cancel do not mutate saved passages', (t) async {
    final surahs = {2, 36}, juz = {1, 2};
    bool cancelled = false;
    await open(
      t,
      surahs: surahs,
      juz: juz,
      onResult: (v) => cancelled = v == null,
    );
    expect(find.text('Ya-Sin'), findsOneWidget);
    await tap(t, find.byTooltip('Clear all'));
    expect(find.text('Clear saved passages?'), findsOneWidget);
    await tap(t, find.text('Juz'));
    await tap(t, find.byKey(const ValueKey('juz-30')));
    await t.pageBack();
    await t.pumpAndSettle();
    expect(cancelled, isTrue);
    expect(surahs, {2, 36});
    expect(juz, {1, 2});
  });

  testWidgets('only adjacent Juz are grouped in the summary', (t) async {
    await open(t, surahs: {36}, juz: {30, 4, 2, 27, 3, 26});
    expect(find.text('Ya-Sin · Juz 2–4, 26–27, 30'), findsOneWidget);
    await tap(t, find.text('Juz'));
    await tap(t, find.byKey(const ValueKey('juz-3')));
    expect(find.text('Ya-Sin · 5 Juz'), findsOneWidget);
    await tap(t, find.byKey(const ValueKey('juz-2')));
    expect(find.text('Ya-Sin · Juz 4, 26–27, 30'), findsOneWidget);
  });

  for (final size in [
    const Size(320, 568),
    const Size(568, 320),
    const Size(667, 292),
  ]) {
    testWidgets('large text stays usable with keyboard at $size', (t) async {
      await open(
        t,
        surahs: {2, 36},
        juz: {26, 27, 28, 29, 30},
        size: size,
        scale: 2,
        dark: true,
      );
      await t.enterText(find.byType(TextField), '36');
      t.view.viewInsets = FakeViewPadding(bottom: size.height * .52);
      await t.pumpAndSettle();
      await tap(t, find.byKey(const ValueKey('surah-36')));
      expect(find.text('Al-Baqarah · Juz 26–30'), findsOneWidget);
      t.view.resetViewInsets();
      await t.pumpAndSettle();
      await tap(t, find.text('Juz'));
      await tap(t, find.byKey(const ValueKey('juz-30')));
      await tap(t, find.text('Save'));
      expect(find.text('Open'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
