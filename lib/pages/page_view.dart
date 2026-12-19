import '../models/mushaf_edition.dart';
import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../utils/cache.dart';
import '../utils/audio_vertical_follower.dart';
import '../components/audio_vertical_viewport.dart';
import '../components/quran_page_turn_view.dart';

class QuranPageView {
  // Spread/adaptive pages use their printed image's native aspect ratio.
  // Phone portrait pages retain v4's full-width, height-only toolbar zoom;
  // highlights and taps share that stretched surface's normalized coordinates.
  static const double pageAspectRatio = 721 / 1058;
  static const double madaniPageAspectRatio = 2096 / 3008;

  static double aspectRatioForMushaf(String mushaf) =>
      MushafEdition.find(mushaf)?.aspectRatio ?? pageAspectRatio;

  static const double minPageScalePortrait = 0.7;
  static const double maxPageScalePortrait = 1.0;
  static const double minPageScaleLandscape = 0.60;
  static const double maxPageScaleLandscape = 1.0;

  static const ColorFilter invertFilter = ColorFilter.matrix([
    -1,
    0,
    0,
    0,
    255,
    0,
    -1,
    0,
    0,
    255,
    0,
    0,
    -1,
    0,
    255,
    0,
    0,
    0,
    1,
    0,
  ]);

