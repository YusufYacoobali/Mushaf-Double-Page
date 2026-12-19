import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation/surah_summary_sheet.dart';
import 'package:mushaf_two_page/components/translation/translation_settings_sheet.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/surah_mapper.dart';
import 'package:mushaf_two_page/utils/surah_summary_manager.dart';
import 'package:mushaf_two_page/utils/translation_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> openSheet(
    WidgetTester t,
    Widget sheet, {
    required Size size,
    double scale = 2,
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme:
            (size.width > size.height
                    ? AppPalette.blackDark
                    : AppPalette.emerald)
                .toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(scale),
            padding: const EdgeInsets.only(bottom: 20),
            viewPadding: const EdgeInsets.only(bottom: 20),
          ),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                useSafeArea: true,
                builder: (_) => sheet,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label);
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  }

  testWidgets('Done stays available on tall screens with a long source list', (
    t,
  ) async {
    await openSheet(
      t,
      TranslationSettingsSheet(
        initial: await TranslationPreferences.load(),
        onApply: (_) {},
      ),
      size: const Size(390, 844),
      scale: 1,
    );
    final button = find.text('Done');
    final initial = t.getCenter(button);
    await tap(t, 'Al-Mokhtasar (Hindi)');
    expect(t.getCenter(button), initial);
    expect(button.hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final size in [const Size(320, 568), const Size(568, 280)]) {
    testWidgets(
      'settings wrap, preserve a translation and apply choices at $size',
      (t) async {
        const initial = TranslationPreferencesData(
          translations: ['Saheeh International'],
          tafseers: ['Tafseer Ibn Kathir'],
          showArabic: true,
          fontSize: 'Medium',
          arabicScript: 'uthmani',
        );
        TranslationPreferencesData? applied;
        await openSheet(
          t,
          TranslationSettingsSheet(
            initial: initial,
            onApply: (value) => applied = value,
          ),
          size: size,
        );
        expect(t.takeException(), isNull);
        expect(
          t.getSize(find.widgetWithText(TextButton, 'Large')).height,
          greaterThanOrEqualTo(48),
        );
        await tap(t, 'Show Arabic text');
        expect(find.text('Indo-Pak'), findsNothing);
        await tap(t, 'Show Arabic text');
        await tap(t, 'Indo-Pak');
        await tap(t, 'Large');
        await tap(t, 'Saheeh International');
        expect(
          t
              .widget<CheckboxListTile>(
                find.widgetWithText(CheckboxListTile, 'Saheeh International'),
              )
              .value,
          true,
        );
        await tap(t, 'Fateh Jalandhry (Urdu)');
        await tap(t, 'Saheeh International');
        await tap(t, 'Maarif ul Quran – Mufti Shafi');
        final stored = await TranslationPreferences.load();
        expect(stored.translations, ['Fateh Jalandhry (Urdu)']);
        expect(stored.tafseers, [
          'Tafseer Ibn Kathir',
          'Maarif ul Quran – Mufti Shafi',
        ]);
        expect(applied, isNull);
        expect(stored.fontSize, initial.fontSize);
        await tap(t, 'Done');
        expect(applied!.fontSize, 'Large');
        expect(applied!.arabicScript, 'indopak');
        expect(applied!.showArabic, isTrue);
        expect(applied!.translations, stored.translations);
        expect(applied!.tafseers, stored.tafseers);
      },
    );

    testWidgets('summary stays readable in both directions at $size', (
      t,
    ) async {
      await t.runAsync(SurahSummaryManager.load);
      const number = 2;
      await openSheet(
        t,
        SurahSummarySheet(surah: indopakSurahRanges[number], fontSize: 'Large'),
        size: size,
      );
      final controller = t.widget<ListView>(find.byType(ListView)).controller!;
      final header = SurahSummaryManager.get(
        number,
        urdu: true,
      )!.sections.first.text;
      expect(t.takeException(), isNull);
      await tap(t, 'اردو');
      await t.scrollUntilVisible(
        find.text(header),
        80,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      final arabic = t.widget<Text>(find.text(header));
      expect(arabic.textDirection, TextDirection.rtl);
      expect(arabic.style!.fontFamily, 'NotoNaskh');
      controller.jumpTo(0);
      await t.pumpAndSettle();
      await tap(t, 'English');
      expect(find.text(header), findsNothing);
      controller.jumpTo(0);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Close summary'));
      await t.pumpAndSettle();
      expect(find.byType(SurahSummarySheet), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
