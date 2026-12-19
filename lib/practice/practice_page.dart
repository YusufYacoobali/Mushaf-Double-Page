import 'package:flutter/material.dart';

import '../bridges/page_bridges.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/page_ayah_index.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'ayah_grid.dart';
import 'practice_round.dart';
import 'quiz.dart';
import 'quiz_audio.dart';
import 'recall_cover.dart';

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
  int _surah = 67;
  int _first = 1;
  late int _last = _length;
  int _questions = 5;
  int _following = 5;
  bool _listen = false;
  bool _opening = false;

  int get _length => quranAyahCounts[_surah - 1];
  String _name(int surah) => surahNameFromNumber(surah, widget.mushaf);
  QuizScope get _scope => QuizScope(
    surah: _surah,
    first: _first,
    last: _last,
    following: _following,
    questions: _questions,
  );

  Future<void> _open(Widget page) async {
    final result = await Navigator.push<(int, int, int)>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (result != null && mounted) Navigator.pop(context, result);
  }

  Future<void> _start() async {
    if (_opening || ModalRoute.isCurrentOf(context) == false) return;
    setState(() => _opening = true);
    final scope = _scope;
    final listen = _listen;
    try {
      final prefs = await QuranArabicStyle.loadPrefs();
      final verses = await widget.loadSurah(scope.surah, source: prefs.script);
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
                  ? 'Every starting ayah repeats in this range. Choose another range to get a clear prompt.'
                  : 'Some starting ayahs repeat in this range. Skip them and practise ${prompts.length} unique ${prompts.length == 1 ? 'prompt' : 'prompts'}?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Change range'),
              ),
              if (prompts.isNotEmpty)
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: const Text('Continue'),
                ),
            ],
          ),
        );
        if (accept != true || !mounted) return;
      }
      await _open(
        PracticeRound(
          scope: scope,
          prompts: prompts,
          name: _name(scope.surah),
          verses: verses,
          script: prefs.script,
          fontSize: prefs.fontSize,
          audio: listen ? widget.createAudio() : null,
          mushaf: widget.scansAvailable ? widget.mushaf : null,
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not load this passage. Please try again.'),
          ),
        );
      }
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
    final surah = label == 'Surah';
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
                      switch (label) {
                        'From' => 'First ayah',
                        'Through' => 'Last ayah',
                        'Surah' => 'Choose a surah',
                        _ => label,
                      },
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
              child: surah
                  ? NavigationListView(
                      key: ValueKey(MediaQuery.orientationOf(ctx)),
                      storageKey: 'quiz-surah-${MediaQuery.orientationOf(ctx)}',
                      initialIndex: selected - 1,
                      itemCount: max,
                      itemExtentBuilder: (context, width, i) =>
                          NavTile.extentFor(context, width, _name(i + 1)),
                      itemBuilder: (context, i) => NavTile(
                        number: i + 1,
                        title: _name(i + 1),
                        selected: selected == i + 1,
                        onTap: () => Navigator.pop(ctx, i + 1),
                      ),
                    )
                  : AyahGrid(
                      first: min,
                      last: max,
                      selected: selected,
                      label: switch (label) {
                        'From' || 'Through' => 'Ayah',
                        _ => label,
                      },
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

  Widget _field(String label, String value, VoidCallback onTap) {
    final p = AppPalette.of(context);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      color: p.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: TextStyle(
                      color: p.surfaceText,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.unfold_more_rounded, color: p.surfaceMuted, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _passage() {
    final from = _field(
      'From',
      'Ayah $_first',
      () => _pick('From', _first, 1, _length - 1, (v) {
        _first = v;
        if (_last <= _first) _last = _length;
      }),
    );
    final through = _field(
      'Through',
      'Ayah $_last',
      () => _pick('Through', _last, _first + 1, _length, (v) => _last = v),
    );
    return GlassPanel(
      child: Column(
        children: [
          _field(
            'Surah',
            '$_surah  ·  ${_name(_surah)}',
            () => _pick('Surah', _surah, 1, quranAyahCounts.length, (v) {
              _surah = v;
              _first = 1;
              _last = _length;
            }),
          ),
          const Divider(),
          LayoutBuilder(
            builder: (context, box) =>
                box.maxWidth < MediaQuery.textScalerOf(context).scale(284)
                ? Column(children: [from, const Divider(), through])
                : Row(
                    children: [
                      Expanded(child: from),
                      const SizedBox(height: 42, child: VerticalDivider()),
                      Expanded(child: through),
                    ],
                  ),
          ),
          if (_first != 1 || _last != _length)
            TextButton.icon(
              onPressed: () => setState(() {
                _first = 1;
                _last = _length;
              }),
              icon: const Icon(Icons.restart_alt_rounded),
              label: const Text('Use whole surah'),
            ),
        ],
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
    final scope = _scope;
    final gap = SizedBox(height: compact ? 10 : 16);
    final howMany = scope.following == 1
        ? 'the next ayah'
        : 'the next ${scope.following} ayahs';
    final p = AppPalette.of(context);
    final selection = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _passage(),
        gap,
        GlassPanel(
          child: Column(
            children: [
              _counter(
                'Questions',
                scope.count,
                scope.available,
                (n) => _questions = n,
              ),
              const Divider(),
              _counter(
                'Next ayahs',
                scope.following,
                _last - _first,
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
                    '${_listen ? 'Hear one ayah once' : 'Read one ayah'}. Recite it and $howMany from memory.',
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
                : scope.count == 1
                ? 'Start 1 question'
                : 'Start ${scope.count} questions',
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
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
    final adjusted = scope.count < _questions || scope.following < _following;
    final note = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        adjusted
            ? 'Counts adjusted to fit the selected range.'
            : 'Random starting ayahs within your range.',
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
      body: LayoutBuilder(
        builder: (context, bounds) {
          final wide =
              bounds.maxWidth >= MediaQuery.textScalerOf(context).scale(690);
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (bounds.maxHeight - 24).clamp(0, double.infinity),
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