  static Widget singlePage({
    required int logicalPage,
    required double pageScale,
    required String Function(int) imagePath,
    required bool isDarkMode,
    double aspectRatio = pageAspectRatio,
    List<Rect> highlightRects = const [],
    List<Rect> endMarkerRects = const [],
    Color highlightColor = const Color(0x5580643B),
    void Function(int logicalPage, double nx, double ny)? onTap,
    VoidCallback? onBackgroundTap,
    ValueChanged<Offset>? onMarginTap,
    TransformationController? transformationController,
    AudioVerticalFollower? verticalFollower,
    ValueChanged<int>? onFocus,
    Widget Function(int, Widget)? wrapLeaf,
    bool fullWidthPortrait = true,
    Rect? viewportBounds,
    bool fitToViewport = false,
  }) {
    final clamped = pageScale.clamp(minPageScalePortrait, maxPageScalePortrait);
    final path = imagePath(logicalPage);
    Widget image = QuranPageCache.getPage(path);

    if (isDarkMode) {
      image = ColorFiltered(colorFilter: invertFilter, child: image);
    }

    return AudioVerticalViewport(
      pages: [logicalPage],
      follower: verticalFollower,
      followAudio: false,
      transformed: true,
      transformationController: transformationController,
      transformIdentity: (
        clamped,
        aspectRatio,
        fullWidthPortrait,
        fitToViewport,
        viewportBounds,
      ),
      builder: (viewport) => _BackgroundTapListener(
        pageSurfaceKey: viewport.pageKey(logicalPage),
        onMarginTap: onMarginTap ?? (_) => onBackgroundTap?.call(),
        builder: (pageSurfaceKey) => LayoutBuilder(
          builder: (context, constraints) {
            // v4 portrait zoom changes height only; phone pages always fill the
            // viewport width. Adaptive single-page regions keep their native ratio.
            final width = fitToViewport
                ? math.min(
                        constraints.maxWidth,
                        constraints.maxHeight * aspectRatio,
                      ) *
                      clamped
                : fullWidthPortrait
                ? constraints.maxWidth
                : math.min(
                    constraints.maxWidth,
                    constraints.maxHeight * clamped * aspectRatio,
                  );
            final content = _PageContent(
              surfaceKey: pageSurfaceKey,
              image: fullWidthPortrait
                  ? FittedBox(fit: BoxFit.fill, child: image)
                  : image,
              aspectRatio: aspectRatio,
              stretchToFit: true,
              highlightRects: highlightRects,
              endMarkerRects: endMarkerRects,
              isDarkMode: isDarkMode,
              highlightColor: highlightColor,
              onTap: onTap == null && onFocus == null
                  ? null
                  : (nx, ny) {
                      onFocus?.call(logicalPage);
                      onTap?.call(logicalPage, nx, ny);
                    },
            );
            final leaf = SizedBox(
              key: ValueKey('quran-page-$logicalPage'),
              width: width,
              height: fullWidthPortrait
                  ? constraints.maxHeight * clamped
                  : width / aspectRatio,
              child: fullWidthPortrait
                  ? QuranPageTurnView.framePortrait(
                      context,
                      logicalPage,
                      width,
                      content,
                    )
                  : content,
            );
            return SizedBox.expand(
              child: InteractiveViewer(
                key: ValueKey(clamped),
                transformationController: viewport.transform,
                onInteractionStart: (_) => QuranPageTurnView.singlePageGesture(
                  context,
                  viewport.transform,
                ),
                onInteractionUpdate: (_) => QuranPageTurnView.singlePageGesture(
                  context,
                  viewport.transform,
                ),
                constrained: false,
                panEnabled:
                    viewport.verticalPanEnabled &&
                    QuranPageTurnView.allowVerticalPan(context),
                panAxis: PanAxis.vertical,
                boundaryMargin: viewport.boundaryMargin,
                minScale: 1,
                maxScale: maxPageScalePortrait / clamped,
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxHeight,
                  child: Center(
                    child: wrapLeaf?.call(logicalPage, leaf) ?? leaf,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  static Widget doublePage({
    required int spreadIndex,
    required String Function(int) imagePath,
    required int totalPages,
    required double pageScale,
    required bool isDarkMode,
    double aspectRatio = pageAspectRatio,
    double? Function(int page)? scanRatio,
    List<Rect> Function(int logicalPage)? highlightFor,
    List<Rect> Function(int logicalPage)? endMarkerFor,
    Color highlightColor = const Color(0x5580643B),
    void Function(int logicalPage, double nx, double ny)? onTap,
    VoidCallback? onBackgroundTap,
    ValueChanged<int>? onFocus,
    Widget Function(int, Widget)? wrapLeaf,
    List<Rect>? pageRegions,
    bool book = false,
    int? rightFilePage,
    int firstPage = 1,
    bool centerShortLandscapeSpread = false,
    bool fitToViewport = false,
    AudioVerticalFollower? verticalFollower,
  }) {
    final rightPageNumber = rightFilePage ?? spreadIndex * 2;
    final leftPageNumber = rightPageNumber + 1;
    int pageAt(int physical) =>
        physical == 0 ? leftPageNumber : rightPageNumber;
    bool visible(int page) => page >= firstPage && page < totalPages;

    // A physical hinge fixes each panel's width, so the wider scan limits
    // the common height there. A continuous spread can share the full width.
    final leftRatio = scanRatio?.call(leftPageNumber);
    final rightRatio = scanRatio?.call(rightPageNumber);
    final spreadRatio = math.max(
      leftRatio ?? rightRatio ?? aspectRatio,
      rightRatio ?? leftRatio ?? aspectRatio,
    );

    Widget buildPage(int index, GlobalKey surfaceKey) {
      final path = imagePath(index);
      Widget image = QuranPageCache.getPage(path);

      if (isDarkMode) {
        image = ColorFiltered(colorFilter: invertFilter, child: image);
      }

      return _PageContent(
        surfaceKey: surfaceKey,
        image: image,
        aspectRatio:
            (index == leftPageNumber ? leftRatio : rightRatio) ?? aspectRatio,
        alignment: index == leftPageNumber
            ? Alignment.centerRight
            : Alignment.centerLeft,
        highlightRects: highlightFor?.call(index) ?? const [],
        endMarkerRects: endMarkerFor?.call(index) ?? const [],
        isDarkMode: isDarkMode,
        highlightColor: highlightColor,
        onTap: onTap == null && onFocus == null
            ? null
            : (nx, ny) {
                onFocus?.call(index);
                if (onTap != null) {
                  onTap(index, nx, ny);
                } else {
                  onBackgroundTap?.call();
                }
              },
      );
    }

    Widget framedPage(
      int index,
      AudioViewportHandle viewport, {
      double? ratio,
    }) {
      final leaf = AspectRatio(
        key: ValueKey('quran-page-$index'),
        aspectRatio: ratio ?? spreadRatio,
        child: buildPage(index, viewport.pageKey(index)),
      );
      return wrapLeaf?.call(index, leaf) ?? leaf;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onBackgroundTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final clamped = pageScale.clamp(
            minPageScaleLandscape,
            maxPageScaleLandscape,
          );
          if (pageRegions != null) {
            // Book zoom is relative to a complete page fitted inside each
            // hinge-safe panel. Use the smaller fitted panel for BOTH pages so
            // navigation clearance or an off-centre hinge cannot change their
            // relative text size. Legacy/iPad spreads retain their width zoom.
            final bookWidth = !book && !fitToViewport
                ? null
                : pageRegions
                          .map(
                            (region) => math.min(
                              region.width,
                              region.height * spreadRatio,
                            ),
                          )
                          .reduce(math.min) *
                      clamped;
            return Stack(
              children: [
                for (var physical = 0; physical < 2; physical++)
                  if (visible(pageAt(physical)))
                    Positioned.fromRect(
                      rect: pageRegions[physical],
                      child: AudioVerticalViewport(
                        pages: [pageAt(physical)],
                        follower: verticalFollower,
                        onScrollFocus: onFocus,
                        transformIdentity: (
                          clamped,
                          spreadRatio,
                          pageRegions[physical],
                          bookWidth,
                        ),
                        builder: (viewport) => bookWidth != null
                            ? Center(
                                child: SizedBox(
                                  width: bookWidth,
                                  child: framedPage(pageAt(physical), viewport),
                                ),
                              )
                            : SingleChildScrollView(
                                controller: viewport.scroll,
                                padding: viewport.scrollPadding,
                                child: Align(
                                  alignment: Alignment.topCenter,
                                  child: SizedBox(
                                    width:
                                        pageRegions[physical].width * clamped,
                                    child: framedPage(
                                      pageAt(physical),
                                      viewport,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ),
              ],
            );
          }
          if (fitToViewport) {
            final width =
                math.min(
                  (constraints.maxWidth - 1) / 2,
                  constraints.maxHeight * spreadRatio,
                ) *
                clamped;
            return AudioVerticalViewport(
              pages: [
                if (visible(leftPageNumber)) leftPageNumber,
                if (visible(rightPageNumber)) rightPageNumber,
              ],
              follower: verticalFollower,
              onScrollFocus: onFocus,
              transformIdentity: (width, spreadRatio, constraints.biggest),
              builder: (viewport) => Center(
                child: Row(
                  textDirection: TextDirection.ltr,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: width,
                      child: visible(leftPageNumber)
                          ? framedPage(leftPageNumber, viewport)
                          : null,
                    ),
                    const SizedBox(width: 1),
                    SizedBox(
                      width: width,
                      child: visible(rightPageNumber)
                          ? framedPage(rightPageNumber, viewport)
                          : null,
                    ),
                  ],
                ),
              ),
            );
          }
          // Marginal marks can make one scan wider. Divide the available
          // paper in proportion to both scans, keeping one common height
          // and the 1px gutter without cropping or padding the outer edges.
          final leftAspect = leftRatio ?? spreadRatio;
          final rightAspect = rightRatio ?? spreadRatio;
          final paperWidth = (constraints.maxWidth - 1) * clamped;
          final leftWidth =
              paperWidth * (leftAspect / (leftAspect + rightAspect));
          final rightWidth = paperWidth - leftWidth;

          return AudioVerticalViewport(
            pages: [
              if (visible(leftPageNumber)) leftPageNumber,
              if (visible(rightPageNumber)) rightPageNumber,
            ],
            follower: verticalFollower,
            onScrollFocus: onFocus,
            transformIdentity: (
              clamped,
              leftAspect,
              rightAspect,
              constraints.biggest,
              centerShortLandscapeSpread,
            ),
            builder: (viewport) {
              final row = Row(
                textDirection: TextDirection.ltr,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: leftWidth,
                    child: visible(leftPageNumber)
                        ? framedPage(
                            leftPageNumber,
                            viewport,
                            ratio: leftAspect,
                          )
                        : null,
                  ),
                  const SizedBox(width: 1),
                  SizedBox(
                    width: rightWidth,
                    child: visible(rightPageNumber)
                        ? framedPage(
                            rightPageNumber,
                            viewport,
                            ratio: rightAspect,
                          )
                        : null,
                  ),
                ],
              );

              // Only vertical scrolling belongs to the spread. A minimum
              // height centres short foldable pages without padding tall ones.
              return SingleChildScrollView(
                controller: viewport.scroll,
                scrollDirection: Axis.vertical,
                padding: viewport.scrollPadding,
                child: centerShortLandscapeSpread
                    ? ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                        ),
                        child: Center(child: row),
                      )
                    : row,
              );
            },
          );
        },
      ),
    );
  }
}

class _PageContent extends StatelessWidget {
  final Key? surfaceKey;
  final Alignment alignment;
  final Widget image;
  final double aspectRatio;
  final bool stretchToFit;
  final List<Rect> highlightRects;
  final List<Rect> endMarkerRects;
  final bool isDarkMode;
  final Color highlightColor;
  final void Function(double nx, double ny)? onTap;

  const _PageContent({
    this.surfaceKey,
    this.alignment = Alignment.center,
    required this.image,
    required this.aspectRatio,
    this.stretchToFit = false,
    required this.highlightRects,
    required this.endMarkerRects,
    required this.isDarkMode,
    required this.highlightColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final h = constraints.maxHeight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTap == null
              ? null
              : (d) {
                  if (w <= 0 || h <= 0) return;
                  onTap!(
                    (d.localPosition.dx / w).clamp(0.0, 1.0),
                    (d.localPosition.dy / h).clamp(0.0, 1.0),
                  );
                },
          child: Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(child: image),
              if (highlightRects.isNotEmpty || endMarkerRects.isNotEmpty)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _HighlightPainter(
                        highlightRects,
                        highlightColor,
                        endMarkerRects,
                        isDarkMode,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (stretchToFit) {
      return SizedBox.expand(key: surfaceKey, child: surface);
    }
    return Align(
      alignment: alignment,
      child: AspectRatio(
        key: surfaceKey,
        aspectRatio: aspectRatio,
        child: surface,
      ),
    );
  }
}

/// Observes taps without adding a recognizer to Flutter's gesture arena.
/// This keeps two-finger scaling entirely owned by [InteractiveViewer].
class _BackgroundTapListener extends StatefulWidget {
  final ValueChanged<Offset> onMarginTap;
  final GlobalKey? pageSurfaceKey;
  final Widget Function(GlobalKey pageSurfaceKey) builder;

  const _BackgroundTapListener({
    required this.onMarginTap,
    required this.builder,
    this.pageSurfaceKey,
  });

  @override
  State<_BackgroundTapListener> createState() => _BackgroundTapListenerState();
}

class _BackgroundTapListenerState extends State<_BackgroundTapListener> {
  final GlobalKey _fallbackSurfaceKey = GlobalKey();
  GlobalKey get _pageSurfaceKey => widget.pageSurfaceKey ?? _fallbackSurfaceKey;
  int? _primaryPointer;
  Offset? _downPosition;
  bool _cancelTap = false;

  void _onPointerDown(PointerDownEvent event) {
    if (_primaryPointer != null) {
      // A second pointer means pinch/zoom, never a background tap.
      _cancelTap = true;
      return;
    }
    _primaryPointer = event.pointer;
    _downPosition = event.position;
    _cancelTap = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _primaryPointer || _downPosition == null) return;
    if ((event.position - _downPosition!).distance > 8) {
      _cancelTap = true;
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _primaryPointer) return;
    if (!_cancelTap && !_pageContains(event.position)) {
      widget.onMarginTap(event.position);
    }
    _resetPointer();
  }

  bool _pageContains(Offset globalPosition) {
    final renderObject = _pageSurfaceKey.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.hasSize) return false;
    final pageRect = MatrixUtils.transformRect(
      renderObject.getTransformTo(null),
      Offset.zero & renderObject.size,
    );
    return pageRect.contains(globalPosition);
  }

  void _resetPointer() {
    _primaryPointer = null;
    _downPosition = null;
    _cancelTap = false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onPointerDown,
      onPointerMove: _onPointerMove,
      onPointerUp: _onPointerUp,
      onPointerCancel: (_) => _resetPointer(),
      child: widget.builder(_pageSurfaceKey),
    );
  }
}

class _HighlightPainter extends CustomPainter {
  final List<Rect> rects;
  final Color color;
  final List<Rect> endMarkerRects;
  final bool dark;

  _HighlightPainter(this.rects, this.color, this.endMarkerRects, this.dark);

  @override
  void paint(Canvas canvas, Size size) {
    RRect region(Rect r) => RRect.fromRectAndRadius(
      Rect.fromLTRB(
        r.left * size.width,
        r.top * size.height,
        r.right * size.width,
        r.bottom * size.height,
      ),
      const Radius.circular(4),
    );
    final paint = Paint()..color = color;
    for (final r in rects) {
      canvas.drawRRect(region(r), paint);
    }
    if (endMarkerRects.isEmpty) return;

    // Preserve black ink on paper and white ink on an inverted scan. The
    // fine outline stays visible even when playback selects the same ayah.
    final green = dark ? const Color(0xff77edbd) : const Color(0xff08754d);
    final mode = dark ? BlendMode.screen : BlendMode.multiply;
    final tint = Paint()
      ..blendMode = mode
      ..color = green.withValues(alpha: .16);
    final outline = Paint()
      ..blendMode = mode
      ..color = green.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    for (final rect in endMarkerRects) {
      final shape = region(rect);
      canvas.drawRRect(shape, tint);
      canvas.drawRRect(shape.deflate(outline.strokeWidth / 2), outline);
    }
  }

  @override
  bool shouldRepaint(_HighlightPainter old) =>
      old.rects != rects ||
      old.color != color ||
      old.endMarkerRects != endMarkerRects ||
      old.dark != dark;
}
