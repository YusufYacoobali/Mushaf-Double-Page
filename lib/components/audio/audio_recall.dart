part of '../audio_modal.dart';

/// Each prompt is a finite, single-ayah listening plan. Waiting for the
/// controller's actual end of queue avoids guessing durations or pausing
/// between recordings (which can cut through an introduction or a repeat).
class _ListenRecall extends StatefulWidget {
  const _ListenRecall({required this.plan, required this.controller});
  final AudioPlaybackPlan plan;
  final QuranAudioController controller;

  @override
  State<_ListenRecall> createState() => _ListenRecallState();
}

typedef _Answer = ({String text, String script, String size});

class _ListenRecallState extends State<_ListenRecall> {
  late final _passage = [
    for (
      int i = widget.plan.effectiveFromAyah;
      i <= widget.plan.effectiveToAyah;
      i++
    )
      i,
  ];
  late List<int> _round = _passage;
  final _marked = <int>{};
  final _scroll = ScrollController();
  int _index = 0;
  int _count = 1;
  bool _finished = false;
  bool _reviewing = false;
  AudioPlaybackPlan? _attempt;
  Future<_Answer>? _answer;
  int? _answerSession;

  // A media-button replay reuses the plan. The previous answer must stay
  // hidden until the listener chooses to reveal it in the new session.
  bool get _revealed =>
      _answer != null && _answerSession == _audio.playbackSessionId;

  QuranAudioController get _audio => widget.controller;
  int get _ayah => _round[_index];
  // Every prompt creates a distinct plan. Media-button navigation replaces
  // the playback session but keeps this plan, including on Previous.
  bool get _owned => _attempt != null && identical(_audio.plan, _attempt);
  bool get _heard => _owned && _audio.phase == QuranPlaybackPhase.completed;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  AudioPlaybackPlan _selection(int first, int last, int repeats) =>
      AudioPlaybackPlan(
        reciter: widget.plan.reciter,
        surah: widget.plan.surah,
        fromAyah: first,
        toAyah: last,
        repeatCount: repeats,
        repeatMode: AudioRepeatMode.ayah,
        sourceMode: AudioSourceMode.range,
      );

