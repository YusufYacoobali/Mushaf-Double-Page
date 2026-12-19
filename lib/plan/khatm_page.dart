import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import '../utils/app_motion.dart';
import '../utils/juz_quarters.dart';
import 'khatm_checkpoint.dart';
import 'group_khatm.dart';
import 'khatm_cover.dart';
import 'khatm_labels.dart';
import 'khatm_plan.dart';

/// Pops the inclusive [ReadingRange]. The reader owns edition-specific page
/// lookup. Opening any portion here never changes the completed quarters.
class KhatmPage extends StatefulWidget {
  const KhatmPage({super.key, required this.mushaf, this.currentAyah});

  final VerseReference? currentAyah;

  final String mushaf;

  static Future<String> summary() async {
    final KhatmPlan? plan;
    try {
      plan = await KhatmPlan.load(throwOnInvalid: true);
    } on FormatException {
      return 'Review saved progress';
    }
    if (plan == null) return 'Read on your own or with a group';
    if (plan.complete) return 'Complete · 30 of 30 juz';
    if (plan.quarterProgress != plan.read) {
      return 'Day ${plan.day} · Resume at ${verseRef(plan.remaining!.first)}';
    }
    return 'Day ${plan.day} of ${plan.days} · ${juzLabel(plan.read, plan.dayEnd)}';
  }

  @override
  State<KhatmPage> createState() => _KhatmPageState();
}

