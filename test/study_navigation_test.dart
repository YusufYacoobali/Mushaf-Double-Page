import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation_modal.dart';
import 'package:mushaf_two_page/parallels/parallel_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _showStudy(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  int pagesPerView = 1,
}) async {
  const mushaf = 'indopak_tajweed';
  SharedPreferences.setMockInitialValues({
    'show_arabic': false,
    'tafseer_selected': <String>[],
  });
  await tester.runAsync(() async {
    await PageAyahIndex.ensureLoaded(mushaf);
    await TranslationManager.load();
    await ParallelIndex.load();
  });
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: TranslationModal(
        logicalPage: 5,
        mushaf: mushaf,
        pagesPerView: pagesPerView,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final list = find.byType(ListView);
  final bar = find.byType(AppBar);
  final left = find.byIcon(Icons.chevron_left_rounded);
  final right = find.byIcon(Icons.chevron_right_rounded);
  final text = find.byType(SelectableText).first;

  testWidgets(
    'Study swipes turn pages in the same direction as the arrows',
    (tester) async {
      await _showStudy(tester);
      expect(
        tester.getRect(bar).bottom,
        lessThanOrEqualTo(tester.getRect(list).top),
      );
      expect(
        tester.getRect(left).top,
        greaterThanOrEqualTo(tester.getRect(list).bottom),
      );
      expect(find.text('Page 5 of 850'), findsOneWidget);
      await tester.fling(text, const Offset(140, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Page 6 of 850'), findsOneWidget);
      await tester.tap(right);
      await tester.pumpAndSettle();
      expect(find.text('Page 5 of 850'), findsOneWidget);
      await tester.tap(left);
      await tester.pumpAndSettle();
      expect(find.text('Page 6 of 850'), findsOneWidget);
      await tester.fling(text, const Offset(-140, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Page 5 of 850'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
  );

  testWidgets('Study text still scrolls vertically and supports long press', (
    tester,
  ) async {
    await _showStudy(tester);
    await tester.drag(text, const Offset(0, -110));
    await tester.pumpAndSettle();
    expect(tester.widget<ListView>(list).controller!.offset, greaterThan(0));
    await tester.longPressAt(tester.getTopLeft(text) + const Offset(12, 12));
    await tester.pumpAndSettle();
    final field = tester.widget<EditableText>(find.byType(EditableText).first);
    expect(field.controller.selection.isCollapsed, isFalse);
    expect(find.text('Page 5 of 850'), findsOneWidget);
  });

  testWidgets('Study keeps the full landscape toolbar inside the safe bottom', (
    tester,
  ) async {
    await _showStudy(tester, size: const Size(844, 390), pagesPerView: 2);
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding(
      left: 59,
      right: 59,
      bottom: 21,
    );
    await tester.pumpAndSettle();
    final bounds = tester.getRect(bar);
    expect(bounds.bottom, 390 - 21);
    expect(tester.getRect(list).bottom, lessThanOrEqualTo(bounds.top));
    for (final item in [
      find.byType(BackButton),
      find.text('Al-Baqarah'),
      left,
      find.text('Pages 5–6 of 850'),
      right,
      find.text('Tools'),
      find.byTooltip('Translation settings'),
    ]) {
      expect(bounds.contains(tester.getCenter(item)), isTrue);
      expect(tester.getRect(item).left, greaterThanOrEqualTo(59));
      expect(tester.getRect(item).right, lessThanOrEqualTo(844 - 59));
    }
    await tester.drag(list, const Offset(40, 0));
    await tester.pumpAndSettle();
    expect(find.text('Pages 5–6 of 850'), findsOneWidget);
    await tester.drag(list, const Offset(200, 0));
    await tester.pumpAndSettle();
    expect(find.text('Pages 7–8 of 850'), findsOneWidget);
    tester.view.padding = tester.view.viewPadding = const FakeViewPadding();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('Pages 7–8 of 850'), findsOneWidget);
    expect(
      tester.getRect(bar).bottom,
      lessThanOrEqualTo(tester.getRect(list).top),
    );
  });

  testWidgets('Study uses the same swipe direction for whole-surah batches', (
    tester,
  ) async {
    await _showStudy(tester, size: const Size(568, 320));
    expect(tester.getRect(bar).contains(tester.getCenter(left)), isTrue);
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Al-Baqarah').last);
    await tester.pumpAndSettle();
    expect(find.text('Ayahs 1–20 of 286'), findsOneWidget);
    await tester.fling(list, const Offset(-140, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Ayahs 1–20 of 286'), findsOneWidget);
    await tester.fling(list, const Offset(140, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.text('Ayahs 21–40 of 286'), findsOneWidget);
  });
}
