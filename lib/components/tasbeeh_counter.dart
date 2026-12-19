import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';

/// Physical shell and LCD are painted; the three controls are real buttons.
class TasbeehCounter extends StatelessWidget {
  const TasbeehCounter({
    super.key,
    required this.value,
    required this.onCount,
    required this.onUndo,
    required this.onReset,
  });
  final String value;
  final VoidCallback? onCount, onUndo, onReset;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 340 / 460,
    child: LayoutBuilder(
      builder: (context, box) {
        final scale = box.maxWidth / 340;
        final night = AppPalette.of(context).isDark;
        Widget control(
          String label,
          double x,
          IconData icon,
          VoidCallback? tap,
        ) {
          final width = (76 * scale).clamp(54.0, double.infinity);
          final height = (83 * scale).clamp(48.0, 68.0);
          return Positioned(
            left: x * scale - (width - 62 * scale) / 2,
            top: 181 * scale - (height - 56 * scale) / 2,
            width: width,
            height: height,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              // Check the count at tap time. The first count and an undo
              // can both land before the next frame refreshes the buttons.
              onTap: tap ?? () {},
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: IconButton(
                          tooltip: label,
                          onPressed: value == '00000' ? null : tap,
                          style: IconButton.styleFrom(
                            backgroundColor: night
                                ? AppPalette.champagne
                                : const Color(0xfffff5dc),
                            foregroundColor: const Color(0xff163b32),
                            disabledBackgroundColor: const Color(0xff9db4a6),
                            disabledForegroundColor: const Color(0xff405349),
                            shape: const CircleBorder(),
                            elevation: 2,
                            shadowColor: Colors.black54,
                            padding: EdgeInsets.zero,
                            side: const BorderSide(color: Color(0xffac9873)),
                          ),
                          icon: Icon(
                            icon,
                            size: (21 * scale).clamp(18.0, 24.0),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: 3 * scale),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: height * .34),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13,
                          height: 1.15,
                          color: Color(0xfffaf3e6),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        return Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _CounterShell(night))),
            Positioned(
              left: 65 * scale,
              top: 76 * scale,
              width: 210 * scale,
              height: 68 * scale,
              child: Semantics(
                label: 'Tasbeeh count',
                value: value,
                button: true,
                onTap: onCount,
                child: ExcludeSemantics(
                  child: CustomPaint(painter: SevenSegmentDisplay(value)),
                ),
              ),
            ),
            control('Undo', 74, Icons.undo_rounded, onUndo),
            control('Reset', 204, Icons.restart_alt_rounded, onReset),
            Positioned(
              left: 81 * scale,
              top: 254 * scale,
              width: 178 * scale,
              height: 178 * scale,
              child: PressMotion(
                enabled: onCount != null,
                child: Semantics(
                  label: 'Count dhikr',
                  button: true,
                  onTap: onCount,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: night
                            ? const [
                                Color(0xffefdbb6),
                                Color(0xffcab080),
                                Color(0xffb39567),
                              ]
                            : const [
                                Color(0xfffffdf6),
                                Color(0xfff8efd9),
                                Color(0xffded1b2),
                              ],
                      ),
                      border: Border.all(
                        color: const Color(0xffb79b64),
                        width: 2,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x99000000),
                          blurRadius: 10,
                          offset: Offset(0, 6),
                        ),
                        BoxShadow(
                          color: Color(0x44ffffff),
                          blurRadius: 3,
                          offset: Offset(-1, -2),
                        ),
                      ],
                    ),
                    child: Material(
                      color: Colors.transparent,
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: onCount,
                        enableFeedback: false,
                        excludeFromSemantics: true,
                        child: const CustomPaint(
                          painter: _Engraving(),
                          child: SizedBox.expand(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Shallow two-tone relief on the physical counting button.
class _Engraving extends CustomPainter {
  const _Engraving();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 178);
    final petal = Path()
      ..moveTo(0, 14)
      ..lineTo(-12, 31)
      ..lineTo(0, 55)
      ..lineTo(12, 31)
      ..close();
    final link = Path()
      ..moveTo(0, 55)
      ..lineTo(13, 36)
      ..lineTo(39, 39);
    for (final (color, offset) in const [
      (Color(0xb0ffffff), 1.6),
      (Color(0xb095753b), 0.0),
    ]) {
      canvas.save();
      canvas.translate(0, offset);
      final pen = Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.5
        ..color = color;
      canvas.drawCircle(Offset.zero, 79, pen);
      canvas.drawCircle(Offset.zero, 5, pen);
      for (var i = 0; i < 8; i++) {
        canvas.drawPath(petal, pen);
        canvas.drawPath(link, pen);
        canvas.drawCircle(const Offset(0, -64), 1.25, pen);
        canvas.rotate(math.pi / 4);
      }
      pen.strokeWidth = .85;
      canvas.drawCircle(Offset.zero, 74, pen);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Engraving oldDelegate) => false;
}

class _CounterShell extends CustomPainter {
  const _CounterShell(this.night);
  final bool night;

  Path _body() => Path()
    ..moveTo(87, 10)
    ..lineTo(253, 10)
    ..cubicTo(301, 10, 329, 40, 329, 92)
    ..lineTo(316, 299)
    ..cubicTo(311, 395, 267, 452, 170, 452)
    ..cubicTo(73, 452, 29, 395, 24, 299)
    ..lineTo(11, 92)
    ..cubicTo(11, 40, 39, 10, 87, 10)
    ..close();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 340, size.height / 460);
    final body = _body();
    canvas.drawShadow(body, const Color(0x90172820), 12, true);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xfffff5d6),
            AppPalette.champagne,
            Color(0xffad894d),
            Color(0xfff5e6bf),
            Color(0xffc5a868),
          ],
        ).createShader(const Rect.fromLTWH(0, 0, 340, 460)),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xffae9161),
    );
    canvas.save();
    canvas.translate(170, 230);
    canvas.scale(.93, .95);
    canvas.translate(-170, -230);
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff2d6659), AppPalette.evergreen, Color(0xff0a2925)],
        ).createShader(const Rect.fromLTWH(0, 0, 340, 460)),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xff907b56),
    );
    canvas.translate(170, 230);
    canvas.scale(.973, .98);
    canvas.translate(-170, -230);
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x80e9cc93),
    );
    canvas.restore();
    final recess = RRect.fromRectAndRadius(
      const Rect.fromLTWH(47, 52, 246, 112),
      const Radius.circular(16),
    );
    canvas.drawRRect(recess, Paint()..color = const Color(0xff181a18));
    canvas.drawRRect(
      recess,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0xff8d805f),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(57, 63, 226, 90),
        const Radius.circular(7),
      ),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: night
              ? const [Color(0xff9aa993), Color(0xffb7c7ad)]
              : const [Color(0xffb0bb9e), Color(0xffc9cfb1)],
        ).createShader(const Rect.fromLTWH(57, 63, 226, 90)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(59, 65, 222, 86),
        const Radius.circular(6),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0x66383e2c),
    );
  }

  @override
  bool shouldRepaint(_CounterShell oldDelegate) => oldDelegate.night != night;
}

