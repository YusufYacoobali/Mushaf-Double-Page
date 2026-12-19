part of '../audio_modal.dart';

/// All audio sheets use the same safe region and allow the reader to rotate
/// with the draft selection still open.
class _Picker extends StatelessWidget {
  const _Picker({
    required this.title,
    required this.child,
    this.footer,
    this.compact = false,
  });
  final bool compact;
  final String title;
  final Widget child;
  final Widget? footer;

  @override
  Widget build(BuildContext context) => GlassSheet(
    child: SafeArea(
      top: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.maxHeight < 460;
          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: short
                  ? box.maxHeight
                  : math.min(box.maxHeight * .86, 740),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                short ? 2 : 8,
                16,
                short ? 6 : 14,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading(title: title),
                  const Divider(),
                  Flexible(
                    fit: compact ? FlexFit.loose : FlexFit.tight,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: child,
                    ),
                  ),
                  if (footer != null) ...[const SizedBox(height: 6), footer!],
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}

class _Reciters extends StatelessWidget {
  const _Reciters({required this.selected});
  final Reciter selected;

  @override
  Widget build(BuildContext context) => _Picker(
    title: 'Choose reciter',
    child: _ChoiceList(
      count: quranReciters.length,
      selected: quranReciters.indexOf(selected),
      build: (index) {
        final reciter = quranReciters[index];
        return _Choice(
          title: reciter.name,
          detail: reciter.bitrate.replaceFirst('kbps', ' kbps'),
          selected: reciter == selected,
          onTap: () => Navigator.pop(context, reciter),
        );
      },
    ),
  );
}

class _Surahs extends StatelessWidget {
  const _Surahs({required this.selected});
  final int selected;

