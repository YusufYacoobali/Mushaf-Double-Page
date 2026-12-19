import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

class NavTile extends StatelessWidget {
  // The scroll view assigns a fixed height to each row. Use the exact
  // same metrics for painting and measuring, including variable font axes.
  static TextStyle? _titleStyle(ThemeData theme) =>
      theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 610)],
        letterSpacing: 0,
      );

  static TextStyle? _captionStyle(ThemeData theme) =>
      theme.textTheme.bodySmall?.copyWith(letterSpacing: .05);

  static TextStyle? _badgeStyle(ThemeData theme) =>
      theme.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w600,
        fontVariations: const [FontVariation('wght', 630)],
      );

  static TextStyle? _measureStyle(BuildContext context, TextStyle? style) =>
      MediaQuery.boldTextOf(context)
      ? style?.copyWith(fontWeight: FontWeight.bold)
      : style;

  /// Measure once when computing scroll extents for the entire list.
  static Size badgeSize(BuildContext context) {
    final painter = TextPainter(
      text: TextSpan(
        text: '114',
        style: _measureStyle(context, _badgeStyle(Theme.of(context))),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final size = Size(
      math.max(42, painter.width + 12),
      math.max(42, painter.height + 12),
    );
    painter.dispose();
    return size;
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

  // Equal row heights with a 42px badge or a 48px expansion button.
  static double _verticalInset(BuildContext context, bool hasButton) =>
      (MediaQuery.sizeOf(context).height <= 440 ? 4.0 : 10.0) -
      (hasButton ? 3.0 : 0.0);

  static double extentFor(
    BuildContext context,
    double width,
    String title, {
    String? englishTitle,
    Size? badge,
    bool hasButton = false,
    int? printedPage,
  }) {
    final theme = Theme.of(context);
    final badgeDimensions = badge ?? badgeSize(context);
    final trailingWidth =
        _pageWidth(context, printedPage) ?? (hasButton ? 48.0 : 16.0);
    // Row padding/border, number badge, gap and trailing icon.
    final textWidth =
        (width - 24 - badgeDimensions.width - 12 - 8 - trailingWidth - 2).clamp(
          1.0,
          double.infinity,
        );
    double height(String text, TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: _measureStyle(context, style)),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: textWidth);
      final result = painter.height;
      painter.dispose();
      return result;
    }

    final textHeight =
        height(title, _titleStyle(theme)) +
        (englishTitle == null ? 0 : height(englishTitle, _captionStyle(theme)));
    return 10 +
        2 * _verticalInset(context, hasButton) +
        math.max(
          textHeight,
          math.max(badgeDimensions.height, hasButton ? 48 : 16),
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);
    final reader = showStart || trailing != null || badgeText != null;
    const gold = AppPalette.champagne;
    final badgeColor = selected ? gold : palette.accent;
    final pageWidth = _pageWidth(context, printedPage);
    final frameSize = badgeSize(context);
    final inline = reader && !selected;

    return Semantics(
      selected: selected,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4),
        decoration: inline
            ? BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: palette.border.withValues(alpha: .72),
                    width: 0,
                  ),
                ),
              )
            : null,
        child: Material(
          color: selected
              ? AppPalette.evergreen
              : inline
              ? Colors.transparent
              : palette.surfaceRaised.withValues(alpha: .94),
          borderRadius: BorderRadius.circular(19),
          child: InkWell(
            borderRadius: BorderRadius.circular(19),
            onTap: onTap,
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: _verticalInset(context, trailing != null),
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(19),
                border: Border.all(
                  color: selected
                      ? palette.isDark
                            ? gold.withValues(alpha: .46)
                            : AppPalette.evergreen
                      : inline
                      ? Colors.transparent
                      : palette.border.withValues(alpha: .5),
                ),
              ),
              child: Row(
                children: [
                  CustomPaint(
                    painter: _NumberFrame(
                      reader
                          ? selected
                                ? gold
                                : palette.gold
                          : badgeColor,
                      filled: reader && selected,
                      quarter: badgeText != null,
                    ),
                    child: Container(
                      width: frameSize.width,
                      constraints: const BoxConstraints(minHeight: 42),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      child: Text(
                        badgeText ?? number.toString(),
                        style: _badgeStyle(theme)?.copyWith(
                          color: reader && selected
                              ? AppPalette.evergreen
                              : badgeColor,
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
                          style: _titleStyle(theme)?.copyWith(
                            color: selected
                                ? Colors.white
                                : palette.surfaceText,
                          ),
                        ),

                        if (englishTitle != null)
                          Text(
                            englishTitle!,
                            style: _captionStyle(theme)?.copyWith(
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
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0,
                                color: selected ? gold : palette.surfaceMuted,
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
  const _NumberFrame(this.color, {required this.filled, required this.quarter});
  final Color color;
  final bool filled;
  final bool quarter;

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
    // A wrapped title can be several times taller than the number. Keep
    // the medallion centred and independent of the number of title lines.
    canvas.scale(size.width / 42, math.min(size.width, size.height) / 42);
    final fill = Paint()..color = filled ? color : color.withValues(alpha: .07);
    if (quarter) {
      canvas.drawCircle(Offset.zero, 17, fill);
      canvas.drawCircle(Offset.zero, 17, outline);
    } else {
      canvas.drawPath(_frame, fill);
      canvas.drawPath(_frame, outline);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NumberFrame oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.filled != filled ||
      oldDelegate.quarter != quarter;
}
