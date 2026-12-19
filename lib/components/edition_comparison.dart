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
  final _zoom = TransformationController();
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

  final _viewport = GlobalKey();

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
    final result = await showModalBottomSheet<MushafEdition>(
      context: context,
      backgroundColor: palette.surfaceRaised,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: BoxConstraints(
        maxWidth: 520,
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Compare with',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 8),
              for (final choice in _choices)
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
                  title: Text(choice.title),
                  trailing: choice == _other
                      ? const Icon(Icons.check_circle_rounded)
                      : null,
                  onTap: () => Navigator.pop(context, choice),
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
    final center = _viewport.currentContext!.size!.center(Offset.zero);
    _zoom.value = Matrix4.identity()
      ..translateByDouble(-center.dx * 1.5, -center.dy * 1.5, 0, 1)
      ..scaleByDouble(2.5, 2.5, 1, 1);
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
              tall ? (bounds.maxHeight - 192) / 2 : bounds.maxHeight - 104,
            );
            final first = _sample(widget.edition, height, fixed: true);
            final second = _sample(_other, height, fixed: false);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      'Pinch either page to zoom both. Tap the second title to change the edition.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        color: AppPalette.of(context).text,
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
    final heading = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                edition.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  color: fixed ? palette.text : palette.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (!fixed) Icon(Icons.expand_more_rounded, color: palette.accent),
          ],
        ),
      ),
    );
    return GlassPanel(
      radius: 24,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
            child: SizedBox(
              height: height,
              child: Center(
                child: AspectRatio(
                  // Equal viewports keep both zoom gestures aligned even when
                  // the original scans have slightly different proportions.
                  aspectRatio: .68,
                  child: InteractiveViewer(
                    key: fixed ? _viewport : null,
                    transformationController: _zoom,
                    maxScale: 5,
                    child: Image.asset(
                      edition.preview,
                      fit: BoxFit.contain,
                      semanticLabel: '${edition.title} sample page',
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (fixed)
            heading
          else
            Tooltip(
              message: 'Change comparison edition',
              child: InkWell(onTap: _choose, child: heading),
            ),
        ],
      ),
    );
  }
}
