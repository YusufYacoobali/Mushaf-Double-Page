import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/app_palette.dart';

// The launch mark uses the same binding and ornament as the opening book.
// Drawing the cover on its own avoids decoding the pages on every startup.
class MushafEmblem extends StatelessWidget {
  const MushafEmblem({super.key});

  @override
  Widget build(BuildContext context) => const FittedBox(
    child: SizedBox.square(
      dimension: 240,
      child: CustomPaint(
        painter: _Illumination(Color(0xFFBA914E)),
        child: Center(child: SizedBox(width: 92, height: 142, child: _Cover())),
      ),
    ),
  );
}

/// The cover opens to the right. Both pages are original scans, displayed
/// upright throughout the turn. No network or installed edition is required.
class WelcomeMushaf extends StatelessWidget {
  const WelcomeMushaf({super.key, this.animation = kAlwaysCompleteAnimation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) => Hero(
    tag: 'welcome-mushaf',
    createRectTween: (begin, end) => _BookFlight(begin: begin, end: end),
    // Keep the page turn running if the reader taps before the cover opens.
    flightShuttleBuilder: (_, _, _, from, _) => (from.widget as Hero).child,
    child: FittedBox(
      key: const ValueKey('welcome-spread'),
      child: SizedBox.square(
        dimension: 360,
        child: _Book(animation: animation),
      ),
    ),
  );
}

// Settle the spread above the heading before the picker copy appears.
class _BookFlight extends RectTween {
  _BookFlight({super.begin, super.end});

  @override
  Rect? lerp(double t) => super.lerp(Curves.easeOutCubic.transform(t));
}

class _Book extends StatelessWidget {
  const _Book({required this.animation});
  final Animation<double> animation;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    const left = _Leaf(right: false);
    const right = _Leaf(right: true);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, bounds) {
          final width = bounds.maxWidth * .378;
          final height = width * 1.54;
          return AnimatedBuilder(
            animation: animation,
            child: CustomPaint(
              painter: _Illumination(
                palette.isDark ? palette.accent : const Color(0xFFAC813E),
              ),
              size: Size.square(bounds.maxWidth),
            ),
            builder: (context, ornament) {
              final open = const Interval(
                .12,
                .90,
                curve: Curves.easeInOutCubic,
              ).transform(animation.value);
              final rise = const Interval(
                0,
                .48,
                curve: Curves.easeOutCubic,
              ).transform(animation.value);
              final angle = open * math.pi;
              final showingCover = open < .5;
              final ribbon = const Interval(
                .75,
                1,
                curve: Curves.easeOutBack,
              ).transform(animation.value);
              return Stack(
                alignment: Alignment.center,
                children: [
                  Transform.rotate(
                    angle: (open - 1) * .21,
                    child: Transform.scale(
                      scale: .82 + open * .18,
                      child: ornament,
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(
                      width * (1 - open) / 2,
                      height * .12 * (1 - rise),
                    ),
                    child: Transform.scale(
                      scale: .78 + .22 * rise,
                      child: SizedBox(
                        width: width * 2,
                        height: height,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            if (ribbon > 0)
                              Positioned(
                                top: height - 4,
                                left: width * .83,
                                child: CustomPaint(
                                  size: Size(
                                    width * .102,
                                    height * .16 * ribbon,
                                  ),
                                  painter: const _Ribbon(),
                                ),
                              ),
                            Positioned(
                              left: 0,
                              width: width,
                              top: 0,
                              bottom: 0,
                              child: left,
                            ),
                            Positioned(
                              left: showingCover ? 0 : width,
                              width: width,
                              top: 0,
                              bottom: 0,
                              child: Transform(
                                alignment: showingCover
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, .26 / width)
                                  ..rotateY(
                                    showingCover ? -angle : math.pi - angle,
                                  ),
                                child: showingCover ? const _Cover() : right,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

const _binding = AppPalette.evergreen;

class _Leaf extends StatelessWidget {
  const _Leaf({required this.right});
  final bool right;

  @override
  Widget build(BuildContext context) {
    final edge = right ? Alignment.centerRight : Alignment.centerLeft;
    const round = Radius.circular(7);
    final radius = right
        ? const BorderRadius.horizontal(right: round)
        : const BorderRadius.horizontal(left: round);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: _binding,
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x442C2520),
            blurRadius: 20,
            offset: Offset(0, 14),
          ),
          BoxShadow(
            color: Color(0x382C2520),
            blurRadius: 5,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(right ? 0 : 4, 3, right ? 4 : 0, 6),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: radius,
            color: const Color(0xFFDFD3BD),
            boxShadow: const [
              BoxShadow(color: Color(0xFFBEAE90), offset: Offset(0, 2)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ColoredBox(
                    color: Colors.white,
                    child: Image.asset(
                      'assets/mushaf/welcome_${right ? "fatihah" : "baqarah"}.png',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.medium,
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: -edge,
                        end: edge,
                        colors: const [
                          Color(0x80342112),
                          Color(0x16342112),
                          Color(0x00FFFDF6),
                          Color(0x00FFFDF6),
                          Color(0x16342112),
                        ],
                        stops: const [0, .07, .21, .94, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover();
  @override
  Widget build(BuildContext context) {
    const gold = AppPalette.champagne;
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(7)),
        gradient: LinearGradient(
          colors: [_binding, Color(0xFF21675A), _binding],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x42000000),
            blurRadius: 9,
            offset: Offset(2, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: gold, width: .8),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(color: gold, width: .55),
                borderRadius: BorderRadius.circular(3),
              ),
              child: const CustomPaint(
                painter: _Illumination(gold, cover: true),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Illumination extends CustomPainter {
  const _Illumination(this.color, {this.cover = false});
  final Color color;
  final bool cover;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * .48;
    canvas.translate(size.width / 2, size.height / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8
      ..color = color.withValues(alpha: cover ? .9 : .30);
    canvas.drawCircle(Offset.zero, r * .89, pen);
    canvas.drawCircle(Offset.zero, r * .91, pen);
    final ray = Path()
      ..moveTo(0, -r)
      ..lineTo(r * .10, -r * .81)
      ..lineTo(0, -r * (cover ? .26 : .57))
      ..lineTo(-r * .10, -r * .81)
      ..close();
    for (var i = 0; i < 24; i++) {
      canvas.drawPath(ray, pen);
      canvas.drawCircle(Offset(0, -r * .95), 1, pen);
      canvas.rotate(math.pi / 12);
    }
    if (cover) {
      for (final x in [-1, 1]) {
        for (final y in [-1, 1]) {
          final corner = Offset(size.width * x / 2, size.height * y / 2);
          canvas.drawArc(
            Rect.fromCircle(center: corner, radius: r * .29),
            math.atan2(-y.toDouble(), -x.toDouble()) - math.pi / 4,
            math.pi / 2,
            false,
            pen,
          );
        }
      }
      canvas.drawCircle(Offset.zero, r * .19, pen);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: r * .22, height: r * .22),
        pen,
      );
      canvas.rotate(math.pi / 4);
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: r * .22, height: r * .22),
        pen,
      );
    }
  }

  @override
  bool shouldRepaint(_Illumination old) =>
      color != old.color || cover != old.cover;
}

class _Ribbon extends CustomPainter {
  const _Ribbon();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    canvas.drawPath(
      Path()
        ..lineTo(w, 0)
        ..lineTo(w, h)
        ..lineTo(w / 2, h * .79)
        ..lineTo(0, h)
        ..close(),
      Paint()..color = const Color(0xFF954E3B),
    );
  }

  @override
  bool shouldRepaint(_Ribbon old) => false;
}
