import 'dart:async';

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

class _BookmarksModalState extends State<BookmarksModal> {
  late List<Bookmark> _bookmarks = widget.bookmarks;
  late List<ReadingPosition> _positions = widget.positions;
  String get _mushaf => widget.page.mushaf;
  bool _saving = false;
  bool _failed = false;
  ({String message, VoidCallback undo})? _deletion;
  Timer? _undoTimer;

  @override
  void dispose() {
    _undoTimer?.cancel();
    super.dispose();
  }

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
    // Keep only the last deletion undoable. A later successful write
    // must never be overwritten by restoring an older list.
    final oldBookmarks = _bookmarks;
    final oldPositions = _positions;
    _undoTimer?.cancel();
    setState(() {
      _deletion = null;
      if (nextBookmarks.length < oldBookmarks.length) {
        _deletion = (
          message: 'Bookmark deleted',
          undo: () => _save(bookmarks: oldBookmarks),
        );
      } else if (nextPositions.length < oldPositions.length) {
        _deletion = (
          message: 'Position deleted',
          undo: () => _save(positions: oldPositions),
        );
      }
      _bookmarks = nextBookmarks;
      _positions = nextPositions;
      _saving = false;
    });
    if (_deletion != null && !MediaQuery.accessibleNavigationOf(context)) {
      _undoTimer = Timer(
        const Duration(seconds: 5),
        () => setState(() => _deletion = null),
      );
    }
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
        for (final b in _bookmarks) b == bookmark ? b.renamed(edit.name) : b,
      ],
    );
  }

  void _open(Bookmark bookmark) {
    Navigator.pop(context);
    widget.onJumpToBookmark(bookmark);
  }

  Widget _previous(SurahVisit visit, AppPalette p) => Material(
    color: p.accentSoft.withValues(alpha: .75),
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
                maxLines: 1,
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

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final saved = _bookmarks.any(widget.page.sameAs);
    final previous = widget.previousSurah;
    final sorted = [..._bookmarks]
      ..sort((a, b) {
        final page = a.pageNumber.compareTo(b.pageNumber);
        if (page != 0) return page;
        final surah = (a.surahNumber ?? 0).compareTo(b.surahNumber ?? 0);
        return surah != 0 ? surah : (a.ayah ?? 0).compareTo(b.ayah ?? 0);
      });
    final heading = TextStyle(
      fontWeight: FontWeight.w700,
      color: p.text,
      fontSize: 17,
    );
    final hint = TextStyle(color: p.muted, fontSize: 13, height: 1.45);
    final height = MediaQuery.sizeOf(context).height;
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 8, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Bookmarks',
                          style: heading.copyWith(
                            fontSize: 23,
                            letterSpacing: -.55,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: saved ? p.accentSoft : p.accent,
                        disabledBackgroundColor: p.accentSoft,
                        disabledForegroundColor: p.accent,
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        textStyle: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Inter',
                        ),
                      ),
                      onPressed: saved
                          ? null
                          : () =>
                                _save(bookmarks: [..._bookmarks, widget.page]),
                      icon: Icon(
                        saved
                            ? Icons.check_rounded
                            : Icons.bookmark_add_outlined,
                        size: 18,
                      ),
                      label: Text(saved ? 'Saved' : 'Save page'),
                    ),
                    IconButton(
                      tooltip: 'Close bookmarks',
                      onPressed: () => Navigator.pop(context),
                      icon: Icon(Icons.close_rounded, color: p.muted, size: 22),
                    ),
                  ],
                ),
              ),
              if (_failed)
                Text(
                  'Could not save. Please try again.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              Expanded(
                child: CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.list(
                        children: [
                          if (previous != null &&
                              widget.onJumpToPreviousSurah != null)
                            _previous(previous, p),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Reading positions',
                                  style: heading,
                                ),
                              ),
                              TextButton.icon(
                                onPressed: widget.anchor == null
                                    ? null
                                    : () => _editPosition(),
                                icon: const Icon(Icons.add_rounded, size: 19),
                                label: const Text('New'),
                              ),
                            ],
                          ),
                          if (widget.anchor == null)
                            Text(
                              'Open a page with ayahs to set a position.',
                              style: hint,
                            )
                          else if (_positions.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                'Keep a place for daily reading, Hifdh or revision. Each position moves only when you update it.',
                                style: hint,
                              ),
                            ),
                        ],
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
                        onDelete: () =>
                            _save(positions: [..._positions]..remove(position)),
                      );
                    }),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                        child: Text('Saved bookmarks', style: heading),
                      ),
                    ),
                    if (sorted.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Text(
                            'Use Save page or tap an ayah and choose the bookmark icon.',
                            style: hint,
                          ),
                        ),
                      ),
                    _rows(sorted.length, (index) {
                      final mark = sorted[index];
                      return BookmarkWidget(
                        key: ValueKey(mark.id),
                        bookmark: mark,
                        onOpen: () => _open(mark),
                        onEdit: () => _editBookmark(mark),
                        onDelete: () =>
                            _save(bookmarks: [..._bookmarks]..remove(mark)),
                      );
                    }),
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  ],
                ),
              ),
              if (_deletion case final deletion?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                  child: Material(
                    color: p.surfaceRaised,
                    borderRadius: BorderRadius.circular(16),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              liveRegion: true,
                              child: Text(deletion.message),
                            ),
                          ),
                          TextButton(
                            onPressed: deletion.undo,
                            child: const Text('Undo'),
                          ),
                        ],
                      ),
                    ),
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
