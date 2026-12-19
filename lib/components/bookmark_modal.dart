import 'package:flutter/material.dart';

import '../logic/storage_manager.dart';
import '../models/bookmark.dart';
import '../models/reading_position.dart';
import '../pages/bookmark.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/page_ayah_index.dart';
import '../utils/recent_surah_history.dart';
import '../utils/surah_mapper.dart';
import 'bookmark_editor.dart';
import 'glass.dart';

class BookmarksModal extends StatefulWidget {
  const BookmarksModal({
    super.key,
    required this.bookmarks,
    required this.positions,
    required this.page,
    required this.anchor,
    required this.onChanged,
    required this.onJumpToBookmark,
    this.previousSurah,
    this.onJumpToPreviousSurah,
  });

  final List<Bookmark> bookmarks;
  final List<ReadingPosition> positions;
  final Bookmark page;
  final Bookmark? anchor;
  final void Function(List<Bookmark>, List<ReadingPosition>) onChanged;
  final ValueChanged<Bookmark> onJumpToBookmark;
  final SurahVisit? previousSurah;
  final ValueChanged<SurahVisit>? onJumpToPreviousSurah;

  Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    sheetAnimationStyle: AppMotion.style(context),
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => this,
  );

  @override
  State<BookmarksModal> createState() => _BookmarksModalState();
}

enum _Order {
  page('Page order'),
  recent('Newest first'),
  name('Name');

  const _Order(this.label);
  final String label;
}

class _BookmarksModalState extends State<BookmarksModal> {
  late List<Bookmark> _bookmarks = widget.bookmarks;
  late List<ReadingPosition> _positions = widget.positions;
  String get _mushaf => widget.page.mushaf;
  _Order _order = _Order.page;
  bool _saving = false;
  bool _failed = false;

