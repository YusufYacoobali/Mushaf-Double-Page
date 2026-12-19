import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'khatm_cover.dart';
import 'khatm_labels.dart';
import 'khatm_plan.dart';

/// No accounts or contact list. A circle is a set of numbered readings on
/// this device. Copying an assignment never confirms it or sends a message.
class GroupKhatm extends StatefulWidget {
  const GroupKhatm({
    super.key,
    required this.mushaf,
    required this.tabs,
    required this.controller,
  });
  final String mushaf;
  final Widget tabs;
  final ScrollController controller;

  @override
  State<GroupKhatm> createState() => _GroupKhatmState();
}

class _GroupKhatmState extends State<GroupKhatm> {
  GroupPlan? _plan;
  int? _draft;
  bool _remainingOnly = false;
  bool _busy = false, _failed = false;
  bool _invalid = false;

  GroupPlan _fresh(int size) => GroupPlan(
    portions: size,
    madani: MushafEdition.of(widget.mushaf).isMadani,
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final circle = await GroupPlan.load(throwOnInvalid: true);
      if (mounted) {
        setState(() {
          _failed = false;
          _plan = circle ?? _fresh(10);
        });
      }
    } on FormatException {
      if (mounted) setState(() => _invalid = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<bool> _save(GroupPlan next) async {
    if (_busy) return false;
    setState(() => _busy = true);
    final ok = await next.save().catchError((_) => false);
    if (!mounted) return false;
    setState(() {
      _busy = false;
      _draft = null;
      if (ok) {
        if (next.checked.isEmpty ||
            next.checked.length == next.portions ||
            (next.mine != _plan?.mine && next.checked.contains(next.mine))) {
          _remainingOnly = false;
        }
        _plan = next;
        _invalid = false;
      }
    });
    if (ok &&
        next.checked.length == next.portions &&
        widget.controller.hasClients) {
      widget.controller.jumpTo(0);
    }
    if (!ok) _message('Couldn’t save group progress. Try again.');
    return ok;
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(duration: const Duration(seconds: 2), content: Text(text)),
      );
  }

  Future<void> _reset() async {
    final confirmations = _plan?.checked.length ?? 0;
    final clearing = [
      if (confirmations > 0)
        '$confirmations ${confirmations == 1 ? 'confirmation' : 'confirmations'}',
      if (_plan?.mine != null) 'your pinned reading',
    ].join(' and ');
    final clear = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Start a new group?'),
        contentTextStyle: Theme.of(
          context,
        ).textTheme.bodyLarge?.copyWith(height: 1.5),
        content: Text(
          _invalid
              ? 'This replaces the unreadable group reading and clears its checkmarks. Your personal plan stays the same.'
              : 'This replaces all ${_plan!.portions} assignments${clearing.isEmpty ? '' : ' and clears $clearing'}. Your personal plan stays the same.',
        ),
        actions: [
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep group'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('Start again'),
          ),
        ],
      ),
    );
    if (clear == true && mounted) await _save(_fresh(_plan?.portions ?? 10));
  }

  Future<void> _copy(String text, String message) async {
    // Pin the division on the first handoff. A later copy is read-only.
    if (!_plan!.assigned && !await _save(_plan!.assign())) return;
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      message = 'Couldn’t copy the reading. Please try again.';
    }
    if (mounted) _message(message);
  }

  String _size(int readers) {
    const fractions = ['', '¼', '½', '¾'];
    String juz(int quarters) => '${quarters ~/ 4}${fractions[quarters % 4]}';
    final min = KhatmDivision.quarters ~/ readers;
    return KhatmDivision.quarters % readers == 0
        ? '${juz(min)} juz each'
        : '${juz(min)} or ${juz(min + 1)} juz each';
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    if (plan == null) {
      return KhatmPanes(
        controller: widget.controller,
        summary: [
          widget.tabs,
          const SizedBox(height: 24),
          if (_invalid) ...[
            const Text(
              'We couldn’t read this group’s saved progress. The saved data is still on this device.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _busy ? null : _reset,
              child: const Text('New group reading'),
            ),
          ] else if (_failed)
            TextButton(
              onPressed: _load,
              child: const Text('Couldn’t load the group. Retry'),
            )
          else
            const Center(child: CircularProgressIndicator()),
        ],
        details: const [],
      );
    }
    final p = AppPalette.of(context);
    final count = _draft ?? plan.portions;
    final division = _draft == null ? plan : _fresh(count);
    final convention = division.madani ? 'Madani' : 'Indo-Pak';
    final done = division.checked.length;
    final waiting = done < count;
    final instruction = !waiting
        ? 'All 30 juz covered. Tap a checkmark to correct it.'
        : plan.assigned
        ? 'Tap to read. Confirmations stay on this device.'
        : 'Tap to read. Copying locks these assignments.';
    final enabled = !_busy && _draft == null;
    final numbers = [for (int i = 1; i <= count; i++) i];
    final mine = division.mine;
    final visible = [
      if (mine != null && (!_remainingOnly || !division.checked.contains(mine)))
        mine,
      for (final n in numbers)
        if (n != mine && (!_remainingOnly || !division.checked.contains(n))) n,
    ];
    String label(int n) =>
        'Reader $n · ${partLabel(division.boundary(n - 1), division.boundary(n))}';
    String detail(int n) {
      final range = division.portion(n);
      return '${namedVerse(range.first, widget.mushaf)} to ${namedVerse(range.last, widget.mushaf)}';
    }

    String text(Iterable<int> list, {bool remaining = false}) => [
      'Group khatm · $count readers · $convention divisions',
      if (remaining)
        '$done of $count readings confirmed. Remaining assignments',
      if (30 % count != 0)
        'Some juz are split. Read from the first ayah through the last ayah shown.',
      for (final n in list) '${label(n)}\n${detail(n)}',
    ].join('\n\n');

    return KhatmPanes(
      controller: widget.controller,
      summary: [
        widget.tabs,
        const SizedBox(height: 12),
        KhatmHeading(
          label: waiting ? 'Group khatm · $convention' : 'Group khatm complete',
          title: '$count readers',
          group: division,
          detail: done == 0
              ? _size(count)
              : '$done of $count readings confirmed',
        ),
        if (!plan.assigned && mine == null) ...[
          const SizedBox(height: 10),
          GlassPanel(
            child: Row(
              children: [
                IconButton(
                  tooltip: 'One fewer reader',
                  icon: Icon(
                    Icons.remove_rounded,
                    color: enabled && count > 2 ? p.accent : null,
                  ),
                  onPressed: enabled && count > 2
                      ? () => _save(_fresh(count - 1))
                      : null,
                ),
                Expanded(
                  child: Semantics(
                    label: 'Group size',
                    child: Slider(
                      min: 2,
                      max: 30,
                      divisions: 28,
                      value: count.toDouble(),
                      label: '$count',
                      semanticFormatterCallback: (v) => '${v.round()} readers',
                      onChanged: _busy
                          ? null
                          : (value) => setState(() => _draft = value.round()),
                      onChangeEnd: _busy
                          ? null
                          : (value) => _save(_fresh(value.round())),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'One more reader',
                  icon: Icon(
                    Icons.add_rounded,
                    color: enabled && count < 30 ? p.accent : null,
                  ),
                  onPressed: enabled && count < 30
                      ? () => _save(_fresh(count + 1))
                      : null,
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (!waiting)
          FilledButton.icon(
            onPressed: enabled ? _reset : null,
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('New group reading'),
          )
        else if (done == 0)
          FilledButton.icon(
            onPressed: enabled
                ? () => _copy(text(numbers), 'Copied all $count assignments')
                : null,
            icon: const Icon(Icons.copy_all_rounded, size: 20),
            label: const Text('Copy all assignments'),
          )
        else
          FilledButton.icon(
            onPressed: enabled
                ? () => _copy(
                    text(
                      numbers.where((n) => !division.checked.contains(n)),
                      remaining: true,
                    ),
                    'Copied ${count - done} remaining readings',
                  )
                : null,
            icon: const Icon(Icons.copy_all_rounded, size: 20),
            label: const Text('Copy remaining'),
          ),
        if (plan.assigned || mine != null)
          Wrap(
            alignment: WrapAlignment.spaceEvenly,
            children: [
              if (done > 0)
                TextButton(
                  onPressed: enabled
                      ? () => _copy(
                          text(numbers),
                          'Copied all $count assignments',
                        )
                      : null,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text('Copy all assignments'),
                ),
              if (waiting)
                TextButton(
                  onPressed: enabled ? _reset : null,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                  ),
                  child: const Text('New group reading'),
                ),
            ],
          ),
      ],
      details: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<int>(
              tooltip: 'Pin my reading on this device',
              enabled: enabled,
              initialValue: mine,
              onSelected: (n) => _save(plan.pin(n == 0 ? null : n)),
              itemBuilder: (_) => [
                if (mine != null)
                  const PopupMenuItem(
                    value: 0,
                    child: Text('Unpin my reading'),
                  ),
                for (final n in numbers)
                  PopupMenuItem(value: n, child: Text(label(n))),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 14,
                ),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Icon(
                      mine == null
                          ? Icons.push_pin_outlined
                          : Icons.push_pin_rounded,
                      size: 18,
                      color: p.accent,
                    ),
                    Text(
                      mine == null ? 'Pin my reading' : 'My reading · $mine',
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(Icons.expand_more_rounded, size: 18, color: p.accent),
                  ],
                ),
              ),
            ),
            if (done > 0 && waiting)
              FilterChip(
                label: Text('Remaining (${count - done})'),
                selected: _remainingOnly,
                shape: const StadiumBorder(),
                backgroundColor: p.surfaceRaised,
                selectedColor: p.accent,
                checkmarkColor: p.onAccent,
                labelStyle: TextStyle(
                  color: _remainingOnly ? p.onAccent : p.surfaceText,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
                onSelected: (v) => setState(() => _remainingOnly = v),
              ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 12),
          child: Text(
            waiting && 30 % count != 0
                ? 'Q means quarter. Follow the exact ayah ranges.\n$instruction'
                : instruction,
            style: TextStyle(
              color: p.muted,
              height: 1.45,
              fontSize: 13.5,
              letterSpacing: 0,
            ),
          ),
        ),
        GlassPanel(
          child: Column(
            children: [
              for (final n in visible) ...[
                if (n != visible.first)
                  const Divider(indent: 48, endIndent: 14),
                Material(
                  color: n == mine ? p.accentSoft : Colors.transparent,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: division.checked.contains(n)
                            ? 'Undo reader $n confirmation'
                            : 'Confirm reader $n',
                        onPressed: enabled ? () => _save(plan.toggle(n)) : null,
                        color: division.checked.contains(n)
                            ? (p.isDark
                                  ? const Color(0xff82d8bf)
                                  : const Color(0xff0e694d))
                            : p.accent,
                        icon: Icon(
                          division.checked.contains(n)
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: enabled
                              ? () => Navigator.pop<ReadingRange>(
                                  context,
                                  division.portion(n),
                                )
                              : null,
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: MediaQuery.sizeOf(context).height < 460
                                  ? 10
                                  : 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (n == mine)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        Icon(
                                          Icons.push_pin_rounded,
                                          size: 14,
                                          color: p.gold,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            division.checked.contains(n)
                                                ? 'My reading · Confirmed'
                                                : 'Open my reading',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: p.surfaceText,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                Text(
                                  label(n),
                                  style: TextStyle(
                                    color: p.accent,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  detail(n),
                                  style: TextStyle(
                                    height: 1.4,
                                    fontSize: 14.5,
                                    letterSpacing: 0,
                                    color: p.surfaceText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Copy reader $n assignment',
                        icon: Icon(
                          Icons.copy_rounded,
                          color: p.accent,
                          size: 19,
                        ),
                        onPressed: enabled
                            ? () => _copy(
                                text([n]),
                                'Copied assignment for reader $n',
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
