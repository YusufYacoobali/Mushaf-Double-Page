import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/pages/tasbeeh.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/tasbeeh_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('rapid count and undo work before the display refreshes', (
    tester,
  ) async {
    final store = TasbeehStore();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        home: TasbeehPage(store: store),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Undo'));
    await tester.tap(find.byTooltip('Reset'));
    expect(store.count, BigInt.zero);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.bySemanticsLabel('Count dhikr'));
    expect(store.count, BigInt.one);
    await tester.tap(find.byTooltip('Undo'));
    expect(store.count, BigInt.zero);
    await tester.pumpWidget(const SizedBox());
    await store.flush();
    store.dispose();
  });

  testWidgets(
    'rotation, nested Back and reopening preserve the selected RTL phrase and count',
    (tester) async {
      final store = TasbeehStore();
      const label = '«تجربة»';
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppPalette.blackDark.toThemeData(),
          builder: (ctx, child) => MediaQuery(
            data: MediaQuery.of(
              ctx,
            ).copyWith(textScaler: const TextScaler.linear(1.5)),
            child: child!,
          ),
          home: TasbeehPage(store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tap(tester, find.text('SubhanAllah'));
      await tap(tester, find.text('Custom dhikr'));
      await tester.enterText(find.byType(TextField), label);
      tester.view.physicalSize = const Size(568, 320);
      tester.view.viewInsets = const FakeViewPadding(bottom: 165);
      await tester.pumpAndSettle();
      final input = tester.widget<TextField>(find.byType(TextField));
      expect(input.textDirection, TextDirection.rtl);
      expect(input.controller!.text, label);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('Choose your dhikr'), findsOneWidget);
      expect(store.dhikrs.where((d) => d.custom), isEmpty);
      await tap(tester, find.text('Custom dhikr'));
      await tester.enterText(find.byType(TextField), label);
      await tap(tester, find.text('Save'));
      expect(store.selected.label, label);
      final counter = find.bySemanticsLabel('Count dhikr');
      expect(tester.getRect(counter).bottom, lessThanOrEqualTo(320));
      await tap(tester, counter);
      expect(store.count, BigInt.one);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tap(tester, find.text(label));
      await tap(tester, find.byTooltip('Edit saved phrases'));
      await tap(tester, find.byTooltip('Delete $label'));
      await back(tester);
      expect(find.byTooltip('Rename $label'), findsOneWidget);
      await back(tester);
      expect(find.text('Choose your dhikr'), findsOneWidget);
      await back(tester);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await store.flush();
      store.dispose();
      final reopened = TasbeehStore();
      await reopened.restore();
      expect(reopened.selected.label, label);
      expect(reopened.count, BigInt.one);
      reopened.dispose();
      expect(tester.takeException(), isNull);
    },
  );
}
