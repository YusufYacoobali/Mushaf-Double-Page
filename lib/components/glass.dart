import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/reader_glass.dart';
import 'glass_optics.dart';

class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _Paper(p.isDark))),
        child,
      ],
    );
  }
}

/// A pair of cropped, eightfold ornaments leaves the reading column quiet.
class _Paper extends CustomPainter {
  const _Paper(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: dark
              ? const [Color(0xFF16332F), Color(0xFF0C1C1B), Color(0xFF091514)]
              : const [Color(0xFFE4EFE7), Color(0xFFFAF8F1), Color(0xFFF1EAD9)],
        ).createShader(rect),
    );
    final radius = size.shortestSide.clamp(280.0, 630.0) * .51;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = (dark ? AppPalette.champagne : AppPalette.evergreen).withValues(
        alpha: dark ? .08 : .067,
      );
    final petal = Path()
      ..moveTo(0, -radius)
      ..lineTo(.22 * radius, -.47 * radius)
      ..lineTo(0, -.25 * radius)
      ..lineTo(-.22 * radius, -.47 * radius)
      ..close();
    for (final origin in [rect.topRight, rect.bottomLeft]) {
      canvas.save();
      canvas.translate(origin.dx, origin.dy);
      canvas.drawCircle(Offset.zero, radius * .73, ink);
      canvas.drawCircle(Offset.zero, radius * .76, ink);
      for (var i = 0; i < 16; i++) {
        canvas.drawPath(petal, ink);
        canvas.rotate(math.pi / 8);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Paper old) => old.dark != dark;
}

/// The dock and sheets can cross white scans and black margins at once.
/// The paper and action tones maintain contrast over both backdrops.
enum GlassTone { standard, paper, actions }

BoxDecoration glassDecoration(
  AppPalette p, {
  double radius = 26,
  bool selected = false,
  bool floating = false,
  double? readerOpacity,
  GlassTone tone = GlassTone.standard,
}) {
  final dark = p.isDark;
  final raised = p.surfaceRaised;
  final (start, middle, end) = switch (tone) {
    GlassTone.actions => const (
      Color(0xFF19574D),
      AppPalette.evergreen,
      Color(0xFF0C372F),
    ),
    _ when selected => (raised, p.accentSoft, p.accentSoft),
    _ => (raised, raised, p.surface),
  };
  // Leave the opacity slider in control of the remaining transparency.
  final (topDepth, midDepth, endDepth) = switch (tone) {
    GlassTone.standard when dark => (.67, .23, .56),
    GlassTone.standard => (.54, .0, .30),
    _ => (.86, .60, .76),
  };
  double tint(double original, double depth) => readerOpacity == null
      ? original
      : readerOpacity + (1 - readerOpacity) * depth;

  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      stops: const [0, .48, 1],
      colors: [
        start.withValues(alpha: tint(dark ? .82 : .74, topDepth)),
        middle.withValues(
          alpha: tint(
            floating ? (dark ? .57 : .44) : (dark ? .8 : .63),
            midDepth,
          ),
        ),
        end.withValues(alpha: tint(dark ? .76 : .61, endDepth)),
      ],
    ),
    border: selected ? Border.all(color: p.accent, width: 1.8) : null,
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? .25 : .075),
        blurRadius: 2,
        spreadRadius: -.1,
        offset: const Offset(0, .8),
      ),
      BoxShadow(
        color: (dark ? Colors.black : AppPalette.evergreen).withValues(
          alpha: dark
              ? .3
              : floating
              ? .12
              : .08,
        ),
        offset: Offset(0, floating ? 6 : 4),
        blurRadius: floating ? 21 : 15,
        spreadRadius: -4,
      ),
    ],
  );
}

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.radius = 26,
    this.floating = false,
    this.readerOverlay = false,
    this.tone = GlassTone.standard,
    this.selected = false,
    this.palette,
  });
  final Widget child;
  final double radius;
  final bool floating, selected, readerOverlay;
  final GlassTone tone;
  final AppPalette? palette;

  @override
  Widget build(BuildContext context) {
    if (!readerOverlay) return _panel(context, null);
    return ValueListenableBuilder<double>(
      valueListenable: ReaderGlass.opacityFor(
        MediaQuery.highContrastOf(context),
      ),
      builder: (context, value, _) => _panel(context, value),
    );
  }

  Widget _panel(BuildContext context, double? opacity) {
    final p = palette ?? AppPalette.of(context);
    final decoration = glassDecoration(
      p,
      radius: radius,
      selected: selected,
      floating: floating,
      readerOpacity: opacity,
      tone: tone,
    );
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: decoration.gradient,
        borderRadius: decoration.borderRadius,
        border: decoration.border,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    content = GlassRim(
      radius: radius,
      dark: p.isDark || tone == GlassTone.actions,
      child: content,
    );
    if (floating) content = GlassOptics(radius: radius, child: content);
    return CustomPaint(
      painter: _OuterShadow(radius, decoration.boxShadow!),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: content,
      ),
    );
  }
}

