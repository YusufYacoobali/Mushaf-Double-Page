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
                  RecallCover(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _title(current),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${current.reciter.name} · ${_repeatLabel(current)}',
                            style: const TextStyle(
                              color: Color(0xffe8eee9),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFFFFBF2),
                              foregroundColor: _jade,
                            ),
                            onPressed: _busy
                                ? null
                                : () => _write([current, ...plans]),
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: const Text(
                              'Save current setup',
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                Text(
                  plans.isEmpty
                      ? 'Save the reciter, passage and repeat settings for next time.'
                      : 'Tap a setup to load it without starting playback.',
                  style: TextStyle(color: p.surfaceText, height: 1.45),
                ),
                const SizedBox(height: 12),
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
                    color: p.surfaceRaised,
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
                                    Text(
                                      'Selected',
                                      style: TextStyle(
                                        color: p.accent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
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
                                      fontWeight: FontWeight.w700,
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
                            if (!AudioLibrary.same(plan, current))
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

  String _title(
    AudioPlaybackPlan plan, {
    bool expanded = false,
  }) => switch (plan.sourceMode) {
    AudioSourceMode.playlist
        when !expanded && plan.effectiveSurahs.length > 3 =>
      'Queue · ${_queueTitle(plan.effectiveSurahs)}',
    AudioSourceMode.playlist =>
      'Queue · ${plan.effectiveSurahs.map((s) => quranSurahs[s - 1].name).join(' → ')}',
    AudioSourceMode.surah => '${plan.surahInfo.name} · Full surah',
    AudioSourceMode.range => '${plan.surahInfo.name} · ${_rangeText(plan)}',
  };
}
