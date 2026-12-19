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
  ReadingPosition? _previousPosition;
  final _controllers = <String, ScrollController>{};

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool _saving = false;
  bool _failed = false;

  Future<bool> _save({
    List<Bookmark>? bookmarks,
    List<ReadingPosition>? positions,
    ReadingPosition? previousPosition,
    bool fromEditor = false,
  }) async {
    if (_saving || !mounted) return false;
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
          _failed = !fromEditor;
          _saving = false;
        });
      }
      return false;
    }
    publish(nextBookmarks, nextPositions);
    if (!mounted) return true;
    setState(() {
      _bookmarks = nextBookmarks;
      _positions = nextPositions;
      if (positions != null) _previousPosition = previousPosition;
      _saving = false;
    });
    return true;
  }

  Future<void> _undoMove(ReadingPosition before) async {
    final next = [
      for (final item in _positions)
        if (item.id == before.id)
          ReadingPosition(
            id: item.id,
            name: item.name,
            colour: item.colour,
            origin: before.origin,
          )
        else
          item,
    ];
    await _save(positions: next);
  }

  Future<void> _editPosition({
    ReadingPosition? position,
    bool moving = false,
  }) async {
    final here = widget.anchor;
    final mark = position?.resolve(_mushaf) ?? here;
    if (mark == null) return;
    const colours = PositionColour.values;
    final available = colours.firstWhere(
      (c) => !_positions.any((item) => item.colour == c),
      orElse: () => colours[_positions.length % colours.length],
    );
    await BookmarkEditor(
      name: position?.name,
      moving: moving,
      location: mark,
      current: here,
      creating: position == null,
      colour: position?.colour ?? available,
      usedNames: {for (final item in _positions) item.name.toLowerCase()},
      onSave: (edit) {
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
        return _save(
          positions: next,
          fromEditor: true,
          previousPosition: edit.move && !edit.delete ? position : null,
        );
      },
    ).open(context);
  }

  Future<void> _editBookmark(Bookmark bookmark) async {
    await BookmarkEditor(
      location: bookmark,
      name: bookmark.name,
      onSave: (edit) => _save(
        fromEditor: true,
        bookmarks: [
          for (final b in _bookmarks)
            if (b != bookmark) b else if (!edit.delete) b.renamed(edit.name),
        ],
      ),
    ).open(context);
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
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 14),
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
    elevation: 0,
    icon: Icon(Icons.sort_rounded, color: p.accent),
    shape: RoundedRectangleBorder(
      side: BorderSide(color: p.border),
      borderRadius: BorderRadius.circular(20),
    ),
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
    final anchor = widget.anchor;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Saved',
                    style: TextStyle(
                      color: p.text,
                      fontWeight: FontWeight.w700,
                      fontSize: 23,
                      letterSpacing: -.55,
                    ),
                  ),
                ),

                if (anchor != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'Here · ${anchor.surahNumber}:${anchor.ayah} · p. ${anchor.printedPage}',
                      style: TextStyle(
                        color: Color.lerp(p.muted, p.text, .55),
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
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
                    minimumSize: const Size(0, 46),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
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
                          saved == null ? 'Save page' : 'Edit page',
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

  Widget _empty(
    AppPalette p,
    IconData icon,
    String detail, {
    String? action,
    VoidCallback? onTap,
  }) => Container(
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
                detail,
                style: TextStyle(
                  color: Color.lerp(p.surfaceMuted, p.surfaceText, .35),
                  fontSize: 13,
                  height: 1.45,
                ),
              ),
              if (action != null && onTap != null)
                TextButton.icon(
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    alignment: Alignment.centerLeft,
                  ),
                  onPressed: onTap,
                  label: Text(action),
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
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
    final anchor = widget.anchor;
    final moved = _previousPosition;
    final movedName = moved == null
        ? null
        : _positions.firstWhere((p) => p.id == moved.id).name;
    final empty = _positions.isEmpty && _bookmarks.isEmpty;
    final heading = TextStyle(
      fontWeight: FontWeight.w700,
      color: p.text,
      fontSize: 17,
    );
    final height = MediaQuery.sizeOf(context).height;
    final canSaveAyah = anchor != null && !_bookmarks.any(anchor.sameAs);
    final scale = MediaQuery.textScalerOf(context).scale(14);
    final secondary = TextStyle(
      color: Color.lerp(p.muted, p.text, .55),
      fontWeight: FontWeight.w500,
      fontSize: 12,
    );
    Widget sectionTitle(String text, String? detail) => Semantics(
      header: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: heading),
          if (detail != null) Text(detail, style: secondary),
        ],
      ),
    );
    Widget section(Widget child) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      sliver: SliverToBoxAdapter(child: child),
    );
    final positions = [
      section(
        Row(
          children: [
            Expanded(
              child: sectionTitle(
                'Reading positions',
                _positions.isEmpty ? null : 'Across editions',
              ),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: p.isDark
                    ? const Color(0xffa3e1cb)
                    : const Color(0xff17483e),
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
            'Open a page with ayahs to set a position.',
          ),
        )
      else if (_positions.isEmpty)
        section(
          _empty(
            p,
            Icons.bookmarks_outlined,
            'Keep a place for daily reading or Hifdh. It follows the ayah across editions.',
          ),
        ),
      _rows(_positions.length, (index) {
        final position = _positions[index];
        final mark = position.resolve(_mushaf);
        final here =
            anchor != null &&
            mark.sameAs(anchor) &&
            anchor.pageNumber == mark.pageNumber;
        return BookmarkWidget(
          key: ValueKey(position.id),
          bookmark: mark,
          position: position,
          onOpen: () => _open(mark),
          isHere: here,
          onMove: anchor == null || here
              ? null
              : () => _editPosition(position: position, moving: true),
          onEdit: () => _editPosition(position: position),
        );
      }),
    ];
    final bookmarks = [
      section(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: LayoutBuilder(
            builder: (context, box) {
              final title = sectionTitle(
                'Bookmarks',
                sorted.isEmpty
                    ? null
                    : sorted.length > 1
                    ? 'This edition · ${_order.label}'
                    : 'This edition',
              );
              final save = canSaveAyah && sorted.isNotEmpty
                  ? TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: p.isDark
                            ? const Color(0xffa3e1cb)
                            : const Color(0xff17483e),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () =>
                          _save(bookmarks: [..._bookmarks, anchor]),
                      child: Text('Save ${anchor.surahNumber}:${anchor.ayah}'),
                    )
                  : null;
              final stack = save != null && box.maxWidth < scale * 21;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Row(
                    children: [
                      Expanded(child: title),
                      if (!stack && save != null) save,
                      if (sorted.length > 1) _orderButton(p),
                    ],
                  ),
                  if (stack) save,
                ],
              );
            },
          ),
        ),
      ),
      if (sorted.isEmpty)
        section(
          _empty(
            p,
            Icons.bookmark_add_outlined,
            'Page and ayah bookmarks stay in this edition.',
            action: anchor == null
                ? null
                : 'Save ${anchor.surahNumber}:${anchor.ayah}',
            onTap: anchor == null
                ? null
                : () => _save(bookmarks: [..._bookmarks, anchor]),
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
    Widget pane(String id, List<Widget> slivers) {
      final controller = _controllers.putIfAbsent(id, () => ScrollController());
      final shrink = empty && id == 'all';
      return Flexible(
        fit: shrink ? FlexFit.loose : FlexFit.tight,
        child: RawScrollbar(
          controller: controller,
          thumbVisibility: true,
          thickness: 4,
          minThumbLength: 32,
          radius: const Radius.circular(4),
          crossAxisMargin: 4,
          mainAxisMargin: 8,
          thumbColor: p.accent.withValues(alpha: .72),
          child: CustomScrollView(
            shrinkWrap: shrink,
            controller: controller,
            key: PageStorageKey('saved-$id'),
            primary: false,
            slivers: [
              ...slivers,
              const SliverToBoxAdapter(child: SizedBox(height: 14)),
            ],
          ),
        ),
      );
    }

    final maxHeight = (height * (height < 540 ? .95 : .80)).clamp(0.0, 840.0);
    return GlassSheet(
      child: ColoredBox(
        color: p.surface.withValues(alpha: .58),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: SafeArea(
            top: false,
            child: AbsorbPointer(
              absorbing: _saving,
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                  if (moved != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                      child: Material(
                        color: const Color(0xff17483e),
                        borderRadius: BorderRadius.circular(18),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.check_circle_outline_rounded,
                                color: Color(0xffefd398),
                                size: 19,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Semantics(
                                  liveRegion: true,
                                  child: Text(
                                    'Moved $movedName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontFamilyFallback: ['NotoNaskh'],
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton(
                                    style: TextButton.styleFrom(
                                      foregroundColor: const Color(0xffefd398),
                                    ),
                                    onPressed: () => _undoMove(moved),
                                    child: const FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text('Undo move'),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  if (_failed)
                    Text(
                      'Could not save. Please try again.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  Flexible(
                    fit: empty ? FlexFit.loose : FlexFit.tight,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final split =
                            constraints.maxWidth >= 540 &&
                            MediaQuery.textScalerOf(context).scale(14) <= 22;
                        final lastSurah =
                            previous != null &&
                                widget.onJumpToPreviousSurah != null
                            ? _previous(previous, p)
                            : null;
                        if (!split) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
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
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                ),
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
