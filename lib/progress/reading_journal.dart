import 'package:flutter/material.dart';

import '../components/glass.dart';
import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../plan/khatm_labels.dart' show verseRef;
import '../practice/ayah_grid.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/juz_quarters.dart' show VerseReference;
import '../utils/surah_mapper.dart' show indopakSurahRanges;
import 'reading_log.dart';

String _name(int surah) => indopakSurahRanges[surah].name;

String _label(Passage entry) {
  final start = '${_name(entry.first.$1)} ${verseRef(entry.first)}';
  if (entry.first == entry.last) return start;
  if (entry.first.$1 == entry.last.$1) return '$start–${entry.last.$2}';
  return '$start – ${_name(entry.last.$1)} ${verseRef(entry.last)}';
}

String _count(int n) => '$n ${n == 1 ? 'ayah' : 'ayahs'}';

String _summary(({int unique, int rereads}) totals) {
  final distinct =
      '${totals.unique} distinct ${totals.unique == 1 ? 'ayah' : 'ayahs'}';
  if (totals.rereads == 0) return distinct;
  return '$distinct  ·  ${totals.rereads} ${totals.rereads == 1 ? 'reread' : 'rereads'}';
}

class ReadingJournal extends StatelessWidget {
  const ReadingJournal({
    super.key,
    required this.log,
    required this.today,
    required this.onSaved,
  });

  final ReadingLog log;
  final DateTime today;
  final void Function(ReadingLog, DateTime) onSaved;

