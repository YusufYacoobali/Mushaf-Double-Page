import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../logic/quran_audio_controller.dart';
import '../models/quran_audio.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/audio_library.dart';
import '../utils/audio_preferences.dart';
import 'glass.dart';

part 'audio/audio_pickers.dart';
part 'audio/audio_player_panel.dart';
part 'audio/audio_saved.dart';

const _jade = Color(0xff18453e);
const _gold = Color(0xffefd398);

Future<T?> _audioSheet<T>(BuildContext context, Widget child) =>
    showModalBottomSheet<T>(
      context: context,
      sheetAnimationStyle: AppMotion.style(context),
      constraints: const BoxConstraints(maxWidth: 820),
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => child,
    );

class AudioModal extends StatefulWidget {
  const AudioModal({
    super.key,
    required this.initialSurah,
    this.initialFromAyah,
    this.initialToAyah,
    this.controller,
  });

  final int initialSurah;
  final int? initialFromAyah;
  final int? initialToAyah;
  final QuranAudioController? controller;

  static void show(
    BuildContext context, {
    required int initialSurah,
    int? initialFromAyah,
    int? initialToAyah,
  }) {
    _audioSheet<void>(
      context,
      AudioModal(
        initialSurah: initialSurah,
        initialFromAyah: initialFromAyah,
        initialToAyah: initialToAyah,
      ),
    );
  }

  @override
  State<AudioModal> createState() => _AudioModalState();
}

class _AudioModalState extends State<AudioModal> {
  static const _counts = [1, 3, 5, 10, null];

  Reciter _reciter = quranReciters.first;
  late int _surah;
  int _fromAyah = 1;
  int _toAyah = 7;
  int? _repeatCount = 10;
  AudioRepeatMode _repeatMode = AudioRepeatMode.range;
  AudioSourceMode _sourceMode = AudioSourceMode.range;
  List<int> _queue = [];
  bool _ready = false;

  QuranAudioController get _controller =>
      widget.controller ?? QuranAudioController.instance;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  void _currentPage() {
    _surah = widget.initialSurah.clamp(1, 114);
    final count = quranAyahCounts[_surah - 1];
    _fromAyah = (widget.initialFromAyah ?? 1).clamp(1, count);
    _toAyah = (widget.initialToAyah ?? 7).clamp(_fromAyah, count);
    _sourceMode = AudioSourceMode.range;
  }

  Future<void> _restore() async {
    AudioPreferencesData? saved;
    try {
      saved = await AudioPreferences.load();
    } catch (_) {
      // A damaged local preference must not block playback.
    }
    if (!mounted) return;
    _currentPage();
    if (saved != null) {
      final id = saved.reciterId;
      _reciter =
          quranReciters.where((r) => r.id == id).firstOrNull ??
          quranReciters.first;
      _repeatCount = _counts.contains(saved.repeatCount)
          ? saved.repeatCount
          : 10;
      _repeatMode = saved.repeatMode;
      _queue = saved.surahQueue;
      if (saved.surah == _surah && widget.initialFromAyah == null) {
        final count = quranAyahCounts[_surah - 1];
        _fromAyah = saved.fromAyah.clamp(1, count);
        _toAyah = saved.toAyah.clamp(_fromAyah, count);
        if (saved.sourceMode != AudioSourceMode.playlist || _queue.isNotEmpty) {
          _sourceMode = saved.sourceMode;
        }
      }
    }
    final active = _controller.plan;
    if (active != null &&
        (_controller.hasActivePlayback || _controller.preparing)) {
      _apply(active);
    }
    setState(() => _ready = true);
  }

  void _apply(AudioPlaybackPlan selection) {
    _reciter = selection.reciter;
    _surah = selection.surah;
    _fromAyah = selection.fromAyah;
    _toAyah = selection.toAyah;
    _sourceMode = selection.sourceMode;
    _repeatCount = selection.repeatCount;
    _repeatMode = selection.repeatMode;
    if (_sourceMode == AudioSourceMode.playlist) {
      _queue = selection.effectiveSurahs;
    }
  }

