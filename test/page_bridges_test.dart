import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/bridges/page_bridges.dart';
import 'package:mushaf_two_page/bridges/page_turn.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const id = 'indopak_classic_13';
  final edition = MushafEdition.of(id);
  late Directory directory;
  File scan(int page) => File('${directory.path}/$id/$page.webp');

  setUpAll(() async {
    await PageAyahIndex.load();
    await AyahRectIndex.load();
    directory = await Directory.systemTemp.createTemp('page-turns');
    await scan(3).parent.create();
    // Use the edition's bundled third scan as a local file fixture. Other
    // files stand in for downloads, not for visual verification of the text.
    for (final page in [1, 2, 3, 4, 5, 6]) {
      await File(edition.preview).copy(scan(page).path);
    }
  });
  tearDownAll(() => directory.delete(recursive: true));

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      paths,
      (_) async => directory.path,
    );
  });
  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(paths, null);
  });

  test(
    'every viewport boundary clears all mapped ayah lines, including split verses',
    () {
      for (final edition in MushafEdition.all) {
        expect(PageTurn(edition, 0).page, edition.firstAyahPage);
        expect(PageTurn(edition, edition.fileCount).next, edition.lastAyahPage);
        for (
          var page = edition.firstAyahPage;
          page < edition.lastAyahPage;
          page++
        ) {
          final turn = PageTurn(edition, page);
          for (final reveal in [false, true]) {
            final regions = AyahRectIndex.forPage(
              reveal ? turn.next : turn.page,
              mushaf: edition.id,
            );
            final edge = reveal ? regions.first : regions.last;
            final verse = reveal ? turn.opening : turn.ending;
            final reason = '${edition.id} $page reveal=$reveal';
            expect(verse, (surah: edge.surah, ayah: edge.ayah), reason: reason);
            final window = turn.viewport(reveal: reveal);
            expect(window.top, inInclusiveRange(0, window.bottom));
            expect(window.bottom, lessThanOrEqualTo(1));
            if (!reveal) {
              final last = regions
                  .expand((region) => region.rects)
                  .map((rect) => rect.bottom)
                  .reduce((a, b) => a > b ? a : b);
              expect(window.bottom, greaterThanOrEqualTo(last), reason: reason);
            }
            for (final boundary in [window.top, window.bottom]) {
              expect(
                regions
                    .expand((r) => r.rects)
                    .any(
                      (rect) => rect.top < boundary && boundary < rect.bottom,
                    ),
                isFalse,
                reason: reason,
              );
            }
            final fraction = turn.fraction(reveal: reveal);
            expect(fraction, inInclusiveRange(.01, 1), reason: reason);
            final cut = reveal ? fraction : 1 - fraction;
            expect(
              regions
                  .expand((r) => r.rects)
                  .any((r) => r.top < cut && cut < r.bottom),
              isFalse,
              reason: reason,
            );
          }
        }
      }
    },
  );

  test(
    'saved turns ignore corrupt or out of range pages and stay per edition',
    () async {
      SharedPreferences.setMockInitialValues({
        'page_turns.$id': <String>['847', 'x', '11', '0', '3', '11', '4'],
      });
      final prefs = await SharedPreferences.getInstance();
      final saved = TurnReview(edition, prefs);
      expect(saved.read(), [3, 4, 11]);
      await saved.save([3, 11]);
      expect(TurnReview(edition, prefs).read(), [3, 11]);
      expect(TurnReview(MushafEdition.of('madani'), prefs).read(), isEmpty);
    },
  );

  Future<void> open(
    WidgetTester tester, {
    int page = 3,
    double scale = 1,
    AppPalette palette = AppPalette.emerald,
    void Function((int, int, int)?)? onResult,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: palette.toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                final result = await Navigator.push<(int, int, int)>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PageBridges(mushaf: id, page: page),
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
    final context = tester.element(find.byType(Scaffold));
    await tester.runAsync(() async {
      for (final file in page < 3 ? [1, 2] : [3, 4, 5, 6]) {
        await precacheImage(FileImage(scan(file)), context);
      }
    });
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder item) async {
    await tester.ensureVisible(item);
    await tester.tap(item);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  for (final (page, size) in [
    (1, const Size(812, 375)), // An ornamental opening with a tall header.
    (3, const Size(640, 300)), // A split ayah at the top of an ordinary scan.
  ]) {
    testWidgets(
      'landscape reveal keeps the first printed line visible at $size',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await open(tester, page: page);
        await tap(tester, find.text('Reveal next page'));

        final viewport = tester.getRect(find.byType(SingleChildScrollView));
        final image = tester.getRect(
          find.descendant(
            of: find.byKey(ValueKey(scan(page + 1).path)),
            matching: find.byType(RawImage),
          ),
        );
        final first = AyahRectIndex.forPage(
          page + 1,
          mushaf: id,
        ).first.rects.first;
        expect(
          image.top + image.height * first.top,
          greaterThanOrEqualTo(viewport.top),
        );
        expect(
          image.top + image.height * first.bottom,
          lessThanOrEqualTo(viewport.bottom),
        );
      },
    );
  }

  testWidgets(
    'hides the next scan, zooms original, then opens the correct side of a split ayah',
    (tester) async {
      (int, int, int)? target;
      await open(tester, onResult: (result) => target = result);
      expect(find.text('Split ayah · 2:13'), findsOneWidget);
      expect(find.byKey(ValueKey(scan(3).path)), findsOneWidget);
      expect(find.byKey(ValueKey(scan(4).path)), findsNothing);
      expect(find.text('Continues 2:13'), findsNothing);
      await tap(tester, find.byTooltip('Zoom page 4'));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tap(tester, find.byTooltip('Zoom in'));
      await tap(tester, find.byTooltip('Fit page'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tap(tester, find.text('Reveal next page'));
      expect(find.byKey(ValueKey(scan(4).path)), findsOneWidget);
      expect(find.text('Continues 2:13'), findsOneWidget);
      await tap(tester, find.text('Read in context'));
      expect(target, (2, 13, 4));
    },
  );

  testWidgets(
    'only reveals the complete accessible text after recall, once per split ayah',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final longVerse = 'Complete verse fixture ' * 30;
      const channel = MethodChannel('com.tekartik.sqflite');
      databaseFactory = databaseFactorySqflitePlugin;
      binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        if (call.method == 'openDatabase') return {'id': 1};
        if (call.method == 'query') {
          return {
            'columns': ['ayah', 'text'],
            'rows': [
              [13, longVerse],
            ],
          };
        }
        return null;
      });
      addTearDown(
        () => binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      await tester.runAsync(() => ArabicTextManager.getSurah(2));

      await open(tester);
      final read = find.byTooltip('Read full ayahs');
      expect(read, findsNothing);
      await tap(tester, find.text('Reveal next page'));
      await tap(tester, read);
      expect(find.text('Across both pages · 2:13'), findsOneWidget);
      final text = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(text.data, longVerse);
      expect(text.textDirection, TextDirection.rtl);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      final close = find.byTooltip('Close text').hitTestable();
      final pinned = tester.getCenter(close);
      final label = find.text('Across both pages · 2:13');
      final before = tester.getTopLeft(label).dy;
      await tester.drag(label, const Offset(0, -120));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(label).dy, lessThan(before));
      expect(tester.getCenter(close), pinned);
      await tap(tester, close);
      await tap(tester, find.text('Hide next page'));
      expect(read, findsNothing);
    },
  );

  testWidgets(
    'saved review skips unflagged joins and resets the answer when moving',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await open(tester, scale: 1.7, palette: AppPalette.blackDark);
      await tap(tester, find.text('Save for review'));
      await tap(tester, find.byTooltip('Next turn'));
      await tap(tester, find.byTooltip('Next turn'));
      await tap(tester, find.text('Save for review'));
      await tap(tester, find.byTooltip('Saved turns'));
      await tap(tester, find.text('Pages 4–5'));
      expect(find.text('Saved turn 1 of 2'), findsOneWidget);
      await tap(tester, find.text('Reveal next page'));
      tester.view.physicalSize = const Size(812, 375);
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Next turn'));
      expect(find.byKey(ValueKey(scan(5).path)), findsOneWidget);
      expect(find.byKey(ValueKey(scan(6).path)), findsNothing);
      await tap(tester, find.text('Saved for review'));
      expect(
        TurnReview(edition, await SharedPreferences.getInstance()).read(),
        [3],
      );
      expect(find.text('Saved turn 1 of 1'), findsOneWidget);
      expect(find.byKey(ValueKey(scan(3).path)), findsOneWidget);
      expect(find.byKey(ValueKey(scan(4).path)), findsNothing);
      await tap(tester, find.text('Saved for review'));
      expect(find.textContaining('Saved turn '), findsNothing);
    },
  );

  testWidgets(
    'missing scan offers recovery guidance without revealing another page',
    (tester) async {
      await open(tester, page: 6);
      await tester.tap(find.text('Reveal next page'));
      final missing = find.textContaining('could not open');
      for (var i = 0; i < 100 && missing.evaluate().isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 15)),
        );
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(missing, findsOneWidget);
      expect(find.textContaining('Pick Mushaf'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'printed page picker respects edition offset and enters saved review',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await open(tester);
      await tap(tester, find.text('Choose page'));
      await tester.enterText(find.byType(TextField), '848');
      await tap(tester, find.text('Practise'));
      expect(find.text('Enter a page in this range.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '\u200f٦');
      await tester.pumpAndSettle();
      expect(find.text('Enter a page in this range.'), findsNothing);
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      await tap(tester, find.text('Practise'));
      expect(find.byKey(ValueKey(scan(5).path)), findsOneWidget);
      expect(find.byKey(ValueKey(scan(6).path)), findsNothing);
      await tap(tester, find.text('Save for review'));
      await tap(tester, find.byTooltip('Saved turns'));
      await tap(tester, find.text('Review 1 turn'));
      expect(find.text('Saved turn 1 of 1'), findsOneWidget);
      await tap(tester, find.text('Reveal next page'));
      final cue = tester.getCenter(find.byKey(ValueKey(scan(5).path)));
      final answer = tester.getCenter(find.byKey(ValueKey(scan(6).path)));
      expect(cue.dx, greaterThan(answer.dx));
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('Hide next page'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('Indo-Pak cue leaves its catchword outside the viewport', () {
    final window = PageTurn(edition, 3).viewport(reveal: false);
    expect(window.bottom, greaterThan(.939));
    expect(window.bottom, lessThan(.96));
  });

  testWidgets('empty saved view starts a normal turn from a printed number', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Choose page').hitTestable(), findsOneWidget);
    await tap(tester, find.byTooltip('Saved turns'));
    await tap(tester, find.text('Choose page'));
    await tester.enterText(find.byType(TextField), '۶');
    await tap(tester, find.text('Practise'));
    expect(find.byKey(ValueKey(scan(5).path)), findsOneWidget);
    expect(find.textContaining('Saved turn '), findsNothing);
    await tap(tester, find.text('Reveal next page'));
    expect(find.text('Read in context').hitTestable(), findsOneWidget);
  });

  testWidgets('zoom follows the same part of the scan across rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await open(tester);
    expect(find.text('Continue ayah 2:13 from memory.'), findsOneWidget);
    await tap(tester, find.byTooltip('Zoom page 4'));
    final viewer = find.byType(InteractiveViewer);
    final scan = find.descendant(
      of: viewer,
      matching: find.byType(AspectRatio),
    );
    double fraction() {
      final bounds = tester.getRect(scan);
      return (tester.getCenter(viewer).dy - bounds.top) / bounds.height;
    }

    await tap(tester, find.byTooltip('Zoom in'));
    final focus = fraction();
    expect(focus, greaterThan(.5));
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fit page').hitTestable(), findsOneWidget);
    expect(fraction(), closeTo(focus, .01));
    await tap(tester, find.byTooltip('Fit page'));
    expect(fraction(), closeTo(.5, .01));
    // Tapping the blank margin must not enlarge an empty area.
    final margin = tester.getRect(viewer).centerLeft + const Offset(16, 0);
    await tester.tapAt(margin);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(margin);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Fit page'), findsOneWidget);
    expect(tester.getRect(scan).contains(tester.getCenter(viewer)), isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Reveal next page'), findsOneWidget);
    expect(find.text('Continues 2:13'), findsNothing);
  });
}
