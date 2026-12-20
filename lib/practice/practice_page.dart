import 'package:flutter/material.dart';

import '../bridges/page_bridges.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/page_ayah_index.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'ayah_grid.dart';
import 'memorisation_picker.dart';
import 'memorisation_selection.dart';
import 'practice_round.dart';
import 'quiz.dart';
import 'quiz_audio.dart';
import 'recall_cover.dart';
import 'selection_summary.dart';

/// Practice has its own selection, independent of the reader's position.
class PracticePage extends StatefulWidget {
  const PracticePage({
    super.key,
    required this.mushaf,
    required this.scansAvailable,
    this.loadSurah = ArabicTextManager.getSurah,
    this.createAudio = QuizAudio.new,
  });

  final String mushaf;
  final bool scansAvailable;
  final Future<Map<int, String>> Function(int, {required String source})
  loadSurah;
  final QuizAudio Function() createAudio;

  @override
  State<PracticePage> createState() => _PracticePageState();
}

class _PracticePageState extends State<PracticePage> {
  MemorisationSelection _selection = MemorisationSelection();
  bool _ready = false;
  bool _editing = false;
  int _questions = 5;
  int _following = 5;
  bool _listen = false;
  bool _opening = false;

  String _name(int surah) => surahNameFromNumber(surah, widget.mushaf);
  QuizScope get _scope => QuizScope(
    surahs: _selection.surahs,
    juz: _selection.juz,
    madani: MushafEdition.of(widget.mushaf).isMadani,
    following: _following,
    questions: _questions,
  );

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    try {
      _selection = await MemorisationSelection.load();
    } catch (_) {
      if (mounted) {
        _notice('Could not load saved passages. Choose passages to practise.');
      }
    } finally {
      if (mounted) setState(() => _ready = true);
    }
  }

  void _notice(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _edit() async {
    if (_editing || !_ready || ModalRoute.isCurrentOf(context) == false) return;
    _editing = true;
    try {
      final draft = await Navigator.push<(Set<int>, Set<int>)>(
        context,
        MaterialPageRoute(
          builder: (_) => MemorisationPicker(
            mushaf: widget.mushaf,
            surahs: _selection.surahs,
            juz: _selection.juz,
          ),
        ),
      );
      if (!mounted || draft == null) return;
      final selection = MemorisationSelection(surahs: draft.$1, juz: draft.$2);
      setState(() => _selection = selection);
      var saved = false;
      try {
        saved = await selection.save();
      } catch (_) {
        // Keep the unsaved selection usable for this session.
      }
      if (!saved && mounted) {
        _notice(
          'Could not save your passages. You can still practise them now.',
        );
      }
    } finally {
      _editing = false;
    }
  }

  Future<void> _open(Widget page) async {
    final result = await Navigator.push<(int, int, int)>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (result != null && mounted) Navigator.pop(context, result);
  }

  Future<void> _start() async {
    if (_opening ||
        _selection.isEmpty ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    setState(() => _opening = true);
    final scope = _scope;
    final listen = _listen;
    try {
      final prefs = await QuranArabicStyle.loadPrefs();
      final loaded = await Future.wait(
        scope.neededSurahs.map(
          (s) async =>
              MapEntry(s, await widget.loadSurah(s, source: prefs.script)),
        ),
      );
      if (!mounted) return;
      final verses = Map.fromEntries(loaded);
      final prompts = scope.prompts(verses);
      if (widget.scansAvailable) {
        await PageAyahIndex.ensureLoaded(widget.mushaf);
      }
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (prompts.length < scope.count) {
        final accept = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Repeated ayahs'),
            content: Text(
              prompts.isEmpty
                  ? 'These passages have no distinct starting ayahs. Try adding another surah or Juz.'
                  : 'Some starting ayahs repeat. Skip them and practise ${prompts.length} unique ${prompts.length == 1 ? 'prompt' : 'prompts'}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Edit selection'),
              ),
              if (prompts.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Continue'),
                ),
            ],
          ),
        );
        if (!mounted) return;
        if (accept == false) await _edit();
        if (accept != true) return;
      }
      await _open(
        PracticeRound(
          prompts: prompts,
          surahName: _name,
          verses: verses,
          script: prefs.script,
          fontSize: prefs.fontSize,
          audio: listen ? widget.createAudio() : null,
          mushaf: widget.mushaf,
          scansAvailable: widget.scansAvailable,
        ),
      );
    } catch (_) {
      if (mounted) _notice('Could not load these passages. Please try again.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _pick(
    String label,
    int selected,
    int min,
    int max,
    ValueChanged<int> onChanged,
  ) async {
    if (_opening) return;
    final choice = await showDialog<int>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  CloseButton(onPressed: () => Navigator.pop(ctx)),
                ],
              ),
            ),
            Flexible(
              child: AyahGrid(
                first: min,
                last: max,
                selected: selected,
                label: label,
              ),
            ),
          ],
        ),
      ),
    );
    if (mounted && choice != null && choice != selected) {
      setState(() => onChanged(choice));
    }
  }

  Widget _passages(QuizScope scope) {
    final p = AppPalette.of(context);
    final count = scope.verseCount.toString().replaceFirstMapped(
      RegExp(r'^(\d)(\d{3})$'),
      (m) => '${m[1]},${m[2]}',
    );
    return GlassPanel(
      child: InkWell(
        key: const ValueKey('practice-selection'),
        onTap: _edit,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
          child: Row(
            children: [
              GlassIcon(
                Icons.collections_bookmark_outlined,
                color: p.accent,
                size: 38,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selectionSummary(widget.mushaf, scope.surahs, scope.juz),
                      style: TextStyle(
                        color: p.surfaceText,
                        fontSize: 16,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$count ayahs selected',
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.edit_outlined, size: 21, color: p.accent),
            ],
          ),
        ),
      ),
    );
  }

  Widget _counter(
    String label,
    int value,
    int max,
    ValueChanged<int> onChanged,
  ) {
    final p = AppPalette.of(context);
    final title = Text(
      label,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Decrease $label',
          onPressed: value == 1
              ? null
              : () => setState(() => onChanged(value - 1)),
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        TextButton(
          onPressed: max == 1
              ? null
              : () => _pick(label, value, 1, max, onChanged),
          style: TextButton.styleFrom(
            minimumSize: const Size(46, 48),
            padding: EdgeInsets.zero,
          ),
          child: Text(
            '$value',
            style: TextStyle(
              color: p.surfaceText,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Increase $label',
          onPressed: value == max
              ? null
              : () => setState(() => onChanged(value + 1)),
          icon: Icon(
            Icons.add_circle_outline_rounded,
            color: value == max ? null : p.accent,
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
      child: LayoutBuilder(
        builder: (_, box) =>
            box.maxWidth < MediaQuery.textScalerOf(context).scale(280)
            ? Column(children: [title, controls])
            : Row(
                children: [
                  Expanded(child: title),
                  controls,
                ],
              ),
      ),
    );
  }

  Widget _setup(bool compact) {
    final gap = SizedBox(height: compact ? 10 : 16);
    final p = AppPalette.of(context);
    final turns = GlassPanel(
      child: ListTile(
        leading: const GlassIcon(Icons.auto_stories_outlined),
        title: const Text(
          'Page turns',
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: const Text('Recall the start of the next page'),
        trailing: Icon(Icons.chevron_right_rounded, color: p.accent),
        onTap: () => _open(
          PageBridges(
            mushaf: widget.mushaf,
            page: MushafEdition.of(widget.mushaf).firstAyahPage,
          ),
        ),
      ),
    );
    if (_selection.isEmpty) {
      final welcome = GlassPanel(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              GlassIcon(
                Icons.collections_bookmark_outlined,
                color: p.accent,
                size: 48,
              ),
              const SizedBox(height: 14),
              const Text(
                'What have you memorised?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                'Mix surahs and Juz in one quiz. Read or listen to the first ayah, then continue from memory.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: p.surfaceMuted,
                  fontSize: 15,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
      );
      final actions = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            key: const ValueKey('practice-selection'),
            onPressed: _edit,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Choose passages'),
          ),
          if (widget.scansAvailable) ...[gap, turns],
        ],
      );
      return compact
          ? Row(
              children: [
                Expanded(child: welcome),
                const SizedBox(width: 18),
                Expanded(child: actions),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [welcome, gap, actions],
            );
    }
    final scope = _scope;
    final count = scope.count;
    final following = scope.following;
    final howMany = following == 1
        ? 'the next ayah'
        : 'the next $following ayahs';
    final selection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _passages(scope),
        gap,
        GlassPanel(
          child: Column(
            children: [
              _counter(
                'Questions',
                count,
                scope.available,
                (n) => _questions = n,
              ),
              const Divider(),
              _counter(
                'Next ayahs',
                following,
                scope.maxFollowing,
                (n) => _following = n,
              ),
            ],
          ),
        ),
      ],
    );
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GlassSegments(
          labels: const ['Look', 'Listen'],
          index: _listen ? 1 : 0,
          onChanged: (i) => setState(() => _listen = i == 1),
        ),
        gap,
        RecallCover(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: compact ? 12 : 20,
            ),
            child: Row(
              children: [
                Icon(
                  _listen ? Icons.headphones_rounded : Icons.menu_book_rounded,
                  color: RecallCover.gold,
                  size: 30,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    '${_listen ? 'Listen to one ayah' : 'Read one ayah'}. Recite it and $howMany from memory.',
                  ),
                ),
              ],
            ),
          ),
        ),
        gap,
        FilledButton.icon(
          onPressed: _opening ? null : _start,
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(
            _opening
                ? 'Opening…'
                : count == 1
                ? 'Start 1 question'
                : 'Start $count questions',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
    final adjusted = count < _questions || following < _following;
    final note = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        adjusted
            ? 'Counts adjusted to fit your passages.'
            : scope.hasShorter
            ? 'Shorter passages use fewer ayahs.'
            : 'Each question stays within one surah.',
        textAlign: TextAlign.center,
        style: TextStyle(color: p.muted, fontSize: 13),
      ),
    );
    if (compact) {
      return Row(
        children: [
          Expanded(child: Column(children: [selection, note])),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              children: [
                actions,
                if (widget.scansAvailable) ...[gap, turns],
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        selection,
        gap,
        actions,
        note,
        if (widget.scansAvailable) turns,
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 860,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(context, 'Memorisation'),
      body: !_ready
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, bounds) {
                final wide =
                    bounds.maxWidth >=
                    MediaQuery.textScalerOf(context).scale(690);
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (bounds.maxHeight - 24).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 860 : 510),
                        child: AbsorbPointer(
                          absorbing: _opening,
                          child: _setup(wide),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    ),
  );
}
