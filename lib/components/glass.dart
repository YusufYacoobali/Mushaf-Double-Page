import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../utils/app_palette.dart';

/// Paint the ambient wash once across the safe region and tablet gutters.
class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (MediaQuery.highContrastOf(context)) {
      return ColoredBox(color: p.scaffold, child: child);
    }
    final glow = p.isDark ? const Color(0x44226794) : const Color(0x99C0DCFA);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: p.isDark
              ? const [Color(0xFF123D42), Color(0xFF0A1823), Color(0xFF12182E)]
              : const [Color(0xFFC5F0E9), Color(0xFFEDF5FB), Color(0xFFE2E7FA)],
          stops: const [0, .48, 1],
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(1, -.82),
            radius: .76,
            colors: [glow, glow.withValues(alpha: 0)],
          ),
        ),
        child: child,
      ),
    );
  }
}

BoxDecoration glassDecoration(
  AppPalette p, {
  double radius = 26,
  bool selected = false,
  bool opaque = false,
  bool floating = false,
}) {
  final fill = selected ? p.accentSoft : p.surfaceRaised;
  final base = selected ? Color.lerp(p.accentSoft, p.surface, .48)! : p.surface;
  final rim = Colors.white.withValues(alpha: p.isDark ? .14 : .89);
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        fill.withValues(alpha: opaque ? 1 : .94),
        base.withValues(alpha: opaque ? 1 : floating ? .83 : .72),
      ],
    ),
    border: Border.all(
      color: selected ? p.accent : opaque ? p.border : rim,
      width: selected ? 1.7 : 1,
    ),
    boxShadow: [
      BoxShadow(
        color: p.shadow,
        offset: Offset(0, floating ? 6 : 4),
        blurRadius: floating ? 18 : 14,
        spreadRadius: -5,
      ),
    ],
  );
}

/// Scrolling cards are translucent. Only overlays sample moving content
/// below them, clipped to the exact bounds of the glass.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 26,
    this.floating = false,
    this.selected = false,
    this.palette,
  });

  final Widget child;
  final double radius;
  final bool floating, selected;
  final AppPalette? palette;

  @override
  Widget build(BuildContext context) {
    final p = palette ?? AppPalette.of(context);
    final opaque = MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final decoration = glassDecoration(
      p,
      radius: radius,
      selected: selected,
      opaque: opaque,
      floating: floating,
    );
    final content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: decoration.gradient,
        borderRadius: decoration.borderRadius,
        border: decoration.border,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: decoration.borderRadius,
        boxShadow: decoration.boxShadow,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: floating && !opaque
            ? BackdropFilter(
                filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                child: content,
              )
            : content,
      ),
    );
  }
}

class GlassIcon extends StatelessWidget {
  const GlassIcon(this.icon, {super.key, this.color, this.size = 36});
  final IconData icon;
  final Color? color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tint = color ?? p.accent;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint.withValues(alpha: .09), tint.withValues(alpha: .2)],
        ),
      ),
      child: Icon(
        icon,
        color: p.isDark ? Color.lerp(tint, Colors.white, .35) : tint,
        size: size * .56,
      ),
    );
  }
}

AppBar glassAppBar(
  BuildContext context,
  String title, {
  VoidCallback? onBack,
  List<Widget>? actions,
}) {
  final p = AppPalette.of(context);
  return AppBar(
    backgroundColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    toolbarHeight: 64,
    leadingWidth: 68,
    centerTitle: true,
    titleSpacing: 0,
    leading: Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 10),
      child: GlassPanel(
        radius: 24,
        child: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(Icons.arrow_back_ios_new, size: 19, color: p.text),
          onPressed: onBack ?? () => Navigator.maybePop(context),
        ),
      ),
    ),
    title: FittedBox(fit: BoxFit.scaleDown, child: Text(title)),
    actions: actions == null ? null : [
      for (final action in actions)
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 16),
          child: GlassPanel(
            radius: 24,
            child: SizedBox.square(dimension: 44, child: action),
          ),
        ),
    ],
  );
}

class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.child, this.height, this.padding});
  final Widget child;
  final double? height;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => GlassPanel(
    radius: 30,
    floating: true,
    child: SizedBox(
      height: height,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    ),
  );
}
