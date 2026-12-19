import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'adaptive_surface.dart';
import 'glass.dart';

/// A read-only comparison of bundled sample pages. The samples intentionally
/// keep their original line breaks and may show different passages.
class EditionComparison extends StatefulWidget {
  const EditionComparison({super.key, required this.edition, this.current});

  final MushafEdition edition;
  final String? current;

  @override
  State<EditionComparison> createState() => _EditionComparisonState();
}

class _EditionComparisonState extends State<EditionComparison> {
  final _zoom = _PageZoom();
  late MushafEdition _other = _choices.firstWhere(
    (e) => e.id == widget.current,
    orElse: () => _choices.firstWhere((e) => e.recommended),
  );
  Size? _size;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final size = MediaQuery.sizeOf(context);
    if (_size != null && size != _size) _reset();
    _size = size;
  }

  Iterable<MushafEdition> get _choices => MushafEdition.all.where(
    (edition) => !edition.legacy && edition.id != widget.edition.id,
  );

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  Future<void> _choose() async {
    final palette = AppPalette.of(context);
    final choices = [_other, ..._choices.where((e) => e != _other)];
    final result = await showModalBottomSheet<MushafEdition>(
      context: context,
      backgroundColor: palette.surfaceRaised,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (context) => SafeArea(
        top: false,
        child: ConstrainedBox(
          // Resolve against the new window when rotating with the list open.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .81,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          'Compare with',
                          style: AppPalette.heading(
                            23,
                            color: palette.surfaceText,
                          ),
                        ),
                      ),
                    ),
                    const CloseButton(),
                  ],
                ),
              ),
              Flexible(
                child: Scrollbar(
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    primary: true,
                    padding: const EdgeInsets.fromLTRB(8, 0, 12, 12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final choice in choices)
                          ListTile(
                            key: ValueKey('compare-${choice.id}'),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            selected: choice == _other,
                            selectedTileColor: palette.accentSoft,
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(5),
                              child: Image.asset(
                                choice.preview,
                                width: 36,
                                height: 42,
                                fit: BoxFit.cover,
                                cacheWidth: 152,
                                excludeFromSemantics: true,
                              ),
                            ),
                            subtitle: choice.id == widget.current
                                ? const Text('In use')
                                : null,
                            title: Text(
                              choice.title,
                              style: TextStyle(
                                fontWeight: choice == _other
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                fontSize: 15,
                                letterSpacing: 0,
                                height: 1.35,
                              ),
                            ),
                            trailing: choice == _other
                                ? const Icon(Icons.check_circle_rounded)
                                : null,
                            onTap: () => Navigator.pop(context, choice),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || result == null || result == _other) return;
    _reset();
    setState(() => _other = result);
  }

  void _reset() => _zoom.value = Matrix4.identity();

  void _enlarge() {
    final size = _zoom.viewport;
    final center = size.center(Offset.zero);
    final factor =
        (size.aspectRatio /
                math.min(widget.edition.aspectRatio, _other.aspectRatio))
            .clamp(2.2, 5.0);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(
        center.dx * (1 - factor),
        center.dy * (1 - factor),
        0,
        1,
      )
      ..scaleByDouble(factor, factor, 1, 1);
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    child: Builder(
      builder: (context) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          'Compare editions',
          actions: [
            ValueListenableBuilder<Matrix4>(
              valueListenable: _zoom,
              builder: (_, matrix, child) {
                final zoomed = matrix.getMaxScaleOnAxis() > 1.001;
                return IconButton(
                  tooltip: zoomed ? 'Reset both pages' : 'Zoom both pages',
                  icon: Icon(
                    zoomed ? Icons.zoom_out_map_rounded : Icons.zoom_in_rounded,
                  ),
                  onPressed: zoomed ? _reset : _enlarge,
                );
              },
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, bounds) {
            final tall = bounds.maxHeight > bounds.maxWidth;
            final height = math.max(
              168.0,
              tall ? (bounds.maxHeight - 200) / 2 : bounds.maxHeight - 108,
            );
            final first = _sample(widget.edition, height, fixed: true);
            final second = _sample(_other, height, fixed: false);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: ValueListenableBuilder<Matrix4>(
                      valueListenable: _zoom,
                      builder: (context, matrix, _) => Text(
                        matrix.getMaxScaleOnAxis() > 1.001
                            ? 'Drag either sample to move both. Passages may differ.'
                            : 'Pinch to zoom both samples. Passages may differ.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13.5,
                          letterSpacing: 0,
                          color: AppPalette.of(context).muted,
                        ),
                      ),
                    ),
                  ),
                  if (tall) ...[
                    first,
                    const SizedBox(height: 12),
                    second,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: first),
                        const SizedBox(width: 12),
                        Expanded(child: second),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _sample(MushafEdition edition, double height, {required bool fixed}) {
    final palette = AppPalette.of(context);
    final ink = palette.accent;
    return GlassPanel(
      radius: 22,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(7, 8, 7, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                width: double.infinity,
                height: height,
                // Keep the viewport full width. Scaling a fixed page-shaped
                // viewport would crop each scan to a sliver in landscape.
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    if (fixed) {
                      _zoom.viewport = bounds.biggest;
                      _zoom.pageRatio = math.max(
                        widget.edition.aspectRatio,
                        _other.aspectRatio,
                      );
                    }
                    return InteractiveViewer(
                      transformationController: _zoom,
                      minScale: 1,
                      maxScale: 5,
                      child: Image.asset(
                        edition.preview,
                        fit: BoxFit.contain,
                        semanticLabel: '${edition.title} sample page',
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          _caption(edition, fixed, palette, ink),
        ],
      ),
    );
  }

  Widget _caption(
    MushafEdition edition,
    bool fixed,
    AppPalette palette,
    Color ink,
  ) {
    final title = Tooltip(
      message: 'Preview ${edition.title}',
      child: InkWell(
        key: ValueKey('preview-${edition.id}'),
        onTap: () => Navigator.pop(context, edition),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    edition.title,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.34,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                      color: palette.surfaceText,
                    ),
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: ink, size: 20),
              ],
            ),
          ),
        ),
      ),
    );
    if (fixed) return title;
    final change = Tooltip(
      message: 'Change comparison edition',
      child: TextButton(
        onPressed: _choose,
        style: TextButton.styleFrom(
          foregroundColor: ink,
          backgroundColor: palette.accentSoft,
          minimumSize: const Size(48, 42),
        ),
        child: const Text('Change'),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth <
            MediaQuery.textScalerOf(context).scale(14.5) * 20) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [title, const Divider(), change],
          );
        }
        return Row(
          children: [
            Expanded(child: title),
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: change,
            ),
          ],
        );
      },
    );
  }
}

/// InteractiveViewer bounds the entire child, including the letterbox on
/// either side of a portrait scan. Keep both pages in view even at the ends
/// of a fast pan, while still allowing the widest page to reach its margins.
class _PageZoom extends TransformationController {
  late Size viewport;
  late double pageRatio;

  @override
  set value(Matrix4 next) {
    if (next.isIdentity()) {
      super.value = next;
      return;
    }
    final scale = next.getMaxScaleOnAxis();
    final pageWidth = math.min(viewport.width, viewport.height * pageRatio);
    final center = viewport.width * (1 - scale) / 2;
    final travel = math.max(0.0, (pageWidth * scale - viewport.width) / 2);
    super.value = next.clone()
      ..setEntry(
        0,
        3,
        next.entry(0, 3).clamp(center - travel, center + travel),
      );
  }
}
