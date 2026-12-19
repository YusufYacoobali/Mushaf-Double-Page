import 'dart:async';

import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/page_ayah_index.dart';
import '../utils/quran_arabic_style.dart';
import 'quiz.dart';
import 'quiz_audio.dart';
import 'recall_cover.dart';

/// A single shuffled round. Neither rotation nor a rebuild chooses new prompts.
class PracticeRound extends StatefulWidget {
  const PracticeRound({
    super.key,
    required this.surahName,
    required this.prompts,
    required this.verses,
    required this.script,
    required this.fontSize,
    required this.mushaf,
    this.audio,
    this.scansAvailable = true,
  });

  final String Function(int) surahName;
  final List<QuizPrompt> prompts;
  final String script, fontSize;
  final Map<int, Map<int, String>> verses;
  final String mushaf;
  final bool scansAvailable;
  final QuizAudio? audio;

  @override
  State<PracticeRound> createState() => _PracticeRoundState();
}

class _PracticeRoundState extends State<PracticeRound> {
  late List<QuizPrompt> _prompts = widget.prompts;
  final _missed = <QuizPrompt>[];
  int _index = 0;
  bool _revealed = false;
  bool _hidden = false;
  bool _left = false;

  QuizPrompt get _current => _prompts[_index];
  bool get _complete => _index == _prompts.length;
  QuizAudio? get _audio => widget.audio;

  @override
  void initState() {
    super.initState();
    if (_audio != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    }
  }

  @override
  void dispose() {
    _audio?.dispose();
    super.dispose();
  }

  void _play() {
    final audio = _audio;
    if (!mounted ||
        _left ||
        audio == null ||
        _complete ||
        _revealed ||
        audio.isPlaying ||
        audio.isLoading) {
      return;
    }
    unawaited(audio.play(_current.surah, _current.start));
  }

  void _reveal() {
    if (_complete || _revealed || (_audio != null && !_audio!.completed)) {
      return;
    }
    setState(() => _revealed = true);
    unawaited(_audio?.stop());
  }

  void _mark(bool remembered) {
    if (!_revealed || _complete) return;
    setState(() {
      if (!remembered) _missed.add(_current);
      _index++;
      _revealed = false;
      _hidden = false;
    });
    _play();
  }

  void _retry() {
    if (!_complete || _missed.isEmpty) return;
    setState(() {
      _prompts = [..._missed]..shuffle();
      _missed.clear();
      _index = 0;
    });
    _play();
  }

  String get _progressLabel {
    final count = 'Question ${_index + 1} of ${_prompts.length}';
    if (!_revealed) return count;
    return '$count  ·  ${_current.surah}:${_current.start}–${_current.last}';
  }

  Widget _progress(AppPalette p, {required bool compact}) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
    child: Column(
      children: [
        if (!compact) ...[
          Text(
            _progressLabel,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.accent, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
        ],
        LinearProgressIndicator(
          borderRadius: BorderRadius.circular(8),
          backgroundColor: p.accentSoft,
          color: p.accent,
          value: (_index + 1) / _prompts.length,
        ),
      ],
    ),
  );

