import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

class NavTile extends StatelessWidget {
  static double _badgeWidth(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: '114',
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = (painter.width + 12).clamp(42.0, double.infinity);
    painter.dispose();
    return width;
  }

  final int number;
  final String? badgeText;
  final String title;
  final String? englishTitle;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final int? printedPage;
  final bool showStart;

  static double? _pageWidth(BuildContext context, int? page) {
    if (page == null) return null;
    final scaled = MediaQuery.textScalerOf(context).scale(12);
    // Preserve room for the surah name on narrow panels at large text sizes.
    if (scaled > 18 && MediaQuery.sizeOf(context).width < 410) return null;
    return scaled * 4;
  }

  const NavTile({
    super.key,
    required this.number,
    this.badgeText,
    required this.title,
    this.englishTitle,
    required this.onTap,
    this.selected = false,
    this.trailing,
    this.printedPage,
    this.showStart = false,
  });

  static double _verticalInset(BuildContext context) =>
      MediaQuery.sizeOf(context).height <= 440 ? 4 : 10;

  static double extentFor(
    BuildContext context,
    double width,
    String title, {
    String? englishTitle,
    double trailingWidth = 16,
    int? printedPage,
  }) {
    final theme = Theme.of(context);
    trailingWidth = _pageWidth(context, printedPage) ?? trailingWidth;
    // Row padding/border, number badge, gap and trailing icon.
    final textWidth =
        (width - 24 - _badgeWidth(context) - 12 - 8 - trailingWidth - 2).clamp(
          1.0,
          double.infinity,
        );
    double height(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: textWidth);
      final result = painter.height;
      painter.dispose();
      return result;
    }

    final textHeight =
        height(
          title,
          theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        ) +
        (englishTitle == null
            ? 0
            : height(englishTitle, theme.textTheme.bodySmall));
    final badgeHeight =
        (height(
                  '114',
                  theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ) +
                12)
            .clamp(42.0, double.infinity);
    return 10 +
        2 * _verticalInset(context) +
        (textHeight > badgeHeight ? textHeight : badgeHeight);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    const gold = Color(0xfff3d89e);
    final badgeColor = selected ? gold : palette.accent;
    final pageWidth = _pageWidth(context, printedPage);

    return Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: selected
              ? const Color(0xff17483e)
              : palette.surfaceRaised.withValues(alpha: .8),
          borderRadius: BorderRadius.circular(19),
          child: InkWell(
            borderRadius: BorderRadius.circular(19),
            onTap: onTap,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: _verticalInset(context),
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: selected
                      ? const Color(0xff225c50)
                      : palette.border.withValues(alpha: .5),
                ),
              ),
              child: Row(
                children: [
                  CustomPaint(
                    painter: _NumberFrame(badgeColor),
                    child: Container(
                      width: _badgeWidth(context),
                      constraints: const BoxConstraints(minHeight: 42),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      child: Text(
                        badgeText ?? number.toString(),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: badgeColor,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: selected
                                ? Colors.white
                                : palette.surfaceText,
                          ),
                        ),

                        if (englishTitle != null)
                          Text(
                            englishTitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: selected
                                  ? gold
                                  : Color.lerp(
                                      palette.surfaceMuted,
                                      palette.surfaceText,
                                      .22,
                                    ),
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 8),
                  if (pageWidth != null)
                    SizedBox(
                      width: pageWidth,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (showStart && selected)
                              ExcludeSemantics(
                                child: Text(
                                  'Starts',
                                  style: TextStyle(
                                    color: badgeColor,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            Text(
                              'p. $printedPage',
                              semanticsLabel: showStart
                                  ? 'Starts on page $printedPage'
                                  : 'Page $printedPage',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: badgeColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    trailing ??
                        Icon(
                          selected
                              ? Icons.my_location_rounded
                              : Icons.arrow_forward_ios_rounded,
                          size: 16,
                          color: selected ? gold : palette.surfaceMuted,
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

class _NumberFrame extends CustomPainter {
  const _NumberFrame(this.color);
  final Color color;

  static final Path _frame = _createFrame();

  static Path _createFrame() {
    final square = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 32, height: 32),
      const Radius.circular(6),
    );
    return Path.combine(
      PathOperation.union,
      Path()..addRRect(square),
      (Path()..addRRect(square)).transform(
        Matrix4.rotationZ(math.pi / 4).storage,
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: .5);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 42, size.height / 42);
    canvas.drawPath(_frame, Paint()..color = color.withValues(alpha: .08));
    canvas.drawPath(_frame, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NumberFrame oldDelegate) => oldDelegate.color != color;
}
