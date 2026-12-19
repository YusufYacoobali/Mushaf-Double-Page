import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../logic/quran_audio_controller.dart';
import '../models/quran_audio.dart';
import '../practice/recall_cover.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/audio_library.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/audio_preferences.dart';
import 'glass.dart';

part 'audio/audio_pickers.dart';
part 'audio/audio_player_panel.dart';
part 'audio/audio_saved.dart';
part 'audio/audio_recall.dart';

const _jade = AppPalette.evergreen;
const _gold = AppPalette.champagne;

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
  int? _repeatCount = 1;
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
          : 1;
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
                SizedBox(height: wide ? 12 : 16),
                _PlayerPanel(
                  controller: _controller,
                  selection: plan,
                  onRestore: (plan) => _edit(() => _apply(plan)),
                  onChooseReciter: _chooseReciter,
                ),
              ],
            );
            final heading = _Heading(
              title: 'Recitation',
              action: TextButton.icon(
                style: TextButton.styleFrom(
                  foregroundColor: p.accent,
                  backgroundColor: p.surfaceRaised,
                  textStyle: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.bookmarks_outlined, size: 18),
                label: const Text('Saved'),
                onPressed: _saved,
              ),
            );
            // Keep the two sides independently reachable when the transport
            // grows for a download, recovery, or pending edits.
            if (wide) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    heading,
                    const SizedBox(height: 8),
                    Flexible(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              child: source,
                            ),
                          ),
                          const SizedBox(width: 18),
                          Expanded(
                            child: SingleChildScrollView(
                              primary: false,
                              child: player,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  heading,
                  const SizedBox(height: 12),
                  source,
                  const SizedBox(height: 12),
                  player,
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
            borderRadius: BorderRadius.circular(18),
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
              const Divider(indent: 48, endIndent: 16),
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
                  const Divider(indent: 48, endIndent: 16),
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
        if (!playlist || canReset) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            children: [
              if (!playlist)
                TextButton.icon(
                  onPressed: () => _audioSheet<void>(
                    context,
                    _ListenRecall(plan: plan, controller: _controller),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: p.accent,
                    backgroundColor: p.accentSoft,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    minimumSize: const Size(48, 42),
                  ),
                  icon: const Icon(Icons.record_voice_over_outlined, size: 19),
                  label: const Text(
                    'Listen & recall',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              if (canReset)
                TextButton.icon(
                  onPressed: () => _edit(_currentPage),
                  style: TextButton.styleFrom(foregroundColor: p.surfaceText),
                  icon: const Icon(Icons.my_location_outlined, size: 18),
                  label: const Text('Use current page'),
                ),
            ],
          ),
        ],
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
      child: Container(
        constraints: const BoxConstraints(minHeight: 54),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Icon(icon, color: p.accent, size: 21),
            const SizedBox(width: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final stacked =
                      _sourceMode == AudioSourceMode.playlist ||
                      box.maxWidth <
                          MediaQuery.textScalerOf(context).scale(248);
                  final caption = Text(
                    label,
                    style: TextStyle(
                      color: p.surfaceMuted,
                      fontSize: stacked ? 13 : 14,
                      fontWeight: FontWeight.w500,
                      height: 1.35,
                    ),
                  );
                  final selection = Text(
                    value,
                    textAlign: stacked ? TextAlign.start : TextAlign.end,
                    style: TextStyle(
                      color: p.surfaceText,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [caption, const SizedBox(height: 3), selection],
                    );
                  }
                  return Row(
                    children: [
                      caption,
                      const SizedBox(width: 12),
                      Expanded(child: selection),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(width: 6),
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
        underline: true,
        labels: [
          _sourceMode == AudioSourceMode.playlist
              ? 'Whole queue'
              : _sourceMode == AudioSourceMode.surah
              ? 'Whole surah'
              : 'Whole passage',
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
                            ? _jade
                            : p.surfaceText,
                        backgroundColor: _repeatCount == count
                            ? _gold
                            : p.surfaceRaised,
                        side: BorderSide(
                          color: _repeatCount == count ? _gold : p.border,
                        ),
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        minimumSize: const Size(0, 44),
                      ),
                      child: Text(
                        count == null ? '∞' : '$count×',
                        semanticsLabel: count == null
                            ? 'Repeat continuously'
                            : count == 1
                            ? 'Play once'
                            : 'Repeat $count times',
                        style: TextStyle(
                          fontSize: count == null ? 22 : 16,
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
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppPalette.heading(24, color: p.surfaceText),
              ),
            ),
          ),
        ),
        ?action,
        const SizedBox(width: 2),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
          icon: Icon(Icons.close_rounded, size: 22, color: p.surfaceMuted),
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
    this.underline = false,
  });
  final bool underline;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> choose;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Material(
      color: underline ? Colors.transparent : p.surfaceRaised,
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
                      color: index == selected && !underline
                          ? (p.isDark ? const Color(0xff21695c) : _jade)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(19),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(19),
                        onTap: () => choose(index),
                        child: Container(
                          decoration: underline
                              ? BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      color: index == selected
                                          ? (p.isDark ? _gold : _jade)
                                          : p.surfaceMuted.withValues(
                                              alpha: .4,
                                            ),
                                      width: index == selected ? 3 : 1,
                                    ),
                                  ),
                                )
                              : null,
                          constraints: const BoxConstraints(minHeight: 42),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            vertical: 6,
                            horizontal: 4,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (underline &&
                                  MediaQuery.textScalerOf(context).scale(16) <=
                                      20) ...[
                                Icon(
                                  index == 0
                                      ? Icons.repeat_rounded
                                      : Icons.repeat_one_rounded,
                                  size: 18,
                                  color: index == selected
                                      ? (p.isDark ? _gold : _jade)
                                      : p.surfaceMuted,
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: index == selected
                                        ? (underline ? p.accent : Colors.white)
                                        : p.surfaceText,
                                    fontSize: 14,
                                    height: 1.3,
                                    fontWeight: index == selected
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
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
