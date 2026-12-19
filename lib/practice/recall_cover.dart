import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../plan/khatm_cover.dart';
import '../utils/app_palette.dart';

/// The book-cover treatment is reserved for prompts. Quran text stays on paper.
class RecallCover extends StatelessWidget {
  const RecallCover({super.key, required this.child, this.onTap});

  static const gold = AppPalette.champagne;
  static const ivory = Color(0xfffffbf2);

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    clipBehavior: Clip.antiAlias,
    borderRadius: BorderRadius.circular(24),
    child: KhatmCover(
      compact: true,
      child: InkWell(
        onTap: onTap,
        child: DefaultTextStyle(
          style: const TextStyle(
            color: ivory,
            fontFamily: 'Inter',
            height: 1.4,
            fontSize: 15,
          ),
          child: child,
        ),
      ),
    ),
  );
}

/// Keep the same reading surface for a one-word hint and a long passage.
/// The minimum height is a preference, never a limit on the Arabic text.
class RecallPaper extends StatelessWidget {
  const RecallPaper({super.key, required this.child, this.minHeight = 0});

  final Widget child;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.shadow.withValues(alpha: .055),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: child,
    );
  }
}

class RecallSeal extends StatelessWidget {
  const RecallSeal({super.key, required this.color, this.size = 86});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: size,
      child: FittedBox(
        child: CustomPaint(
          painter: _Rosette(color),
          child: Padding(
            padding: const EdgeInsets.all(30),
            child: Icon(Icons.visibility_off_outlined, size: 26, color: color),
          ),
        ),
      ),
    ),
  );
}

class _Rosette extends CustomPainter {
  const _Rosette(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color.withValues(alpha: .6)
      ..style = PaintingStyle.stroke;
    canvas.translate(size.width / 2, size.height / 2);
    final square = Rect.fromCenter(center: Offset.zero, width: 60, height: 60);
    for (var i = 0; i < 4; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(square, const Radius.circular(5)),
        stroke,
      );
      canvas.rotate(math.pi / 8);
    }
    canvas.drawCircle(Offset.zero, 24, stroke);
  }

  @override
  bool shouldRepaint(_Rosette old) => old.color != color;
}
