import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../utils/app_motion.dart';

/// The controls are composed after this filter. Only the scenery seen
/// through the rounded edge is refracted, including a moving page below it.
class GlassOptics extends StatefulWidget {
  const GlassOptics({super.key, required this.radius, required this.child});
  final double radius;
  final Widget child;

  @override
  State<GlassOptics> createState() => _GlassOpticsState();
}

class _GlassOpticsState extends State<GlassOptics> {
  static Future<ui.FragmentProgram>? _program;
  ui.FragmentShader? _lens;

  @override
  void initState() {
    super.initState();
    if (ui.ImageFilter.isShaderFilterSupported) _load();
  }

  Future<void> _load() async {
    try {
      final program = await (_program ??= ui.FragmentProgram.fromAsset(
        'shaders/liquid_glass.frag',
      ));
      if (mounted) setState(() => _lens = program.fragmentShader());
    } catch (error) {
      debugPrint('Using frosted glass without refraction: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final shader = _lens;
    final ratio = MediaQuery.devicePixelRatioOf(context);
    shader
      ?..setFloat(2, widget.radius * ratio)
      ..setFloat(3, ratio);
    return BackdropFilter(
      filter: shader == null
          ? ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6)
          : ui.ImageFilter.shader(shader),
      child: widget.child,
    );
  }

  @override
  void dispose() {
    _lens?.dispose();
    super.dispose();
  }
}

/// Draws grazing light on the polished edges, including on non-Impeller
/// renderers. Pointer movement is confined to paint, without relayout.
class GlassRim extends StatefulWidget {
  const GlassRim({
    super.key,
    required this.radius,
    required this.dark,
    required this.child,
  });
  final double radius;
  final bool dark;
  final Widget child;

  @override
  State<GlassRim> createState() => _GlassRimState();
}

class _GlassRimState extends State<GlassRim> {
  final _light = ValueNotifier<Offset?>(null);

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final surface = CustomPaint(
      foregroundPainter: _EdgeLight(widget.radius, widget.dark, _light),
      child: widget.child,
    );
    if (reduced) return surface;
    return Listener(
      onPointerDown: (e) => _light.value = e.localPosition,
      onPointerMove: (e) => _light.value = e.localPosition,
      onPointerCancel: (_) => _light.value = null,
      onPointerUp: (_) => _light.value = null,
      child: surface,
    );
  }

  @override
  void dispose() {
    _light.dispose();
    super.dispose();
  }
}

class _EdgeLight extends CustomPainter {
  _EdgeLight(this.radius, this.dark, this.light) : super(repaint: light);
  final double radius;
  final bool dark;
  final ValueNotifier<Offset?> light;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 5) return;
    final rect = Offset.zero & size;
    final edge = RRect.fromRectAndRadius(
      rect,
      Radius.circular(radius),
    ).scaleRadii();
    final p = Paint()..style = PaintingStyle.stroke;
    // Two opposed reflections and the narrow inner shadow define the lip
    // even against white paper or a uniform black reader background.
    final reflection = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: dark
          ? const [
              Color(0xCCFFFFFF),
              Color(0x32FFFFFF),
              Color(0x16FFFFFF),
              Color(0x8CFFFFFF),
            ]
          : const [
              Colors.white,
              Color(0x99FFFFFF),
              Color(0x55FFFFFF),
              Colors.white,
            ],
      stops: const [0, .33, .67, 1],
    ).createShader(rect);
    canvas.drawRRect(
      edge.deflate(1.9),
      p
        ..strokeWidth = 2.4
        ..color = Colors.black.withValues(alpha: dark ? .09 : .04),
    );
    canvas.drawRRect(
      edge.deflate(.7),
      p
        ..strokeWidth = 1.4
        ..color = Colors.white
        ..shader = reflection,
    );
    final spot = light.value;
    if (spot != null) {
      final shine = ui.Gradient.radial(spot, 78, [
        Colors.white.withValues(alpha: dark ? .15 : .3),
        const Color(0x00FFFFFF),
      ]);
      canvas.drawRRect(edge, Paint()..shader = shine);
    }
  }

  @override
  bool shouldRepaint(_EdgeLight old) =>
      old.dark != dark || old.radius != radius || old.light != light;
}
