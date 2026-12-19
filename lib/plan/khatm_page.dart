import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'group_khatm.dart';
import 'khatm_cover.dart';
import 'khatm_labels.dart';
import 'khatm_plan.dart';

/// Pops the inclusive [ReadingRange]. The reader owns edition-specific page
/// lookup. Opening any portion here never changes the completed quarters.
class KhatmPage extends StatefulWidget {
  const KhatmPage({super.key, required this.mushaf});

  final String mushaf;

  static Future<String> summary() async {
    final plan = await KhatmPlan.load();
    if (plan == null) return 'Read on your own or with a group';
    if (plan.complete) return 'Complete · 30 of 30 juz';
    return 'Day ${plan.day} of ${plan.days} · ${juzLabel(plan.read, plan.dayEnd)}';
  }

  @override
  State<KhatmPage> createState() => _KhatmPageState();
}

class _KhatmPageState extends State<KhatmPage> {
  KhatmPlan? _plan;
  bool _loading = true, _saving = false, _failed = false;
  int _days = 30;
  bool _group = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final plan = await KhatmPlan.load();
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _loading = _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save(KhatmPlan? next) async {
    if (_saving) return;
    setState(() => _saving = true);
    final saved = await KhatmPlan.save(next).catchError((_) => false);
    if (!mounted) return;
    if (!saved) {
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn’t save your plan. Try again.')),
      );
      return;
    }
    final newDay = _plan?.day != next?.day || next?.complete != _plan?.complete;
    setState(() {
      _plan = next;
      _saving = false;
    });
    if (newDay && _scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<void> _reset() async {
    final reset = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Clear this plan?'),
        content: const Text(
          'This removes the plan and its checkmarks from this device. '
          'Bookmarks and your Quran Journey stay as they are.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep plan'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Clear plan'),
          ),
        ],
      ),
    );
    if (reset == true && mounted) await _save(null);
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 960,
    child: Builder(
      builder: (context) {
        final plan = _plan;
        final p = AppPalette.of(context);
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            'Khatm plan',
            actions: [
              if (!_group && plan != null && plan.read > 0)
                IconButton(
                  tooltip: 'Undo last checkmark',
                  icon: const Icon(Icons.undo_rounded),
                  onPressed: _saving ? null : () => _save(plan.undo()),
                ),
            ],
          ),
          body: _failed
              ? Center(
                  child: TextButton(
                    onPressed: _load,
                    child: const Text('Couldn’t load your plan. Retry'),
                  ),
                )
              : _loading
              ? const Center(child: CircularProgressIndicator())
              : _content(context, p, plan),
        );
      },
    ),
  );

  Widget _content(BuildContext context, AppPalette p, KhatmPlan? plan) {
    final tabs = SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: false, label: Text('My plan')),
        ButtonSegment(value: true, label: Text('Group')),
      ],
      selected: {_group},
      style: SegmentedButton.styleFrom(
        foregroundColor: p.text,
        selectedForegroundColor: p.onAccent,
        selectedBackgroundColor: p.accent,
        backgroundColor: p.surfaceRaised,
        side: BorderSide.none,
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          fontWeight: FontWeight.w600,
        ),
      ),
      showSelectedIcon: false,
      onSelectionChanged: (mode) => setState(() => _group = mode.single),
    );
    if (_group) {
      return GroupKhatm(mushaf: widget.mushaf, tabs: tabs, controller: _scroll);
    }
    final parts = plan == null ? _setup(context) : _reading(context, plan);
    return KhatmPanes(
      controller: _scroll,
      summary: [tabs, const SizedBox(height: 12), ...parts.summary],
      details: parts.details,
    );
  }

  ({List<Widget> summary, List<Widget> details}) _setup(BuildContext context) {
    final p = AppPalette.of(context);
    final plan = KhatmPlan(
      days: _days,
      madani: MushafEdition.of(widget.mushaf).isMadani,
    );
    final pace = switch (_days) {
      7 => 'Just over 4 juz a day',
      15 => '2 juz a day',
      29 => 'About 1 juz a day',
      60 => 'Half a juz a day',
      120 => 'A quarter juz a day',
      _ => '1 juz a day',
    };
    final first = plan.range(0, plan.dayEnd);
    return (
      summary: [
        KhatmHeading(
          label: '$_days reading days',
          title: pace,
          detail: 'Day 1 · ${verseRef(first.first)} to ${verseRef(first.last)}',
        ),
        _note(
          context,
          'The plan moves forward only when you mark a reading complete.',
        ),
      ],
      details: [
        GlassPanel(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Choose your pace', style: _title(p)),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, box) {
                    const gap = 8.0;
                    final columns =
                        (box.maxWidth /
                                MediaQuery.textScalerOf(context).scale(92))
                            .floor()
                            .clamp(1, 3);
                    final width =
                        (box.maxWidth - gap * (columns - 1)) / columns;
                    return Wrap(
                      runSpacing: gap,
                      spacing: gap,
                      children: [
                        for (final days in [7, 15, 29, 30, 60, 120])
                          SizedBox(
                            width: width,
                            child: Semantics(
                              selected: _days == days,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  backgroundColor: _days == days
                                      ? p.accentSoft
                                      : null,
                                  foregroundColor: _days == days
                                      ? p.accent
                                      : p.surfaceText,
                                  side: BorderSide(
                                    color: _days == days ? p.accent : p.border,
                                    width: _days == days ? 1.6 : 1,
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 12,
                                  ),
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => setState(() => _days = days),
                                child: Text(
                                  '$days days',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: _saving ? null : () => _save(plan),
                  child: const Text('Start plan'),
                ),
              ],
            ),
          ),
        ),
        _note(
          context,
          'Saved on this device. Check off a whole day or a quarter of a juz at a time.',
        ),
      ],
    );
  }

  ({List<Widget> summary, List<Widget> details}) _reading(
    BuildContext context,
    KhatmPlan plan,
  ) {
    final p = AppPalette.of(context);
    final start = plan.dayStart;
    final end = plan.dayEnd;
    final day = plan.portion(plan.day);
    final next = plan.complete ? null : plan.range(plan.read, end);
    final convention = plan.madani ? 'Madani' : 'Indo-Pak';
    return (
      summary: [
        KhatmHeading(
          label: plan.complete
              ? '30 of 30 juz'
              : 'Day ${plan.day} of ${plan.days}',
          title: plan.complete ? 'Khatm complete' : juzLabel(start, end),
          detail: plan.complete
              ? 'You’ve marked every portion of the Quran as read.'
              : '${namedVerse(day.first, widget.mushaf)} to ${namedVerse(day.last, widget.mushaf)}',
          read: plan.read,
        ),
        if (next != null) ...[
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => Navigator.pop<ReadingRange>(context, next),
            icon: const Icon(Icons.menu_book_rounded, size: 20),
            label: Text('Read from ${verseRef(next.first)}'),
          ),
          TextButton.icon(
            onPressed: _saving
                ? null
                : () => _save(plan.markRead(wholeDay: true)),
            icon: const Icon(Icons.done_all_rounded),
            label: const Text('Mark day as read'),
          ),
        ],
        if (plan.complete) ...[
          const SizedBox(height: 12),
          TextButton(
            onPressed: _saving ? null : _reset,
            child: const Text('Start a new plan'),
          ),
        ],
      ],
      details: [
        if (next != null) ...[
          GlassPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
                  child: Text(
                    'Day ${plan.day} · ${plan.read - start} of ${end - start} read',
                    style: _title(p),
                  ),
                ),
                for (int i = start; i < end; i++) ...[
                  if (i != start) const Divider(indent: 18, endIndent: 18),
                  _quarter(context, plan, i),
                ],
              ],
            ),
          ),
          _note(
            context,
            'Tap any part to open it. Check off each quarter in order. '
            'The $convention divisions stay the same across editions.',
          ),
          TextButton(
            onPressed: _saving ? null : _reset,
            child: const Text('Reset plan'),
          ),
        ] else
          GlassPanel(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Revisit a juz', style: _title(p)),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (int i = 0; i < 30; i++)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: () => Navigator.pop<ReadingRange>(
                            context,
                            plan.range(i * 4, i * 4 + 4),
                          ),
                          child: Text(
                            '${i + 1}',
                            semanticsLabel: 'Juz ${i + 1}',
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _quarter(BuildContext context, KhatmPlan plan, int i) {
    final p = AppPalette.of(context);
    final range = plan.range(i, i + 1);
    final current = i == plan.read;
    final label = 'Juz ${i ~/ 4 + 1} · Part ${i % 4 + 1}';
    final ref = '${verseRef(range.first)} – ${verseRef(range.last)}';
    return Material(
      color: current ? p.accentSoft.withValues(alpha: .55) : Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop<ReadingRange>(context, range),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 4, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: current ? p.accent : p.surfaceMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ref,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: current
                  ? IconButton(
                      tooltip: 'Mark $label as read',
                      icon: Icon(
                        Icons.radio_button_unchecked_rounded,
                        color: p.accent,
                      ),
                      onPressed: _saving ? null : () => _save(plan.markRead()),
                    )
                  : SizedBox.square(
                      dimension: 48,
                      child: i < plan.read
                          ? Icon(
                              Icons.check_circle_rounded,
                              color: p.accent,
                              semanticLabel: 'Read',
                            )
                          : Icon(
                              Icons.chevron_right_rounded,
                              color: p.surfaceMuted,
                            ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  TextStyle _title(AppPalette p) => TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w700,
    letterSpacing: -.4,
    color: p.surfaceText,
  );

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        color: AppPalette.of(context).text,
        height: 1.5,
      ),
      textAlign: TextAlign.center,
    ),
  );
}