  void _edit(VoidCallback change) {
    setState(change);
    AudioPreferences.save(
      AudioPreferencesData(
        reciterId: _reciter.id,
        surah: _surah,
        fromAyah: _fromAyah,
        toAyah: _toAyah,
        repeatCount: _repeatCount,
        repeatMode: _repeatMode,
        sourceMode: _sourceMode,
        surahQueue: _queue,
      ),
    ).ignore();
  }

  AudioPlaybackPlan get _plan => AudioPlaybackPlan(
    reciter: _reciter,
    surah: _surah,
    fromAyah: _fromAyah,
    toAyah: _toAyah,
    repeatCount: _repeatCount,
    repeatMode: _repeatMode,
    sourceMode: _sourceMode,
    surahQueue: List.unmodifiable(_queue),
  );

  Future<void> _chooseReciter() async {
    final value = await _audioSheet<Reciter>(
      context,
      _Reciters(selected: _reciter),
    );
    if (mounted && value != null) _edit(() => _reciter = value);
  }

  Future<void> _chooseSurah() async {
    final value = await _audioSheet<int>(context, _Surahs(selected: _surah));
    if (!mounted || value == null || value == _surah) return;
    _edit(() {
      _surah = value;
      _fromAyah = 1;
      _toAyah = math.min(7, quranAyahCounts[value - 1]);
    });
  }

  Future<void> _chooseQueue() async {
    final value = await _audioSheet<List<int>>(
      context,
      _QueuePicker(initial: _queue.isEmpty ? [_surah] : _queue),
    );
    if (!mounted || value == null) return;
    _edit(() {
      _queue = value;
      _sourceMode = AudioSourceMode.playlist;
    });
  }

  Future<void> _chooseRange() async {
    final value = await _audioSheet<(int, int)>(
      context,
      _RangePicker(plan: _plan),
    );
    if (!mounted || value == null) return;
    _edit(() {
      _fromAyah = value.$1;
      _toAyah = value.$2;
    });
  }

