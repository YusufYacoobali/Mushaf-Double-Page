import 'glass.dart';
import 'nav_bar_icon.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureType;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;
import '../utils/app_palette.dart';
import '../utils/app_motion.dart';
import '../utils/reader_layout.dart';

/// Phone docks use screen coordinates. Partitioned layouts own a hinge-safe region.
class ReaderDockOverlay extends StatelessWidget {
  const ReaderDockOverlay({
    super.key,
    required this.layout,
    required this.child,
    this.cameraOnLeft = false,
  });
  final ReaderLayout layout;
  final Widget child;
  final bool cameraOnLeft;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final iPhoneLandscape =
        Theme.of(context).platform == TargetPlatform.iOS &&
        size.width > size.height &&
        size.shortestSide < 600 &&
        !layout.centerSideDock &&
        layout.spreadLayout == ReaderSpreadLayout.centeredLandscape &&
        layout.usableContentBounds == (Offset.zero & size) &&
        !media.displayFeatures.any(
          (feature) =>
              feature.type == DisplayFeatureType.fold ||
              feature.type == DisplayFeatureType.hinge,
        );
    // Only discount a mirrored inset when UIKit confirms a clear right edge.
    // Keep right-side cutouts and unknown orientations protected.
    final mirroredInset =
        iPhoneLandscape &&
        cameraOnLeft &&
        media.padding.left == media.padding.right &&
        !media.displayFeatures.any(
          (f) =>
              f.type == DisplayFeatureType.cutout &&
              f.bounds.right > size.width / 2,
        );
    final scoped = _ReaderDockRegion(
      centerSideDock: layout.centerSideDock,
      iPhoneLandscape: iPhoneLandscape,
      mirroredInset: mirroredInset,
      child: child,
    );
    if (layout.fullWidthPortrait || iPhoneLandscape) {
      return scoped;
    }
    // The portrait reading band already owns the horizontal insets. Leave
    // vertical insets to the dock, whose tab is positioned from the app edge.
    final portraitBand =
        layout.sizing == ReaderPageSizing.portraitHeight && layout.bottomDock;
    return Positioned.fromRect(
      rect:
          layout.foldedDockRegion ??
          (portraitBand ? layout.usableContentBounds : layout.controlsRegion),
      child: MediaQuery.removePadding(
        context: context,
        removeLeft: true,
        removeRight: true,
        removeTop: !portraitBand,
        removeBottom: !portraitBand,
        child: Stack(children: [scoped]),
      ),
    );
  }
}

class _ReaderDockRegion extends InheritedWidget {
  const _ReaderDockRegion({
    required this.centerSideDock,
    required this.iPhoneLandscape,
    required this.mirroredInset,
    required super.child,
  });
  final bool centerSideDock, iPhoneLandscape, mirroredInset;
  @override
  bool updateShouldNotify(_ReaderDockRegion oldWidget) =>
      oldWidget.centerSideDock != centerSideDock ||
      oldWidget.iPhoneLandscape != iPhoneLandscape ||
      oldWidget.mirroredInset != mirroredInset;
}

class ReaderDock extends StatelessWidget {
  const ReaderDock({
    super.key,
    bool? portrait,
    DockPlacement? placement,
    required this.expanded,
    required this.onToggle,
    required this.palette,
    required this.zoom,
    required this.actions,
    this.contextControls,
    this.geometryKey,
    this.pinned = false,
  }) : placement =
           placement ??
           (portrait == false ? DockPlacement.side : DockPlacement.bottom);
  final DockPlacement placement;
  bool get portrait => placement == DockPlacement.bottom;
  final bool expanded;
  final bool pinned;
  final VoidCallback onToggle;
  final AppPalette palette;
  final Widget zoom;
  final List<Widget> actions;
  final Widget? contextControls;

  /// Measures the compact contents, rather than the full-height overlay.
  final GlobalKey? geometryKey;

