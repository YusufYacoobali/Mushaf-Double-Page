import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';

class NavTile extends StatelessWidget {
  /// Measure once when computing scroll extents for the entire list.
  static Size badgeSize(BuildContext context) {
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

  static const _pageStyle = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );

  Widget _pageLabel(Color color) => Text(
    'p. $printedPage',
    semanticsLabel: showStart
        ? 'Starts on page $printedPage'
        : 'Page $printedPage',
    style: _pageStyle.copyWith(color: color),
  );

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
    double trailingWidth = 16,
    int? printedPage,
  }) {
    final theme = Theme.of(context);
    final badgeDimensions = badge ?? badgeSize(context);
    final pageWidth = _pageWidth(context, printedPage);
    final pageBelow = printedPage != null && pageWidth == null;
    final endWidth = pageBelow
        ? 0
        : pageWidth ?? (hasButton ? 48.0 : trailingWidth);
    // Row padding/border, number badge, gap and trailing icon.
    final textWidth =
        (width - 24 - badgeDimensions.width - 12 - 8 - endWidth - 2).clamp(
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
            : height(englishTitle, theme.textTheme.bodySmall)) +
        (pageBelow ? height('p. $printedPage', _pageStyle) : 0);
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
    final gold = AppPalette.blackDark.accent;
    final badgeColor = selected ? gold : palette.accent;
    final pageWidth = _pageWidth(context, printedPage);

    return Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: selected
              ? AppPalette.blackDark.surface.withValues(alpha: .96)
              : palette.surfaceRaised.withValues(alpha: .80),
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
                  color: selected ? gold : palette.border.withValues(alpha: .5),
                ),
              ),
              child: Row(
                children: [
                  CustomPaint(
                    painter: _NumberFrame(badgeColor),
                    child: Container(
                      width: badgeSize(context).width,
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
                                ? AppPalette.blackDark.text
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
                        if (printedPage != null && pageWidth == null)
                          _pageLabel(badgeColor),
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
                            _pageLabel(badgeColor),
                          ],
                        ),
                      ),
                    )
                  else if (printedPage == null)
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
    // A long title can span several lines. Keep the number frame compact.
    canvas.scale(size.width / 42, math.min(size.width, size.height) / 42);
    canvas.drawPath(_frame, Paint()..color = color.withValues(alpha: .08));
    canvas.drawPath(_frame, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NumberFrame oldDelegate) => oldDelegate.color != color;
}
