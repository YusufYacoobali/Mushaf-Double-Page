import 'package:flutter/material.dart';

import '../models/bookmark.dart';
import '../models/reading_position.dart';
import '../utils/app_palette.dart';

extension PositionTint on PositionColour {
  Color tint(bool dark) => switch (this) {
    PositionColour.teal => Color(dark ? 0xff5cd8b7 : 0xff117861),
    PositionColour.blue => Color(dark ? 0xff83b7ff : 0xff3868bd),
    PositionColour.violet => Color(dark ? 0xffbaa2ff : 0xff7c52b8),
    PositionColour.rose => Color(dark ? 0xfffc99b7 : 0xffba4568),
    PositionColour.orange => Color(dark ? 0xffffb37e : 0xffbd5520),
    PositionColour.gold => Color(dark ? 0xffebc96d : 0xff946a16),
  };
}

class BookmarkWidget extends StatelessWidget {
  const BookmarkWidget({
    super.key,
    required this.bookmark,
    required this.onOpen,
    required this.onEdit,
    this.position,
    this.onMove,
    this.isHere = false,
  });

  final Bookmark bookmark;
  final ReadingPosition? position;
  final VoidCallback onOpen, onEdit;
  final VoidCallback? onMove;
  final bool isHere;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tint =
        position?.colour.tint(p.isDark) ??
        (bookmark.isAyah ? p.accent : p.gold);
    final label = position?.name ?? bookmark.name;
    final title = label ?? bookmark.surah ?? 'Page ${bookmark.printedPage}';
    final detail = switch ((bookmark.isAyah, label != null)) {
      (true, true) => bookmark.location,
      (true, false) => '${bookmark.surahNumber}:${bookmark.ayah}',
      (false, true) => bookmark.surah ?? 'Page bookmark',
      (false, false) => 'Page bookmark',
    };
    final pageLabel = Text(
      'p. ${bookmark.printedPage}',
      semanticsLabel: 'Page ${bookmark.printedPage}',
      style: TextStyle(
        fontSize: 13,
        letterSpacing: 0,
        color: p.accent,
        fontWeight: FontWeight.w600,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final compact =
            box.maxWidth < 290 ||
            box.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 20;
        final stacked = compact || position != null;
        final dense =
            position == null && MediaQuery.sizeOf(context).height <= 440;
        final narrow =
            box.maxWidth < 276 ||
            box.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 17;
        final move = onMove == null
            ? null
            : Tooltip(
                message: 'Move $title here',
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 40),
                    tapTargetSize: MaterialTapTargetSize.padded,
                    foregroundColor: p.accent,
                    backgroundColor: p.accentSoft,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Inter',
                    ),
                  ),
                  onPressed: onMove,
                  child: const Text('Move here'),
                ),
              );
        return Material(
          color: position == null ? Colors.transparent : p.surfaceRaised,
          shape: position == null
              ? Border(bottom: BorderSide(color: p.border, width: .7))
              : RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                  side: BorderSide(color: tint.withValues(alpha: .32)),
                ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onOpen,
            onLongPress: onEdit,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                position != null ? 10 : 4,
                dense ? 4 : 6,
                2,
                dense ? 4 : 6,
              ),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: tint.withValues(alpha: p.isDark ? .18 : .105),
                      shape: BoxShape.circle,
                    ),
                    child: SizedBox.square(
                      dimension: stacked ? 32 : 36,
                      child: Icon(
                        position != null
                            ? Icons.bookmark_rounded
                            : bookmark.isAyah
                            ? Icons.format_quote_rounded
                            : Icons.menu_book_rounded,
                        size: 21,
                        color: tint,
                      ),
                    ),
                  ),
                  SizedBox(width: stacked ? 8 : 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontFamilyFallback: const ['NotoNaskh'],
                            fontWeight: FontWeight.w600,
                            fontVariations: const [FontVariation('wght', 610)],
                            letterSpacing: 0,
                            color: p.surfaceText,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              detail,
                              style: TextStyle(
                                fontSize: 13,
                                letterSpacing: 0,
                                color: Color.lerp(
                                  p.surfaceMuted,
                                  p.surfaceText,
                                  .25,
                                ),
                              ),
                            ),
                            if (stacked) pageLabel,
                            if (isHere)
                              Text(
                                'Here',
                                style: TextStyle(
                                  color: tint,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                          ],
                        ),
                        if (narrow && move != null) move,
                      ],
                    ),
                  ),
                  if (!narrow && move != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: move,
                    ),
                  if (!stacked)
                    Padding(
                      padding: const EdgeInsets.only(left: 4),
                      child: pageLabel,
                    ),
                  IconButton(
                    tooltip: 'Edit $title',
                    icon: Icon(
                      position == null
                          ? Icons.more_horiz_rounded
                          : Icons.edit_outlined,
                      size: position == null ? 24 : 19,
                      color: p.surfaceMuted,
                    ),
                    onPressed: onEdit,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
