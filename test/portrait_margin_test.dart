import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/quran_page_turn_view.dart';
import 'package:mushaf_two_page/utils/ayah_rect_index.dart';
import 'package:mushaf_two_page/utils/reader_layout.dart';
import 'package:mushaf_two_page/utils/reader_paging.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const edition = 'madani_1441h_15';
  EdgeInsets margins(int page) => AyahRectIndex.portraitMargins(edition, page);

  setUpAll(() => AyahRectIndex.ensureLoaded(edition));

  test('Madani 1441H preserves type width and excludes decorated openings', () {
    expect(margins(4), EdgeInsets.zero);
    expect(margins(5), EdgeInsets.zero);
    expect(margins(523), EdgeInsets.zero);
    expect(margins(522).right, greaterThan(.12));
    expect(margins(522).left, 0);
    expect(margins(275).left, greaterThan(.12));
    expect(margins(275).right, 0);
    expect(AyahRectIndex.portraitMargins('unknown', 522), EdgeInsets.zero);

    double relativeWidth(int page) {
      final regions = AyahRectIndex.forPage(page, mushaf: edition);
      var left = 1.0, right = 0.0;
      for (final region in regions) {
        for (final r in region.rects) {
          if (r.left < left) left = r.left;
          if (r.right > right) right = r.right;
        }
      }
      return (right - left) / (1 - margins(page).horizontal);
    }

    expect(relativeWidth(522), closeTo(relativeWidth(523), .005));
  });

  for (final page in [275, 522]) {
    testWidgets('page $page reveals its margin then resumes normal turns', (
      tester,
    ) async {
      const size = Size(390, 844);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final layout = ReaderLayout.resolve(size: size);
      final paging = ReaderPaging(initialPage: page, lastPage: 607)
        ..configure(layout.pageMode);
      final transform = TransformationController();
      final turns = <int>[];
      Offset? tapped;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: size, disableAnimations: true),
            child: QuranPageTurnView(
              paging: paging,
              layout: layout,
              layoutIdentity: size,
              portraitMargins: margins,
              isDarkMode: false,
              onPageChanged: turns.add,
              buildSurface: (index, active, wrap) => Builder(
                builder: (context) {
                  final number = paging.firstPageAt(index);
                  void drag() => QuranPageTurnView.singlePageGesture(
                    context,
                    transform,
                  );
                  return InteractiveViewer(
                    transformationController: transform,
                    panAxis: PanAxis.vertical,
                    onInteractionStart: (_) => drag(),
                    onInteractionUpdate: (_) => drag(),
                    child: wrap(
                      number,
                      QuranPageTurnView.framePortrait(
                        context,
                        number,
                        size.width,
                        GestureDetector(
                          key: ValueKey('scan-$number'),
                          onTapUp: (event) => tapped = event.localPosition,
                          child: const ColoredBox(color: Colors.white),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      final scan = find.byKey(ValueKey('scan-$page'));
      final rest = tester.getRect(scan);
      expect(rest.width, greaterThan(size.width));
      final onLeft = margins(page).left > 0;
      await tester.dragFrom(
        Offset(onLeft ? 24 : size.width - 24, 400),
        Offset(onLeft ? 165 : -165, 0),
      );
      await tester.pump();
      final revealed = tester.getRect(scan);
      if (onLeft) {
        expect(revealed.left, closeTo(0, .01));
      } else {
        expect(revealed.right, closeTo(size.width, .01));
      }
      expect(turns, isEmpty);
      expect(paging.settled, isTrue);
      await tester.tapAt(const Offset(150, 400));
      expect(tapped!.dx, closeTo(150 - revealed.left, .01));
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(tester.getRect(scan), rest);
      await tester.dragFrom(const Offset(188, 400), const Offset(172, 0));
      await tester.pumpAndSettle();
      expect(turns, [page + 1]);
      await tester.pumpWidget(const SizedBox.shrink());
      transform.dispose();
      paging.dispose();
    });
  }
}
