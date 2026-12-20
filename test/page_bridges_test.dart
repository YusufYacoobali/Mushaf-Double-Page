import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/bridges/page_bridges.dart';
import 'package:mushaf_two_page/bridges/page_turn.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  Future<void> open(
    WidgetTester tester, {
    int page = 3,
    double scale = 1,
    AppPalette palette = AppPalette.emerald,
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
              onPressed: () => showPageTurn(context, mushaf: id, page: page),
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
    if (page == 6) {
      // The intentionally missing scan needs real I/O before the loading
      // indicator can settle.
      await tester.pump();
      return;
    }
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
    'page preview shows the split verse across both printed pages without an extra quiz',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      await open(tester);
      expect(find.text('Pages 4–5'), findsOneWidget);
      expect(find.text('Split ayah · 2:13'), findsOneWidget);
      expect(find.text('Continues 2:13'), findsOneWidget);
      expect(find.text('Save for review'), findsNothing);
      expect(find.text('Choose page'), findsNothing);
      final first = find.byKey(ValueKey(scan(3).path));
      final second = find.byKey(ValueKey(scan(4).path));
      expect(tester.getCenter(first).dy, lessThan(tester.getCenter(second).dy));
      tester.view.physicalSize = const Size(844, 390);
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(first).dx,
        greaterThan(tester.getCenter(second).dx),
      );
      await tap(tester, find.byType(CloseButton));
      expect(find.byType(CloseButton), findsNothing);
    },
  );

  testWidgets('large text keeps both scan controls reachable', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await open(tester, scale: 1.7, palette: AppPalette.blackDark);
    await tap(tester, find.byTooltip('Zoom page 5'));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(CloseButton).hitTestable(), findsOneWidget);
  });

  testWidgets(
    'missing scan offers recovery guidance without revealing another page',
    (tester) async {
      await open(tester, page: 6);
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

  test('Indo-Pak cue leaves its catchword outside the viewport', () {
    final window = PageTurn(edition, 3).viewport(reveal: false);
    expect(window.bottom, greaterThan(.939));
    expect(window.bottom, lessThan(.96));
  });

  testWidgets('zoom follows the same part of the scan across rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await open(tester);
    expect(find.text('Split ayah · 2:13'), findsOneWidget);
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
    expect(find.text('Pages 4–5'), findsOneWidget);
    expect(find.text('Continues 2:13'), findsOneWidget);
  });
}
