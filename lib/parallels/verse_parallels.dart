import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../practice/practice_progress.dart' show wordEnds;
import '../practice/recall_cover.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'parallel_index.dart';

/// Compact entry point for a practice round. No new destination is returned
/// to the round: back always restores its assessment controls and verse.
class CompareAction extends StatelessWidget {
  const CompareAction({super.key, required this.verse});
  final VerseReference verse;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: ParallelIndex.load(),
    builder: (_, snapshot) {
      if (snapshot.data?.matches(verse).isNotEmpty != true) {
        return const SizedBox.shrink();
      }
      return TextButton.icon(
        icon: const Icon(Icons.compare_rounded),
        label: const Text('Compare similar ayahs', textAlign: TextAlign.center),
        onPressed: () => Navigator.push<void>(
          context,
          MaterialPageRoute(builder: (_) => VerseParallels(start: verse)),
        ),
      );
    },
  );
}

class VerseParallels extends StatefulWidget {
  const VerseParallels({
    super.key,
    required this.start,
    this.page,
    this.mushaf,
    this.loadSurah = ArabicTextManager.getSurah,
  });

  final VerseReference start;
  final int? page;
  final String? mushaf;
  final Future<Map<int, String>> Function(int surah) loadSurah;

  @override
  State<VerseParallels> createState() => _VerseParallelsState();
}

typedef _Comparison = ({
  ComparedText first,
  ComparedText second,
  bool repeated,
  String? nextFirst,
  String? nextSecond,
});

class _VerseParallelsState extends State<VerseParallels> {
  late final Future<ParallelIndex> _index = ParallelIndex.load();
  late final Future<double> _size = QuranArabicStyle.loadPrefs().then(
    (prefs) => QuranArabicStyle.ayahSize(prefs.fontSize),
  );
  final _scroll = ScrollController();
  VerseReference? _selection;
  int _match = 0;
  bool _recall = false;
  bool _prompt = false;
  final _hinted = <VerseReference>{};
  final _revealed = <VerseReference>{};
  final _comparisons =
      <(VerseReference, VerseReference), Future<_Comparison>>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<_Comparison> _compare(VerseReference a, VerseReference b) async {
    final left = await widget.loadSurah(a.$1);
    final right = a.$1 == b.$1 ? left : await widget.loadSurah(b.$1);
    final (first, second) = ComparedText.align(left[a.$2]!, right[b.$2]!);
    final same = listEquals(first.tokens, second.tokens);
    if (same && (!left.containsKey(a.$2 + 1) || !right.containsKey(b.$2 + 1))) {
      throw StateError('Missing continuation');
    }
    return (
      first: first,
      second: second,
      repeated: same,
      nextFirst: same ? left[a.$2 + 1] : null,
      nextSecond: same ? right[b.$2 + 1] : null,
    );
  }