  Widget _action(Widget child, int index, double reveal) {
    final t = Interval(
      index * .045,
      .75 + index * .045,
      curve: AppMotion.curve,
    ).transform(reveal);
    return Opacity(
      opacity: t,
      child: Transform.translate(
        offset: portrait ? Offset(0, 5 * (1 - t)) : Offset(5 * (1 - t), 0),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (pinned) {
      return Positioned.fill(
        child: Center(
          child: KeyedSubtree(
            key: geometryKey,
            child: _contents(context, 1, 0, true),
          ),
        ),
      );
    }
    final safe = MediaQuery.paddingOf(context);
    final region = context
        .dependOnInheritedWidgetOfExactType<_ReaderDockRegion>();
    final centerSide = !portrait && (region?.centerSideDock ?? false);
    // iOS keeps the pull tab near the physical edge. Android's system navigation
    // bar can occupy the bottom or right edge, so the collapsed tab must clear it
    // as well as the expanded controls. Avoid adding the inset and margin twice.
    final isIOS = Theme.of(context).platform == TargetPlatform.iOS;
    final collapsedBottom = isIOS ? 16.0 : math.max(8.0, safe.bottom);
    final collapsedRight = isIOS ? 4.0 : math.max(4.0, safe.right);
    final expandedBottom = math.max(collapsedBottom, safe.bottom);
    final expandedRight = region?.mirroredInset == true
        ? 6.0
        : math.max(6.0, safe.right);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: expanded ? 1 : 0),
      duration: AppMotion.duration(context, expanded),
      curve: AppMotion.curve,
      builder: (context, reveal, _) => Positioned(
        left: portrait ? math.max(10.0, safe.left) : null,
        right: portrait
            ? math.max(10.0, safe.right)
            : collapsedRight + (expandedRight - collapsedRight) * reveal,
        top: portrait ? null : math.max(12.0, safe.top),
        bottom: portrait
            ? collapsedBottom + (expandedBottom - collapsedBottom) * reveal
            : math.max(12.0, safe.bottom),
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: contextControls == null ? 0 : (portrait ? 56 : 58)),
          duration: AppMotion.duration(context, contextControls != null),
          curve: AppMotion.curve,
          builder: (context, extra, _) {
            final contents = KeyedSubtree(
              key: geometryKey,
              child: _contents(
                context,
                reveal,
                extra,
                centerSide,
                pinNavigation: region?.iPhoneLandscape ?? false,
              ),
            );
            return centerSide
                ? Align(
                    alignment: Alignment.centerRight,
                    widthFactor: 1,
                    child: contents,
                  )
                : contents;
          },
        ),
      ),
    );
  }

  Widget _contents(
    BuildContext context,
    double reveal,
    double extra,
    bool centerSide, {
    bool pinNavigation = false,
  }) {
    // Selection and playback update the same surface in place. Only entering or
    // leaving the contextual state animates the secondary bar's visibility.
    final contextPanel = MotionSwitcher(
      alignment: portrait ? Alignment.bottomCenter : Alignment.centerRight,
      offset: portrait ? const Offset(0, .08) : const Offset(.08, 0),
      child: contextControls == null
          ? const SizedBox.shrink(key: ValueKey('no-reader-context'))
          : GlassPanel(
              readerOverlay: true,
              key: const ValueKey('reader-context-panel'),
              tone: GlassTone.actions,
              radius: portrait ? 25 : 23,
              palette: palette,
              floating: true,
              child: contextControls!,
            ),
    );
    final tab = NavigationPullTab(
      portrait: portrait,
      expanded: expanded,
      reveal: reveal,
      palette: palette,
      onToggle: onToggle,
    );
    Widget fading(Widget child) => IgnorePointer(
      ignoring: !expanded,
      child: ExcludeSemantics(
        excluding: !expanded,
        child: Opacity(opacity: reveal, child: child),
      ),
    );
    final panel = SizedBox(
      key: const ValueKey('reader-navigation-panel'),
      height: portrait ? 56 : null,
      width: portrait ? null : ReaderLayout.sideDockWidth,
      child: portrait
          ? _PortraitBar(palette: palette, actions: actions, zoom: zoom)
          : SingleChildScrollView(
              primary: pinned ? false : null,
              child: GlassPanel(
                readerOverlay: true,
                tone: GlassTone.paper,
                radius: 26,
                floating: true,
                palette: palette,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < actions.length; i++)
                        _action(actions[i], i, reveal),
                      Divider(
                        height: 14,
                        indent: 12,
                        endIndent: 12,
                        color: palette.text.withValues(alpha: .22),
                      ),
                      zoom,
                    ],
                  ),
                ),
              ),
            ),
    );
    if (pinned) {
      return SingleChildScrollView(
        primary: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            panel,
            if (contextControls != null) ...[
              const SizedBox(height: 6),
              contextPanel,
            ],
          ],
        ),
      );
    }
    if (portrait) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: SizedBox(
            width: double.infinity,
            height: 24 + (54 + extra) * reveal,
            child: Stack(
              alignment: Alignment.topCenter,
              clipBehavior: Clip.none,
              children: [
                if (reveal > 0) ...[
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 22 + 10 * (1 - reveal),
                    child: fading(panel),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 84,
                    child: fading(contextPanel),
                  ),
                ],
                tab,
              ],
            ),
          ),
        ),
      );
    }
    if (centerSide) {
      return SizedBox(
        width: 22 + (50 + extra) * reveal,
        child: OverflowBox(
          alignment: Alignment.centerLeft,
          minWidth: 72 + extra,
          maxWidth: 72 + extra,
          fit: OverflowBoxFit.deferToChild,
          child: Stack(
            alignment: Alignment.centerLeft,
            clipBehavior: Clip.none,
            children: [
              if (reveal > 0) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 20),
                  child: fading(panel),
                ),
                Positioned(
                  left: 78,
                  width: 52,
                  top: 0,
                  bottom: 0,
                  child: fading(
                    Center(child: SingleChildScrollView(child: contextPanel)),
                  ),
                ),
              ],
              tab,
            ],
          ),
        ),
      );
    }
    // On iPhone the ayah controls open inward, leaving the navigation
    // buttons at the same screen coordinates throughout the animation.
    final secondary = Positioned(
      left: pinNavigation ? 20 : 78,
      width: 52,
      top: 0,
      bottom: 0,
      child: fading(Center(child: SingleChildScrollView(child: contextPanel))),
    );
    return SizedBox(
      width: 22 + (50 + extra) * reveal,
      child: Stack(
        alignment: Alignment.centerLeft,
        clipBehavior: Clip.none,
        children: [
          if (reveal > 0) ...[
            if (pinNavigation) secondary,
            Positioned(
              left: 20 + (pinNavigation ? extra : 0) + 10 * (1 - reveal),
              top: 0,
              bottom: 0,
              child: fading(panel),
            ),
            if (!pinNavigation) secondary,
          ],
          tab,
        ],
      ),
    );
  }
}

