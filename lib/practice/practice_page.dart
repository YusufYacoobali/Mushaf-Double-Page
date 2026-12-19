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
import 'practice_progress.dart';
import 'practice_round.dart';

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

  Future<void> _start({PracticePassage? passage, int? reviewSurah}) async {
    if (_opening) return;
    final previous = _progress!.passage;
    if (passage != null &&
        previous != null &&
        previous != passage &&
        previous.current != previous.first) {
      final replace = await showDialog<bool>(
        context: context,
        animationStyle: AppMotion.style(context),
        builder: (ctx) => AlertDialog(
          scrollable: true,
          title: const Text('Start a new passage?'),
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
      if (passage != null && previous != passage) {
        final saved = await _save(
          PracticeProgress(passage: passage, review: _progress!.review),
        );
        if (!mounted || !saved || ModalRoute.isCurrentOf(context) != true) {
          return;
        }
      }
      Navigator.of(context)
          .push<bool>(
            MaterialPageRoute(
              builder: (_) => PracticeRound(
                surah: surah,
                name: _name(surah),
                ayahs: ayahs,
                initialIndex: passage == null
                    ? 0
                    : passage.current - passage.first,
                verses: verses,
                script: prefs.script,
                fontSize: prefs.fontSize,
                reviewing: passage == null,
                reviewCount: () => _progress!.review[surah]?.length ?? 0,
                onAssess: (ayah, again) => _save(
                  _progress!.assess(
                    surah: surah,
                    ayah: ayah,
                    again: again,
                    reviewing: passage == null,
                  ),
                ),
              ),
            ),
          )
          .then((review) {
            if (mounted && review == true) _start(reviewSurah: surah);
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
                    child: NavigationListView(
                      storageKey: 'practice-$label',
                      initialIndex: value - min,
                      itemCount: max - min + 1,
                      itemExtentBuilder: (context, width, i) =>
                          NavTile.extentFor(context, width, title(min + i)),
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

  Widget _setup(PracticeProgress progress) {
    final palette = AppPalette.of(context);
    final current = progress.passage;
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
      children: [
        if (current != null) ...[
          GlassPanel(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 6,
              ),
              leading: const GlassIcon(Icons.play_arrow_rounded),
              title: const Text('Resume practice'),
              subtitle: Text(
                '${_name(current.surah)} · ${current.surah}:${current.current}',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _start(passage: current),
            ),
          ),
          const SizedBox(height: 16),
        ],
        GlassPanel(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose a passage',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Recite from memory, reveal the ayah and check your recall.',
                  style: TextStyle(color: palette.surfaceMuted, height: 1.5),
                ),
                const SizedBox(height: 18),
                _picker('Surah', _surah, 1, quranAyahCounts.length, _name, (
                  value,
                ) {
                  _surah = value;
                  _first = 1;
                  _last = 5.clamp(1, _count);
                }),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth <
                        120 +
                            MediaQuery.textScalerOf(context).scale(16) * 9.5) {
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
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => _start(
                    passage: (
                      surah: _surah,
                      first: _first,
                      current: _first,
                      last: _last,
                    ),
                  ),
                  child: const Text(
                    'Start practice',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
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
    maxWidth: 580,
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
