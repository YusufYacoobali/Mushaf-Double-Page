import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/edition_comparison.dart';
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
      expect(find.text('Indo-Pak Classic (16 lines)'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Download and use · 235 MB'), findsOneWidget);
      await tap(tester, find.text('Cancel'));
      await prefs.reload();
      expect({for (final k in prefs.getKeys()) k: prefs.get(k)}, original);
      expect(tester.takeException(), isNull);
    },
  );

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