/// Keep the drop shadow out of the transparent lens, including on renderers
/// that approximate outer blur masks using rectangular slices.
class _OuterShadow extends CustomPainter {
  const _OuterShadow(this.radius, this.shadows);
  final double radius;
  final List<BoxShadow> shadows;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final shape = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius),
    ).scaleRadii();
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(rect.inflate(48))
        ..addRRect(shape),
    );
    for (final shadow in shadows) {
      canvas.drawRRect(
        shape.shift(shadow.offset).inflate(shadow.spreadRadius),
        shadow.toPaint(),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OuterShadow old) =>
      old.radius != radius || !listEquals(old.shadows, shadows);
}

/// Sliding selection for the mushaf filters.
class GlassSegments extends StatelessWidget {
  const GlassSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return GlassPanel(
      floating: true,
      radius: 28,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Stack(
          children: [
            Positioned.fill(
              child: AnimatedAlign(
                duration: AppMotion.duration(context, false),
                curve: AppMotion.curve,
                alignment: AlignmentDirectional(
                  2 * index / (labels.length - 1) - 1,
                  0,
                ),
                child: FractionallySizedBox(
                  widthFactor: 1 / labels.length,
                  heightFactor: 1,
                  child: DecoratedBox(decoration: selectionLens(p)),
                ),
              ),
            ),
            Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Expanded(
                    child: Semantics(
                      selected: i == index,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(24),
                        onTap: () => onChanged(i),
                        child: SizedBox(
                          height: 42,
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  labels[i],
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: i == index
                                        ? p.onAccent
                                        : p.surfaceMuted,
                                    fontVariations: [
                                      FontVariation(
                                        'wght',
                                        i == index ? 640 : 520,
                                      ),
                                    ],
                                    fontWeight: i == index
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

BoxDecoration selectionLens(AppPalette p) => BoxDecoration(
  borderRadius: BorderRadius.circular(32),
  gradient: LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: p.isDark
        ? const [Color(0xFFF2DCAE), AppPalette.champagne]
        : const [Color(0xFF216255), AppPalette.evergreen],
  ),
  border: Border.all(color: Colors.white24),
  boxShadow: const [
    BoxShadow(color: Color(0x25000000), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x0F000000), blurRadius: 1),
  ],
);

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
          colors: [tint.withValues(alpha: .055), tint.withValues(alpha: .13)],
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
  String? subtitle,
  Widget? titleContent,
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
        floating: true,
        radius: 24,
        child: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: Icon(Icons.arrow_back_ios_new, size: 19, color: p.text),
          onPressed: onBack ?? () => Navigator.maybePop(context),
        ),
      ),
    ),
    title: titleContent == null
        ? FittedBox(
            fit: BoxFit.scaleDown,
            child: subtitle == null
                ? Text(title)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        style: TextStyle(
                          color: p.muted,
                          fontFamily: 'Inter',
                          fontVariations: const [FontVariation('wght', 520)],
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
          )
        : Semantics(label: title, child: titleContent),
    actions: actions == null
        ? null
        : [
            for (final action in actions)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 16),
                child: GlassPanel(
                  floating: true,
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
    readerOverlay: true,
    tone: GlassTone.paper,
    radius: 30,
    floating: true,
    child: SizedBox(
      height: height,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    ),
  );
}
