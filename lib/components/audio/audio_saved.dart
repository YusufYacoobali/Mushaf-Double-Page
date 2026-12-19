part of '../audio_modal.dart';

class _SavedAudio extends StatefulWidget {
  const _SavedAudio({required this.selection});
  final AudioPlaybackPlan selection;
  @override
  State<_SavedAudio> createState() => _SavedAudioState();
}

class _SavedAudioState extends State<_SavedAudio> {
  List<AudioPlaybackPlan>? _entries;
  List<AudioPlaybackPlan>? _undo;
  final _expanded = <AudioPlaybackPlan>{};
  bool _busy = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final plans = await AudioLibrary.load();
      if (mounted) {
        setState(() {
          _entries = plans;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not open saved recitations. Retry');
      }
    }
  }

  Future<void> _write(
    List<AudioPlaybackPlan> next, {
    bool removing = false,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    final ok = await AudioLibrary.save(next).catchError((_) => false);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok) {
        _error = null;
        _undo = removing ? _entries : null;
        _entries = next;
      } else {
        _error = 'Could not save your changes. Try again.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final plans = _entries;
    final current = widget.selection;
    final saved =
        plans?.any((value) => AudioLibrary.same(value, current)) ?? false;
    return _Picker(
      title: 'Saved recitations',
      compact: true,
      footer: _undo == null && _error == null || plans == null
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_error != null)
                  Text(_error!, style: TextStyle(color: p.surfaceText)),
                if (_undo case final undo?)
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _write(undo),
                    icon: const Icon(Icons.undo_rounded),
                    label: const Text('Undo removal'),
                  ),
              ],
            ),
      child: plans == null
          ? Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : TextButton(onPressed: _load, child: Text(_error!)),
            )
          : ListView(
              shrinkWrap: true,
              children: [
                if (!saved) ...[
                  _saveCard(current, plans),
                  const SizedBox(height: 14),
                ],
                if (!saved || plans.length > 1) ...[
                  Text(
                    plans.isEmpty
                        ? 'Saved setups stay on this device.'
                        : 'Load a setup without starting playback.',
                    textAlign: plans.isEmpty
                        ? TextAlign.center
                        : TextAlign.start,
                    style: TextStyle(color: p.surfaceMuted, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                ],
                for (final plan in plans) ...[
                  Material(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(
                        color: AudioLibrary.same(plan, current)
                            ? p.accent
                            : p.border,
                      ),
                    ),
                    color: AudioLibrary.same(plan, current)
                        ? p.accentSoft
                        : p.surfaceRaised,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _busy ? null : () => Navigator.pop(context, plan),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (AudioLibrary.same(plan, current))
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.check_circle_outline_rounded,
                                            size: 17,
                                            color: p.accent,
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Selected',
                                              style: TextStyle(
                                                color: p.accent,
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  Text(
                                    _title(
                                      plan,
                                      expanded: _expanded.contains(plan),
                                    ),
                                    style: TextStyle(
                                      color: p.surfaceText,
                                      fontSize: 16,
                                      height: 1.35,
                                      fontWeight: FontWeight.w600,
                                      fontVariations: const [
                                        FontVariation('wght', 600),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${plan.reciter.name} · ${_repeatLabel(plan)}',
                                    style: TextStyle(
                                      color: p.surfaceMuted,
                                      height: 1.4,
                                      fontSize: 13,
                                    ),
                                  ),
                                  if (plan.sourceMode ==
                                          AudioSourceMode.playlist &&
                                      plan.effectiveSurahs.length > 3)
                                    TextButton(
                                      onPressed: () => setState(() {
                                        if (!_expanded.remove(plan)) {
                                          _expanded.add(plan);
                                        }
                                      }),
                                      child: Text(
                                        _expanded.contains(plan)
                                            ? 'Hide order'
                                            : 'Show all ${plan.effectiveSurahs.length} surahs',
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (!AudioLibrary.same(plan, current) &&
                                MediaQuery.sizeOf(context).width >=
                                    MediaQuery.textScalerOf(context).scale(440))
                              IconButton(
                                tooltip: 'Load ${_title(plan)}',
                                icon: Icon(
                                  Icons.arrow_forward_rounded,
                                  color: p.accent,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => Navigator.pop(context, plan),
                              ),
                            IconButton(
                              tooltip: 'Remove ${_title(plan)}',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: p.surfaceMuted,
                              ),
                              onPressed: _busy
                                  ? null
                                  : () => _write(
                                      [...plans]..remove(plan),
                                      removing: true,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ),
    );
  }

  Widget _saveCard(AudioPlaybackPlan current, List<AudioPlaybackPlan> plans) {
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _title(current),
          style: const TextStyle(
            color: _cream,
            fontSize: 18,
            fontWeight: FontWeight.w600,
            fontVariations: [FontVariation('wght', 600)],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '${current.reciter.name} · ${_repeatLabel(current)}',
          style: const TextStyle(color: _pale, fontSize: 14),
        ),
      ],
    );
    final save = FilledButton.icon(
      style: _playStyle(),
      onPressed: _busy ? null : () => _write([current, ...plans]),
      icon: const Icon(Icons.bookmark_add_outlined),
      label: const Text('Save current setup', textAlign: TextAlign.center),
    );
    return RecallCover(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= MediaQuery.textScalerOf(context).scale(584)) {
              return Row(
                children: [
                  Expanded(flex: 3, child: details),
                  const SizedBox(width: 16),
                  Expanded(flex: 2, child: save),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [details, const SizedBox(height: 16), save],
            );
          },
        ),
      ),
    );
  }

  String _title(
    AudioPlaybackPlan plan, {
    bool expanded = false,
  }) => switch (plan.sourceMode) {
    AudioSourceMode.playlist
        when !expanded && plan.effectiveSurahs.length > 3 =>
      'Queue · ${_queueTitle(plan.effectiveSurahs)}',
    AudioSourceMode.playlist =>
      'Queue · ${plan.effectiveSurahs.map((s) => quranSurahs[s - 1].name).join(' →\u00a0')}',
    AudioSourceMode.surah => '${plan.surahInfo.name} · Full surah',
    AudioSourceMode.range => '${plan.surahInfo.name} · ${_rangeText(plan)}',
  };
}