  Future<void> _save({
    List<Bookmark>? bookmarks,
    List<ReadingPosition>? positions,
  }) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _failed = false;
    });
    final publish = widget.onChanged;
    final nextBookmarks = bookmarks ?? _bookmarks;
    final nextPositions = positions ?? _positions;
    try {
      if (bookmarks != null) {
        await StorageManager.saveBookmarks(bookmarks, mushaf: _mushaf);
      } else {
        await StorageManager.saveReadingPositions(nextPositions);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _saving = false;
        });
      }
      return;
    }
    publish(nextBookmarks, nextPositions);
    if (!mounted) return;
    setState(() {
      _bookmarks = nextBookmarks;
      _positions = nextPositions;
      _saving = false;
    });
  }

  Future<void> _editPosition([ReadingPosition? position]) async {
    final here = widget.anchor;
    final mark = position?.resolve(_mushaf) ?? here;
    if (mark == null) return;
    const colours = PositionColour.values;
    final edit = await BookmarkEditor(
      name: position?.name,
      location: mark,
      current: here,
      creating: position == null,
      colour: position?.colour ?? colours[_positions.length % colours.length],
    ).open(context);
    if (!mounted || edit == null) return;
    final next = [..._positions];
    if (edit.delete) {
      next.removeWhere((p) => p.id == position!.id);
    } else {
      final updated = ReadingPosition(
        id: position?.id,
        name: edit.name,
        colour: edit.colour!,
        origin: position == null || edit.move ? here! : position.origin,
      );
      if (position == null) {
        next.insert(0, updated);
      } else {
        next[next.indexWhere((p) => p.id == position.id)] = updated;
      }
    }
    await _save(positions: next);
  }

  Future<void> _editBookmark(Bookmark bookmark) async {
    final edit = await BookmarkEditor(
      location: bookmark,
      name: bookmark.name,
    ).open(context);
    if (!mounted || edit == null) return;
    await _save(
      bookmarks: [
        for (final b in _bookmarks)
          if (b != bookmark) b else if (!edit.delete) b.renamed(edit.name),
      ],
    );
  }

  void _open(Bookmark bookmark) {
    Navigator.pop(context);
    widget.onJumpToBookmark(bookmark);
  }

  Widget _previous(SurahVisit visit, AppPalette p) => Material(
    color: p.accentSoft.withValues(alpha: .93),
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () {
        Navigator.pop(context);
        widget.onJumpToPreviousSurah!(visit);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
        child: Row(
          children: [
            Icon(Icons.swap_horiz_rounded, size: 20, color: p.accent),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                'Last surah · ${surahNameFromNumber(visit.surah, _mushaf)}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: p.surfaceText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              'p. ${PageAyahIndex.printedPage(visit.page, mushaf: _mushaf)}',
              style: TextStyle(fontSize: 12, color: p.surfaceMuted),
            ),
          ],
        ),
      ),
    ),
  );

  List<Bookmark> _sorted() {
    // Storage keeps insertion order. Leave it untouched when changing views.
    if (_order == _Order.recent) return _bookmarks.reversed.toList();
    return [..._bookmarks]..sort((a, b) {
      if (_order == _Order.name) {
        String title(Bookmark b) => (b.name ?? b.surah ?? '').toLowerCase();
        final name = title(a).compareTo(title(b));
        if (name != 0) return name;
      }
      final page = a.pageNumber.compareTo(b.pageNumber);
      if (page != 0) return page;
      final surah = (a.surahNumber ?? 0).compareTo(b.surahNumber ?? 0);
      return surah != 0 ? surah : (a.ayah ?? 0).compareTo(b.ayah ?? 0);
    });
  }

  Widget _orderButton(AppPalette p) => PopupMenuButton<_Order>(
    tooltip: 'Organise bookmarks',
    icon: Icon(Icons.sort_rounded, color: p.accent),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    color: p.surfaceRaised,
    onSelected: (order) => setState(() => _order = order),
    itemBuilder: (_) => [
      for (final option in _Order.values)
        CheckedPopupMenuItem(
          checked: option == _order,
          value: option,
          child: Text(option.label),
        ),
    ],
  );

  Widget _header(AppPalette p) {
    final saved = _bookmarks.where(widget.page.sameAs).firstOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Bookmarks',
                style: TextStyle(
                  color: p.text,
                  fontWeight: FontWeight.w700,
                  fontSize: 23,
                  letterSpacing: -.55,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            flex: 4,
            child: Align(
              alignment: Alignment.centerRight,
              child: Tooltip(
                message: saved == null ? 'Save this page' : 'Edit saved page',
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: saved == null
                        ? const Color(0xff17483e)
                        : p.accentSoft,
                    foregroundColor: saved == null ? Colors.white : p.accent,
                    minimumSize: const Size(0, 42),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: saved == null
                      ? () => _save(bookmarks: [..._bookmarks, widget.page])
                      : () => _editBookmark(saved),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Icon(
                          saved == null
                              ? Icons.bookmark_add_outlined
                              : Icons.bookmark_added_rounded,
                          size: 18,
                          color: saved == null
                              ? const Color(0xffefd398)
                              : p.accent,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          saved == null ? 'Save page' : 'Saved',
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Close bookmarks',
            onPressed: () => Navigator.pop(context),
            icon: Icon(Icons.close_rounded, color: p.text, size: 22),
          ),
        ],
      ),
    );
  }

  Widget _empty(AppPalette p, IconData icon, String title, String detail) =>
      Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.surfaceRaised.withValues(alpha: .76),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: p.accent, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: p.surfaceText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    detail,
                    style: TextStyle(
                      color: Color.lerp(p.surfaceMuted, p.surfaceText, .35),
                      fontSize: 13,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final previous = widget.previousSurah;
    final sorted = _sorted();
    final heading = TextStyle(
      fontWeight: FontWeight.w700,
      color: p.text,
      fontSize: 17,
    );
    final height = MediaQuery.sizeOf(context).height;
    Widget section(Widget child) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      sliver: SliverToBoxAdapter(child: child),
    );
    final positions = [
      section(
        Row(
          children: [
            Expanded(child: Text('Reading positions', style: heading)),
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              onPressed: widget.anchor == null ? null : () => _editPosition(),
              icon: const Icon(Icons.add_rounded, size: 19),
              label: const Text('New'),
            ),
          ],
        ),
      ),
      if (widget.anchor == null)
        section(
          _empty(
            p,
            Icons.menu_book_rounded,
            'Choose a place',
            'Open a page with ayahs to set a position.',
          ),
        )
      else if (_positions.isEmpty)
        section(
          _empty(
            p,
            Icons.bookmarks_outlined,
            'Keep your place',
            'Use New to start daily reading, Hifdh or revision. Each position moves only when you update it.',
          ),
        ),
      _rows(_positions.length, (index) {
        final position = _positions[index];
        final mark = position.resolve(_mushaf);
        return BookmarkWidget(
          key: ValueKey(position.id),
          bookmark: mark,
          position: position,
          onOpen: () => _open(mark),
          onEdit: () => _editPosition(position),
        );
      }),
    ];
    final bookmarks = [
      section(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              Expanded(child: Text('Saved bookmarks', style: heading)),
              if (sorted.length > 1) ...[
                Semantics(
                  label: '${sorted.length} bookmarks',
                  excludeSemantics: true,
                  child: Text(
                    '${sorted.length}',
                    style: TextStyle(
                      color: p.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                _orderButton(p),
              ],
            ],
          ),
        ),
      ),
      if (sorted.isEmpty)
        section(
          _empty(
            p,
            Icons.bookmark_add_outlined,
            'Save a page or ayah',
            'Choose Save page above, or tap an ayah in the reader and select the bookmark icon.',
          ),
        ),
      _rows(sorted.length, (index) {
        final mark = sorted[index];
        return BookmarkWidget(
          key: ValueKey(mark.id),
          bookmark: mark,
          onOpen: () => _open(mark),
          onEdit: () => _editBookmark(mark),
        );
      }),
    ];
    Widget pane(String id, List<Widget> slivers) => Expanded(
      child: CustomScrollView(
        key: PageStorageKey('saved-$id'),
        primary: false,
        slivers: [
          ...slivers,
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
        ],
      ),
    );
    return GlassSheet(
      height: (height * (height < 540 ? .95 : .80)).clamp(0, 840),
      child: SafeArea(
        top: false,
        child: AbsorbPointer(
          absorbing: _saving,
          child: Column(
            children: [
              Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(top: 10, bottom: 4),
                decoration: BoxDecoration(
                  color: p.muted.withValues(alpha: .42),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              _header(p),
              if (_failed)
                Text(
                  'Could not save. Please try again.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final split =
                        constraints.maxWidth >= 540 &&
                        MediaQuery.textScalerOf(context).scale(14) <= 22;
                    final lastSurah =
                        previous != null && widget.onJumpToPreviousSurah != null
                        ? _previous(previous, p)
                        : null;
                    if (!split) {
                      return Column(
                        children: [
                          pane('all', [
                            if (lastSurah != null) section(lastSurah),
                            ...positions,
                            ...bookmarks,
                          ]),
                        ],
                      );
                    }
                    return Column(
                      children: [
                        if (lastSurah != null)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            child: lastSurah,
                          ),
                        Expanded(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              pane('positions', positions),
                              VerticalDivider(
                                width: 1,
                                indent: 12,
                                endIndent: 12,
                                color: p.muted.withValues(alpha: .23),
                              ),
                              pane('bookmarks', bookmarks),
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _rows(int count, Widget Function(int) buildRow) => SliverPadding(
    padding: const EdgeInsets.symmetric(horizontal: 14),
    sliver: SliverList.builder(
      itemCount: count,
      itemBuilder: (_, index) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: buildRow(index),
      ),
    ),
  );
}
