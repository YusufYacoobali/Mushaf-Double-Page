import 'dart:io';

import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../pages/page_view.dart';
import '../utils/app_palette.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/surah_mapper.dart';
import 'page_turn.dart';

class BridgeScan extends StatelessWidget {
  const BridgeScan({
    super.key,
    required this.turn,
    required this.reveal,
    required this.directory,
    required this.inverted,
    this.openingHeight,
  });

  final PageTurn turn;
  final bool reveal;
  final double? openingHeight;
  final Directory directory;
  final bool inverted;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final edition = turn.edition;
    final page = reveal ? turn.next : turn.page;
    final number = edition.printedNumber(page);
    final reference = reveal ? turn.opening : turn.ending;
    final name = surahNameFromNumber(reference.surah, edition.id);
    final ref = '${reference.surah}:${reference.ayah}';
    final phrase = !reveal
        ? turn.continues
              ? 'Split ayah ·'
              : 'Ends at'
        : turn.continues
        ? 'Continues'
        : 'Starts at';
    final window = turn.viewport(reveal: reveal);
    final portion = window.bottom - window.top;
    final alignment = portion == 1
        ? 0.0
        : (2 * window.top / (1 - portion) - 1).clamp(-1.0, 1.0);
    final height = MediaQuery.sizeOf(context).height;
    final compact = height <= 450;
    // A tall ornamental opening can otherwise put the end of the cue
    // below the reveal button in landscape. Preserve the whole text block,
    // leaving room for both toolbars and the scan heading.
    final fitOpening =
        (compact || openingHeight != null) &&
        page <= edition.firstAyahPage + 1 &&
        window.top > 0 &&
        window.bottom < 1;
    final maxOpeningHeight =
        openingHeight ?? (height - 225).clamp(135.0, 225.0);
    final ratio =
        AyahRectIndex.pageAspectRatio(edition.id, page) ?? edition.aspectRatio;
    final file = File('${directory.path}/${edition.id}/$page.webp');

    final scan = Image.file(
      file,
      key: ValueKey(file.path),
      width: double.infinity,
      fit: BoxFit.fitWidth,
      errorBuilder: (_, _, _) => _MissingScan(number),
      frameBuilder: (context, image, frame, synchronous) {
        if (frame == null) {
          return AspectRatio(
            aspectRatio: ratio / portion,
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        // Keep the original scan intact. Only the viewport changes, and
        // opening it always provides access to the complete page.
        final viewport = ClipRect(
          child: Align(
            alignment: Alignment(0, alignment),
            heightFactor: portion,
            child: _ink(image, inverted),
          ),
        );
        // Mark the open edge explicitly, outside the ink. No fade or overlay
        // is ever placed on top of the original scan.
        final gutter = ExcludeSemantics(
          child: Row(
            children: [
              const Expanded(child: Divider()),
              Expanded(
                flex: 3,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Text(
                    'View full page',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const Expanded(child: Divider()),
            ],
          ),
        );
        if (compact || fitOpening) return viewport;
        return Column(
          children: [if (!reveal) gutter, viewport, if (reveal) gutter],
        );
      },
    );

    void zoom() => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => _ZoomPage(
          ratio: ratio,
          number: number,
          file: file,
          inverted: inverted,
          reveal: reveal,
        ),
      ),
    );

    return Semantics(
      button: true,
      label:
          'Open full page $number. $phrase $name, surah ${reference.surah}, ayah ${reference.ayah}.',
      onTap: zoom,
      child: Material(
        color: p.surfaceRaised,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.border),
          borderRadius: BorderRadius.circular(22),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: zoom,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExcludeSemantics(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, 4, 8, reveal ? 10 : 2),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Page $number  ·  $name',
                                style: TextStyle(
                                  fontSize: compact ? 16 : 17,
                                  fontWeight: FontWeight.w600,
                                  color: p.accent,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$phrase $ref',
                                style: TextStyle(
                                  color: p.gold,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tooltip(
                          message: 'Zoom page $number',
                          child: const GlassIcon(Icons.zoom_in_rounded),
                        ),
                      ],
                    ),
                  ),
                ),
                if (fitOpening)
                  Center(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: maxOpeningHeight * ratio / portion,
                      ),
                      child: scan,
                    ),
                  )
                else
                  scan,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _ink(Widget image, bool inverted) => inverted
    ? ColorFiltered(
        colorFilter: QuranPageView.invertFilter,
        child: ColoredBox(color: Colors.white, child: image),
      )
    : ColoredBox(color: Colors.white, child: image);