  Future<void> _saved() async {
    final value = await _audioSheet<AudioPlaybackPlan>(
      context,
      _SavedAudio(selection: _plan),
    );
    if (mounted && value != null) _edit(() => _apply(value));
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (!_ready) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return GlassSheet(
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 580;
            final plan = _plan;
            final source = _source(p, plan);
            final player = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _repeat(p),
                const SizedBox(height: 12),
                _PlayerPanel(
                  controller: _controller,
                  selection: plan,
                  onRestore: (plan) => _edit(() => _apply(plan)),
                ),
              ],
            );
            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                wide ? 20 : 16,
                6,
                wide ? 20 : 16,
                14,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Heading(
                    title: 'Recitation',
                    action: TextButton.icon(
                      icon: const Icon(Icons.bookmarks_outlined, size: 18),
                      label: const Text('Saved'),
                      onPressed: _saved,
                    ),
                  ),
                  const SizedBox(height: 6),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: source),
                        const SizedBox(width: 20),
                        Expanded(child: player),
                      ],
                    )
                  else ...[
                    source,
                    const SizedBox(height: 16),
                    player,
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _source(AppPalette p, AudioPlaybackPlan plan) {
    final range = _sourceMode == AudioSourceMode.range;
    final playlist = _sourceMode == AudioSourceMode.playlist;
    final canReset =
        widget.initialFromAyah != null &&
        (!range ||
            widget.initialSurah != _surah ||
            widget.initialFromAyah != _fromAyah ||
            widget.initialToAyah != _toAyah);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Options(
          labels: const ['Ayahs', 'Surah', 'Queue'],
          selected: _sourceMode.index,
          choose: (index) {
            final mode = AudioSourceMode.values[index];
            if (mode == AudioSourceMode.playlist) {
              _chooseQueue();
            } else {
              _edit(() => _sourceMode = mode);
            }
          },
        ),
        const SizedBox(height: 12),
        Material(
          color: p.surfaceRaised,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: p.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _row(
                p,
                Icons.mic_none_rounded,
                'Reciter',
                _reciter.name,
                _chooseReciter,
              ),
              const Divider(indent: 50),
              if (playlist)
                _row(
                  p,
                  Icons.queue_music_rounded,
                  'Listening queue',
                  _queueTitle(_queue),
                  _chooseQueue,
                )
              else ...[
                _row(
                  p,
                  Icons.menu_book_rounded,
                  range ? 'Surah' : 'Full surah',
                  '$_surah. ${plan.surahInfo.name}',
                  _chooseSurah,
                ),
                if (range) ...[
                  const Divider(indent: 50),
                  _row(
                    p,
                    Icons.format_list_numbered_rounded,
                    'Ayah range',
                    _rangeText(plan),
                    _chooseRange,
                  ),
                ],
              ],
            ],
          ),
        ),
        if (canReset)
          TextButton.icon(
            onPressed: () => _edit(_currentPage),
            icon: const Icon(Icons.my_location_outlined, size: 17),
            label: const Text('Use current page'),
          ),
      ],
    );
  }

  Widget _row(
    AppPalette p,
    IconData icon,
    String label,
    String value,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: p.accent, size: 21),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: p.surfaceText,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: p.surfaceMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _repeat(AppPalette p) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Options(
        labels: [
          _sourceMode == AudioSourceMode.playlist
              ? 'Repeat queue'
              : _sourceMode == AudioSourceMode.surah
              ? 'Repeat surah'
              : 'Repeat range',
          'Each ayah',
        ],
        selected: _repeatMode.index,
        choose: (index) =>
            _edit(() => _repeatMode = AudioRepeatMode.values[index]),
      ),
      const SizedBox(height: 8),
      LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(14);
          final columns = box.maxWidth < scale * 13 ? 3 : 5;
          final width = (box.maxWidth - 6 * (columns - 1)) / columns;
          return Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final count in _counts)
                SizedBox(
                  width: width,
                  child: Semantics(
                    selected: _repeatCount == count,
                    child: OutlinedButton(
                      onPressed: () => _edit(() => _repeatCount = count),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _repeatCount == count
                            ? p.onAccent
                            : p.surfaceText,
                        backgroundColor: _repeatCount == count
                            ? p.accent
                            : p.surfaceRaised,
                        side: BorderSide(
                          color: _repeatCount == count ? p.accent : p.border,
                        ),
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 42),
                      ),
                      child: Text(
                        count == null ? '∞' : '$count×',
                        semanticsLabel: count == null
                            ? 'Repeat continuously'
                            : count == 1
                            ? 'Play once'
                            : 'Repeat $count times',
                        style: TextStyle(
                          fontSize: count == null ? 21 : 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ],
  );
}

String _rangeText(AudioPlaybackPlan plan) =>
    plan.effectiveFromAyah == plan.effectiveToAyah
    ? 'Ayah ${plan.effectiveFromAyah}'
    : 'Ayahs ${plan.effectiveFromAyah}–${plan.effectiveToAyah}';

String _queueTitle(List<int> queue) => [
  for (final s in queue.take(2)) quranSurahs[s - 1].name,
  if (queue.length > 2) '+${queue.length - 2}',
].join(' · ');

class _Heading extends StatelessWidget {
  const _Heading({required this.title, this.action});
  final String title;
  final Widget? action;
  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      children: [
        const SizedBox(width: 4),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 21,
                color: p.surfaceText,
                letterSpacing: -.6,
              ),
            ),
          ),
        ),
        ?action,
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.close_rounded, size: 22),
        ),
      ],
    );
  }
}

class _Options extends StatelessWidget {
  const _Options({
    required this.labels,
    required this.selected,
    required this.choose,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> choose;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Material(
      color: p.accentSoft.withValues(alpha: .68),
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, label) in labels.indexed)
                Expanded(
                  child: Semantics(
                    selected: index == selected,
                    button: true,
                    child: Material(
                      color: index == selected ? _jade : Colors.transparent,
                      borderRadius: BorderRadius.circular(19),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(19),
                        onTap: () => choose(index),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 42),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 4,
                          ),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: index == selected
                                  ? Colors.white
                                  : p.surfaceText,
                              fontSize: 13,
                              fontWeight: index == selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
