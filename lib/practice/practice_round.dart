import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../parallels/verse_parallels.dart';
import '../components/glass.dart';
import '../utils/app_palette.dart';
import '../utils/quran_arabic_style.dart';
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
  });

  final int surah, initialIndex;
  final String name, script, fontSize;
  final List<int> ayahs;
  final Map<int, String> verses;
  final bool reviewing;
  final PracticePassage? following;
  final Future<bool> Function(int ayah, bool again) onAssess;
  final int Function() reviewCount;

  @override
  State<PracticeRound> createState() => _PracticeRoundState();
}

class _PracticeRoundState extends State<PracticeRound> {
  final _scroll = ScrollController();
  final _arabic = GlobalKey();
  late int _index = widget.initialIndex;
  bool _busy = false;
  bool _revealed = false;
  bool _previous = false;
  int _missed = 0;
  int _words = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _assess(bool again) async {
    if (!_revealed || _busy) return;
    setState(() => _busy = true);
    final saved = await widget.onAssess(widget.ayahs[_index], again);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (saved) {
        _index++;
        if (again) _missed++;
        _previous = false;
        _revealed = false;
        _words = 0;
      }
    });
    if (saved && _scroll.hasClients) _scroll.jumpTo(0);
  }

  void _hint(int wordCount) {
    if (_busy || _revealed || _words >= wordCount - 1) return;
    setState(() {
      _previous = false;
      _words++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final text = _arabic.currentContext;
      if (!mounted || _revealed || text == null || !_scroll.hasClients) return;
      // Short screens scroll the controls with the hint. Keep the new word
      // in view even when the ayah itself is longer than a screen.
      final tall = text.size!.height > _scroll.position.viewportDimension;
      Scrollable.ensureVisible(text, alignment: tall ? 1 : .25);
    });
  }

  Widget _summary(BuildContext context) {
    final remaining = widget.reviewCount();
    final answered = _index - widget.initialIndex;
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
            const Text(
              'Practice complete',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 6),
            Text(
              widget.name,
              textAlign: TextAlign.center,
              style: const TextStyle(color: RecallCover.gold),
            ),
            const SizedBox(height: 10),
            Text(
              '${answered - _missed} of $answered remembered this round',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (remaining > 0)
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
    final ayah = widget.ayahs[_index];
    final text = widget.verses[ayah]!;
    final ends = wordEnds(text);
    final visibleText = _revealed
        ? text
        : _words == 0
        ? ''
        : text.substring(0, ends[_words - 1]);
    final previousText = ayah > 1 ? widget.verses[ayah - 1] : null;
    final hidden = visibleText.isEmpty && !_previous;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              '${widget.name} · ${widget.surah}:$ayah',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: hidden ? RecallCover.gold : palette.accent,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 22),
          if (_previous && previousText != null) ...[
            Text(
              'Previous ayah · ${widget.surah}:${ayah - 1}',
              style: TextStyle(color: palette.surfaceMuted),
              textAlign: TextAlign.center,
            ),
            Text(
              previousText,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: QuranArabicStyle.ayah(
                script: widget.script,
                fontSize: widget.fontSize,
                color: palette.surfaceText,
                sizeBoost: 4,
              ),
            ),
          ] else if (hidden) ...[
            Center(
              child: CustomPaint(
                painter: _Rosette(RecallCover.gold),
                child: Padding(
                  padding: const EdgeInsets.all(30),
                  child: Icon(
                    Icons.visibility_off_outlined,
                    size: 26,
                    color: RecallCover.gold,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Recite from memory',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: RecallCover.ivory,
              ),
            ),
          ] else ...[
            if (!_revealed)
              Text(
                'Hint · $_words of ${ends.length} words',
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
                  sizeBoost: 7,
                  height: 2,
                ),
              ),
            ),
            if (_revealed) CompareAction(verse: (widget.surah, ayah)),
          ],
        ],
      ),
    );
    final card = hidden
        ? RecallCover(child: content)
        : GlassPanel(child: content);
    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_revealed || _words > 0)
          TextButton(
            onPressed: () {
              setState(() {
                _revealed = false;
                _words = 0;
              });
              if (_scroll.hasClients) _scroll.jumpTo(0);
            },
            child: const Text('Hide ayah'),
          ),
        if (_revealed) ...[
          FilledButton(
            onPressed: () => _assess(false),
            child: const Text('Remembered', textAlign: TextAlign.center),
          ),
          const SizedBox(height: 6),
          FilledButton.tonal(
            onPressed: () => _assess(true),
            child: const Text('Again'),
          ),
        ] else ...[
          FilledButton(
            onPressed: () {
              setState(() {
                _previous = false;
                _revealed = true;
              });
              if (_scroll.hasClients) _scroll.jumpTo(0);
            },
            child: const Text('Reveal ayah'),
          ),
          if (previousText != null && _words == 0)
            TextButton(
              onPressed: () {
                setState(() => _previous = !_previous);
                if (_scroll.hasClients) _scroll.jumpTo(0);
              },
              child: Text(
                _previous ? 'Hide previous ayah' : 'Previous ayah',
                textAlign: TextAlign.center,
              ),
            ),
          if (_words < ends.length - 1) ...[
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => _hint(ends.length),
              child: Text(_words == 0 ? 'First word' : 'Next word'),
            ),
          ],
        ],
      ],
    );
    final progress = Column(
      children: [
        Text(
          '${_index + 1} of ${widget.ayahs.length}',
          style: TextStyle(fontWeight: FontWeight.w600, color: palette.text),
        ),
        const SizedBox(height: 10),
        LinearProgressIndicator(
          value: _index / widget.ayahs.length,
          semanticsLabel: 'Ayahs reviewed',
          borderRadius: BorderRadius.circular(12),
          backgroundColor: palette.border,
        ),
        const SizedBox(height: 18),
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
                  Expanded(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      child: Column(children: [progress, card]),
                    ),
                  ),
                  const SizedBox(width: 18),
                  SizedBox(
                    width: 210,
                    child: SingleChildScrollView(
                      primary: false,
                      child: controls,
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
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      controller: _scroll,
                      child: card,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                controls,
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
            widget.reviewing ? 'Review' : 'Practice',
          ),
          body: _index == widget.ayahs.length
              ? _summary(context)
              : _practice(context),
        ),
      ),
    ),
  );
}

class _Rosette extends CustomPainter {
  const _Rosette(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color.withValues(alpha: .6)
      ..style = PaintingStyle.stroke;
    canvas.translate(size.width / 2, size.height / 2);
    final square = Rect.fromCenter(center: Offset.zero, width: 60, height: 60);
    for (var i = 0; i < 4; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(square, const Radius.circular(5)),
        stroke,
      );
      canvas.rotate(math.pi / 8);
    }
    canvas.drawCircle(Offset.zero, 24, stroke);
  }

  @override
  bool shouldRepaint(_Rosette old) => old.color != color;
}