  void _listen() {
    _answer = null;
    final plan = _selection(_ayah, _ayah, _count);
    setState(() => _attempt = plan);
    _audio.playPlan(plan);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() {
    if (!_heard || _finished) return;
    if (_index + 1 < _round.length) {
      _index++;
      _listen();
    } else {
      setState(() {
        _finished = true;
        _answer = null;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  void _review() {
    _reviewing = _marked.isNotEmpty;
    _round = _reviewing ? (_marked.toList()..sort()) : _passage;
    _marked.clear();
    _index = 0;
    _finished = false;
    _listen();
  }

  void _toggleAnswer({bool retry = false}) {
    if (!_heard || _finished) return;
    final future = !_revealed || retry ? _read(_ayah) : null;
    setState(() {
      _answer = future;
      _answerSession = _audio.playbackSessionId;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<_Answer> _read(int ayah) async {
    final prefs = await QuranArabicStyle.loadPrefs();
    final verses = await ArabicTextManager.getSurah(
      widget.plan.surah,
      source: prefs.script,
    );
    final text = verses[ayah];
    if (text == null || text.isEmpty) throw StateError('Missing ayah');
    return (text: text, script: prefs.script, size: prefs.fontSize);
  }

  @override
  Widget build(BuildContext context) => PopScope<void>(
    onPopInvokedWithResult: (didPop, _) {
      if (didPop && _owned && _audio.hasActivePlayback) _audio.stop();
    },
    child: AnimatedBuilder(
      animation: _audio,
      builder: (context, _) {
        final p = AppPalette.of(context);
        final active = _owned && _audio.hasActivePlayback;
        final heard = _heard && !_finished;
        final shown = heard && _revealed;
        final reference =
            '${widget.plan.surahInfo.name} · ${widget.plan.surah}:$_ayah';
        final hide = TextButton.icon(
          onPressed: _toggleAnswer,
          style: TextButton.styleFrom(foregroundColor: p.accent),
          icon: const Icon(Icons.visibility_off_outlined, size: 19),
          label: const Text('Hide ayah'),
        );
        final wide =
            MediaQuery.sizeOf(context).width >=
            MediaQuery.textScalerOf(context).scale(560);
        return _Picker(
          title: shown && wide ? reference : 'Listen & recall',
          action: shown && wide ? hide : null,
          compact: true,
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: _scroll,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (shown) ...[
                    if (!wide)
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              reference,
                              style: TextStyle(
                                color: p.surfaceText,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          hide,
                        ],
                      ),
                    _reveal(p),
                    const SizedBox(height: 12),
                    _controls(p, heard),
                  ] else if (active)
                    _card(active, heard)
                  else
                    LayoutBuilder(
                      builder: (context, box) {
                        final card = _card(active, heard);
                        final controls = _controls(p, heard);
                        return box.maxWidth >= 570
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(child: card),
                                  const SizedBox(width: 16),
                                  Expanded(child: controls),
                                ],
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  card,
                                  const SizedBox(height: 14),
                                  controls,
                                ],
                              );
                      },
                    ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _card(bool active, bool heard) {
    final plan = widget.plan;
    final complete = _finished && !active;
    final done = complete ? _round.length : _index;
    final title = complete
        ? (_reviewing ? 'Review complete' : 'Round complete')
        : heard
        ? 'Your turn'
        : active
        ? _audio.statusLabel
        : _attempt != null
        ? 'Ready to restart'
        : 'One ayah at a time';
    final detail = complete
        ? _marked.isEmpty
              ? 'No ayahs marked for review'
              : '${_marked.length} marked for review'
        : heard
        ? 'Recite from memory, then check the ayah.'
        : active
        ? '${plan.reciter.name}${_repeatProgress(_audio)}'
        : '${plan.reciter.name} · ${_rangeText(plan)}';
    final passage = !_reviewing
        ? _rangeText(plan)
        : _round.length == 1
        ? 'Ayah ${_round.first}'
        : '${_round.length} ayahs';
    final reference = complete
        ? '${plan.surahInfo.name} · $passage'
        : '${plan.surahInfo.name} · ${plan.surah}:$_ayah';
    final index = complete ? done : done + 1;
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(
              complete
                  ? Icons.done_all_rounded
                  : heard
                  ? Icons.record_voice_over_rounded
                  : Icons.headphones_rounded,
              color: _gold,
              size: 22,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                reference,
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w600,
                  fontSize: 14,
                  fontVariations: [FontVariation('wght', 600)],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Semantics(
          liveRegion: true,
          child: Text(title, style: AppPalette.heading(25, color: _cream)),
        ),
        const SizedBox(height: 4),
        Text(
          detail,
          style: const TextStyle(color: _pale, fontSize: 14, height: 1.4),
        ),
        if (_attempt != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: done / _round.length,
                  semanticsLabel: 'Ayahs practised',
                  semanticsValue: '$done of ${_round.length}',
                  backgroundColor: Colors.white24,
                  color: _gold,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$index of ${_round.length}',
                style: const TextStyle(
                  color: _pale,
                  fontSize: 13,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ],
      ],
    );
    final listening = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _audio.error ??
              (_audio.isIntroduction
                  ? 'The opening comes before the ayah.'
                  : 'When the audio stops, recite from memory.'),
          style: const TextStyle(color: _pale, fontSize: 14, height: 1.45),
        ),
        if (_audio.introductionNotice case final notice?)
          Text(notice, style: const TextStyle(color: _pale, fontSize: 14)),
        const SizedBox(height: 12),
        _Transport(_audio, navigation: false),
      ],
    );
    return RecallCover(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: !active
            ? info
            : LayoutBuilder(
                builder: (_, box) => box.maxWidth >= 540
                    ? Row(
                        children: [
                          Expanded(child: info),
                          const SizedBox(width: 30),
                          Expanded(child: listening),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [info, const SizedBox(height: 12), listening],
                      ),
              ),
      ),
    );
  }

  Widget _controls(AppPalette p, bool heard) {
    final marked = _marked.contains(_ayah);
    final last = _index == _round.length - 1;
    final copy = TextStyle(color: p.surfaceText, height: 1.5);
    final secondary = FilledButton.styleFrom(
      foregroundColor: p.surfaceText,
      backgroundColor: p.surfaceRaised,
      minimumSize: const Size(48, 48),
    );
    if (heard) {
      final next = FilledButton.icon(
        style: _revealed ? null : secondary,
        onPressed: _next,
        icon: Icon(last ? Icons.check_rounded : Icons.skip_next_rounded),
        label: Text(last ? 'Finish round' : 'Listen to next ayah'),
      );
      final actions = Wrap(
        alignment: WrapAlignment.spaceEvenly,
        children: [
          TextButton.icon(
            onPressed: _listen,
            style: TextButton.styleFrom(foregroundColor: p.surfaceText),
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Replay'),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: marked ? _cream : p.surfaceText,
              backgroundColor: marked ? _jade : null,
            ),
            onPressed: () => setState(() {
              if (marked) {
                _marked.remove(_ayah);
              } else {
                _marked.add(_ayah);
              }
            }),
            icon: Icon(
              marked ? Icons.flag_rounded : Icons.outlined_flag_rounded,
            ),
            label: Text(marked ? 'Marked' : 'Mark for review'),
          ),
        ],
      );
      return LayoutBuilder(
        builder: (context, box) {
          if (_revealed &&
              box.maxWidth >= MediaQuery.textScalerOf(context).scale(590)) {
            return Row(
              children: [
                Expanded(child: next),
                const SizedBox(width: 12),
                Expanded(child: actions),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_revealed) ...[
                FilledButton.icon(
                  onPressed: _toggleAnswer,
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Reveal ayah'),
                ),
                const SizedBox(height: 8),
              ],
              next,
              const SizedBox(height: 4),
              actions,
            ],
          );
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_finished) ...[
          Text(
            _marked.isEmpty
                ? (_reviewing
                      ? 'Original passage · ${_rangeText(widget.plan)}'
                      : 'Listen through or practise again.')
                : '${_marked.length == 1 ? 'Ayah' : 'Ayahs'} to revisit · ${_marked.take(8).join(', ')}${_marked.length > 8 ? ' +${_marked.length - 8}' : ''}',
            style: copy,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _review,
            icon: const Icon(Icons.replay_rounded),
            label: Text(
              _marked.isEmpty
                  ? 'Practise again'
                  : 'Review marked · ${_marked.length}',
            ),
          ),
          const SizedBox(height: 6),
          FilledButton(
            style: secondary,
            onPressed: () {
              final plan = _selection(_passage.first, _passage.last, 1);
              Navigator.pop(context);
              _audio.playPlan(plan);
            },
            child: const Text('Listen to whole passage'),
          ),
        ] else ...[
          Text(
            'Recite from memory after each ayah. Reveal the text to check your recitation.',
            style: copy,
          ),
          if (_audio.hasActivePlayback)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Starting practice replaces the current audio.',
                style: copy.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          const SizedBox(height: 12),
          _Options(
            labels: const ['Listen once', '3 times'],
            selected: _count == 1 ? 0 : 1,
            choose: (i) => setState(() => _count = i == 0 ? 1 : 3),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: _listen,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(_attempt == null ? 'Start practice' : 'Listen again'),
          ),
        ],
      ],
    );
  }

  Widget _reveal(AppPalette p) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    decoration: BoxDecoration(
      color: p.surfaceRaised,
      borderRadius: BorderRadius.circular(20),
    ),
    child: FutureBuilder<_Answer>(
      future: _answer,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final answer = snapshot.data;
        if (answer == null) {
          return TextButton(
            onPressed: () => _toggleAnswer(retry: true),
            child: const Text('Couldn’t open the ayah. Try again'),
          );
        }
        return Text(
          answer.text,
          textAlign: TextAlign.center,
          textDirection: TextDirection.rtl,
          style: QuranArabicStyle.ayah(
            script: answer.script,
            fontSize: answer.size,
            color: p.surfaceText,
            sizeBoost: 4,
          ),
        );
      },
    ),
  );
}
