import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/edition_comparison.dart';
import 'package:mushaf_two_page/components/edition_matcher.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/mushaf_picker.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/reader_glass.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(
    () => SharedPreferences.setMockInitialValues({
      'mushaf': 'madani_1441h_15',
      'CurrentPage1_madani_1441h_15': 85,
      ReaderGlass.key: .8,
    }),
  );

  Future<void> tap(WidgetTester tester, Finder action) async {
    await tester.ensureVisible(action);
    await tester.pumpAndSettle();
    await tester.tap(action);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'the comparison list expands on rotation and closes without replacing either sample',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(844, 390);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          home: EditionComparison(
            edition: MushafEdition.of('madani_1441h_15'),
            current: 'indopak_tajweed',
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Change comparison edition'));
      expect(find.text('In use'), findsOneWidget);
      final bottom = find.byKey(const ValueKey('compare-madani_shamarly_15'));
      final sheet = find.byType(BottomSheet);
      final short = t.getSize(sheet).height;
      expect(bottom.hitTestable(), findsNothing);
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      expect(t.getSize(sheet).height, greaterThan(short * 1.5));
      await t.ensureVisible(bottom);
      await t.pumpAndSettle();
      expect(bottom.hitTestable(), findsOneWidget);
      await tap(t, find.byType(CloseButton));
      expect(find.text('Compare with'), findsNothing);
      expect(find.text('Indo-Pak Tajweed (13 lines)'), findsOneWidget);
    },
  );

  testWidgets(
    'matcher retains the script and filters when a preview is closed',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(844, 390);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(home: MushafPicker(selected: 'madani_1441h_15')),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Indo-Pak'));
      await tap(t, find.byTooltip('Match my printed Mushaf'));
      expect(find.text('7 possible matches'), findsOneWidget);
      await tap(t, find.text('11'));
      await tap(t, find.text('Yes'));
      expect(find.text('Different tajweed colours'), findsOneWidget);
      expect(find.text('Different line count'), findsWidgets);
      await tap(t, find.byKey(const ValueKey('match-indopak_classic_11')));
      t.view.physicalSize = const Size(390, 844);
      await t.pumpAndSettle();
      await tap(t, find.text('Cancel'));
      expect(find.textContaining('No exact match'), findsOneWidget);
      await tap(t, find.text('No'));
      expect(find.text('1 possible match'), findsOneWidget);
      await tap(t, find.byKey(const ValueKey('match-indopak_classic_11')));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('1 possible match'), findsOneWidget);
      await tap(t, find.byTooltip('Reset choices'));
      expect(find.text('All 10 editions'), findsOneWidget);
      await tap(t, find.text('Madani'));
      await tap(t, find.text('11'));
      await tap(t, find.text('Yes'));
      expect(find.text('No exact match · 1 close alternative'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.text('Madani 1441H'), findsNothing);
      expect(await StorageManager.getMushaf(), 'madani_1441h_15');
    },
  );

  testWidgets(
    'match a printed copy, rotate and preview either edition without changing the reader',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(390, 844);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(home: MushafPicker(selected: 'madani_1441h_15')),
      );
      await t.pumpAndSettle();
      await tap(t, find.byTooltip('Match my printed Mushaf'));
      expect(find.text('All 10 editions'), findsOneWidget);
      expect(find.byKey(const ValueKey('match-madani')), findsNothing);
      await tap(t, find.text('Indo-Pak'));
      await tap(t, find.text('11'));
      await tap(t, find.text('Yes'));
      expect(find.textContaining('No exact match'), findsOneWidget);
      await tap(t, find.text('15'));
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('1 possible match'), findsOneWidget);
      final result = find.byKey(const ValueKey('match-indopak_tajweed_15'));
      final sample = find.descendant(of: result, matching: find.byType(Image));
      expect(t.widget<Image>(sample).fit, BoxFit.contain);
      await tap(t, result);
      expect(find.text('Indo-Pak Colour Tajweed (15 lines)'), findsOneWidget);
      await tap(t, find.text('Compare editions'));
      await tap(t, find.byKey(const ValueKey('preview-madani_1441h_15')));
      expect(find.text('Close'), findsOneWidget);
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.textContaining('Download and use'), findsNothing);
      await tap(t, find.text('Close'));
      expect(await StorageManager.getMushaf(), 'madani_1441h_15');
      expect(await StorageManager.getCurrentPage(), 85);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'compare against the active edition, zoom together and return without switching',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final prefs = await SharedPreferences.getInstance();
      final original = {for (final k in prefs.getKeys()) k: prefs.get(k)};
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.emerald.toThemeData(),
          home: const MushafPicker(selected: 'madani_1441h_15'),
        ),
      );
      await tester.pumpAndSettle();
      await tap(
        tester,
        find.byKey(const ValueKey('mushaf-indopak_classic_11')),
      );
      await tap(tester, find.text('Compare editions'));
      expect(find.byType(EditionComparison), findsOneWidget);
      expect(find.text('Madani 1441H (15 lines)'), findsOneWidget);
      final samples = tester
          .widgetList<InteractiveViewer>(find.byType(InteractiveViewer))
          .toList();
      expect(samples, hasLength(2));
      final zoom = samples.first.transformationController!;
      expect(samples.last.transformationController, same(zoom));
      await tap(tester, find.byTooltip('Zoom both pages'));
      expect(zoom.value.getMaxScaleOnAxis(), greaterThan(1));
      await tap(tester, find.byTooltip('Reset both pages'));
      expect(zoom.value.isIdentity(), isTrue);
      await tap(tester, find.byTooltip('Change comparison edition'));
      expect(
        find.byKey(const ValueKey('compare-indopak_classic_11')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('compare-madani')), findsNothing);
      await tap(
        tester,
        find.byKey(const ValueKey('compare-indopak_classic_16')),
      );
      expect(find.text('Indo-Pak Classic (16 lines)'), findsOneWidget);
      await tap(tester, find.byTooltip('Zoom both pages'));
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(zoom.value.isIdentity(), isTrue);
      expect(
        tester.getSize(find.byType(InteractiveViewer).first).width,
        greaterThan(350),
      );
      expect(find.text('Indo-Pak Classic (16 lines)'), findsOneWidget);
      await tap(tester, find.byTooltip('Zoom both pages'));
      // Flinging towards a letterboxed edge must never hide the scans.
      final viewer = find.byType(InteractiveViewer).first;
      await tester.drag(viewer, const Offset(-900, 0));
      await tester.pumpAndSettle();
      final viewport = tester.getSize(viewer);
      final middle = zoom.toScene(viewport.center(Offset.zero));
      expect((middle.dx - viewport.width / 2).abs(), lessThan(20));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Download and use · 235 MB'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      await prefs.reload();
      expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, original);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keep appearance controls visible when the columns change', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Settings()));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('Appearance'));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    expect(find.text('Night').hitTestable(), findsOneWidget);
    await t.ensureVisible(find.text('Quran reader'));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(390, 844);
    await t.pumpAndSettle();
    expect(find.text('Fit text in portrait').hitTestable(), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'Day and Night preserve custom opacity and independent overrides',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.padding = const FakeViewPadding(
        left: 59,
        right: 59,
        bottom: 21,
      );
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: Settings()));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(SingleChildScrollView));
      expect(rect.left, greaterThanOrEqualTo(59));
      expect(rect.right, lessThanOrEqualTo(785));
      await tap(tester, find.text('Night'));
      expect(await StorageManager.getDarkMode(), isTrue);
      expect(await StorageManager.getAppDarkMode(), isTrue);
      expect(await StorageManager.getReaderWhiteBackground(), isFalse);
      await tap(tester, find.text('Mushaf Dark Mode'));
      expect(await StorageManager.getDarkMode(), isFalse);
      expect(await StorageManager.getAppDarkMode(), isTrue);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.resetPadding();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Day'));
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      expect(await StorageManager.getDarkMode(), isFalse);
      expect(await StorageManager.getAppDarkMode(), isFalse);
      expect(await StorageManager.getReaderWhiteBackground(), isTrue);
      expect(prefs.getDouble(ReaderGlass.key), .8);
      expect(await StorageManager.getMushaf(), 'madani_1441h_15');
      expect(await StorageManager.getCurrentPage(), 85);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'small screens with double text keep all comparison and recovery controls reachable',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      for (final size in [const Size(320, 568), const Size(568, 320)]) {
        tester.view.physicalSize = size;
        Future<void> show(Widget page) async {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppPalette.blackDark.toThemeData(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(2)),
                child: child!,
              ),
              home: page,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }

        await show(const EditionMatcher());
        await tap(tester, find.text('16'));
        await tap(tester, find.text('Yes'));
        expect(
          find.byKey(const ValueKey('match-indopak_tajweed_16')),
          findsOneWidget,
        );
        await show(const Settings());
        await tap(tester, find.text('Night'));
        await tap(tester, find.text('Day'));
        await show(
          EditionComparison(edition: MushafEdition.of('indopak_tajweed')),
        );
        await tap(tester, find.byTooltip('Change comparison edition'));
        await tap(
          tester,
          find.byKey(const ValueKey('compare-indopak_classic_11')),
        );
        expect(find.text('Indo-Pak Classic (11 lines)'), findsOneWidget);
        await show(
          MushafPicker(
            selected: null,
            onOpened: () {},
            repairEdition: MushafEdition.of('indopak_classic_11'),
          ),
        );
        await tap(tester, find.text('Repair download'));
        expect(find.text('Repair · 235 MB'), findsOneWidget);
        await tap(tester, find.text('Cancel'));
        expect(tester.takeException(), isNull);
      }
    },
  );
}