/// The size control swaps the tabs for a stepped slider. Expanding
/// it doesn't move the page, ayah selection or audio controls.
class _PortraitBar extends StatefulWidget {
  const _PortraitBar({
    required this.palette,
    required this.actions,
    required this.zoom,
  });
  final AppPalette palette;
  final List<Widget> actions;
  final Widget zoom;

  @override
  State<_PortraitBar> createState() => _PortraitBarState();
}

class _PortraitBarState extends State<_PortraitBar> {
  bool _sizing = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final control = widget.zoom;
    final sizing = _sizing && control is ReaderZoom;
    return GlassPanel(
      readerOverlay: true,
      tone: GlassTone.paper,
      radius: 28,
      floating: true,
      palette: p,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: AnimatedSwitcher(
                duration: AppMotion.duration(context, false),
                switchInCurve: Curves.easeOutCubic,
                layoutBuilder: (current, outgoing) => Stack(
                  fit: StackFit.expand,
                  children: [
                    for (final old in outgoing)
                      ExcludeSemantics(child: IgnorePointer(child: old)),
                    if (current != null) current,
                  ],
                ),
                child: sizing
                    ? control
                    : ReaderTabs(actions: widget.actions, palette: p),
              ),
            ),
          ),
          VerticalDivider(
            indent: 13,
            endIndent: 13,
            color: p.text.withValues(alpha: .22),
          ),
          if (control is ReaderZoom)
            SizedBox(
              width: 54,
              child: Tooltip(
                message: sizing ? 'Done resizing' : 'Page size',
                child: InkWell(
                  onTap: () => setState(() => _sizing = !_sizing),
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Center(
                      child: sizing
                          ? Icon(
                              CupertinoIcons.check_mark,
                              color: p.accent,
                              size: 24,
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.zoom_in,
                                  color: p.text,
                                  size: 22,
                                ),
                                const SizedBox(height: 2),
                                Flexible(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      control.percentage,
                                      style: TextStyle(
                                        color: p.text,
                                        fontWeight: FontWeight.w600,
                                        fontVariations: const [
                                          FontVariation('wght', 610),
                                        ],
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                        fontSize: 11.5,
                                        height: 1.1,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ),
              ),
            )
          else
            Center(child: control),
        ],
      ),
    );
  }
}