  @override
  Widget build(BuildContext context) => _Picker(
    title: 'Choose surah',
    child: _surahList([selected], (s) => Navigator.pop(context, s)),
  );
}

Widget _surahList(List<int> selected, ValueChanged<int> choose) => _ChoiceList(
  count: quranSurahs.length,
  selected: (selected.firstOrNull ?? 1) - 1,
  build: (i) {
    final picked = selected.contains(i + 1);
    return _Choice(
      title: '${i + 1}. ${quranSurahs[i].name}',
      detail: '${quranAyahCounts[i]} ayahs',
      selected: picked,
      onTap: () => choose(i + 1),
    );
  },
);

class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    required this.count,
    required this.selected,
    required this.build,
  });
  final int count;
  final int selected;
  final Widget Function(int index) build;
  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  ScrollController? _controller;
  int _columns = 1;
  double _extent = 64;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 580 ? 2 : 1;
      final extent = math.max(64.0, MediaQuery.textScalerOf(context).scale(54));
      if (_controller case final old?) {
        if (old.hasClients && (columns != _columns || extent != _extent)) {
          final first = (old.offset / _extent).floor() * _columns;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && old.hasClients) {
              old.jumpTo(
                ((first ~/ columns) * extent).clamp(
                  0,
                  old.position.maxScrollExtent,
                ),
              );
            }
          });
        }
      }
      _columns = columns;
      _extent = extent;
      final rows = (widget.count / columns).ceil();
      final max = math.max(0.0, rows * extent - box.maxHeight);
      _controller ??= ScrollController(
        initialScrollOffset: ((widget.selected ~/ columns - 1) * extent).clamp(
          0,
          max,
        ),
      );
      return Scrollbar(
        controller: _controller,
        thumbVisibility: true,
        interactive: true,
        child: ListView.builder(
          controller: _controller,
          itemCount: rows,
          // Keep full names visible at large scales, including long reciter names.
          itemBuilder: (context, i) => Row(
            children: [
              for (var column = 0; column < columns; column++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 4),
                    child: i * columns + column >= widget.count
                        ? null
                        : widget.build(i * columns + column),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });
  final String title, detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? p.accentSoft : p.surfaceRaised.withValues(alpha: .67),
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          color: selected ? p.accent : p.surfaceText,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detail,
                        style: TextStyle(
                          color: Color.lerp(p.surfaceMuted, p.surfaceText, .28),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 20,
                  color: selected
                      ? p.accent
                      : p.surfaceMuted.withValues(alpha: .48),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _QueuePicker extends StatefulWidget {
  const _QueuePicker({required this.initial});
  final List<int> initial;
  @override
  State<_QueuePicker> createState() => _QueuePickerState();
}

class _QueuePickerState extends State<_QueuePicker> {
  late final _queue = [...widget.initial];
  bool _ordering = false;

  void _toggle(int surah) => setState(() {
    if (!_queue.remove(surah)) _queue.add(surah);
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final count = _queue.length;
    return _Picker(
      title: 'Listening queue',
      footer: FilledButton(
        onPressed: _queue.isEmpty ? null : () => Navigator.pop(context, _queue),
        child: Text(
          'Save queue · $count ${count == 1 ? 'surah' : 'surahs'}',
          textAlign: TextAlign.center,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final browse = _surahList(_queue, _toggle);
          final order = _queue.isEmpty
              ? const Center(child: Text('Choose surahs to build your queue.'))
              : ListView.separated(
                  separatorBuilder: (_, _) => const SizedBox(height: 4),
                  itemCount: _queue.length,
                  itemBuilder: (context, i) {
                    final s = _queue[i];
                    final name = quranSurahs[s - 1].name;
                    return Material(
                      color: p.surfaceRaised,
                      borderRadius: BorderRadius.circular(16),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${i + 1}. $name',
                                style: TextStyle(
                                  color: p.surfaceText,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Move $name up',
                              onPressed: i == 0
                                  ? null
                                  : () => setState(
                                      () => _queue.insert(
                                        i - 1,
                                        _queue.removeAt(i),
                                      ),
                                    ),
                              icon: const Icon(
                                Icons.arrow_upward_rounded,
                                size: 20,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Remove $name',
                              onPressed: () => _toggle(s),
                              icon: const Icon(Icons.close_rounded, size: 20),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
          if (box.maxWidth >= 580) {
            Widget column(String title, Widget body) => Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 6),
                    child: Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: p.accent,
                      ),
                    ),
                  ),
                  Expanded(child: body),
                ],
              ),
            );
            return Row(
              children: [
                column('Choose surahs', browse),
                const VerticalDivider(width: 24),
                column('Play order · $count', order),
              ],
            );
          }
          return Column(
            children: [
              _Options(
                labels: ['Choose surahs', 'Play order · $count'],
                selected: _ordering ? 1 : 0,
                choose: (i) => setState(() => _ordering = i == 1),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: IndexedStack(
                  index: _ordering ? 1 : 0,
                  children: [browse, order],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _RangePicker extends StatefulWidget {
  const _RangePicker({required this.plan});
  final AudioPlaybackPlan plan;
  @override
  State<_RangePicker> createState() => _RangePickerState();
}

class _RangePickerState extends State<_RangePicker> {
  late int _from = widget.plan.fromAyah;
  late int _to = widget.plan.toAyah;
  bool _end = false;
  final _scroll = ScrollController();
  int _columns = 0;
  double _step = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _position() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final row = ((_end ? _to : _from) - 1) ~/ _columns;
      _scroll.jumpTo((row * _step).clamp(0, _scroll.position.maxScrollExtent));
    });
  }

  void _pick(int value) => setState(() {
    if (_end) {
      _to = value;
      _from = math.min(_from, value);
    } else {
      _from = value;
      _to = math.max(_to, value);
      _end = true;
    }
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return _Picker(
      title: widget.plan.surahInfo.name,
      compact: true,
      footer: FilledButton(
        onPressed: () => Navigator.pop(context, (_from, _to)),
        child: Text(
          _from == _to ? 'Use ayah $_from' : 'Use ayahs $_from–$_to',
          textAlign: TextAlign.center,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Options(
            labels: ['From · $_from', 'To · $_to'],
            selected: _end ? 1 : 0,
            choose: (i) {
              setState(() => _end = i == 1);
              _position();
            },
          ),
          const SizedBox(height: 10),
          Flexible(
            child: LayoutBuilder(
              builder: (context, box) {
                final step = math.max(
                  48.0,
                  MediaQuery.textScalerOf(context).scale(38),
                );
                final columns = math.max(1, (box.maxWidth / step).floor());
                if (columns != _columns || step != _step) {
                  _columns = columns;
                  _step = step;
                  _position();
                }
                return Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  interactive: true,
                  child: GridView.builder(
                    shrinkWrap: true,
                    controller: _scroll,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisExtent: step,
                    ),
                    itemCount: widget.plan.ayahCount,
                    itemBuilder: (context, index) {
                      final n = index + 1;
                      final edge = n == _from || n == _to;
                      final selected = _from <= n && n <= _to;
                      return Padding(
                        padding: const EdgeInsets.all(2),
                        child: Semantics(
                          selected: selected,
                          button: true,
                          child: Material(
                            color: edge
                                ? p.accent
                                : selected
                                ? p.accentSoft
                                : p.surfaceRaised,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => _pick(n),
                              child: Center(
                                child: Text(
                                  '$n',
                                  semanticsLabel: 'Ayah $n',
                                  style: TextStyle(
                                    fontWeight: selected
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: edge ? p.onAccent : p.surfaceText,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