class _MissingScan extends StatelessWidget {
  const _MissingScan(this.number);
  final int number;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        'Page $number could not open. Check this edition in Settings → Pick Mushaf.',
        textAlign: TextAlign.center,
      ),
    ),
  );
}

class _ZoomPage extends StatefulWidget {
  const _ZoomPage({
    required this.number,
    required this.ratio,
    required this.file,
    required this.inverted,
    required this.reveal,
  });
  final int number;
  final double ratio;
  final File file;
  final bool inverted, reveal;

  @override
  State<_ZoomPage> createState() => _ZoomPageState();
}

class _ZoomPageState extends State<_ZoomPage> {
  final _controller = TransformationController();
  Size? _size;
  Offset? _tap;

  Rect _page(Size size) => Alignment.center.inscribe(
    applyBoxFit(BoxFit.contain, Size(widget.ratio, 1), size).destination,
    Offset.zero & size,
  );

  void _place(Size size, Offset focus, double scale, {double vertical = .5}) {
    // Clamp to the printed page. A double tap in the margin should
    // never zoom into an empty portion of the screen.
    final frame = _page(size);
    double shift(double extent, double start, double end, double target) =>
        (end - start) * scale <= extent
        ? (extent - (start + end) * scale) / 2
        : target.clamp(extent - end * scale, -start * scale);
    final dx = shift(
      size.width,
      frame.left,
      frame.right,
      size.width / 2 - focus.dx * scale,
    );
    final dy = shift(
      size.height,
      frame.top,
      frame.bottom,
      size.height * vertical - focus.dy * scale,
    );
    _controller.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _toggle([Offset? tap]) {
    final size = _size;
    if (size == null) return;
    if (_controller.value.getMaxScaleOnAxis() > 1.001) {
      _controller.value = Matrix4.identity();
      return;
    }
    final frame = _page(size);
    final zoom = (size.width / frame.width).clamp(2.0, 6.0);
    if (tap != null) {
      _place(size, tap, zoom);
      return;
    }
    _place(
      size,
      widget.reveal ? frame.topCenter : frame.bottomCenter,
      zoom,
      vertical: widget.reveal ? 0 : 1,
    );
  }

  // A focal point is a fraction of the scan, not the surrounding viewport.
  // Carry it through rotation even when the letterboxing changes axes.
  void _resize(Size size) {
    final old = _size;
    if (old == size) return;
    _size = size;
    final scale = _controller.value.getMaxScaleOnAxis();
    if (old == null || scale <= 1.001) return;
    final before = _page(old);
    final after = _page(size);
    final focus = _controller.toScene(old.center(Offset.zero)) - before.topLeft;
    final next =
        after.topLeft +
        Offset(
          (focus.dx / before.width).clamp(0.0, 1.0) * after.width,
          (focus.dy / before.height).clamp(0.0, 1.0) * after.height,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && size == _size) _place(size, next, scale);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Page ${widget.number}',
        subtitle: 'Double tap to zoom',
        actions: [
          ValueListenableBuilder(
            valueListenable: _controller,
            builder: (context, matrix, _) {
              final fit = matrix.getMaxScaleOnAxis() <= 1.001;
              return IconButton(
                tooltip: fit ? 'Zoom in' : 'Fit page',
                icon: Icon(
                  fit ? Icons.zoom_in_rounded : Icons.fit_screen_rounded,
                ),
                onPressed: _toggle,
              );
            },
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (_, box) {
          _resize(box.biggest);
          return GestureDetector(
            onDoubleTapDown: (d) => _tap = d.localPosition,
            onDoubleTap: () => _toggle(_tap),
            child: InteractiveViewer(
              transformationController: _controller,
              maxScale: 6,
              child: Center(
                child: AspectRatio(
                  aspectRatio: widget.ratio,
                  child: Image.file(
                    widget.file,
                    semanticLabel: 'Page ${widget.number}',
                    fit: BoxFit.contain,
                    frameBuilder: (_, image, _, _) =>
                        _ink(image, widget.inverted),
                    errorBuilder: (_, _, _) => _MissingScan(widget.number),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