  Widget _cover() {
    final audio = _audio;
    final ready = audio == null || audio.completed;
    final status = ready
        ? 'Your turn'
        : audio.error ??
              (audio.isPlaying ? 'Listen carefully' : 'Loading recitation…');
    return RecallCover(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              ready
                  ? Icons.record_voice_over_outlined
                  : Icons.headphones_rounded,
              size: 44,
              color: RecallCover.gold,
            ),
            const SizedBox(height: 16),
            Semantics(
              liveRegion: true,
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (audio?.error != null) ...[
              const SizedBox(height: 16),
              Center(
                child: OutlinedButton.icon(
                  onPressed: _play,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: RecallCover.gold,
                    side: const BorderSide(color: RecallCover.gold),
                  ),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  TextStyle _style(AppPalette p, {double boost = 4}) => QuranArabicStyle.ayah(
    script: widget.script,
    fontSize: widget.fontSize,
    color: p.surfaceText,
    sizeBoost: boost,
  );

  // Indo-Pak numbering includes a second marker inside Al-Fatiha 1:7.
  // Remove only number glyphs and their controls in Look. Preserve all words,
  // diacritics and stop signs, and always reveal the untouched source.
  static final _numberMarks = RegExp(r'[\u06DD\u08E2\u202E\u0660-\u0669]');

  Widget _prompt(AppPalette p) {
    final following = _current.following;
    final next = following == 1 ? 'the next ayah' : 'the next $following ayahs';
    final source = widget.verses[_current.surah]![_current.start]!;
    final text = widget.script == 'indopak'
        ? source.replaceAll(_numberMarks, '').trimRight()
        : source;
    final cue = _audio != null || _hidden
        ? _cover()
        : GlassPanel(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Center(
                child: Text(
                  text,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: _style(p, boost: text.length < 100 ? 12 : 5),
                ),
              ),
            ),
          );
    final instructions = Column(
      children: [
        Text(
          'Recite this ayah and $next from memory.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: p.text,
            fontSize: 17,
            height: 1.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (_audio == null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(() => _hidden = !_hidden),
            icon: Icon(
              _hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
            label: Text(_hidden ? 'Show prompt' : 'Hide prompt'),
          ),
        ],
      ],
    );
    return _centered(
      (wide) => wide
          ? Row(
              children: [
                Expanded(flex: 3, child: cue),
                const SizedBox(width: 26),
                Expanded(flex: 2, child: instructions),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [cue, const SizedBox(height: 24), instructions],
            ),
    );
  }

  Widget _centered(Widget Function(bool wide) child) => LayoutBuilder(
    builder: (context, bounds) => SingleChildScrollView(
      key: ValueKey((_index, _hidden)),
      padding: const EdgeInsets.all(18),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: (bounds.maxHeight - 36).clamp(0, double.infinity),
        ),
        child: Center(
          child: child(
            bounds.maxWidth >= MediaQuery.textScalerOf(context).scale(640),
          ),
        ),
      ),
    ),
  );

  Widget _answer(AppPalette p) {
    // Capture this question for lazy rows, including the context link.
    final prompt = _current;
    final surah = prompt.surah;
    final page = widget.scansAvailable
        ? PageAyahIndex.pageOfAyah(surah, prompt.start, mushaf: widget.mushaf)
        : null;
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      itemCount: prompt.following + 1 + (page == null ? 0 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final n = prompt.start + i;
        if (n > prompt.last) {
          return TextButton.icon(
            onPressed: () =>
                Navigator.pop(context, (surah, prompt.start, page!)),
            icon: const Icon(Icons.menu_book_rounded),
            label: const Text('Read in context'),
          );
        }
        return GlassPanel(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  i == 0 ? 'Starting ayah  ·  $surah:$n' : '$surah:$n',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  widget.verses[surah]![n]!,
                  textDirection: TextDirection.rtl,
                  style: _style(p),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _hint() async {
    if (_complete ||
        _revealed ||
        _left ||
        ModalRoute.isCurrentOf(context) != true ||
        !(_audio?.completed ?? true)) {
      return;
    }

    final prompt = _current;
    final juz = prompt.juzNumber(
      madani: MushafEdition.of(widget.mushaf).isMadani,
    );
    final surah = widget.surahName(prompt.surah);
    final p = AppPalette.of(context);
    // The hint lasts only as long as the sheet. Do not put the next words in
    // the widget (or accessibility) tree until the learner asks for them.
    var more = false;
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.style(context),
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 500),
      builder: (_) => StatefulBuilder(
        builder: (ctx, update) => GlassSheet(
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lightbulb_outline_rounded, color: p.accent),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            'Juz $juz · $surah',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: p.surfaceText,
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close hint',
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (!more)
                    OutlinedButton(
                      onPressed: () => update(() => more = true),
                      child: const Text(
                        'Start of next ayah',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    _nextHint(p, prompt),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _nextHint(AppPalette p, QuizPrompt prompt) {
    final verse = widget.verses[prompt.surah]![prompt.start + 1]!;
    final opening = prompt.openingWords(verse);
    return Semantics(
      liveRegion: true,
      child: opening == null
          ? const Text(
              'The next ayah is one word.',
              textAlign: TextAlign.center,
            )
          : Column(
              children: [
                Text(
                  'The next ayah begins',
                  style: TextStyle(color: p.surfaceMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  opening,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: _style(p, boost: 10),
                ),
              ],
            ),
    );
  }

  Widget _actions() {
    if (!_revealed) {
      final ready = _audio?.completed ?? true;
      final large = MediaQuery.textScalerOf(context).scale(16) > 22;
      return Row(
        children: [
          Expanded(
            flex: 2,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(48, 50),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: ready ? _hint : null,
              icon: large ? null : const Icon(Icons.lightbulb_outline_rounded),
              label: const Text('Hint', textAlign: TextAlign.center),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: ready ? _reveal : null,
              icon: large ? null : const Icon(Icons.fact_check_outlined),
              label: const Text('Reveal ayahs', textAlign: TextAlign.center),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(48, 50),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => _mark(false),
            child: const Text('Try later', textAlign: TextAlign.center),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => _mark(true),
            child: const Text('Got it', textAlign: TextAlign.center),
          ),
        ),
      ],
    );
  }

  Widget _summary() {
    final count = _prompts.length;
    final misses = _missed.length;
    return _centered((wide) {
      final score = RecallCover(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(
                Icons.check_circle_outline_rounded,
                size: 36,
                color: RecallCover.gold,
              ),
              const SizedBox(height: 12),
              Text(
                '${count - misses} of $count',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Text('Remembered', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
      final buttons = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (misses > 0) ...[
            FilledButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.replay_rounded),
              label: Text(
                'Retry $misses ${misses == 1 ? 'question' : 'questions'}',
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Finish'),
            ),
          ] else
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Finish'),
            ),
        ],
      );
      return wide
          ? Row(
              children: [
                Expanded(child: score),
                const SizedBox(width: 24),
                Expanded(child: buttons),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [score, const SizedBox(height: 22), buttons],
            );
    });
  }

  @override
  Widget build(BuildContext context) => PopScope<(int, int, int)>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop) {
        _left = true;
        unawaited(_audio?.stop());
      }
    },
    child: AdaptiveSurface(maxWidth: 840, child: Builder(builder: _scaffold)),
  );

  Widget _scaffold(BuildContext context) {
    final p = AppPalette.of(context);
    // A two-line progress label can otherwise leave almost no room for an
    // answer on a short landscape screen with large accessibility text.
    final height = MediaQuery.sizeOf(context).height;
    final compact =
        height < 360 ||
        (height < 500 && MediaQuery.textScalerOf(context).scale(14) > 20);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        _complete
            ? 'Round complete'
            : _revealed
            ? widget.surahName(_current.surah)
            : 'Memorisation',
        subtitle: compact && !_complete ? _progressLabel : null,
      ),
      body: _complete
          ? _summary()
          : ListenableBuilder(
              listenable: _audio ?? const AlwaysStoppedAnimation(null),
              builder: (context, _) => Column(
                children: [
                  _progress(p, compact: compact),
                  Expanded(child: _revealed ? _answer(p) : _prompt(p)),
                  Padding(
                    padding: compact
                        ? const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          )
                        : const EdgeInsets.fromLTRB(16, 8, 16, 14),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 500),
                      child: SizedBox(
                        width: double.infinity,
                        child: _actions(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
