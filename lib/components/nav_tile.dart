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

  const NavTile({
    super.key,
    required this.number,
    this.badgeText,
    required this.title,
    this.englishTitle,
    required this.onTap,
    this.selected = false,
    this.trailing,
  });

  static double extentFor(
    BuildContext context,
    double width,
    String title, {
    String? englishTitle,
    double trailingWidth = 16,
  }) {
    final theme = Theme.of(context);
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
          theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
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
    return 30 + (textHeight > badgeHeight ? textHeight : badgeHeight);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = AppPalette.of(context);

    return Semantics(
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: selected
              ? palette.accentSoft
              : palette.surfaceRaised.withValues(alpha: .8),
          borderRadius: BorderRadius.circular(23),
          child: InkWell(
            borderRadius: BorderRadius.circular(23),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(23),
                border: Border.all(
                  color: selected
                      ? palette.accent
                      : palette.border.withValues(alpha: .5),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: _badgeWidth(context),
                    constraints: const BoxConstraints(minHeight: 42),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      color: palette.accentSoft,
                    ),
                    child: Text(
                      badgeText ?? number.toString(),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: palette.accent,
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
                            fontWeight: FontWeight.w500,
                            color: palette.surfaceText,
                          ),
                        ),

                        if (englishTitle != null)
                          Text(
                            englishTitle!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: palette.surfaceMuted,
                            ),
                          ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 8),
                  trailing ??
                      Icon(
                        selected
                            ? Icons.my_location_rounded
                            : Icons.arrow_forward_ios_rounded,
                        size: 16,
                        color: selected ? palette.accent : palette.surfaceMuted,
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
