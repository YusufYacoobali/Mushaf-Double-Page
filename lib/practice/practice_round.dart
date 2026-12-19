import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../parallels/verse_parallels.dart';
import '../components/glass.dart';
import '../utils/app_palette.dart';
import '../utils/quran_arabic_style.dart';
import 'cue_drill.dart';
import 'practice_progress.dart';
import 'recall_cover.dart';

enum PracticeNext { review, advance }

class PracticeRound extends StatefulWidget {
  const PracticeRound({
    super.key,
    required this.surah,
    required this.name,
    required this.ayahs,
    required this.initialIndex,
    required this.verses,
    required this.script,
    required this.fontSize,
    required this.reviewing,
    required this.onAssess,
    required this.reviewCount,
    this.following,
    this.cues,
  });

  final int surah, initialIndex;
  final String name, script, fontSize;
  final List<int> ayahs;
  final Map<int, RecitationCue>? cues;
  final Map<int, String> verses;
  final bool reviewing;
  final PracticePassage? following;
  final Future<bool> Function(int ayah, bool again, bool retrying) onAssess;
  final int Function() reviewCount;

  @override
  State<PracticeRound> createState() => _PracticeRoundState();
}

class _PracticeRoundState extends State<PracticeRound> {
  final _scroll = ScrollController();
  final _arabic = GlobalKey();
  late List<int> _items = widget.ayahs;
  late int _index = widget.initialIndex;
  bool _retrying = false;
  bool get _testing => widget.cues != null;
  final _previousText = GlobalKey();
  final _missed = <int>[];
  final _moreBelow = ValueNotifier<bool>(false);

  bool _busy = false;
  bool _revealed = false;
  bool _previous = false;
  int _words = 0;

  @override
  void dispose() {
    _scroll.dispose();
    _moreBelow.dispose();
    super.dispose();
  }