  Future<void> open(
    BuildContext context, {
    DateTime? day,
    bool add = false,
  }) async {
    final target = await showModalBottomSheet<VerseReference>(
      context: context,
      sheetAnimationStyle: AppMotion.style(context),
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: MediaQuery.sizeOf(context).height >= 480,
      backgroundColor: AppPalette.of(context).surface,
      builder: (_) => _JournalSheet(journal: this, day: day, add: add),
    );
    if (target != null && context.mounted) Navigator.pop(context, target);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final latest = log.latest(today);
    final next = latest?.next;
    final totals = readingTotals(log.entries);
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.bookmark_added_outlined, color: p.accent, size: 22),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'What I read',
                    style: TextStyle(
                      fontSize: 21,
                      letterSpacing: -.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (log.entries.isNotEmpty &&
                    MediaQuery.textScalerOf(context).scale(16) > 20)
                  IconButton(
                    tooltip: 'All logged passages',
                    onPressed: () => open(context),
                    icon: Icon(Icons.history_rounded, color: p.accent),
                  )
                else if (log.entries.isNotEmpty)
                  Tooltip(
                    message: 'All logged passages',
                    child: TextButton.icon(
                      onPressed: () => open(context),
                      icon: const Icon(Icons.history_rounded, size: 20),
                      label: const Text('History'),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            if (latest == null)
              const Text(
                'Keep a private record of passages you read, including from a printed Quran.',
                style: TextStyle(height: 1.45),
              )
            else ...[
              Text(
                _summary(totals),
                style: TextStyle(
                  fontSize: 15,
                  color: p.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Last read  ·  ${_label(latest)}',
                style: TextStyle(color: p.text.withValues(alpha: .82)),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xff195044),
                foregroundColor: Colors.white,
              ),
              onPressed: () => open(context, add: true),
              icon: const Icon(Icons.add_rounded, size: 21),
              label: const Text('Log a passage', textAlign: TextAlign.center),
            ),
            if (next != null)
              TextButton.icon(
                onPressed: () => Navigator.pop(context, next),
                icon: const Icon(Icons.menu_book_outlined, size: 19),
                label: Text(
                  'Continue at ${_name(next.$1)} ${verseRef(next)}',
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _JournalSheet extends StatefulWidget {
  const _JournalSheet({
    required this.journal,
    required this.day,
    required this.add,
  });
  final ReadingJournal journal;
  final DateTime? day;
  final bool add;

  @override
  State<_JournalSheet> createState() => _JournalSheetState();
}

class _JournalSheetState extends State<_JournalSheet> {
  ReadingLog get log => widget.journal.log;
  late DateTime date = widget.day ?? widget.journal.today;
  bool get _nested => deleting || editing && !widget.add;

  void _back() {
    if (busy) return;
    if (!_nested) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      failed = false;
      if (deleting) {
        deleting = false;
      } else {
        editing = false;
        original = null;
        date = widget.day ?? widget.journal.today;
      }
    });
  }

  late bool editing = widget.add;
  bool deleting = false, busy = false, failed = false;
  Passage? original;
  bool _changed = false;
  late VerseReference first = log.latest(date)?.next ?? (1, 1);
  late VerseReference last = first;

  void _edit([Passage? entry]) => setState(() {
    original = entry;
    _changed = false;
    date = entry?.day ?? widget.day ?? widget.journal.today;
    first = entry?.first ?? log.latest(date)?.next ?? (1, 1);
    last = entry?.last ?? first;
    editing = true;
    failed = false;
  });

  Future<void> _save() async {
    if (busy) return;
    setState(() => busy = true);
    try {
      final journal = widget.journal;
      final savedDay = deleting ? original!.day : date;
      final updated = await log.save(
        deleting ? null : Passage(date, first, last),
        replacing: original,
      );
      journal.onSaved(updated, savedDay);
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          failed = true;
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final chosen = await showDatePicker(
      context: context,
      firstDate: DateTime(1),
      lastDate: widget.journal.today,
      initialDate: date.isAfter(widget.journal.today)
          ? widget.journal.today
          : date,
      helpText: 'When did you read?',
    );
    if (chosen != null && mounted) {
      setState(() {
        // An untouched suggestion should follow the selected day. Preserve
        // the reader’s range as soon as either end was changed.
        final suggested = original == null && !_changed;
        date = Passage.civilDate(chosen);
        if (suggested) first = last = log.latest(date)?.next ?? (1, 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final material = MaterialLocalizations.of(context);
    final heading = deleting
        ? 'Remove passage?'
        : editing
        ? (original == null ? 'Log a passage' : 'Edit passage')
        : widget.day == null
        ? 'All logged passages'
        : material.formatMediumDate(date);
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (_nested && !busy) BackButton(onPressed: _back),
            Expanded(
              child: Text(
                heading,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -.5,
                ),
              ),
            ),
            if (!_nested && !busy) const CloseButton(),
          ],
        ),
        const SizedBox(height: 8),
        if (!editing)
          ..._historyHeader()
        else ...[
          if (deleting)
            Text(
              'Remove ${_label(original!)} from your log for ${material.formatShortDate(original!.day)}?',
            )
          else
            ..._editor(material),
          if (failed)
            const Text(
              'Couldn’t save your changes. Try again or reopen your reading log.',
            ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (original != null && !deleting)
                IconButton(
                  tooltip: 'Remove passage',
                  color: Theme.of(context).colorScheme.error,
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          deleting = true;
                          failed = false;
                        }),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              TextButton(
                onPressed: busy ? null : _back,
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: deleting
                    ? FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.error,
                      )
                    : null,
                onPressed: busy ? null : _save,
                child: Text(deleting ? 'Remove' : 'Save passage'),
              ),
            ],
          ),
        ],
      ],
    );
    return PopScope<VerseReference>(
      canPop: !busy && !_nested,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: SafeArea(
        top: false,
        child: ListView.builder(
          key: editing
              ? ValueKey(deleting)
              : const PageStorageKey('reading-history'),
          shrinkWrap: true,
          padding: EdgeInsets.fromLTRB(
            20,
            MediaQuery.sizeOf(context).height < 480 ? 12 : 0,
            20,
            18,
          ),
          itemCount: editing ? 1 : _entries.length + 1,
          itemBuilder: (_, i) => i == 0 ? header : _historyRow(i - 1, material),
        ),
      ),
    );
  }

  // The sheet closes with each successful edit. Reuse its sorted snapshot
  // when moving between history and editing, building only visible rows.
  late final List<Passage> _entries = _sortedEntries();
  List<Passage> _sortedEntries() {
    final rows =
        log.entries.indexed
            .where((row) => widget.day == null || row.$2.day == widget.day)
            .toList()
          ..sort((a, b) {
            final order = b.$2.day.compareTo(a.$2.day);
            return order != 0 ? order : b.$1.compareTo(a.$1);
          });
    return rows.map((row) => row.$2).toList();
  }

  List<Widget> _historyHeader() {
    final totals = readingTotals(_entries);
    return [
      Text(
        _entries.isEmpty
            ? 'No passages logged for this day.'
            : _summary(totals),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xff195044),
          foregroundColor: Colors.white,
        ),
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Log a passage'),
      ),
      const SizedBox(height: 12),
    ];
  }

  Widget _historyRow(int index, MaterialLocalizations material) {
    final entry = _entries[index];
    final start = index == 0 || _entries[index - 1].day != entry.day;
    final end =
        index == _entries.length - 1 || _entries[index + 1].day != entry.day;
    final p = AppPalette.of(context);
    const corner = Radius.circular(20);
    return Padding(
      padding: EdgeInsets.only(top: start && index > 0 ? 8 : 0),
      child: Material(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.vertical(
          top: start ? corner : Radius.zero,
          bottom: end ? corner : Radius.zero,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!start) const Divider(height: 1, indent: 16, endIndent: 16),
            if (widget.day == null && start)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Text(
                  material.formatShortDate(entry.day),
                  style: TextStyle(
                    color: p.accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            _row(entry),
          ],
        ),
      ),
    );
  }

  Widget _row(Passage entry) => ListTile(
    contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
    title: Text(
      _label(entry),
      style: const TextStyle(fontWeight: FontWeight.w600),
    ),
    subtitle: Text(_count(entry.length)),
    onTap: () => Navigator.pop(context, entry.first),
    trailing: IconButton(
      tooltip: 'Edit ${_label(entry)}',
      icon: const Icon(Icons.edit_outlined, size: 20),
      onPressed: () => _edit(entry),
    ),
  );

  List<Widget> _editor(MaterialLocalizations material) {
    final passage = Passage(date, first, last);
    final p = AppPalette.of(context);
    final selection = TextButton.icon(
      icon: const Icon(Icons.calendar_today_outlined, size: 18),
      label: Text(material.formatShortDate(date)),
      onPressed: busy ? null : _pickDate,
    );
    final count = Semantics(
      liveRegion: true,
      child: Text(
        _count(passage.length),
        style: TextStyle(
          color: p.accent,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    final endOfSurah = TextButton.icon(
      onPressed: busy
          ? null
          : () => setState(() {
              _changed = true;
              last = (last.$1, quranAyahCounts[last.$1 - 1]);
            }),
      icon: const Icon(Icons.last_page_rounded, size: 19),
      label: const Text('Through end of surah'),
    );
    return [
      LayoutBuilder(
        builder: (ctx, box) {
          final wide = box.maxWidth >= MediaQuery.textScalerOf(ctx).scale(540);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [selection, count, if (wide) endOfSurah],
              ),
              const SizedBox(height: 10),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _fields(true, stacked: true)),
                    const SizedBox(width: 12),
                    Expanded(child: _fields(false, stacked: true)),
                  ],
                )
              else ...[
                _fields(true),
                const SizedBox(height: 10),
                _fields(false),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: endOfSurah,
                ),
              ],
            ],
          );
        },
      ),
    ];
  }

  // The same number grid used by memorisation opens on the selected ayah.
  // Never offer an end that would make the inclusive range run backwards.
  Future<void> _pick({required bool start, required bool surah}) async {
    final verse = start ? first : last;
    final value = surah ? verse.$1 : verse.$2;
    final minimum = start
        ? 1
        : surah
        ? first.$1
        : first.$1 == verse.$1
        ? first.$2
        : 1;
    final maximum = surah
        ? quranAyahCounts.length
        : quranAyahCounts[verse.$1 - 1];
    final label = start ? 'From' : 'Through';
    final choice = await showDialog<int>(
      context: context,
      animationStyle: AppMotion.style(context),
      barrierColor: Colors.black38,
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      surah
                          ? '$label surah'
                          : '${_name(verse.$1)} · $label ayah',
                      style: Theme.of(ctx).textTheme.titleMedium,
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            Expanded(
              child: surah
                  ? NavigationListView(
                      key: ValueKey(MediaQuery.orientationOf(ctx)),
                      storageKey:
                          'journal-$label-${MediaQuery.orientationOf(ctx)}',
                      initialIndex: value - minimum,
                      itemCount: maximum - minimum + 1,
                      itemExtentBuilder: (context, width, i) =>
                          NavTile.extentFor(context, width, _name(minimum + i)),
                      itemBuilder: (context, i) => NavTile(
                        number: minimum + i,
                        title: _name(minimum + i),
                        selected: value == minimum + i,
                        onTap: () => Navigator.pop(ctx, minimum + i),
                      ),
                    )
                  : AyahGrid(first: minimum, last: maximum, selected: value),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null || choice == value) return;
    final selected = surah
        ? (choice, !start && choice == first.$1 ? first.$2 : 1)
        : (verse.$1, choice);
    setState(() {
      _changed = true;
      if (!start) {
        last = selected;
        return;
      }
      if (last == first ||
          selected.$1 > last.$1 ||
          (selected.$1 == last.$1 && selected.$2 > last.$2)) {
        last = selected;
      }
      first = selected;
    });
  }

  Widget _fields(bool start, {bool stacked = false}) {
    final (surah, ayah) = start ? first : last;
    final p = AppPalette.of(context);
    Widget field(String label, String text, bool chapter) => Material(
      color: p.surfaceRaised,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy ? null : () => _pick(start: start, surah: chapter),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: p.accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      text,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: p.surfaceText,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.expand_more_rounded, color: p.accent, size: 20),
            ],
          ),
        ),
      ),
    );
    final chapter = field(
      start ? 'From surah' : 'Through surah',
      '$surah  ${_name(surah)}',
      true,
    );
    final verse = field(start ? 'First ayah' : 'Last ayah', '$ayah', false);
    return LayoutBuilder(
      builder: (ctx, box) =>
          stacked || box.maxWidth < MediaQuery.textScalerOf(ctx).scale(260)
          ? Column(children: [chapter, const SizedBox(height: 8), verse])
          : Row(
              children: [
                Expanded(child: chapter),
                const SizedBox(width: 10),
                SizedBox(
                  width: MediaQuery.textScalerOf(ctx).scale(111),
                  child: verse,
                ),
              ],
            ),
    );
  }
}
