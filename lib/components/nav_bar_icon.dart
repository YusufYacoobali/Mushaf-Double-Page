import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'glass.dart';

ReaderDestination barIcon({
  required IconData icon,
  required VoidCallback onPressed,
  required AppPalette palette,
  bool compact = true,
}) {
  final (label, symbol) = switch (icon) {
    Icons.headphones_rounded => ('Audio', CupertinoIcons.headphones),
    Icons.manage_search_rounded => ('Study', CupertinoIcons.book),
    Icons.menu_book_outlined => ('Quran', CupertinoIcons.book_fill),
    Icons.bookmarks_rounded => ('Saved', CupertinoIcons.bookmark),
    _ => ('Settings', CupertinoIcons.gear_alt),
  };
  return ReaderDestination(
    label: label,
    symbol: symbol,
    compact: compact,
    selected: icon == Icons.menu_book_outlined,
    palette: palette,
    onPressed: onPressed,
  );
}

class ReaderDestination extends StatelessWidget {
  const ReaderDestination({
    super.key,
    required this.label,
    required this.symbol,
    required this.compact,
    required this.selected,
    required this.palette,
    required this.onPressed,
  });
  final String label;
  final IconData symbol;
  final bool compact, selected;
  final AppPalette palette;
  final VoidCallback onPressed;

  String get tooltip => switch (label) {
    'Saved' => 'Bookmarks',
    _ => label,
  };

  @override
  Widget build(BuildContext context) {
    final inBar = _LensFocus.maybeOf(context);
    final active = inBar == null ? selected : inBar.destination == this;
    final color = active ? palette.accent : palette.text;
    return Semantics(
      button: true,
      selected: selected,
      label: tooltip,
      excludeSemantics: true,
      onTap: onPressed,
      child: Tooltip(
        message: tooltip,
        child: PressMotion(
          child: InkResponse(
            onTap: onPressed,
            containedInkWell: true,
            highlightShape: BoxShape.rectangle,
            borderRadius: BorderRadius.circular(26),
            splashColor: Colors.transparent,
            highlightColor: palette.accent.withValues(alpha: .06),
            child: Container(
              height: inBar == null ? 44 : null,
              margin: inBar == null
                  ? const EdgeInsets.symmetric(horizontal: 3)
                  : null,
              decoration: inBar == null && active
                  ? selectionLens(palette)
                  : null,
              alignment: Alignment.center,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (label == 'Study')
                    _StudyIcon(color: color, size: compact ? 23 : 22)
                  else
                    Icon(symbol, size: compact ? 23 : 22, color: color),
                  if (!compact) ...[
                    const SizedBox(height: 2),
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            label,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 10.5,
                              height: 1.1,
                              letterSpacing: -.15,
                              color: color,
                              fontWeight: active
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the book and lens legible on both the glass bar and compact rail.
class _StudyIcon extends StatelessWidget {
  const _StudyIcon({required this.color, required this.size});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          top: 0,
          left: 0,
          child: Icon(CupertinoIcons.book, size: size - 2, color: color),
        ),
        Positioned(
          bottom: -1,
          right: -2,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppPalette.of(context).surfaceRaised,
            ),
            child: Icon(Icons.search_rounded, size: 14, color: color),
          ),
        ),
      ],
    ),
  );
}

class _LensFocus extends InheritedWidget {
  const _LensFocus({required this.destination, required super.child});
  final Widget destination;
  static _LensFocus? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_LensFocus>();
  @override
  bool updateShouldNotify(_LensFocus oldWidget) =>
      oldWidget.destination != destination;
}

/// Sliding across the bar previews a destination. Opening happens on release,
/// so a drag can be cancelled without pushing several routes in succession.
class ReaderTabs extends StatefulWidget {
  const ReaderTabs({super.key, required this.actions, required this.palette});
  final List<Widget> actions;
  final AppPalette palette;

  @override
  State<ReaderTabs> createState() => _ReaderTabsState();
}

class _ReaderTabsState extends State<ReaderTabs> {
  double? _position;
  int get _selected =>
      widget.actions.indexWhere((a) => a is ReaderDestination && a.selected);

  void _track(Offset point, double width) {
    if (width <= 0) return;
    final x = Directionality.of(context) == TextDirection.rtl
        ? width - point.dx
        : point.dx;
    final outside =
        point.dy < -20 ||
        point.dy > 68 ||
        point.dx < -15 ||
        point.dx > width + 15;
    setState(
      () => _position = outside
          ? null
          : (x / width * widget.actions.length - .5).clamp(
              0.0,
              widget.actions.length - 1.0,
            ),
    );
  }

  void _release({bool cancel = false}) {
    final i = _position?.round();
    if (i == null) return;
    setState(() => _position = null);
    if (cancel || i >= widget.actions.length) return;
    final action = widget.actions[i];
    if (action is ReaderDestination) action.onPressed();
  }

  @override
  Widget build(BuildContext context) {
    final actions = widget.actions;
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final action in actions) Expanded(child: action)],
    );
    if (_selected < 0 || actions.length < 2) return row;
    final position = _position ?? _selected.toDouble();
    final reduced = AppMotion.reduced(context);
    final dragging = _position != null;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth / actions.length;
        // Flutter can send dragEnd after an accepted drag loses its pointer.
        // Clear the preview first so system interruptions never open a route.
        return Listener(
          onPointerCancel: (_) => _release(cancel: true),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onHorizontalDragStart: (e) => _track(e.localPosition, box.maxWidth),
            onHorizontalDragUpdate: (e) =>
                _track(e.localPosition, box.maxWidth),
            onHorizontalDragEnd: (_) => _release(),
            onHorizontalDragCancel: () => _release(cancel: true),
            child: Stack(
              fit: StackFit.expand,
              children: [
                AnimatedPositionedDirectional(
                  duration: dragging || reduced
                      ? Duration.zero
                      : AppMotion.exit,
                  curve: AppMotion.curve,
                  start: position * width,
                  width: width,
                  top: 0,
                  bottom: 0,
                  child: AnimatedScale(
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 140),
                    scale: dragging && !reduced ? 1.08 : 1.0,
                    child: DecoratedBox(
                      decoration: selectionLens(widget.palette),
                    ),
                  ),
                ),
                _LensFocus(destination: actions[position.round()], child: row),
              ],
            ),
          ),
        );
      },
    );
  }
}
