import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../pages/page_view.dart';
import '../utils/app_palette.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';
import 'page_turn.dart';

/// Resolve the same local edition and ink preference for both sides of
/// a turn and for the full-page view opened from a quiz.
Future<(Directory, bool)> prepareScans(String mushaf) async {
  await Future.wait([
    PageAyahIndex.ensureLoaded(mushaf),
    AyahRectIndex.ensureLoaded(mushaf),
  ]);
  return (
    await getApplicationDocumentsDirectory(),
    await StorageManager.getDarkMode(),
  );
}

class BridgeScan extends StatelessWidget {
  const BridgeScan({
    super.key,
    required this.turn,
    required this.reveal,
    required this.directory,
    required this.inverted,
    required this.maxScanHeight,
  });

  final PageTurn turn;
  final bool reveal;
  final double maxScanHeight;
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
        return ClipRect(
          child: Align(
            alignment: Alignment(0, alignment),
            heightFactor: portion,
            child: _ink(image, inverted),
          ),
        );
      },
    );

    void zoom() => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (context) => ScanViewer(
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
                    padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Page $number  ·  $name',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: p.surfaceText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$phrase $ref',
                                style: TextStyle(
                                  color: p.accent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tooltip(
                          message: 'Zoom page $number',
                          child: Icon(Icons.zoom_in_rounded, color: p.accent),
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: maxScanHeight * ratio / portion,
                    ),
                    child: scan,
                  ),
                ),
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

class ScanViewer extends StatefulWidget {
  const ScanViewer({
    super.key,
    required this.number,
    required this.ratio,
    required this.file,
    required this.inverted,
    required this.reveal,
    this.subtitle,
    this.highlights = const [],
    this.footer,
  });
  final String? subtitle;
  final List<Rect> highlights;
  final Widget? footer;
  final int number;
  final double ratio;
  final File file;
  final bool inverted, reveal;

  @override
  State<ScanViewer> createState() => _ScanViewerState();
}

class _ScanViewerState extends State<ScanViewer> {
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
    if (widget.highlights.isNotEmpty) {
      // Centre short fragments. With long lines, keep their right edge
      // visible so the reader can begin at the start of the ayah.
      final first = widget.highlights.first;
      final x = math.max(
        first.center.dx * frame.width,
        first.right * frame.width - size.width * .42 / zoom,
      );
      _place(
        size,
        Offset(frame.left + x, frame.top + first.top * frame.height),
        zoom,
        vertical: .24,
      );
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

  Widget _scan(Widget image, {required bool loaded}) {
    final scan = _ink(image, widget.inverted);
    if (!loaded || widget.highlights.isEmpty) return scan;
    return LayoutBuilder(
      builder: (_, box) => Stack(
        key: const ValueKey('quiz-context-highlight'),
        fit: StackFit.expand,
        children: [
          scan,
          for (final r in widget.highlights)
            Positioned.fromRect(
              rect: Rect.fromLTWH(
                r.left * box.maxWidth,
                r.top * box.maxHeight,
                r.width * box.maxWidth,
                r.height * box.maxHeight,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.inverted
                      ? const Color(0x55e9bf73)
                      : const Color(0x5580643b),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
            ),
        ],
      ),
    );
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
        subtitle: widget.subtitle,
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
      bottomNavigationBar: widget.footer,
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
                child: Image.file(
                  widget.file,
                  semanticLabel: 'Page ${widget.number}',
                  fit: BoxFit.contain,
                  frameBuilder: (_, image, frame, _) => AspectRatio(
                    aspectRatio: widget.ratio,
                    child: _scan(image, loaded: frame != null),
                  ),
                  errorBuilder: (_, _, _) => _MissingScan(widget.number),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
