import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'khatm_plan.dart';

/// Renders on the nearest Material so a launcher's ink ripple stays visible.
class KhatmCover extends StatelessWidget {
  const KhatmCover({super.key, required this.child, this.compact = false});
  final bool compact;
  final Widget child;

  @override
  Widget build(BuildContext context) => Ink(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.bottomLeft,
        end: Alignment.topRight,
        colors: [Color(0xff0c332f), AppPalette.evergreen, Color(0xff1b5b4c)],
      ),
    ),
    child: CustomPaint(painter: _CoverPattern(compact), child: child),
  );
}

/// A twelvefold rosette, clipped like the corner of a stamped book cover.
class _CoverPattern extends CustomPainter {
  const _CoverPattern(this.compact);
  final bool compact;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width - 32, 24);
    if (compact) canvas.scale(.77);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .9
      ..shader = const RadialGradient(
        colors: [AppPalette.champagne, Color(0x80e9cc93), Color(0x00e9cc93)],
        stops: [0, .42, 1],
      ).createShader(const Rect.fromLTRB(-147, -147, 147, 147));
    final petal = Path()
      ..moveTo(0, 12)
      ..lineTo(-14, 36)
      ..lineTo(0, 65)
      ..lineTo(14, 36)
      ..close()
      ..moveTo(0, 65)
      ..lineTo(-20, 80)
      ..lineTo(0, 122)
      ..lineTo(20, 80)
      ..close();
    for (var i = 0; i < 12; i++) {
      canvas.drawPath(petal, brush);
      canvas.rotate(math.pi / 12);
      canvas.drawLine(const Offset(0, 41), const Offset(0, 141), brush);
      canvas.drawLine(const Offset(0, 93), const Offset(35, 131), brush);
      canvas.drawLine(const Offset(0, 93), const Offset(-35, 131), brush);
      canvas.rotate(math.pi / 12);
    }
    canvas.drawCircle(Offset.zero, 7, brush);
    canvas.drawCircle(Offset.zero, 86, brush);
    canvas.drawCircle(Offset.zero, 89, brush);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoverPattern oldDelegate) =>
      compact != oldDelegate.compact;
}

class KhatmHeading extends StatelessWidget {
  const KhatmHeading({
    super.key,
    required this.label,
    required this.title,
    required this.detail,
    this.plan,
    this.group,
  });

  final String label, title, detail;
  final KhatmPlan? plan;
  final GroupPlan? group;

  @override
  Widget build(BuildContext context) {
    const gold = AppPalette.champagne;
    final progress = plan;
    final short = MediaQuery.sizeOf(context).height < 460;
    final compact = progress != null && short;
    final count = progress?.readAyahs.toString() ?? '';
    final total = count.length == 4
        ? '${count[0]},${count.substring(1)}'
        : count;
    return Material(
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: KhatmCover(
        compact: true,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: short ? 18 : 22,
            vertical: compact ? 11 : (short ? 16 : 21),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label.toUpperCase(),
                style: const TextStyle(
                  color: gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.35,
                ),
              ),
              SizedBox(height: compact ? 4 : 10),
              Text(
                title,
                style: AppPalette.heading(
                  short ? 26 : 28,
                  color: const Color(0xFFFFFBF2),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                detail,
                style: const TextStyle(
                  color: Color(0xFFFBF3E4),
                  fontSize: 14.5,
                  height: 1.45,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0,
                ),
              ),
              if (group case final circle? when circle.checked.isNotEmpty) ...[
                const SizedBox(height: 14),
                // One mark per assignment preserves gaps in the circle.
                Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    for (var n = 1; n <= circle.portions; n++)
                      Expanded(
                        child: Container(
                          height: 6,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            color: circle.checked.contains(n)
                                ? gold
                                : Colors.white24,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
              if (progress != null) ...[
                SizedBox(height: compact ? 7 : 12),
                Text(
                  '$total of 6,236 ayahs read',
                  style: const TextStyle(
                    color: gold,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Semantics(
                  label: 'Khatm progress',
                  value:
                      '${progress.read} of ${KhatmDivision.quarters} quarters complete',
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: progress.quarterProgress),
                    duration: AppMotion.duration(context),
                    curve: AppMotion.curve,
                    builder: (context, value, _) => CustomPaint(
                      size: const Size.fromHeight(6),
                      painter: _JuzTrack(value / 4),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One segment per juz. A partial segment is filled by ayah within its quarter.
class _JuzTrack extends CustomPainter {
  const _JuzTrack(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final step = size.width / 30;
    final track = Paint()..color = Colors.white24;
    final fill = Paint()..color = AppPalette.champagne;
    for (var i = 0; i < 30; i++) {
      final rect = Rect.fromLTWH(step * i + 1, 0, step - 2, size.height);
      final shape = RRect.fromRectAndRadius(rect, const Radius.circular(3));
      canvas.drawRRect(shape, track);
      if (progress > i) {
        canvas.save();
        canvas.clipRect(
          Rect.fromLTWH(rect.left, 0, (progress - i) * rect.width, size.height),
        );
        canvas.drawRRect(shape, fill);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_JuzTrack oldDelegate) => progress != oldDelegate.progress;
}

/// Keep the current portion visible while moving through the reading list.
/// A narrow or magnified screen uses one continuous scroll instead.
class KhatmPanes extends StatelessWidget {
  const KhatmPanes({
    super.key,
    required this.summary,
    required this.details,
    required this.controller,
  });
  final List<Widget> summary, details;
  final ScrollController controller;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final split =
          box.maxWidth >= 640 &&
          MediaQuery.textScalerOf(context).scale(14) <= 22;
      Widget pane(List<Widget> children, {ScrollController? scroll}) =>
          SingleChildScrollView(
            primary: false,
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(0, 6, 0, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: split && details.isNotEmpty
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 44, child: pane(summary)),
                  const SizedBox(width: 16),
                  Expanded(flex: 56, child: pane(details, scroll: controller)),
                ],
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: pane([
                    ...summary,
                    const SizedBox(height: 16),
                    ...details,
                  ], scroll: controller),
                ),
              ),
      );
    },
  );
}