  void _choose(VerseReference start, int match) {
    setState(() {
      _selection = start;
      _match = match;
      _prompt = false;
      _hinted.clear();
      _revealed.clear();
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  List<VerseReference> _choices(ParallelIndex index) {
    final page = widget.page, mushaf = widget.mushaf;
    return {
      widget.start,
      if (page != null && mushaf != null)
        for (final v in PageAyahIndex.ayahsForPage(page, mushaf: mushaf))
          (v.surah, v.ayah),
    }.where((v) => index.matches(v).isNotEmpty).toList();
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 920,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(context, 'Similar ayahs'),
      body: FutureBuilder(
        future: _index,
        builder: (context, result) {
          if (result.hasError) {
            return const Center(child: Text('Could not load comparisons.'));
          }
          if (!result.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final index = result.requireData;
          final local = _choices(index);
          final choices = local.isNotEmpty
              ? local
              : [
                  for (final v in const [(2, 48), (7, 112), (55, 13), (113, 1)])
                    if (index.matches(v).isNotEmpty) v,
                ];
          if (choices.isEmpty) {
            return const Center(child: Text('No comparisons available.'));
          }
          final selected = _selection ?? choices.first;
          final matches = index.matches(selected);
          // A second tap before the next frame uses the same visible index.
          final match = _match;
          final other = matches[match];
          final comparison = _comparisons.putIfAbsent((
            selected,
            other,
          ), () => _compare(selected, other));
          final p = AppPalette.of(context);
          return ListView(
            controller: _scroll,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (local.isEmpty)
                const Text(
                  'No close match on this page. Try one of these examples.',
                ),
              if (choices.length > 1) ...[
                if (local.isNotEmpty) const Text('On this page'),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final v in choices)
                      ChoiceChip(
                        showCheckmark: false,
                        selected: selected == v,
                        label: Text(reference(v)),
                        onSelected: (_) => _choose(v, 0),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
              if (matches.length > 1)
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous comparison',
                      onPressed: match == 0
                          ? null
                          : () => _choose(selected, match - 1),
                      icon: const Icon(Icons.chevron_left_rounded),
                    ),
                    Expanded(
                      child: Text(
                        'Match ${match + 1} of ${matches.length}',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: p.text,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next comparison',
                      onPressed: match + 1 == matches.length
                          ? null
                          : () => _choose(selected, match + 1),
                      icon: const Icon(Icons.chevron_right_rounded),
                    ),
                  ],
                ),
              FutureBuilder(
                key: ValueKey((selected, other)),
                future: comparison,
                builder: (_, pair) {
                  if (pair.hasError) {
                    return TextButton(
                      onPressed: () => setState(() {
                        _comparisons.clear();
                      }),
                      child: const Text('Could not open the text. Try again'),
                    );
                  }
                  if (!pair.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final data = pair.requireData;
                  return FutureBuilder(
                    future: _size,
                    builder: (context, size) =>
                        _pair(context, data, selected, other, size.data ?? 22),
                  );
                },
              ),
            ],
          );
        },
      ),
    ),
  );

  Widget _pair(
    BuildContext context,
    _Comparison data,
    VerseReference selected,
    VerseReference other,
    double size,
  ) {
    final palette = AppPalette.of(context);
    final opening = ComparedText.commonOpening(data.first, data.second);
    final testing = _recall && !data.repeated;
    final instruction = data.repeated
        ? 'The words match. What follows each ayah?'
        : testing
        ? _prompt
              ? 'Continue each opening from memory.'
              : 'Recite both ayahs before you reveal them.'
        : 'Gold marks changes in wording or order.';
    final message = Text(
      instruction,
      style: const TextStyle(
        color: RecallCover.ivory,
        fontWeight: FontWeight.w500,
        height: 1.45,
      ),
    );
    final controls = Wrap(
      spacing: 6,
      children: [
        TextButton(
          style: TextButton.styleFrom(foregroundColor: RecallCover.gold),
          onPressed: () => setState(() {
            _recall = !_recall;
            _prompt = false;
            _revealed.clear();
          }),
          child: Text(testing ? 'Show both' : 'Test my recall'),
        ),
        if (testing && opening != null)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: RecallCover.gold),
            onPressed: () => setState(() {
              _prompt = !_prompt;
              _revealed.clear();
            }),
            child: Text(_prompt ? 'Hide openings' : 'Show openings'),
          ),
      ],
    );
    final firstCard = _card(
      selected,
      data.first,
      data.nextFirst,
      size,
      _prompt ? opening?.$1 : null,
    );
    final otherCard = _card(
      other,
      data.second,
      data.nextSecond,
      size,
      _prompt ? opening?.$2 : null,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 610;
        final inline = wide && MediaQuery.textScalerOf(context).scale(16) <= 20;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            RecallCover(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  18,
                  data.repeated || !inline ? 12 : 6,
                  68,
                  data.repeated || !inline ? 12 : 6,
                ),
                child: data.repeated
                    ? message
                    : inline
                    ? Row(
                        children: [
                          Expanded(child: message),
                          const SizedBox(width: 8),
                          Flexible(child: controls),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [message, controls],
                      ),
              ),
            ),
            const SizedBox(height: 12),
            if (wide)
              Row(
                textDirection: TextDirection.rtl,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: firstCard),
                  const SizedBox(width: 12),
                  Expanded(child: otherCard),
                ],
              )
            else ...[
              firstCard,
              const SizedBox(height: 12),
              otherCard,
            ],
            const SizedBox(height: 16),
            Text(
              'Uthmani text · Matching ignores vowel marks and pause signs. It compares wording only.',
              style: TextStyle(fontSize: 13, height: 1.5, color: palette.text),
            ),
          ],
        );
      },
    );
  }

  String _differentWords(ComparedText text) {
    final words = text.spans
        .where((span) => span.different)
        .map((span) => span.text);
    return words.isEmpty
        ? 'All words here occur in the other ayah.'
        : 'Highlighted words: ${words.join('، ')}';
  }

  Widget _card(
    VerseReference verse,
    ComparedText text,
    String? next,
    double size,
    String? opening,
  ) {
    final p = AppPalette.of(context);
    final (surah, ayah) = verse;
    final mushaf = widget.mushaf;
    final revealed = _revealed.contains(verse);
    final nextWords = next == null ? const <int>[] : wordEnds(next);
    final hinted = _hinted.contains(verse);
    final hint = next != null && nextWords.length > 1 && hinted
        ? next.substring(0, nextWords.first)
        : null;
    final style = TextStyle(
      fontFamily: QuranArabicStyle.fontFamily('uthmani'),
      height: 1.85,
      fontSize: size + 3,
      color: p.surfaceText,
    );
    final highlight = TextStyle(
      backgroundColor: p.isDark
          ? const Color(0xff514331)
          : const Color(0xfff2dda7),
      color: p.isDark ? Colors.white : const Color(0xff36200d),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${surahNameFromNumber(surah, mushaf ?? 'madani')}  ${reference(verse)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: p.accent,
                    ),
                  ),
                ),
                if (mushaf != null)
                  IconButton(
                    tooltip: 'Read ${reference(verse)} in context',
                    onPressed: () => Navigator.pop(context, verse),
                    icon: Icon(Icons.menu_book_rounded, color: p.accent),
                  ),
              ],
            ),
            if (next != null || !_recall || revealed) ...[
              Text.rich(
                TextSpan(
                  children: [
                    for (final run in text.spans)
                      TextSpan(
                        text: run.text,
                        style: run.different ? highlight : null,
                      ),
                  ],
                ),
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: style,
              ),
              if (next == null) Semantics(label: _differentWords(text)),
            ],
            if (next == null && _recall && !revealed && opening != null) ...[
              Text(
                'Opening only',
                style: TextStyle(color: p.surfaceMuted, fontSize: 13),
              ),
              Text(
                opening,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: style,
              ),
            ],
            if (next != null && !revealed && hint != null) ...[
              const Divider(height: 16),
              Text(
                'First word · $surah:${ayah + 1}',
                style: TextStyle(color: p.accent),
              ),
              Text(
                hint,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: style,
              ),
            ],
            if (next != null && revealed) ...[
              const Divider(height: 24),
              Text('$surah:${ayah + 1}', style: TextStyle(color: p.accent)),
              Text(next, textDirection: TextDirection.rtl, style: style),
            ],
            if (next != null || _recall) ...[
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, box) {
                  final revealButton = OutlinedButton(
                    onPressed: () => setState(() {
                      _hinted.remove(verse);
                      if (revealed) {
                        _revealed.remove(verse);
                      } else {
                        _revealed.add(verse);
                      }
                    }),
                    child: Builder(
                      builder: (_) {
                        final label = revealed
                            ? 'Hide'
                            : next != null
                            ? 'Reveal next ayah'
                            : 'Reveal ayah';
                        return Text(
                          label,
                          textAlign: TextAlign.center,
                          semanticsLabel: '$label for ${reference(verse)}',
                        );
                      },
                    ),
                  );
                  if (nextWords.length < 2 || revealed) return revealButton;
                  final hintButton = TextButton(
                    onPressed: () => setState(() {
                      if (hinted) {
                        _hinted.remove(verse);
                      } else {
                        _hinted.add(verse);
                      }
                    }),
                    child: Text(
                      hinted ? 'Hide hint' : 'First word',
                      semanticsLabel:
                          '${hinted ? 'Hide hint' : 'First word'} for ${reference(verse)}',
                    ),
                  );
                  if (box.maxWidth >= 310 &&
                      MediaQuery.textScalerOf(context).scale(16) <= 17) {
                    return Row(
                      children: [
                        Expanded(flex: 2, child: revealButton),
                        const SizedBox(width: 6),
                        Expanded(child: hintButton),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [revealButton, hintButton],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
