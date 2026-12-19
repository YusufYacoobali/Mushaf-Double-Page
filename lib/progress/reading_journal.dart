import 'package:flutter/material.dart';

import '../components/glass.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../plan/khatm_labels.dart' show verseRef;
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
                if (log.entries.isNotEmpty)
                  IconButton(
                    tooltip: 'All logged passages',
                    onPressed: () => open(context),
                    icon: const Icon(Icons.history_rounded),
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
  late bool editing = widget.add;
  bool deleting = false, busy = false, failed = false;
  Passage? original;
  late VerseReference first = log.latest(date)?.next ?? (1, 1);
  late VerseReference last = first;

  void _edit([Passage? entry]) => setState(() {
    original = entry;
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
      setState(() => date = Passage.civilDate(chosen));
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
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: ValueKey((editing, deleting)),
        padding: EdgeInsets.fromLTRB(
          20,
          MediaQuery.sizeOf(context).height < 480 ? 12 : 0,
          20,
          18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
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
                if (!busy) const CloseButton(),
              ],
            ),
            const SizedBox(height: 8),
            if (!editing)
              ..._history(material)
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
                    onPressed: busy
                        ? null
                        : () {
                            if (deleting) {
                              setState(() {
                                deleting = false;
                                failed = false;
                              });
                            } else if (widget.add) {
                              Navigator.pop(context);
                            } else {
                              setState(() {
                                editing = false;
                                date = widget.day ?? widget.journal.today;
                              });
                            }
                          },
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    style: deleting
                        ? FilledButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.error,
                          )
                        : null,
                    onPressed: busy ? null : _save,
                    child: Text(deleting ? 'Remove' : 'Save passage'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  List<Widget> _history(MaterialLocalizations material) {
    final rows =
        log.entries.indexed
            .where((row) => widget.day == null || row.$2.day == date)
            .toList()
          ..sort((a, b) {
            final order = b.$2.day.compareTo(a.$2.day);
            return order != 0 ? order : b.$1.compareTo(a.$1);
          });
    final entries = rows.map((row) => row.$2);
    final totals = readingTotals(entries);
    return [
      Text(
        entries.isEmpty ? 'No passages logged for this day.' : _summary(totals),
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
      for (final entry in entries)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            Icons.menu_book_outlined,
            color: AppPalette.of(context).accent,
            size: 20,
          ),
          title: Text(
            _label(entry),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${material.formatShortDate(entry.day)}  ·  ${_count(entry.length)}',
          ),
          onTap: () => Navigator.pop(context, entry.first),
          trailing: IconButton(
            tooltip: 'Edit ${_label(entry)}',
            icon: const Icon(Icons.edit_outlined, size: 20),
            onPressed: () => _edit(entry),
          ),
        ),
    ];
  }

  List<Widget> _editor(MaterialLocalizations material) {
    final passage = Passage(date, first, last);
    return [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          TextButton.icon(
            icon: const Icon(Icons.calendar_today_outlined, size: 18),
            label: Text(material.formatShortDate(date)),
            onPressed: busy ? null : _pickDate,
          ),
          Text(
            _count(passage.length),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
      const SizedBox(height: 10),
      _fields(true),
      const SizedBox(height: 18),
      _fields(false),
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: busy
              ? null
              : () => setState(
                  () => last = (last.$1, quranAyahCounts[last.$1 - 1]),
                ),
          child: const Text('Through end of surah'),
        ),
      ),
    ];
  }

  Widget _fields(bool start) {
    final (surah, ayah) = start ? first : last;
    final minAyah = !start && first.$1 == surah ? first.$2 : 1;
    void change(VerseReference verse) => setState(() {
      if (start) {
        if (last == first ||
            verse.$1 > last.$1 ||
            (verse.$1 == last.$1 && verse.$2 > last.$2)) {
          last = verse;
        }
        first = verse;
      } else {
        last = verse;
      }
    });
    Widget field(String label, int value, int min, int max, bool chapter) =>
        DropdownButtonFormField<int>(
          key: ValueKey((start, chapter, value)),
          initialValue: value,
          selectedItemBuilder: (_) => [
            for (var n = min; n <= max; n++)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: n == value
                    ? Text(chapter ? '$n  ${_name(n)}' : '$n')
                    : const SizedBox.shrink(),
              ),
          ],
          isExpanded: true,
          menuMaxHeight: 350,
          itemHeight: null,
          decoration: InputDecoration(
            labelText: label,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
            filled: true,
            fillColor: AppPalette.of(context).surfaceRaised,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 14,
            ),
          ),
          items: [
            for (var n = min; n <= max; n++)
              DropdownMenuItem(
                value: n,
                child: Text(chapter ? '$n  ${_name(n)}' : '$n', softWrap: true),
              ),
          ],
          onChanged: busy
              ? null
              : (n) {
                  if (n == null || n == value) return;
                  change(
                    chapter
                        ? (n, !start && n == first.$1 ? first.$2 : 1)
                        : (surah, n),
                  );
                },
        );
    final chapter = field(
      start ? 'From surah' : 'Through surah',
      surah,
      start ? 1 : first.$1,
      quranAyahCounts.length,
      true,
    );
    final verse = field(
      'Ayah',
      ayah,
      minAyah,
      quranAyahCounts[surah - 1],
      false,
    );
    return LayoutBuilder(
      builder: (ctx, box) =>
          box.maxWidth < MediaQuery.textScalerOf(ctx).scale(305)
          ? Column(children: [chapter, const SizedBox(height: 16), verse])
          : Row(
              children: [
                Expanded(child: chapter),
                const SizedBox(width: 10),
                SizedBox(
                  width: MediaQuery.textScalerOf(ctx).scale(98),
                  child: verse,
                ),
              ],
            ),
    );
  }
}