class NavigationPullTab extends StatelessWidget {
  const NavigationPullTab({
    super.key,
    required this.portrait,
    required this.expanded,
    required this.palette,
    required this.onToggle,
    this.reveal,
  });
  final bool portrait;
  final bool expanded;
  final double? reveal;
  final AppPalette palette;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final label = expanded ? 'Collapse navigation' : 'Open navigation';
    final t = reveal ?? (expanded ? 1.0 : 0.0);
    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        label: label,
        child: PressMotion(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onToggle,
            child: SizedBox(
              width: portrait ? 72 : 22,
              height: portrait ? 24 : 72,
              child: Center(
                child: RotatedBox(
                  quarterTurns: portrait ? 0 : 3,
                  child: SizedBox(
                    width: 58 - t * 6,
                    height: 20 - t * 2,
                    child: GlassPanel(
                      readerOverlay: true,
                      palette: palette,
                      floating: true,
                      radius: 12,
                      tone: GlassTone.actions,
                      child: Transform.rotate(
                        angle: math.pi * t,
                        child: Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: AppPalette.champagne,
                          size: 18,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ReaderZoom extends StatelessWidget {
  const ReaderZoom({
    super.key,
    required this.portrait,
    required this.palette,
    required this.scale,
    required this.minimum,
    required this.onDecrease,
    required this.onIncrease,
    this.onScale,
  });
  final bool portrait;
  final AppPalette palette;
  final double scale;
  final double minimum;
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;
  final ValueChanged<double>? onScale;

  String get percentage => '${(scale * 100).round()}%';

  Widget _button({required bool increase}) {
    final enabled = increase ? scale < 1.0 : scale > minimum;
    return PressMotion(
      enabled: enabled,
      child: SizedBox.square(
        dimension: portrait ? 44 : 38,
        child: IconButton(
          tooltip: increase ? 'Zoom in' : 'Zoom out',
          padding: EdgeInsets.zero,
          onPressed: enabled ? (increase ? onIncrease : onDecrease) : null,
          icon: Icon(
            increase ? Icons.add : Icons.remove,
            size: 21,
            color: enabled
                ? palette.text
                : palette.muted.withValues(alpha: .45),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        percentage,
        style: TextStyle(
          color: palette.text,
          fontSize: portrait ? 13 : 11.5,
          fontVariations: const [FontVariation('wght', 610)],
          fontFeatures: const [FontFeature.tabularFigures()],
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (!portrait) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [_button(increase: true), label, _button(increase: false)],
      );
    }
    return Row(
      children: [
        _button(increase: false),
        if (onScale != null)
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 5,
                trackShape: const RoundedRectSliderTrackShape(),
                tickMarkShape: SliderTickMarkShape.noTickMark,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 12,
                  elevation: 3,
                ),
                thumbColor: Colors.white,
                overlayColor: palette.accent.withValues(alpha: .08),
                inactiveTrackColor: palette.text.withValues(alpha: .14),
                activeTrackColor: palette.accent,
              ),
              child: Slider(
                semanticFormatterCallback: (value) =>
                    '${(value * 100).round()}%',
                value: scale.clamp(minimum, 1.0),
                min: minimum,
                max: 1.0,
                divisions: ((1.0 - minimum) / .05).round(),
                onChanged: onScale,
              ),
            ),
          ),
        if (onScale == null)
          Expanded(child: Center(child: label))
        else
          SizedBox(width: 42, child: label),
        _button(increase: true),
      ],
    );
  }
}
