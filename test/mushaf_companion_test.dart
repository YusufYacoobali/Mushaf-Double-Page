import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/translation/mushaf_companion.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const id = MushafEdition.replacementId;
  setUpAll(() async {
    await PageAyahIndex.load();
    await AyahRectIndex.ensureLoaded(id);
    await TranslationManager.load();
    await TranslationManager.loadSource('Fateh Jalandhry (Urdu)');
  });

  test('ayah steps visit each reference once in every edition', () {
    for (final edition in MushafEdition.all) {
      final mushaf = edition.id;
      var cursor = CompanionPosition.at(mushaf, (1, 1))!;
      expect(cursor.step(-1), isNull);
      var steps = 0;
      for (var s = 1; s <= quranAyahCounts.length; s++) {
        for (var a = 1; a <= quranAyahCounts[s - 1]; a++) {
          if (cursor.verse != (s, a) ||
              !PageAyahIndex.containsAyah(cursor.page, s, a, mushaf: mushaf)) {
            fail('Lost $s:$a in $mushaf at ${cursor.page}');
          }
          final next = cursor.step(1);
          if (next != null) {
            if (next.step(-1)?.verse != cursor.verse) {
              fail('Cannot step back to $s:$a');
            }
            cursor = next;
          }
          steps++;
        }
      }
      expect(steps, 6236);
      expect(cursor.step(1), isNull);
    }
  });

  test('a continuation preserves the exact leaf but has one translation', () {
    const mushaf = 'indopak_classic_13';
    final last = CompanionPosition.at(mushaf, (2, 13), leaf: 4)!;
    final first = last.continuation(-1)!;
    expect(first.page, 3);
    expect(first.verse, last.verse);
    expect(first.continuation(1)?.page, 4);
    expect(last.step(-1)?.verse, (2, 12));
    expect(first.step(1)?.verse, (2, 14));
    expect(CompanionPosition.at(mushaf, (2, 13), leaf: 100)?.page, 3);
  });

  test('a three-page ayah labels the middle leaf as a continuation', () {
    const mushaf = 'indopak_classic_11';
    final last = CompanionPosition.at(mushaf, (2, 282), leaf: 102)!;
    final middle = last.continuation(-1)!;
    final first = middle.continuation(-1)!;
    expect([first.page, middle.page, last.page], [100, 101, 102]);
    expect(first.continuation(-1), isNull);
    expect(last.continuation(1), isNull);
    expect(last.continuationLabel(middle), 'Previous part on page 93');
    expect(middle.continuationLabel(first), 'Begins on page 92');
    expect(middle.continuationLabel(last), 'Continues on page 94');
    expect(middle.step(1)?.verse, (2, 283));
    expect(middle.step(-1)?.verse, (2, 281));
  });

  testWidgets('tap print, recall, rotate, reveal and return to the same leaf', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    final dir = (await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('companion');
      final scans = await Directory('${root.path}/$id').create();
      await File(
        'assets/mushaf/${id}_preview.webp',
      ).copy('${scans.path}/6.webp');
      return root;
    }))!;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => dir.path,
    );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox());
      binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
      tester.view.reset();
      await tester.runAsync(() => dir.delete(recursive: true));
    });
    final scale = ValueNotifier(1.0);
    addTearDown(scale.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppPalette.emerald.toThemeData(),
        builder: (context, child) => ValueListenableBuilder(
          valueListenable: scale,
          builder: (context, value, _) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(value)),
            child: child!,
          ),
        ),
        home: const Scaffold(body: Text('Reader')),
      ),
    );
    final context = tester.element(find.text('Reader'));
    await tester.runAsync(
      () => precacheImage(FileImage(File('${dir.path}/$id/6.webp')), context),
    );
    final result = MushafCompanion.show(
      context,
      mushaf: id,
      verse: (2, 7),
      page: 6,
    );
    await tester.pumpAndSettle();
    final scan = find.byKey(const ValueKey('companion-scan'));
    expect(scan, findsOneWidget);
    final headerNext = find.descendant(
      of: find.byType(AppBar),
      matching: find.byTooltip('Next ayah'),
    );
    expect(headerNext, findsNothing);
    final bar = find.byType(AppBar);
    expect(tester.getTopLeft(bar).dy, 0);
    final translation = TranslationManager.getSurah(2);
    expect(find.text(translation[7]!), findsOneWidget);
    final frame = tester.getRect(scan);
    final ink = AyahRectIndex.rectsFor(6, 2, 8, mushaf: id).first.center;
    await tester.tapAt(
      frame.topLeft + Offset(frame.width * ink.dx, frame.height * ink.dy),
    );
    await tester.pumpAndSettle();
    expect(find.text(translation[8]!), findsOneWidget);
    const second = 'Fateh Jalandhry (Urdu)';
    final urdu = TranslationManager.getSurah(2, source: second);
    await tester.tap(find.byTooltip('Choose translation'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(second));
    await tester.pumpAndSettle();
    await tester.tap(find.text(second));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text(translation[8]!), findsOneWidget);
    expect(find.text(urdu[8]!), findsOneWidget);
    await tester.tap(find.byTooltip('Recall before revealing translation'));
    await tester.pumpAndSettle();
    expect(find.text(translation[8]!), findsNothing);
    expect(find.text(urdu[8]!), findsNothing);
    for (final size in [const Size(1024, 768), const Size(844, 390)]) {
      tester.view.physicalSize = size;
      tester.view.padding = const FakeViewPadding(
        left: 59,
        right: 59,
        bottom: 21,
      );
      await tester.pumpAndSettle();
      expect(headerNext, findsOneWidget);
      final bounds = tester.getRect(bar);
      expect(bounds.bottom, size.height - 21);
      expect(bounds.left, greaterThanOrEqualTo(59));
      expect(bounds.right, lessThanOrEqualTo(size.width - 59));
      for (final tooltip in [
        'Back',
        'Next ayah',
        'Previous ayah',
        'Show full Arabic text',
      ]) {
        final button = find.byTooltip(tooltip).hitTestable();
        expect(button, findsOneWidget);
        expect(bounds.contains(tester.getCenter(button)), isTrue);
      }
    }
    await tester.tap(headerNext);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open 2:9 in Mushaf'), findsOneWidget);
    await tester.tap(find.byTooltip('Previous ayah'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Open 2:8 in Mushaf'), findsOneWidget);
    tester.view.resetPadding();
    await tester.pumpAndSettle();
    final nextIcon = find.descendant(
      of: headerNext,
      matching: find.byIcon(Icons.chevron_left_rounded),
    );
    expect(tester.widget<Icon>(nextIcon).color, AppPalette.emerald.onAccent);
    expect(find.text('Reveal translation'), findsOneWidget);
    await tester.tap(find.text('Reveal translation'));
    await tester.pumpAndSettle();
    expect(find.text(translation[8]!), findsOneWidget);
    expect(find.text(urdu[8]!), findsOneWidget);
    await tester.tap(find.byTooltip('Choose translation'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Swap translation order'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.text(urdu[8]!)).dy,
      lessThan(tester.getTopLeft(find.text(translation[8]!)).dy),
    );
    // Confirming an unchanged pair must not hide a revealed answer.
    await tester.tap(find.byTooltip('Choose translation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text(translation[8]!), findsOneWidget);
    scale.value = 2;
    await tester.pumpAndSettle();
    ScrollPosition meaning() => Scrollable.of(
      tester.element(find.byTooltip('Choose translation')),
    ).position;
    expect(meaning().maxScrollExtent, greaterThan(80));
    meaning().jumpTo(80);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(bar).dy, 0);
    expect(headerNext, findsNothing);
    expect(meaning().pixels, closeTo(80, 1));
    await tester.tap(find.byTooltip('Next ayah'));
    await tester.pumpAndSettle();
    expect(meaning().pixels, 0);
    expect(find.text(translation[9]!), findsNothing);
    expect(find.text('Reveal translation'), findsOneWidget);
    for (final size in [
      const Size(320, 568),
      const Size(420, 320),
      const Size(568, 280),
    ]) {
      tester.view.physicalSize = size;
      scale.value = 2;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byTooltip('Open 2:9 in Mushaf').hitTestable(),
        findsOneWidget,
      );
    }
    await tester.tap(find.byTooltip('Open 2:9 in Mushaf'));
    await tester.pumpAndSettle();
    expect(await result, (2, 9, 6));
  });
}
