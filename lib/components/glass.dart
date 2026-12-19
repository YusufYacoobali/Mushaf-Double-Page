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
        RepaintBoundary(child: CustomPaint(painter: _Silk(p.isDark))),
        child,
      ],
    );
  }
}

/// Soft folds in the original paper and ink tones. The folds stay still while
/// translucent surfaces move over them, including in the tablet gutters.
class _Silk extends CustomPainter {
  const _Silk(this.dark);
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xFF403B35), Color(0xFF232220), Color(0xFF111112)]
              : const [Color(0xFFF8F5F0), Color(0xFFE5E0DA), Color(0xFFECEAE8)],
        ).createShader(rect),
    );
    for (var i = 0; i < 3; i++) {
      final y = h * (.32 + i * .25);
      final path = Path()
        ..moveTo(-5, y + h * .11)
        ..cubicTo(w * .52, y - h * .24, w * .64, y + h * .1, w + 5, y - h * .31)
        ..lineTo(w + 5, h + 5)
        ..lineTo(-5, h + 5)
        ..close();
      canvas.drawShadow(
        path,
        dark ? Colors.black : const Color(0xFF786A55),
        28,
        false,
      );
      final colors = dark
          ? [
              const Color(0xFF101012),
              Color(0xFF36332F - i * 0x040403),
              const Color(0xFF161617),
            ]
          : [
              const Color(0xFFF5F4F2),
              Color(0xFFD3CCC1 + i * 0x040507),
              const Color(0xFFFCFAF6),
            ];
      canvas.drawPath(
        path,
        Paint()
          ..shader = LinearGradient(
            begin: i.isEven ? Alignment.topRight : Alignment.topLeft,
            end: i.isEven ? Alignment.bottomLeft : Alignment.bottomRight,
            colors: colors,
          ).createShader(Rect.fromLTRB(0, y - h * .3, w, y + h * .25)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = Colors.white.withValues(alpha: dark ? .09 : .62)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_Silk old) => old.dark != dark;
}

BoxDecoration glassDecoration(
  AppPalette p, {
  double radius = 26,
  bool selected = false,
  bool floating = false,
  double? readerOpacity,
}) {
  final base = selected ? p.accentSoft : p.surfaceRaised;
  final dark = p.isDark;
  final milk = dark ? const Color(0xFF242424) : Colors.white;
  // The slider controls the lightest tint. Preserve the edge shading
  // and give dark controls a denser background for light icons.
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
        milk.withValues(alpha: tint(dark ? .82 : .74, dark ? .67 : .54)),
        (selected ? base : milk).withValues(
          alpha: tint(
            floating ? (dark ? .57 : .44) : (dark ? .8 : .63),
            dark ? .23 : 0,
          ),
        ),
        (selected ? base : p.surface).withValues(
          alpha: tint(dark ? .76 : .61, dark ? .56 : .30),
        ),
      ],
    ),
    border: selected ? Border.all(color: p.accent, width: 1.8) : null,
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: dark ? .35 : .15),
        blurRadius: 2,
        spreadRadius: -.1,
        offset: const Offset(0, .8),
      ),
      BoxShadow(
        color: Colors.black.withValues(
          alpha: dark
              ? .3
              : floating
              ? .14
              : .085,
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
    this.selected = false,
    this.palette,
  });
  final Widget child;
  final double radius;
  final bool floating, selected, readerOverlay;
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
    );
    Widget content = DecoratedBox(
      decoration: BoxDecoration(
        gradient: decoration.gradient,
        borderRadius: decoration.borderRadius,
        border: decoration.border,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    content = GlassRim(radius: radius, dark: p.isDark, child: content);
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
                                    color: i == index ? p.text : p.surfaceMuted,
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
        ? const [Color(0xFF676664), Color(0xFF494846)]
        : const [Color(0xFFFDFDFD), Color(0xFFEEECE9)],
  ),
  border: Border.all(color: p.isDark ? Colors.white30 : Colors.white),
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
    radius: 30,
    floating: true,
    child: SizedBox(
      height: height,
      child: padding == null ? child : Padding(padding: padding!, child: child),
    ),
  );
}
