part of '../audio_modal.dart';

/// All audio sheets use the same safe region and allow the reader to rotate
/// with the draft selection still open.
class _Picker extends StatelessWidget {
  const _Picker({
    required this.title,
    required this.child,
    this.footer,
    this.action,
    this.compact = false,
  });
  final bool compact;
  final String title;
  final Widget child;
  final Widget? footer, action;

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
                  _Heading(title: title, action: action),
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
  Widget build(BuildContext context) {
    final choices = [
      selected,
      ...quranReciters.where((r) => r.id != selected.id),
    ];
    return _Picker(
      title: 'Choose reciter',
      child: _ChoiceList(
        count: choices.length,
        selected: 0,
        build: (index) {
          final reciter = choices[index];
          final rate = reciter.bitrate.replaceFirst('kbps', ' kbps');
          return _Choice(
            title: reciter.name,
            detail: index == 0 ? 'Current reciter · $rate' : rate,
            selected: index == 0,
            onTap: () => Navigator.pop(context, reciter),
          );
        },
      ),
    );
  }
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

Widget _surahList(
  List<int> selected,
  ValueChanged<int> choose, {
  Key? queueKey,
}) => _ChoiceList(
  key: queueKey,
  jumps: true,
  count: quranSurahs.length,
  selected: (selected.firstOrNull ?? 1) - 1,
  build: (i) {
    final picked = selected.contains(i + 1);
    return _Choice(
      title: '${i + 1}. ${quranSurahs[i].name}',
      detail: '${quranAyahCounts[i]} ayahs',
      isSurah: true,
      selected: picked,
      order: queueKey != null && picked ? selected.indexOf(i + 1) + 1 : null,
      onTap: () => choose(i + 1),
    );
  },
);

class _ChoiceList extends StatefulWidget {
  const _ChoiceList({
    super.key,
    this.jumps = false,
    required this.count,
    required this.selected,
    required this.build,
  });
  final bool jumps;
  final int count;
  final int selected;
  final _Choice Function(int index) build;
  @override
  State<_ChoiceList> createState() => _ChoiceListState();
}

class _ChoiceListState extends State<_ChoiceList> {
  ScrollController? _controller;
  int _columns = 1;
  List<double> _offsets = const [0];
  (double, TextScaler, TextStyle, bool, int)? _metrics;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  // Measure the same labels used by the tiles. A guessed fixed row height
  // drifts by many surahs at larger system text sizes. Reserve the badge
  // column so toggling a queue item never moves the surrounding rows.
  void _measure(BuildContext context, double width) {
    final style = Theme.of(context).textTheme.bodyMedium!;
    final scaler = MediaQuery.textScalerOf(context);
    final bold = MediaQuery.boldTextOf(context);
    final metrics = (width, scaler, style, bold, widget.count);
    if (_metrics == metrics) return;
    _metrics = metrics;
    final controller = _controller;
    final top = controller?.hasClients == true ? controller!.offset : 0.0;
    final first =
        math.max(0, _offsets.lastIndexWhere((y) => y <= top)) * _columns;
    _columns = width >= 580 ? 2 : 1;
    final rows = (widget.count / _columns).ceil();
    final textWidth = math.max(1.0, width / _columns - 6 - 24 - 38);
    final painter = TextPainter(
      textScaler: scaler,
      textDirection: Directionality.of(context),
    );
    double height(String text, TextStyle textStyle) {
      painter.text = TextSpan(
        text: text,
        style: style
            .merge(textStyle)
            .copyWith(
              fontWeight: bold ? FontWeight.bold : textStyle.fontWeight,
            ),
      );
      painter.layout(maxWidth: textWidth);
      return painter.height.ceilToDouble();
    }

    _offsets = [0];
    for (var row = 0; row < rows; row++) {
      var extent = 58.0;
      for (var col = 0; col < _columns; col++) {
        final i = row * _columns + col;
        if (i >= widget.count) break;
        final tile = widget.build(i);
        extent = math.max(
          extent,
          16 +
              height(tile.title, _Choice.titleStyle) +
              2 +
              height(tile.detail, _Choice.detailStyle),
        );
      }
      _offsets.add(_offsets.last + extent + 4);
    }
    painter.dispose();
    if (controller?.hasClients == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _metrics == metrics && controller!.hasClients) {
          _jump(first);
        }
      });
    }
  }

  void _jump(int index) {
    final controller = _controller!;
    final row = (index ~/ _columns).clamp(0, _offsets.length - 2);
    controller.jumpTo(
      _offsets[row].clamp(0, controller.position.maxScrollExtent),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      _measure(context, box.maxWidth);
      final columns = _columns;
      final rows = _offsets.length - 1;
      final jumps =
          widget.jumps &&
          box.maxHeight >= 220 &&
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(220);
      final height = box.maxHeight - (jumps ? 54 : 0);
      final selected = widget.selected ~/ columns;
      final initial =
          _offsets[selected] +
          (_offsets[selected + 1] - _offsets[selected] - height) / 2;
      _controller ??= ScrollController(
        initialScrollOffset: initial.clamp(
          0,
          math.max(0.0, _offsets.last - height),
        ),
      );
      final p = AppPalette.of(context);
      final list = Material(
        color: p.surfaceRaised,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: p.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Scrollbar(
          controller: _controller,
          thumbVisibility: true,
          interactive: true,
          child: ListView.builder(
            controller: _controller,
            itemCount: rows,
            itemExtentBuilder: (row, _) =>
                row < rows ? _offsets[row + 1] - _offsets[row] : null,
            itemBuilder: (context, i) => Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var column = 0; column < columns; column++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 2,
                      ),
                      child: i * columns + column >= widget.count
                          ? null
                          : widget.build(i * columns + column),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
      if (!jumps) return list;
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                const SizedBox(width: 8),
                if (box.maxWidth < MediaQuery.textScalerOf(context).scale(310))
                  Icon(
                    Icons.low_priority_rounded,
                    color: p.surfaceText,
                    size: 20,
                    semanticLabel: 'Jump to surah',
                  )
                else
                  Text(
                    'Jump to',
                    style: TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                      color: p.surfaceMuted,
                    ),
                  ),
                for (final n in [1, 30, 60, 90, 110])
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 5),
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: p.accentSoft,
                          foregroundColor: p.accent,
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 36),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => _jump(n - 1),
                        child: Text(
                          '$n',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          semanticsLabel: 'Jump to surah $n',
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(child: list),
        ],
      );
    },
  );
}

