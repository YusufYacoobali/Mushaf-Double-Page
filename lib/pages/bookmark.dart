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
    required this.onDelete,
    this.position,
  });

  final Bookmark bookmark;
  final ReadingPosition? position;
  final VoidCallback onOpen, onEdit, onDelete;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final tint = position?.colour.tint(p.isDark) ?? p.accent;
    final label = position?.name ?? bookmark.name;
    final title = label ?? bookmark.surah ?? 'Page ${bookmark.printedPage}';
    final compact =
        MediaQuery.sizeOf(context).width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 17;
    final pageLabel = Text(
      'p. ${bookmark.printedPage}',
      style: TextStyle(
        fontSize: 12,
        color: p.surfaceMuted,
        fontWeight: FontWeight.w500,
      ),
    );
    final detail = switch ((bookmark.isAyah, label != null)) {
      (true, true) => bookmark.location,
      (true, false) => 'Ayah ${bookmark.ayah}',
      (false, true) => bookmark.surah ?? 'Page bookmark',
      (false, false) => 'Page bookmark',
    };
    return Material(
      color: p.surfaceRaised.withValues(alpha: .9),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border.withValues(alpha: .58), width: .7),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        onLongPress: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 7, 2, 7),
          child: Row(
            children: [
              if (!compact) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: p.isDark ? .18 : .105),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SizedBox.square(
                    dimension: 40,
                    child: Icon(
                      position != null
                          ? Icons.bookmark_rounded
                          : bookmark.isAyah
                          ? Icons.format_quote_rounded
                          : Icons.menu_book_rounded,
                      size: 23,
                      color: tint,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ] else if (position != null) ...[
                Icon(Icons.bookmark_rounded, color: tint, size: 18),
                const SizedBox(width: 7),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.surfaceText,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: p.surfaceMuted),
                    ),
                    if (compact) pageLabel,
                  ],
                ),
              ),
              if (!compact)
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: pageLabel,
                ),
              IconButton(
                key: ValueKey('delete-${position?.id ?? bookmark.id}'),
                tooltip: position != null
                    ? 'Delete position $title'
                    : 'Delete bookmark ${label ?? bookmark.location}',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: p.surfaceMuted,
                  size: 21,
                ),
                onPressed: onDelete,
              ),
              IconButton(
                tooltip: 'Edit $title',
                icon: Icon(Icons.more_horiz_rounded, color: p.surfaceMuted),
                onPressed: onEdit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
