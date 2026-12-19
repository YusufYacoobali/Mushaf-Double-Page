import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/nav_tile.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/navigator.dart';
import 'package:mushaf_two_page/utils/go_to.dart';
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
  void Function(int, int, int)? onLeaf,
  int? currentPage,
  int? currentAyah,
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
    currentLogicalPage:
        currentPage ?? PageAyahIndex.pageOfAyah(2, 255, mushaf: edition)!,
    currentSurah: 2,
    currentAyah: currentAyah,
    onJumpToLeaf: onLeaf,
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

  test(
    'each source page offers exactly the overlapping leaves in every other edition',
    () {
      // Build an independent reverse index from every printed occurrence.
      // An earliest-page lookup alone would miss continuations of the last ayah.
      final editions = MushafEdition.all;
      for (final reader in editions) {
        final leaves = <({int surah, int ayah}), List<int>>{};
        for (
          var page = reader.firstAyahPage;
          page <= reader.lastAyahPage;
          page++
        ) {
          for (final verse in PageAyahIndex.ayahsForPage(
            page,
            mushaf: reader.id,
          )) {
            (leaves[verse] ??= []).add(page);
          }
        }
        for (final source in editions) {
          if (source == reader) continue;
          for (
            var file = source.firstAyahPage;
            file <= source.lastAyahPage;
            file++
          ) {
            final printed = source.printedNumber(file);
            final from = PageAyahIndex.ayahsForPage(file, mushaf: source.id);
            final expected = <int, JumpTarget>{};
            for (final verse in from) {
              for (final page in leaves[verse]!) {
                expected.putIfAbsent(
                  page,
                  () => (page: page, surah: verse.surah, ayah: verse.ayah),
                );
              }
            }
            final passage = PagePassage.fromPage(
              source: source,
              printed: printed,
              reader: reader,
            );
            final targets = passage?.destinations;
            if (targets == null ||
                targets.isEmpty ||
                targets.length != expected.length ||
                targets.indexed.any(
                  (entry) => entry.$2 != expected.values.elementAt(entry.$1),
                )) {
              fail(
                '${source.id} printed page $printed to ${reader.id} gave $targets, expected ${expected.values}',
              );
            }
          }
        }
      }
    },
  );

  test('classroom page maps onto every leaf and includes split verses', () {
    final source = MushafEdition.of('madani_1441h_15');
    final reader = MushafEdition.of('indopak_classic_11');
    final mapped = PagePassage.fromPage(
      source: source,
      printed: 48,
      reader: reader,
    )!;
    expect(mapped.reference, '2:282');
    expect(mapped.destinations.map((d) => d.page), [100, 101, 102]);
    final back = PagePassage.fromPage(
      source: reader,
      printed: 93,
      reader: source,
    )!;
    expect(back.continued, isTrue);
    expect(back.destinations.single, (page: 51, surah: 2, ayah: 282));
  });

  testWidgets(
    'pasted references can use either input field and common punctuation',
    (t) async {
      (int, int)? jump;
      await openPanel(t, onAyah: (s, a) => jump = (s, a));
      await tap(t, dialog);
      for (final value in [
        '٢:٢٥٥',
        '[2:255]',
        '۲، ۲۵۵',
        '2.255',
        '( 2 / 255 )',
        '2：255',
        ' \u2067٢\u200f:٢٥٥\u2069 ',
      ]) {
        await t.enterText(ayah, '1');
        await t.enterText(value == '٢:٢٥٥' ? ayah : surah, value);
        await t.pump();
        expect(find.text('Al-Baqarah · 2:255 · p. 42'), findsOneWidget);
      }
      await tap(t, go);
      expect(jump, (2, 255));
    },
  );

  testWidgets('keep the selected ayah and leaf across tabs and submit', (
    t,
  ) async {
    (int, int, int)? jump;
    await openPanel(
      t,
      edition: 'indopak_classic_11',
      currentPage: 102,
      currentAyah: 283,
      onLeaf: (s, a, p) => jump = (s, a, p),
    );
    await tap(t, dialog);
    expect(t.widget<TextField>(ayah).controller!.text, '283');
    await tap(t, find.text('Page'));
    await tap(t, find.text('Ayah'));
    await tap(t, go);
    expect(jump, (2, 283, 102));
  });

  testWidgets(
    'choose a continuation from a teacher’s edition without downloading',
    (t) async {
      (int, int, int)? jump;
      await openPanel(
        t,
        edition: 'indopak_classic_11',
        currentPage: 101,
        currentAyah: 282,
        onLeaf: (s, a, p) => jump = (s, a, p),
      );
      await tap(t, dialog);
      expect(
        t
            .widget<ChoiceChip>(find.byKey(const ValueKey('jump-leaf-101')))
            .selected,
        isTrue,
      );
      await tap(t, find.text('Page'));
      await tap(t, find.byTooltip('Page in another edition'));
      expect(find.text('11 lines · pp. 2–1205 · Your copy'), findsOneWidget);
      expect(find.text('15 lines · pp. 1–604'), findsWidgets);
      await tap(t, find.byKey(const ValueKey('edition-madani')));
      await t.enterText(page, '48');
      await t.pumpAndSettle();
      await tap(t, find.byKey(const ValueKey('jump-leaf-102')));
      expect(find.text('Open 2:282 · p. 94'), findsOneWidget);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('Open 2:282 · p. 94'), findsOneWidget);
      expect(t.widget<TextField>(page).controller!.text, '48');
      await tap(t, go);
      expect(jump, (2, 282, 102));
    },
  );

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

  testWidgets(
    'Juz follows the header verse on a shared page even without a highlight',
    (t) async {
      // Shamarly file 38 contains 2:251-257. Juz 3 starts at 2:253.
      for (final (highlight, expected) in <(int?, int)>[(null, 2), (253, 3)]) {
        await openPanel(
          t,
          edition: 'madani_shamarly_15',
          currentPage: 38,
          currentAyah: highlight,
        );
        expect(find.textContaining('2:${highlight ?? 251}'), findsOneWidget);
        await tap(t, find.text('Juz'));
        expect(
          t
              .widget<NavTile>(find.widgetWithText(NavTile, 'Juz $expected'))
              .selected,
          isTrue,
        );
        await tap(t, find.byTooltip('Close navigation'));
      }
    },
  );

  testWidgets(
    'invalid pastes disable the old jump and back keeps the expanded Juz',
    (t) async {
      await openPanel(t, currentAyah: 255);
      await tap(t, find.text('Juz'));
      await tap(t, find.byTooltip('Show quarters of Juz 3'));
      await tap(t, dialog);
      await t.enterText(ayah, '2:255-257');
      await t.pumpAndSettle();
      expect(find.textContaining('from 1 to 286'), findsOneWidget);
      await tap(t, go);
      expect(find.byType(GoToDialog), findsOneWidget);
      await tap(t, find.text('Page'));
      await t.enterText(page, '99999');
      await t.pumpAndSettle();
      expect(find.textContaining('Enter a printed page'), findsOneWidget);
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byTooltip('Hide quarters of Juz 3'), findsOneWidget);
      await tap(t, dialog);
      expect(t.widget<TextField>(ayah).controller!.text, '255');
      expect(t.takeException(), isNull);
    },
  );
}
