import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/navigator.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  if (f.hitTestable().evaluate().isEmpty) await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Future<void> openPanel(
  WidgetTester t, {
  String edition = 'madani_1441h_15',
  void Function(int, int)? onAyah,
  ValueChanged<int>? onPage,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = size;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppPalette.blackDark.toThemeData(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(scale)),
        child: child!,
      ),
      home: const Scaffold(),
    ),
  );
  SurahJuzNavigator.show(
    context: t.element(find.byType(Scaffold)),
    mushaf: edition,
    currentLogicalPage: PageAyahIndex.pageOfAyah(2, 255, mushaf: edition)!,
    currentSurah: 2,
    onJumpToPage: onPage ?? (page) => fail('Unexpected page jump to $page'),
    onJumpToAyah: onAyah,
  );
  await t.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(PageAyahIndex.load);
  final dialog = find.byTooltip('Go to ayah or page');
  final surah = find.byKey(const ValueKey('go-to-surah'));
  final ayah = find.byKey(const ValueKey('go-to-ayah'));
  final page = find.byKey(const ValueKey('go-to-page'));
  final go = find.text('Go');

  testWidgets('Validate verse limits and accept Arabic and Persian digits', (
    t,
  ) async {
    (int, int)? jump;
    await openPanel(t, onAyah: (s, a) => jump = (s, a));
    await tap(t, dialog);
    expect(t.widget<TextField>(surah).controller!.text, '2');
    expect(t.widget<TextField>(ayah).controller!.text, '253');
    await t.enterText(surah, '115');
    await t.pump();
    expect(find.text('Enter a surah from 1 to 114.'), findsOneWidget);
    await t.enterText(surah, '٢');
    await t.enterText(ayah, '287');
    await t.pump();
    expect(find.textContaining('from 1 to 286'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.ancestor(of: go, matching: find.bySubtype<FilledButton>()),
          )
          .onPressed,
      isNull,
    );
    await t.enterText(ayah, '۲۵۵');
    await t.pump();
    expect(find.text('Al-Baqarah · 2:255 · p. 42'), findsOneWidget);
    await tap(t, go);
    expect(jump, (2, 255));
    expect(dialog, findsNothing);
  });

  testWidgets(
    'Printed numbers respect front matter and the first printed number',
    (t) async {
      final edition = MushafEdition.of('indopak_classic_11');
      int? jump;
      await openPanel(t, edition: edition.id, onPage: (p) => jump = p);
      await tap(t, dialog);
      await tap(t, find.text('Page'));
      await t.enterText(page, '1');
      await t.pump();
      expect(find.textContaining('printed page from 2'), findsOneWidget);
      await t.enterText(page, '٠٢');
      await t.pump();
      await tap(t, go);
      expect(jump, edition.firstAyahPage);
    },
  );

  testWidgets('11-line edition accepts its last four-digit printed page', (
    t,
  ) async {
    int? jump;
    await openPanel(t, edition: 'indopak_classic_11', onPage: (p) => jump = p);
    await tap(t, dialog);
    await tap(t, find.text('Page'));
    await t.enterText(page, '1206');
    await t.pump();
    expect(find.text('Enter a printed page from 2 to 1205.'), findsOneWidget);
    await t.enterText(page, '۱۲۰۵');
    await t.pump();
    expect(t.widget<TextField>(page).controller!.text, '۱۲۰۵');
    await tap(t, go);
    expect(jump, 1213);
  });

  testWidgets('A short window and a large keyboard still allow submitting', (
    t,
  ) async {
    int? jump;
    await openPanel(
      t,
      size: const Size(320, 568),
      scale: 2,
      onPage: (p) => jump = p,
    );
    await tap(t, dialog);
    await t.enterText(ayah, '255');
    t.view.physicalSize = const Size(568, 320);
    t.view.viewInsets = const FakeViewPadding(bottom: 155);
    await t.pumpAndSettle();
    await t.testTextInput.receiveAction(TextInputAction.go);
    await t.pumpAndSettle();
    expect(jump, 45);
    expect(t.takeException(), isNull);
  });

  for (final madani in [true, false]) {
    testWidgets('Juz 3 quarter reveals exact local reference, madani=$madani', (
      t,
    ) async {
      (int, int)? jump;
      await openPanel(
        t,
        size: const Size(844, 390),
        edition: madani ? 'madani_1441h_15' : 'indopak_tajweed',
        onAyah: (s, a) => jump = (s, a),
      );
      await tap(t, find.text('Juz'));
      await tap(t, find.byTooltip('Show quarters of Juz 3'));
      final verse = madani ? 272 : 274;
      expect(find.text('Al-Baqarah · 2:$verse').hitTestable(), findsOneWidget);
      expect(find.text('¾ Juz').hitTestable(), findsOneWidget);
      await tap(t, find.text('¼ Juz'));
      expect(jump, (2, verse));
    });
  }
}