class _KhatmPageState extends State<KhatmPage> {
  KhatmPlan? _plan;
  bool _loading = true, _saving = false, _failed = false;
  int _days = 30;
  bool _group = false, _invalid = false;
  bool _showEarlier = false;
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
      final plan = await KhatmPlan.load(throwOnInvalid: true);
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _invalid = _loading = _failed = false;
      });
    } on FormatException {
      if (mounted) {
        setState(() {
          _plan = null;
          _loading = _failed = false;
          _invalid = true;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _save(KhatmPlan? next) async {
    if (_saving) return;
    setState(() => _saving = true);
    final previous = _plan;
    String? error;
    try {
      final saved = _invalid && next == null
          ? await KhatmPlan.clearUnreadable()
          : await KhatmPlan.replace(previous, next);
      if (!saved) throw StateError('Rejected');
    } on StalePlan {
      error = 'Your plan changed. Review the latest progress.';
    } catch (_) {
      error = 'Couldn’t save your plan. Try again.';
    }
    if (!mounted) return;
    await _load();
    if (!mounted) return;
    final dayChanged =
        previous?.day != _plan?.day || previous?.complete != _plan?.complete;
    final collapse = _showEarlier && previous?.read != _plan?.read;
    setState(() {
      _saving = false;
      if (dayChanged || collapse) _showEarlier = false;
    });
    if (error != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(error)));
    }
    if (!_group && (dayChanged || collapse) && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  Future<void> _mark(KhatmPlan plan, VerseReference verse) async {
    if (await confirmKhatmCheckpoint(context, plan, verse) &&
        mounted &&
        identical(plan, _plan)) {
      await _save(plan.markThrough(verse));
    }
  }

  Future<void> _reset() async {
    // A retry can recover a previously unreadable plan while this dialog is
    // open. Use only the snapshot the reader actually agreed to clear.
    final previous = _plan;
    final unreadable = _invalid;
    final reset = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: const Text('Clear this plan?'),
        contentTextStyle: Theme.of(
          dialog,
        ).textTheme.bodyLarge?.copyWith(height: 1.5),
        content: Text(
          unreadable
              ? 'This removes the unreadable personal plan from this device. Your group stays as it is.'
              : 'This removes your plan and all its checkpoints (${ayahCount(previous!.readAyahs)} read). Your bookmarks, group and Journey stay as they are.',
        ),

        actions: [
          FilledButton.tonal(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep plan'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialog, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialog).colorScheme.error,
            ),
            child: const Text('Clear plan'),
          ),
        ],
      ),
    );
    if (reset != true || !mounted) return;
    if (!identical(previous, _plan) || unreadable != _invalid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Your plan changed. Review the latest progress.'),
        ),
      );
      return;
    }
    await _save(null);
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
              if (!_group && plan != null && plan.readAyahs > 0)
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
    final showIcons =
        MediaQuery.sizeOf(context).width >= 350 &&
        MediaQuery.textScalerOf(context).scale(14) <= 16;
    final tabs = SegmentedButton<bool>(
      segments: [
        ButtonSegment(
          value: false,
          icon: showIcons ? const Icon(Icons.person_outline_rounded) : null,
          label: const Text('My plan'),
        ),
        ButtonSegment(
          value: true,
          icon: showIcons ? const Icon(Icons.groups_outlined) : null,
          label: const Text('Group'),
        ),
      ],
      selected: {_group},
      style: SegmentedButton.styleFrom(
        foregroundColor: p.text,
        selectedForegroundColor: p.onAccent,
        selectedBackgroundColor: p.accent,
        backgroundColor: p.surfaceRaised,
        side: BorderSide(color: p.border),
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
    if (_invalid) {
      return KhatmPanes(
        controller: _scroll,
        summary: [tabs],
        details: [
          const Text(
            'Your personal plan couldn’t be read. Its saved data is still on this device.',
            textAlign: TextAlign.center,
          ),
          TextButton(onPressed: _load, child: const Text('Retry')),
          TextButton(
            onPressed: _saving ? null : _reset,
            child: const Text('Reset plan'),
          ),
        ],
      );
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
          'Start with ${ayahCount(plan.todayTotal)}. Your place stays saved if you take a break.',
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
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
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
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    if (_days == days &&
                                        width >=
                                            MediaQuery.textScalerOf(
                                              context,
                                            ).scale(98)) ...[
                                      const Icon(Icons.check_rounded, size: 16),
                                      const SizedBox(width: 4),
                                    ],
                                    Flexible(
                                      child: Text(
                                        '$days days',
                                        style: TextStyle(
                                          fontWeight: _days == days
                                              ? FontWeight.w700
                                              : FontWeight.w500,
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : () => _save(plan),
                  icon: const Icon(Icons.menu_book_rounded),
                  label: const Text('Start plan'),
                ),
              ],
            ),
          ),
        ),
        _note(context, 'Mark any ayah, quarter or day as read.'),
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
    final earlier = plan.read - start;
    final firstVisible = earlier >= 2 && !_showEarlier ? plan.read : start;
    final day = plan.portion(plan.day);
    final next = plan.remaining;
    final target = widget.currentAyah;
    final short = MediaQuery.sizeOf(context).height < 460;
    final convention = plan.madani ? 'Madani' : 'Indo-Pak';
    return (
      summary: [
        KhatmHeading(
          label: plan.complete
              ? '30 of 30 juz'
              : 'Day ${plan.day} of ${plan.days}',
          title: plan.complete ? 'Khatm complete' : partLabel(start, end),
          detail: plan.complete
              ? 'You’ve marked all 30 juz as read.'
              : '${namedVerse(day.first, widget.mushaf)} to ${namedVerse(day.last, widget.mushaf)}',
          plan: plan,
        ),
        if (next != null) ...[
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _saving
                ? null
                : () => Navigator.pop<ReadingRange>(context, next),
            icon: const Icon(Icons.menu_book_rounded, size: 20),
            label: Text('Read from ${verseRef(next.first)}'),
          ),
          if (target != null && plan.canMark(target))
            TextButton.icon(
              icon: const Icon(Icons.bookmark_add_outlined),
              onPressed: _saving ? null : () => _mark(plan, target),
              label: Text(
                'Mark read through ${verseRef(target)}',
                textAlign: TextAlign.center,
              ),
            ),
        ],
        if (plan.complete) ...[
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _saving ? null : _reset,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Start a new plan'),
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
                  padding: EdgeInsets.fromLTRB(
                    18,
                    short ? 13 : 18,
                    18,
                    short ? 10 : 12,
                  ),
                  child: Text(
                    '${ayahCount(plan.remainingToday)} left today',
                    style: _title(p),
                  ),
                ),
                if (earlier >= 2)
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => _showEarlier = !_showEarlier),
                    icon: Icon(
                      _showEarlier
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                    ),
                    label: Text(
                      _showEarlier
                          ? 'Hide earlier parts'
                          : 'Show $earlier completed parts',
                    ),
                  ),
                for (int i = firstVisible; i < end; i++) ...[
                  if (i != start) const Divider(indent: 18, endIndent: 18),
                  _quarter(context, plan, i),
                ],
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _saving
                ? null
                : () => _save(plan.markRead(wholeDay: true)),
            icon: const Icon(Icons.done_all_rounded),
            label: const Text('Mark day as read'),
          ),
          _note(
            context,
            'Tap a range to read. Mark quarters in order. '
            '$convention divisions stay fixed across editions.',
          ),
          TextButton(
            onPressed: _saving ? null : _reset,
            child: const Text('Reset plan'),
          ),
        ] else
          GlassPanel(
            child: Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 18,
                vertical: short ? 10 : 18,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Revisit a juz', style: _title(p)),
                  SizedBox(height: short ? 8 : 14),
                  Align(
                    alignment: Alignment.center,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 318),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: short ? 4 : 6,
                        children: [
                          for (int i = 0; i < 30; i++)
                            OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                minimumSize: const Size(48, 48),
                                backgroundColor: p.surfaceRaised,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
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
                    ),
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
    final current = i == plan.read;
    final textButton =
        MediaQuery.sizeOf(context).width >= 360 &&
        MediaQuery.textScalerOf(context).scale(14) <= 18;
    final mark = _saving ? null : () => _save(plan.markRead());
    final full = plan.range(i, i + 1);
    final range = current
        ? (first: plan.remaining!.first, last: full.last)
        : full;
    final label = 'Juz ${i ~/ 4 + 1} · Part ${i % 4 + 1}';
    final ref = '${verseRef(range.first)} – ${verseRef(range.last)}';
    return Material(
      color: current ? p.accentSoft : Colors.transparent,
      child: InkWell(
        onTap: () => Navigator.pop<ReadingRange>(context, range),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  vertical: MediaQuery.sizeOf(context).height < 460 ? 8 : 12,
                ).add(const EdgeInsets.only(left: 18, right: 4)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        color: current ? p.accent : p.surfaceMuted,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      ref,
                      style: TextStyle(
                        fontSize: current ? 18 : 16,
                        fontWeight: current ? FontWeight.w700 : FontWeight.w500,
                        color: current ? p.accent : p.surfaceText,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (current)
                      Text(
                        'Continue · ${ayahCount(plan.remainingPart)} left',
                        style: TextStyle(
                          color: p.accent,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: current && textButton
                  ? Tooltip(
                      message: 'Mark $label as read',
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          side: BorderSide(color: p.accent),
                        ),
                        onPressed: mark,
                        child: const Text('Mark read'),
                      ),
                    )
                  : current
                  ? IconButton(
                      tooltip: 'Mark $label as read',
                      icon: Icon(
                        Icons.radio_button_unchecked_rounded,
                        color: p.accent,
                      ),
                      onPressed: mark,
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

  TextStyle _title(AppPalette p) =>
      AppPalette.heading(21, color: p.surfaceText);

  Widget _note(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 16, 12, 4),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        color: AppPalette.of(context).muted,
        height: 1.5,
      ),
      textAlign: TextAlign.center,
    ),
  );
}
