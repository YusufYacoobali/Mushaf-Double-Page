import 'dart:async';

import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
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
    required this.scope,
    required this.name,
    required this.prompts,
    required this.verses,
    required this.script,
    required this.fontSize,
    this.audio,
    this.mushaf,
  });

  final QuizScope scope;
  final List<int> prompts;
  final String name, script, fontSize;
  final Map<int, String> verses;
  final String? mushaf;
  final QuizAudio? audio;

  @override
  State<PracticeRound> createState() => _PracticeRoundState();
}

class _PracticeRoundState extends State<PracticeRound> {
  late List<int> _prompts = widget.prompts;
  final _missed = <int>[];
  int _index = 0;
  bool _revealed = false;
  bool _hidden = false;
  bool _left = false;

  int get _start => _prompts[_index];
  int get _last => _start + widget.scope.following;
  int get _surah => widget.scope.surah;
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
    unawaited(audio.play(_surah, _start));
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
      if (!remembered) _missed.add(_start);
      _index++;
      _revealed = false;
      _hidden = false;
    });
    _play();
  }

  void _retry() {
    setState(() {
      _prompts = [..._missed]..shuffle();
      _missed.clear();
      _index = 0;
    });
    _play();
  }

  Widget _progress(AppPalette p) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 2, 20, 6),
    child: Column(
      children: [
        Text(
          'Question ${_index + 1} of ${_prompts.length}${_revealed ? '  ·  $_surah:$_start–$_last' : ''}',
          textAlign: TextAlign.center,
          style: TextStyle(color: p.accent, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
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

  Widget _prompt(AppPalette p) {
    final following = widget.scope.following;
    final next = following == 1 ? 'the next ayah' : 'the next $following ayahs';
    final text = widget.verses[_start]!;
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
    final mushaf = widget.mushaf;
    final page = mushaf == null
        ? null
        : PageAyahIndex.pageOfAyah(_surah, _start, mushaf: mushaf);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
      itemCount: _last - _start + 1 + (page == null ? 0 : 1),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final n = _start + i;
        if (n > _last) {
          return TextButton.icon(
            onPressed: () => Navigator.pop(context, (_surah, _start, page!)),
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
                  i == 0 ? 'Starting ayah  ·  $_surah:$n' : '$_surah:$n',
                  style: TextStyle(
                    color: p.accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  widget.verses[n]!,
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

  Widget _actions() {
    if (!_revealed) {
      return FilledButton.icon(
        onPressed: (_audio?.completed ?? true) ? _reveal : null,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Reveal ayahs', textAlign: TextAlign.center),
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
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return PopScope<(int, int, int)>(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _left = true;
          unawaited(_audio?.stop());
        }
      },
      child: AdaptiveSurface(
        maxWidth: 840,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            _complete ? 'Round complete' : widget.name,
          ),
          body: _complete
              ? _summary()
              : ListenableBuilder(
                  listenable: _audio ?? const AlwaysStoppedAnimation(null),
                  builder: (context, _) => Column(
                    children: [
                      _progress(p),
                      Expanded(child: _revealed ? _answer(p) : _prompt(p)),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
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
        ),
      ),
    );
  }
}