  Future<void> _assess(bool again) async {
    if (!_revealed || _busy) return;
    setState(() => _busy = true);
    final current = _items[_index];
    final saved = await widget.onAssess(current, again, _retrying);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved) {
        _index++;
        if (again) _missed.add(current);
        _previous = false;
        _revealed = false;
        _words = 0;
      }
    });
    if (saved && _scroll.hasClients) _scroll.jumpTo(0);
  }

  void _retryMissed() {
    if (_missed.isEmpty || _busy) return;
    setState(() {
      _items = _testing
          ? shuffledStarts(_missed, retry: true)
          : List.of(_missed);
      _missed.clear();
      _index = 0;
      _retrying = true;
    });
  }

  void _showText(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final text = key.currentContext;
      if (!mounted || text == null || !_scroll.hasClients) return;
      final tall = text.size!.height > _scroll.position.viewportDimension;
      Scrollable.ensureVisible(text, alignment: tall ? 1 : .35);
    });
  }

  void _hint(int wordCount) {
    if (_busy || _revealed || _words >= wordCount - 1) return;
    setState(() {
      _previous = false;
      _words++;
    });
    _showText(_arabic);
  }

  Widget _summary(BuildContext context) {
    final remaining = widget.reviewCount();
    final answered = _index - (_retrying ? 0 : widget.initialIndex);
    final previous = remaining - _missed.length;
    final missed = _missed
        .take(5)
        .map((ayah) => '${widget.surah}:$ayah')
        .join('  ·  ');
    final next = widget.following;
    final intro = RecallCover(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.done_all_rounded,
              color: RecallCover.gold,
              size: 36,
            ),
            const SizedBox(height: 12),
            Text(
              _testing ? 'Cue round complete' : 'Practice complete',
              textAlign: TextAlign.center,
              style: AppPalette.heading(26, color: RecallCover.ivory),
            ),
            const SizedBox(height: 6),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              style: const TextStyle(color: RecallCover.gold),
            ),
            const SizedBox(height: 10),
            Text(
              '${answered - _missed.length} of $answered remembered this round',
              textAlign: TextAlign.center,
            ),
            if (_missed.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Saved for review\n$missed${_missed.length > 5 ? '  +${_missed.length - 5}' : ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: RecallCover.gold),
              ),
            ],
          ],
        ),
      ),
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_missed.isNotEmpty)
          FilledButton.icon(
            onPressed: _retryMissed,
            icon: const Icon(Icons.replay_rounded),
            label: Text(
              _missed.length == 1
                  ? 'Retry 1 ${_testing ? 'cue' : 'ayah'}'
                  : 'Retry ${_missed.length} ${_testing ? 'cues' : 'ayahs'}',
              textAlign: TextAlign.center,
            ),
          ),
        if (previous > 0) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              _missed.isEmpty
                  ? 'From earlier practice · ${widget.name}'
                  : '$previous more saved in ${widget.name}',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppPalette.of(context).text),
            ),
          ),
        ],
        if (remaining > 0 && _missed.isEmpty)
          FilledButton(
            onPressed: () => Navigator.pop(context, PracticeNext.review),
            child: Text(
              'Review ${remaining == 1 ? '1 ayah' : '$remaining ayahs'}',
              textAlign: TextAlign.center,
            ),
          ),
        if (next != null) ...[
          const SizedBox(height: 8),
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, PracticeNext.advance),
            child: Text(
              next.first == next.last
                  ? 'Continue to ${next.surah}:${next.first}'
                  : 'Continue to ${next.surah}:${next.first}–${next.last}',
              textAlign: TextAlign.center,
            ),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 560
              ? Row(
                  children: [
                    Expanded(flex: 5, child: intro),
                    const SizedBox(width: 16),
                    Expanded(flex: 4, child: actions),
                  ],
                )
              : Column(children: [intro, const SizedBox(height: 14), actions]),
        ),
      ),
    );
  }

  Widget _practice(BuildContext context) {
    final palette = AppPalette.of(context);
    final ayah = _items[_index];
    final cue = widget.cues?[ayah];
    final text = widget.verses[ayah]!;
    final ends = wordEnds(text);
    final visibleText = _revealed
        ? text
        : _words == 0
        ? ''
        : text.substring(0, ends[_words - 1]);
    final previousText = ayah > 1 ? widget.verses[ayah - 1] : null;
    final hidden = visibleText.isEmpty && !_previous && cue == null;
    final displayed = _previous ? ayah - 1 : ayah;
    final height = MediaQuery.sizeOf(context).height;
    final compact = height < 460;
    final minHeight = compact
        ? (height - 126).clamp(170.0, 274.0)
        : (height * .42).clamp(220.0, 370.0);
    final labelStyle = TextStyle(
      color: hidden ? RecallCover.gold : palette.accent,
      fontSize: compact ? 17 : 18,
      fontWeight: FontWeight.w600,
    );
    // Use the complete ayah length so successive hints keep their scale.
    TextStyle cueStyle(String cueText) => QuranArabicStyle.ayah(
      script: widget.script,
      fontSize: widget.fontSize,
      color: palette.surfaceText,
      sizeBoost: wordEnds(cueText).length > 12 ? 5 : 11,
    );
    final showCue = cue != null && !_revealed;
    final ref = '${widget.surah}:$displayed';
    final heading = showCue
        ? cue.showReference
              ? 'Cue · ${widget.surah}:${cue.last}'
              : 'Recite the next ayah'
        : _previous
        ? 'Previous ayah · $ref'
        : '${widget.name} · $ref';

    final content = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: compact ? 16 : 24,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              heading,
              textAlign: TextAlign.center,
              style: labelStyle,
            ),
          ),
          SizedBox(height: compact ? 12 : 24),
          if (cue != null && !_revealed) ...[
            if (cue.showReference)
              Text(
                'Repeated cue · Recite what follows here.',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.surfaceMuted),
              ),
            for (var i = cue.first; i <= cue.last; i++) ...[
              if (i > cue.first) Divider(color: palette.border, height: 18),
              Text(
                widget.verses[i]!,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: cueStyle(widget.verses[i]!),
              ),
            ],
            if (_words > 0) Divider(color: palette.border, height: 20),
          ],
          if (_previous && previousText != null) ...[
            Text(
              previousText,
              key: _previousText,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: cueStyle(previousText),
            ),
          ] else if (hidden) ...[
            RecallSeal(color: RecallCover.gold, size: compact ? 82 : 110),
            const SizedBox(height: 22),
            Text(
              'Recite from memory',
              textAlign: TextAlign.center,
              style: AppPalette.heading(
                compact ? 23 : 25,
                color: RecallCover.ivory,
              ),
            ),
          ] else if (visibleText.isNotEmpty) ...[
            if (!_revealed)
              Text(
                _testing
                    ? 'Next ayah · $_words of ${ends.length} words'
                    : 'Hint · $_words of ${ends.length} words',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.surfaceMuted),
              ),
            Semantics(
              liveRegion: true,
              child: Text(
                visibleText,
                key: _arabic,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: QuranArabicStyle.ayah(
                  script: widget.script,
                  fontSize: widget.fontSize,
                  color: palette.surfaceText,
                  sizeBoost: ends.length > 12 ? 7 : 14,
                  height: 1.9,
                ),
              ),
            ),
            if (_revealed) CompareAction(verse: (widget.surah, ayah)),
          ],
        ],
      ),
    );
    final card = hidden
        ? RecallCover(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: content,
            ),
          )
        : RecallPaper(minHeight: minHeight, child: content);
    final secondaryStyle = TextButton.styleFrom(
      foregroundColor: palette.accent,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    );
    final hide = TextButton.icon(
      style: secondaryStyle,
      icon: Icon(
        _testing ? Icons.undo_rounded : Icons.visibility_off_outlined,
        size: 18,
      ),
      onPressed: () {
        setState(() {
          _revealed = false;
          _words = 0;
        });
        if (_scroll.hasClients) _scroll.jumpTo(0);
      },
      label: Text(
        _testing
            ? 'Back to cue'
            : _revealed
            ? 'Hide ayah'
            : 'Hide hint',
      ),
    );
    final previous = TextButton.icon(
      style: secondaryStyle,
      onPressed: () {
        setState(() => _previous = !_previous);
        if (_previous) _showText(_previousText);
        if (_scroll.hasClients) _scroll.jumpTo(0);
      },
      icon: Icon(
        _previous ? Icons.visibility_off_outlined : Icons.history_rounded,
        size: 18,
      ),
      label: Text(
        _previous ? 'Hide previous ayah' : 'Previous ayah',
        textAlign: TextAlign.center,
      ),
    );
    final hint = TextButton(
      style: secondaryStyle,
      onPressed: () => _hint(ends.length),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.lightbulb_outline_rounded, size: 18),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              _words == 0 ? 'First word' : 'Next word',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
    final reveal = FilledButton.icon(
      onPressed: () {
        setState(() {
          _previous = false;
          _revealed = true;
        });
        if (_scroll.hasClients) _scroll.jumpTo(0);
      },
      icon: const Icon(Icons.visibility_outlined, size: 20),
      label: Text(
        _testing ? 'Reveal next ayah' : 'Reveal ayah',
        textAlign: TextAlign.center,
      ),
    );
    final again = FilledButton.tonalIcon(
      onPressed: () => _assess(true),
      icon: const Icon(Icons.replay_rounded, size: 18),
      label: const Text('Again'),
    );
    final remembered = FilledButton.icon(
      onPressed: () => _assess(false),
      icon: const Icon(Icons.check_rounded, size: 18),
      label: const Text('Remembered', textAlign: TextAlign.center),
    );
    final controls = LayoutBuilder(
      builder: (context, box) {
        final two = box.maxWidth >= MediaQuery.textScalerOf(context).scale(320);
        final help = [
          if (_words > 0)
            hide
          else if (!_testing && previousText != null)
            previous,
          if (_words < ends.length - 1) hint,
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_revealed) ...[
              hide,
              if (two)
                Row(
                  children: [
                    Expanded(flex: 2, child: again),
                    const SizedBox(width: 8),
                    Expanded(flex: 3, child: remembered),
                  ],
                )
              else ...[
                remembered,
                const SizedBox(height: 6),
                again,
              ],
            ] else ...[
              reveal,
              if (help.isNotEmpty) const SizedBox(height: 4),
              if (two && help.length == 2)
                Row(
                  children: [
                    Expanded(flex: _words > 0 ? 4 : 5, child: help.first),
                    const SizedBox(width: 6),
                    Expanded(flex: 4, child: help.last),
                  ],
                )
              else
                ...help,
            ],
          ],
        );
      },
    );
    final progress = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          _previous
              ? 'Continue with ${widget.surah}:$ayah'
              : _testing
              ? '${widget.name} · Cue ${_index + 1} of ${_items.length}'
              : '${_index + 1} of ${_items.length}',
          textAlign: TextAlign.center,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: palette.accent),
        ),
        const SizedBox(height: 10),
        Semantics(
          label: _testing ? 'Current cue' : 'Current ayah',
          value: '${_index + 1} of ${_items.length}',
          child: ExcludeSemantics(
            child: _items.length <= 12
                ? Row(
                    children: [
                      for (int i = 0; i < _items.length; i++)
                        Expanded(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            height: 6,
                            decoration: BoxDecoration(
                              color: i == _index
                                  ? palette.gold
                                  : i < _index
                                  ? (palette.isDark
                                        ? const Color(0xff59baa1)
                                        : palette.accent)
                                  : palette.border,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        ),
                    ],
                  )
                : LinearProgressIndicator(
                    value: (_index + 1) / _items.length,
                    borderRadius: BorderRadius.circular(12),
                    backgroundColor: palette.border,
                  ),
          ),
        ),
        const SizedBox(height: 14),
      ],
    );
    Widget readingArea(Widget child) =>
        NotificationListener<ScrollMetricsNotification>(
          onNotification: (notification) {
            if (notification.depth == 0) {
              _moreBelow.value = notification.metrics.extentAfter > 1;
            }
            return false;
          },
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (notification) {
              if (notification.depth == 0) {
                _moreBelow.value = notification.metrics.extentAfter > 1;
              }
              return false;
            },
            child: Scrollbar(
              controller: _scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(controller: _scroll, child: child),
            ),
          ),
        );
    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_revealed || _previous || _testing)
          ValueListenableBuilder<bool>(
            valueListenable: _moreBelow,
            builder: (_, more, _) => more
                ? TextButton.icon(
                    style: secondaryStyle,
                    onPressed: () {
                      if (!_scroll.hasClients) return;
                      final pos = _scroll.position;
                      _scroll.jumpTo(
                        (_scroll.offset + pos.viewportDimension * .7).clamp(
                          0,
                          pos.maxScrollExtent,
                        ),
                      );
                    },
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                    label: const Text('More below'),
                  )
                : const SizedBox.shrink(),
          ),
        controls,
      ],
    );
    return AbsorbPointer(
      absorbing: _busy,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final large = MediaQuery.textScalerOf(context).scale(16);
            // A landscape phone can keep the actions beside even a long ayah.
            if (constraints.maxWidth >= 530 &&
                constraints.maxHeight < 420 &&
                constraints.maxHeight >= 205 &&
                large <= 22) {
              return Row(
                children: [
                  Expanded(child: Center(child: readingArea(card))),
                  const SizedBox(width: 16),
                  SizedBox(
                    width: constraints.maxWidth >= 670 ? 242 : 194,
                    child: SingleChildScrollView(
                      primary: false,
                      child: GlassPanel(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 18, 12, 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [progress, actions],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }
            // Let the entire screen scroll if the controls would crowd the verse.
            if (constraints.maxHeight < 260 + large * 8 || large > 26) {
              return SingleChildScrollView(
                controller: _scroll,
                child: Column(
                  children: [
                    progress,
                    card,
                    const SizedBox(height: 16),
                    controls,
                  ],
                ),
              );
            }
            return Column(
              children: [
                progress,
                Expanded(child: Center(child: readingArea(card))),
                const SizedBox(height: 12),
                actions,
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 810,
    child: Builder(
      builder: (context) => PopScope<PracticeNext>(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            _testing
                ? 'Continue from a cue'
                : widget.reviewing || _retrying
                ? 'Review'
                : 'Practice',
          ),
          body: _index == _items.length
              ? _summary(context)
              : _practice(context),
        ),
      ),
    ),
  );
}