/// Vector segments scale to any number of digits; no rollover or font glyph
/// substitution. A semantics value exposes the full number to screen readers.
class SevenSegmentDisplay extends CustomPainter {
  SevenSegmentDisplay(this.value);
  final String value;
  static const _digits = [
    0x3f,
    0x06,
    0x5b,
    0x4f,
    0x66,
    0x6d,
    0x7d,
    0x07,
    0x7f,
    0x6f,
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final width = size.width / value.length;
    final digitWidth = width * .76;
    final height = (digitWidth * 1.85).clamp(0.0, size.height);
    final unit = height / 2;
    final thickness = height * .085;
    var significant = false;
    for (var i = 0; i < value.length; i++) {
      final number = int.tryParse(value[i]) ?? 0;
      // Soften only the padded zeros. The final digit always has full ink.
      significant = significant || number != 0 || i == value.length - 1;
      final ink = significant
          ? const Color(0xff18291e)
          : const Color(0x6e28332b);
      final x = i * width + (width - digitWidth) / 2;
      final y = (size.height - height) / 2;
      final w = digitWidth;
      final segments = [
        Rect.fromLTWH(x + thickness, y, w - 2 * thickness, thickness),
        Rect.fromLTWH(
          x + w - thickness,
          y + thickness,
          thickness,
          unit - 1.5 * thickness,
        ),
        Rect.fromLTWH(
          x + w - thickness,
          y + unit + thickness / 2,
          thickness,
          unit - 1.5 * thickness,
        ),
        Rect.fromLTWH(
          x + thickness,
          y + height - thickness,
          w - 2 * thickness,
          thickness,
        ),
        Rect.fromLTWH(
          x,
          y + unit + thickness / 2,
          thickness,
          unit - 1.5 * thickness,
        ),
        Rect.fromLTWH(x, y + thickness, thickness, unit - 1.5 * thickness),
        Rect.fromLTWH(
          x + thickness,
          y + unit - thickness / 2,
          w - 2 * thickness,
          thickness,
        ),
      ];
      for (var n = 0; n < segments.length; n++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            segments[n],
            Radius.circular(thickness * .22),
          ),
          Paint()
            ..color = _digits[number] & (1 << n) != 0
                ? ink
                : const Color(0x1228332b),
        );
      }
    }
  }

  @override
  bool shouldRepaint(SevenSegmentDisplay oldDelegate) =>
      oldDelegate.value != value;
}