class _Choice extends StatelessWidget {
  static const titleStyle = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    height: 1.35,
  );
  static const detailStyle = TextStyle(fontSize: 13, height: 1.35);
  const _Choice({
    this.order,
    this.isSurah = false,
    required this.title,
    required this.detail,
    required this.selected,
    required this.onTap,
  });
  final int? order;
  final bool isSurah;
  final String title, detail;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final name = Text(
      title,
      style: titleStyle.copyWith(color: selected ? _cream : p.surfaceText),
    );
    final caption = Text(
      detail,
      style: detailStyle.copyWith(color: selected ? _pale : p.surfaceMuted),
    );
    return Semantics(
      selected: selected,
      button: true,
      child: Stack(
        fit: StackFit.expand,
        clipBehavior: Clip.none,
        children: [
          if (!selected)
            Positioned(
              bottom: -2,
              left: 12,
              right: 12,
              child: Divider(color: p.border.withValues(alpha: .7)),
            ),
          Material(
            color: selected ? _jade : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          // Keep bitrate beneath the reciter's name, even
                          // when neighbouring names are much longer.
                          final inline =
                              isSurah &&
                              box.maxWidth >=
                                  MediaQuery.textScalerOf(context).scale(235);
                          return inline
                              ? Row(
                                  children: [
                                    Expanded(child: name),
                                    const SizedBox(width: 8),
                                    caption,
                                  ],
                                )
                              : Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    name,
                                    const SizedBox(height: 2),
                                    caption,
                                  ],
                                );
                        },
                      ),
                    ),
                    if (selected) ...[
                      const SizedBox(width: 8),
                      if (order != null)
                        _QueuePosition(order!)
                      else
                        const Icon(Icons.check_rounded, size: 22, color: _gold),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QueuePosition extends StatelessWidget {
  const _QueuePosition(this.number);
  final int number;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 15,
    backgroundColor: _gold,
    child: Padding(
      padding: const EdgeInsets.all(3),
      child: FittedBox(
        child: Text(
          '$number',
          semanticsLabel: 'Queue position $number',
          style: const TextStyle(
            fontSize: 14,
            color: _jade,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ),
  );
}

class _QueueRow extends StatelessWidget {
  const _QueueRow({
    super.key,
    required this.index,
    required this.surah,
    required this.count,
    required this.onMove,
    required this.onRemove,
  });

  final int index, surah, count;
  final void Function(int index, int destination) onMove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final name = quranSurahs[surah - 1].name;
    final title = Row(
      children: [
        // Keep the name free for scrolling through a long queue.
        ReorderableDragStartListener(
          index: index,
          child: SizedBox(
            height: 48,
            child: Row(
              children: [
                Icon(
                  Icons.drag_indicator_rounded,
                  size: 18,
                  color: p.surfaceMuted,
                ),
                const SizedBox(width: 4),
                _QueuePosition(index + 1),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: _Choice.titleStyle.copyWith(color: p.surfaceText),
              ),
              Text(
                'Surah $surah',
                style: _Choice.detailStyle.copyWith(color: p.surfaceMuted),
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Move $name up',
          onPressed: index == 0 ? null : () => onMove(index, index - 1),
          icon: const Icon(Icons.arrow_upward_rounded, size: 19),
        ),
        IconButton(
          tooltip: 'Move $name down',
          onPressed: index + 1 == count ? null : () => onMove(index, index + 1),
          icon: const Icon(Icons.arrow_downward_rounded, size: 19),
        ),
        IconButton(
          tooltip: 'Remove $name',
          onPressed: onRemove,
          icon: const Icon(Icons.close_rounded, size: 19),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 2, 6),
          child: LayoutBuilder(
            builder: (context, box) {
              final narrow =
                  box.maxWidth <
                  178 + MediaQuery.textScalerOf(context).scale(120);
              return narrow
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [title, actions],
                    )
                  : Row(
                      children: [
                        Expanded(child: title),
                        actions,
                      ],
                    );
            },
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
  final _browseKey = GlobalKey();
  final _orderKey = GlobalKey();

  void _move(int index, int destination) => setState(() {
    final item = _queue.removeAt(index);
    _queue.insert(destination, item);
  });

  void _toggle(int surah) => setState(() {
    if (!_queue.remove(surah)) _queue.add(surah);
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final count = _queue.length;
    return _Picker(
      title: 'Listening queue',
      compact: true,
      footer: FilledButton(
        onPressed: _queue.isEmpty ? null : () => Navigator.pop(context, _queue),
        child: Text(
          'Save queue · $count ${count == 1 ? 'surah' : 'surahs'}',
          textAlign: TextAlign.center,
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final browse = _surahList(_queue, _toggle, queueKey: _browseKey);
          final order = _queue.isEmpty
              ? const Center(
                  heightFactor: 4,
                  child: Text(
                    'Choose surahs to build your queue.',
                    textAlign: TextAlign.center,
                  ),
                )
              : ReorderableListView.builder(
                  key: _orderKey,
                  shrinkWrap: box.maxWidth < 580,
                  primary: false,
                  buildDefaultDragHandles: false,
                  itemCount: _queue.length,
                  onReorder: (i, to) => _move(i, to > i ? to - 1 : to),
                  itemBuilder: (context, i) {
                    final surah = _queue[i];
                    return _QueueRow(
                      key: ValueKey(surah),
                      index: i,
                      surah: surah,
                      count: count,
                      onMove: _move,
                      onRemove: () => _toggle(surah),
                    );
                  },
                );
          if (box.maxWidth >= 580) {
            final explain =
                box.maxHeight >= 240 &&
                count > 1 &&
                box.maxWidth >= MediaQuery.textScalerOf(context).scale(650);
            Widget column(String title, Widget body, {bool ordering = false}) =>
                Expanded(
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
                      if (ordering && explain)
                        SizedBox(
                          height: 54,
                          child: Center(
                            child: Text(
                              'Drag a number or use the arrows to reorder.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: p.surfaceMuted,
                                fontSize: 13,
                              ),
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
                column('Play order · $count', order, ordering: true),
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _Options(
                labels: ['Choose surahs', 'Play order · $count'],
                selected: _ordering ? 1 : 0,
                choose: (i) => setState(() => _ordering = i == 1),
              ),
              const SizedBox(height: 8),
              if (_ordering && count > 1 && box.maxHeight >= 360)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12, top: 4),
                  child: Text(
                    'Drag a number or use the arrows to reorder.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.surfaceText, fontSize: 13),
                  ),
                ),
              Flexible(
                child: Stack(
                  children: [
                    Offstage(offstage: _ordering, child: browse),
                    Offstage(offstage: !_ordering, child: order),
                  ],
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
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Only ayah $_from',
            onPressed: () {
              setState(() {
                _to = _from;
                _end = true;
              });
              _position();
            },
            icon: const Icon(Icons.looks_one_outlined),
          ),
          IconButton(
            tooltip: 'Next passage',
            onPressed: _to == widget.plan.ayahCount
                ? null
                : () {
                    setState(() {
                      final length = _to - _from + 1;
                      _from = _to + 1;
                      _to = math.min(widget.plan.ayahCount, _to + length);
                      _end = false;
                    });
                    _position();
                  },
            icon: const Icon(Icons.keyboard_double_arrow_right_rounded),
          ),
        ],
      ),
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
            labels: ['Start · $_from', 'End · $_to'],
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
                  52.0,
                  MediaQuery.textScalerOf(context).scale(38),
                );
                final columns = (box.maxWidth / step).floor().clamp(1, 12);
                if (columns != _columns || step != _step) {
                  _columns = columns;
                  _step = step;
                  _position();
                }
                final rows = math.max(1, (box.maxHeight / step).floor());
                final height =
                    math.min(rows, (widget.plan.ayahCount / columns).ceil()) *
                    step;
                return SizedBox(
                  height: height,
                  child: Scrollbar(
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
                          padding: EdgeInsets.symmetric(
                            vertical: 2,
                            horizontal: selected ? 0 : 2,
                          ),
                          child: Semantics(
                            selected: selected,
                            button: true,
                            child: Material(
                              color: edge
                                  ? _jade
                                  : selected
                                  ? _gold
                                  : p.surfaceRaised,
                              borderRadius: selected
                                  ? BorderRadius.horizontal(
                                      left: n == _from || index % columns == 0
                                          ? const Radius.circular(14)
                                          : Radius.zero,
                                      right: n == _to || n % columns == 0
                                          ? const Radius.circular(14)
                                          : Radius.zero,
                                    )
                                  : BorderRadius.circular(14),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => _pick(n),
                                child: Center(
                                  child: Text(
                                    '$n',
                                    semanticsLabel: 'Ayah $n',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: edge
                                          ? Colors.white
                                          : selected
                                          ? _jade
                                          : p.surfaceText,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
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
