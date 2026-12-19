import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import '../models/quran_audio.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'ayah_grid.dart';
import 'cue_drill.dart';
import 'practice_progress.dart';
import 'practice_round.dart';
import 'recall_cover.dart';

class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    required this.surah,
    required this.ayah,
    required this.mushaf,
    this.loadSurah = ArabicTextManager.getSurah,
  });

  final int surah;
  final int ayah;
  final String mushaf;
  final Future<Map<int, String>> Function(int, {required String source})
  loadSurah;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  late int _surah = widget.surah.clamp(1, quranAyahCounts.length);
  int get _count => quranAyahCounts[_surah - 1];
  late int _first = widget.ayah.clamp(1, _count);
  late int _last = (_first + 4).clamp(_first, _count);
  PracticeProgress? _progress;
  bool _opening = false;
  bool _unavailable = false;

  String _name(int surah) => surahNameFromNumber(surah, widget.mushaf);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final progress = await PracticeProgress.load();
      if (mounted) setState(() => _progress = progress);
    } catch (_) {
      if (mounted) setState(() => _unavailable = true);
    }
  }

  Future<bool> _save(PracticeProgress progress) async {
    try {
      if (await progress.save() && mounted) {
        setState(() => _progress = progress);
        return true;
      }
    } catch (_) {
      // Leave the same ayah open for retry if the device cannot save.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save practice. Please try again.'),
        ),
      );
    }
    return false;
  }

  Future<void> _start({
    PracticePassage? passage,
    int? reviewSurah,
    bool fromCue = false,
  }) async {
    if (_opening) return;
    final previous = _progress!.passage;
    if (!fromCue &&
        passage != null &&
        previous != null &&
        previous != passage &&
        previous.current != previous.first) {
      final replace = await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.style(context),
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: Text(
            _sameRange(passage, previous)
                ? 'Restart this passage?'
                : 'Start a new passage?',
          ),
          content: Text(
            'This replaces your place at ${_name(previous.surah)} '
            '${previous.surah}:${previous.current}. Your review list stays saved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Start'),
            ),
          ],
        ),
      );
      if (!mounted || replace != true) return;
    }

    setState(() => _opening = true);
    final surah = reviewSurah ?? passage!.surah;
    final ayahs = passage == null
        ? (_progress!.review[surah]!.toList()..sort())
        : [for (var i = passage.first; i <= passage.last; i++) i];
    try {
      final prefs = await QuranArabicStyle.loadPrefs();
      final verses = await widget.loadSurah(surah, source: prefs.script);
      if (ayahs.any((a) => verses[a]?.trim().isEmpty ?? true)) {
        throw StateError('Missing Arabic text');
      }
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (!fromCue && passage != null && previous != passage) {
        final saved = await _save(
          PracticeProgress(passage: passage, review: _progress!.review),
        );
        if (!mounted || !saved || ModalRoute.isCurrentOf(context) != true) {
          return;
        }
      }
      final cues = fromCue && passage != null
          ? continuationCues(
              first: passage.first,
              last: passage.last,
              verses: verses,
            )
          : null;
      if (cues != null && cues.isEmpty) return;
      final next = passage == null || fromCue
          ? null
          : followingPassage(passage);
      Navigator.of(context)
          .push<PracticeNext>(
            MaterialPageRoute(
              builder: (_) => PracticeRound(
                surah: surah,
                name: _name(surah),
                ayahs: cues?.keys.toList() ?? ayahs,
                cues: cues,
                initialIndex: passage == null || fromCue
                    ? 0
                    : passage.current - passage.first,
                verses: verses,
                script: prefs.script,
                fontSize: prefs.fontSize,
                reviewing: passage == null,
                following: next,
                reviewCount: () => _progress!.review[surah]?.length ?? 0,
                onAssess: (ayah, again, retrying) => _save(
                  _progress!.assess(
                    surah: surah,
                    ayah: ayah,
                    again: again,
                    reviewing: passage == null || fromCue || retrying,
                  ),
                ),
              ),
            ),
          )
          .then((intent) {
            if (!mounted) return;
            if (intent == PracticeNext.review) _start(reviewSurah: surah);
            if (intent == PracticeNext.advance && next != null) {
              _start(passage: next);
            }
          });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load the Arabic text. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Widget _picker(
    String label,
    int value,
    int min,
    int max,
    String Function(int) title,
    ValueChanged<int> onChanged,
  ) {
    final palette = AppPalette.of(context);
    return Material(
      color: palette.surfaceRaised,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          final choice = await showDialog<int>(
            context: context,
            animationStyle: AppMotion.style(context),
            builder: (ctx) => Dialog(
              clipBehavior: Clip.antiAlias,
              insetPadding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(switch (label) {
                            'From' => 'First ayah',
                            'Through' => 'Last ayah',
                            _ => label,
                          }, style: Theme.of(ctx).textTheme.titleMedium),
                        ),
                        CloseButton(onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: label != 'Surah' && max - min >= 7
                        ? AyahGrid(first: min, last: max, selected: value)
                        : NavigationListView(
                            key: ValueKey(MediaQuery.orientationOf(ctx)),
                            storageKey:
                                'practice-$label-${MediaQuery.orientationOf(ctx)}',
                            initialIndex: value - min,
                            itemCount: max - min + 1,
                            itemExtentBuilder: (context, width, i) =>
                                NavTile.extentFor(
                                  context,
                                  width,
                                  title(min + i),
                                ),
                            itemBuilder: (context, i) => NavTile(
                              number: min + i,
                              title: title(min + i),
                              selected: value == min + i,
                              onTap: () => Navigator.pop(ctx, min + i),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          );
          if (mounted && choice != null && choice != value) {
            setState(() => onChanged(choice));
          }
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title(value),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.expand_more_rounded, color: palette.accent),
            ],
          ),
        ),
      ),
    );
  }

  bool _sameRange(PracticePassage a, PracticePassage b) =>
      a.surah == b.surah && a.first == b.first && a.last == b.last;

  Widget _setup(PracticeProgress progress) {
    final palette = AppPalette.of(context);
    final current = progress.passage;
    final range = (surah: _surah, first: _first, current: _first, last: _last);
    final restarting =
        current != null &&
        _sameRange(current, range) &&
        current.current > current.first;
    final surahs = progress.review.keys.toList()..sort();
    final first = _picker('From', _first, 1, _count, (a) => 'Ayah $a', (value) {
      final length = _last - _first;
      _first = value;
      _last = (value + length).clamp(value, _count);
    });
    final last = _picker('Through', _last, _first, _count, (a) => 'Ayah $a', (
      value,
    ) {
      _last = value;
    });
    final remaining = current == null ? 0 : current.last - current.current + 1;
    final intro = RecallCover(
      onTap: current == null ? null : () => _start(passage: current),
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Icon(
                current == null
                    ? Icons.auto_stories_rounded
                    : Icons.play_circle_outline_rounded,
                size: 29,
                color: RecallCover.gold,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              current == null ? 'Choose a passage' : 'Resume practice',
              style: const TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w600,
                letterSpacing: -.6,
              ),
            ),
            const SizedBox(height: 6),
            if (current == null)
              const Text(
                'Recite each ayah, then reveal it to check your recall.',
              )
            else ...[
              Text(
                '${_name(current.surah)} · ${current.surah}:${current.current}',
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value:
                    (current.current - current.first) /
                    (current.last - current.first + 1),
                color: RecallCover.gold,
                backgroundColor: Colors.white24,
                borderRadius: BorderRadius.circular(6),
              ),
              const SizedBox(height: 6),
              Text(
                remaining == 1 ? '1 ayah left' : '$remaining ayahs left',
                style: const TextStyle(color: RecallCover.gold, fontSize: 13),
              ),
            ],
          ],
        ),
      ),
    );
    final form = GlassPanel(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _picker('Surah', _surah, 1, quranAyahCounts.length, _name, (value) {
              _surah = value;
              _first = 1;
              _last = 5.clamp(1, _count);
            }),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                if (constraints.maxWidth <
                    120 + MediaQuery.textScalerOf(context).scale(16) * 9.5) {
                  return Column(
                    children: [first, const SizedBox(height: 10), last],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: first),
                    const SizedBox(width: 10),
                    Expanded(child: last),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => _start(passage: range),
              child: Text(
                restarting ? 'Restart passage' : 'Start practice',
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
    final cue = GlassPanel(
      child: ListTile(
        enabled: _first < _last,
        leading: const GlassIcon(Icons.shuffle_rounded),
        title: const Text(
          'Continue from a cue',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          _first == _last
              ? 'Choose at least two ayahs.'
              : _last - _first == 1
              ? 'Read the first ayah. Recite the next.'
              : 'Recite what follows ${(_last - _first).clamp(1, 5)} shuffled prompts. Your place stays saved.',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _first == _last
            ? null
            : () => _start(passage: range, fromCue: true),
      ),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth < 630 ||
                MediaQuery.textScalerOf(context).scale(16) > 22) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro,
                  const SizedBox(height: 14),
                  form,
                  const SizedBox(height: 14),
                  cue,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [intro, const SizedBox(height: 12), cue],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(flex: 11, child: form),
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            'Review again',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: palette.text,
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (surahs.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              'Ayahs you mark “Again” will appear here on this device.',
            ),
          ),
        for (final s in surahs) ...[
          GlassPanel(
            child: ListTile(
              leading: const GlassIcon(Icons.replay_rounded),
              title: Text(_name(s)),
              subtitle: Text(
                progress.review[s]!.length == 1
                    ? 'Ayah ${progress.review[s]!.single}'
                    : '${progress.review[s]!.length} ayahs',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _start(reviewSurah: s),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 820,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(context, 'Memorisation'),
      body: _progress == null
          ? Center(
              child: _unavailable
                  ? TextButton(
                      onPressed: _load,
                      child: const Text('Retry loading practice'),
                    )
                  : const CircularProgressIndicator(),
            )
          : Stack(
              children: [
                AbsorbPointer(absorbing: _opening, child: _setup(_progress!)),
                if (_opening) const LinearProgressIndicator(),
              ],
            ),
    ),
  );
}
