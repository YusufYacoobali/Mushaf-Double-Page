import 'package:flutter/material.dart';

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
import 'quiz_preferences.dart';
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
  bool _hasPageMap = false;
  QuizPreferences _options = const QuizPreferences();
  bool _editing = false;
  bool _opening = false;

  // A temporary lack of scans must not erase the preferred quiz mode.
  QuizMode get _mode => _hasPageMap ? _options.mode : QuizMode.ayahs;
  bool get _listen => _options.listen;

  String _name(int surah) => surahNameFromNumber(surah, widget.mushaf);
  QuizScope get _scope => QuizScope(
    mode: _mode,
    mushaf: widget.mushaf,
    surahs: _selection.surahs,
    juz: _selection.juz,
    madani: MushafEdition.of(widget.mushaf).isMadani,
    following: _options.following,
    questions: _options.questions,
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
    }
    if (!mounted) return;
    try {
      _options = await QuizPreferences.load();
    } catch (_) {
      if (mounted) _notice('Could not load saved quiz settings.');
    }
    if (!mounted) return;
    if (widget.scansAvailable) {
      // The reader normally already has the active map. Opening practice
      // independently must use that same edition, even before the first quiz.
      try {
        await PageAyahIndex.ensureLoaded(widget.mushaf);
        _hasPageMap = PageAyahIndex.supportsMushaf(widget.mushaf);
      } catch (_) {
        if (mounted) _notice('Page turns are unavailable for this Mushaf.');
      }
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _update({
    QuizMode? mode,
    int? questions,
    int? following,
    bool? listen,
  }) async {
    final next = QuizPreferences(
      mode: mode ?? _options.mode,
      questions: questions ?? _options.questions,
      following: following ?? _options.following,
      listen: listen ?? _options.listen,
    );
    setState(() => _options = next);
    if (!await next.save() && mounted && identical(_options, next)) {
      _notice('Could not save these settings. You can still practise now.');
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

  Future<void> _open(Widget page) => Navigator.push<void>(
    context,
    MaterialPageRoute(builder: (_) => page),
  );

  Future<void> _start(QuizScope scope) async {
    if (_opening ||
        scope.count == 0 ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    setState(() => _opening = true);
    final listen = _listen && scope.mode != QuizMode.pageTurns;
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
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      if (prompts.length < scope.count) {
        final accept = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Repeated ayahs'),
            content: Text(
              prompts.isEmpty
                  ? 'There aren’t enough distinct starting ayahs for this quiz. Try adding another surah or Juz.'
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
          scansAvailable: _hasPageMap,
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
      onChanged(choice);
    }
  }

  Widget _passages(QuizScope scope) {
    final p = AppPalette.of(context);
    final count = scope.verseCount.toString().replaceFirstMapped(
      RegExp(r'^(\d)(\d{3})$'),
      (m) => '${m[1]},${m[2]}',
    );
    final turns = scope.availableTurns;
    final detail = turns == 0
        ? '$count ayahs selected'
        : '$count ayahs · $turns ${turns == 1 ? 'page turn' : 'page turns'}';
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
                      detail,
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
    ValueChanged<int> onChanged, {
    int min = 1,
  }) {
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
          onPressed: value == min ? null : () => onChanged(value - 1),
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        TextButton(
          onPressed: max == min
              ? null
              : () => _pick(label, value, min, max, onChanged),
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
          onPressed: value == max ? null : () => onChanged(value + 1),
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

  Widget _modePicker() => GlassSegments(
    key: const ValueKey('practice-mode'),
    labels: const ['Ayah recall', 'Page turns', 'Mixed'],
    index: _mode.index,
    onChanged: (index) => _update(mode: QuizMode.values[index]),
  );

  Widget _welcome() {
    final p = AppPalette.of(context);
    final (icon, detail) = switch (_mode) {
      QuizMode.ayahs => (
        Icons.collections_bookmark_outlined,
        'Choose surahs and Juz. Read or listen to one ayah, then continue from memory.',
      ),
      QuizMode.pageTurns => (
        Icons.auto_stories_outlined,
        'Choose surahs and Juz. Read the bottom of a Mushaf page, then recall how the next page begins.',
      ),
      QuizMode.mixed => (
        Icons.shuffle_rounded,
        'Choose surahs and Juz. Practise both ayah recall and page turns in one quiz.',
      ),
    };
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            GlassIcon(icon, color: p.accent, size: 48),
            const SizedBox(height: 14),
            const Text(
              'What have you memorised?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 10),
            Text(
              detail,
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
  }

  String _instructions(QuizScope scope) {
    final cue = _listen ? 'Listen to one ayah' : 'Read one ayah';
    final next = scope.following == 1
        ? 'the next ayah'
        : 'the next ${scope.following} ayahs';
    return switch (_mode) {
      QuizMode.ayahs => '$cue. Recite it and $next from memory.',
      QuizMode.pageTurns =>
        'Read the bottom of the page, then recite the start of the next page from memory.',
      QuizMode.mixed =>
        '$cue. Recite it and $next. Page turns use your printed Mushaf.',
    };
  }

  Widget _setup(bool compact) {
    final gap = SizedBox(height: compact ? 10 : 16);
    final p = AppPalette.of(context);
    Widget layout(Widget left, Widget right) => compact
        ? Row(
            crossAxisAlignment: _selection.isEmpty
                ? CrossAxisAlignment.center
                : CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: 18),
              Expanded(child: right),
            ],
          )
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [left, gap, right],
          );

    if (_selection.isEmpty) {
      return layout(
        _welcome(),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_hasPageMap) ...[_modePicker(), gap],
            FilledButton.icon(
              key: const ValueKey('practice-selection'),
              onPressed: _edit,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Choose passages'),
            ),
          ],
        ),
      );
    }
    final scope = _scope;
    final count = scope.count;
    final recall = _mode != QuizMode.pageTurns;
    // A short selection may have one shared cue. Reducing the continuation
    // length can make a second starting ayah available for a mixed quiz.
    final canShorten =
        _mode == QuizMode.mixed &&
        scope.availableTurns > 0 &&
        scope.maxFollowing > 1;
    final selection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _passages(scope),
        if (_hasPageMap) ...[gap, _modePicker()],
        if (count > 0 || canShorten) ...[
          gap,
          GlassPanel(
            child: Column(
              children: [
                if (count > 0)
                  _counter(
                    'Questions',
                    count,
                    scope.available,
                    (n) => _update(questions: n),
                    min: _mode == QuizMode.mixed ? 2 : 1,
                  ),
                if (recall) ...[
                  if (count > 0) const Divider(),
                  _counter(
                    'Next ayahs',
                    scope.following,
                    scope.maxFollowing,
                    (n) => _update(following: n),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );

    if (count == 0) {
      return layout(
        selection,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              scope.availableTurns == 0
                  ? 'No page turns in these passages. Choose a longer passage or switch to Ayah recall.'
                  : canShorten && scope.following > 1
                  ? 'A mixed quiz needs two different prompts. Reduce Next ayahs or add another passage.'
                  : 'A mixed quiz needs two different prompts. Add another passage or switch to Page turns.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.text, fontSize: 15, height: 1.4),
            ),
            gap,
            FilledButton.icon(
              onPressed: _edit,
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Change passages'),
            ),
          ],
        ),
      );
    }

    final adjusted =
        count < _options.questions ||
        (recall && scope.following < _options.following);
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (recall) ...[
          GlassSegments(
            labels: _mode == QuizMode.mixed
                ? const ['Read ayah', 'Listen to ayah']
                : const ['Look', 'Listen'],
            index: _listen ? 1 : 0,
            onChanged: (i) => _update(listen: i == 1),
          ),
          gap,
        ],
        RecallCover(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 18,
              vertical: compact ? 12 : 20,
            ),
            child: Row(
              children: [
                Icon(
                  recall && _listen
                      ? Icons.headphones_rounded
                      : Icons.menu_book_rounded,
                  color: RecallCover.gold,
                  size: 30,
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(_instructions(scope))),
              ],
            ),
          ),
        ),
        gap,
        FilledButton.icon(
          onPressed: _opening ? null : () => _start(scope),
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
        if (adjusted || (recall && scope.hasShorter))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              adjusted
                  ? 'Counts adjusted to fit your passages.'
                  : 'Shorter passages use fewer ayahs.',
              textAlign: TextAlign.center,
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
          ),
      ],
    );
    return layout(selection, actions);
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
                // Keep the mode selector steady when a row appears or
                // disappears. Larger text can grow and scroll as usual.
                final height = (bounds.maxHeight - 24).clamp(
                  0.0,
                  double.infinity,
                );
                final setupHeight = _selection.isEmpty
                    ? 0.0
                    : height.clamp(0.0, wide ? 270.0 : 570.0);
                return SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: height),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? 860 : 510,
                          minHeight: setupHeight,
                        ),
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
