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
  late Future<ParallelIndex> _index = ParallelIndex.load();
  late final Future<double> _size = QuranArabicStyle.loadPrefs().then(
    (prefs) => QuranArabicStyle.ayahSize(prefs.fontSize),
  );
  final _scroll = ScrollController();
  final _cards = <VerseReference, GlobalKey>{};
  final _answers = <VerseReference, GlobalKey>{};
  VerseReference? _focus;
  Orientation? _orientation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != orientation && _focus != null) _showAnswer(_focus!);
    _orientation = orientation;
  }

  // Keep the answer and its controls together if possible. On a tall ayah,
  // show its beginning and allow scrolling through the rest.
  void _showAnswer(VerseReference verse) {
    _focus = verse;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focus != verse || !_scroll.hasClients) return;
      final card = _cards[verse]?.currentContext;
      final answer = _answers[verse]?.currentContext;
      if (card == null || answer == null) return;
      final height = _scroll.position.viewportDimension;
      if (card.size!.height <= height) {
        // A landscape rotation can leave the card above the viewport, while
        // a new answer usually pushes it below. Correct either edge.
        for (final policy in [
          ScrollPositionAlignmentPolicy.keepVisibleAtStart,
          ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ]) {
          Scrollable.ensureVisible(card, alignmentPolicy: policy);
        }
      } else {
        Scrollable.ensureVisible(
          answer,
          alignment: answer.size!.height >= height ? 0 : .4,
        );
      }
    });
  }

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
    String read(Map<int, String> verses, int ayah) {
      final text = verses[ayah];
      if (text == null || text.trim().isEmpty) throw StateError('Missing ayah');
      return text;
    }

    final (first, second) = ComparedText.align(
      read(left, a.$2),
      read(right, b.$2),
    );
    final same = listEquals(first.tokens, second.tokens);
    return (
      first: first,
      second: second,
      repeated: same,
      nextFirst: same ? read(left, a.$2 + 1) : null,
      nextSecond: same ? read(right, b.$2 + 1) : null,
    );
  }

  void _choose(VerseReference start, int match) {
    setState(() {
      _focus = null;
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
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  _index = ParallelIndex.load();
                }),
                child: const Text('Could not load comparisons. Try again'),
              ),
            );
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
          return ListView(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(
              16,
              MediaQuery.sizeOf(context).height < 440 ? 0 : 8,
              16,
              32,
            ),
            children: [
              if (local.isEmpty || choices.length > 1) ...[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Text(
                      local.isEmpty
                          ? 'No close match here. Explore an example.'
                          : 'On this page',
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final v in choices)
                          ChoiceChip(
                            showCheckmark: false,
                            selected: selected == v,
                            selectedColor: AppPalette.of(context).accent,
                            labelStyle: TextStyle(
                              color: selected == v
                                  ? AppPalette.of(context).onAccent
                                  : AppPalette.of(context).surfaceText,
                              fontWeight: selected == v
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                            label: Text(reference(v)),
                            onSelected: (_) => _choose(v, 0),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 6),
              ],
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
                    builder: (context, size) => _pair(
                      context,
                      data,
                      selected,
                      other,
                      size.data ?? 22,
                      match,
                      matches.length,
                    ),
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
    int match,
    int count,
  ) {
    final palette = AppPalette.of(context);
    final opening = ComparedText.commonOpening(data.first, data.second);
    final testing = _recall && !data.repeated;
    final complete = testing && _revealed.length == 2;
    final instruction = data.repeated
        ? 'What follows each repeated ayah?'
        : !testing || complete
        ? 'Gold marks the differences.'
        : _prompt
        ? 'Continue from each opening.'
        : 'Recite both ayahs from memory.';
    final message = Text(
      instruction,
      style: const TextStyle(
        color: RecallCover.ivory,
        fontWeight: FontWeight.w600,
        fontVariations: [FontVariation('wght', 570)],
        fontSize: 15,
        height: 1.4,
      ),
    );
    final controls = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            foregroundColor: AppPalette.evergreen,
            backgroundColor: RecallCover.gold,
            minimumSize: const Size(48, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          onPressed: () {
            setState(() {
              _focus = null;
              _recall = !testing || complete;
              _prompt = false;
              _revealed.clear();
            });
          },
          icon: Icon(
            !testing
                ? Icons.visibility_off_outlined
                : complete
                ? Icons.replay_rounded
                : Icons.visibility_outlined,
            size: 18,
          ),
          label: Text(
            !testing
                ? 'Test my recall'
                : complete
                ? 'Try again'
                : 'Show both',
            textAlign: TextAlign.center,
          ),
        ),
        if (testing && opening != null && !complete)
          TextButton(
            style: TextButton.styleFrom(foregroundColor: RecallCover.gold),
            onPressed: () => setState(() => _prompt = !_prompt),
            child: Text(_prompt ? 'Hide openings' : 'Show openings'),
          ),
      ],
    );
    // Keep matched phrases on the same scale, including while one is
    // hidden. A short comparison can take the foreground on both sides.
    final words = data.first.tokens.length > data.second.tokens.length
        ? data.first.tokens.length
        : data.second.tokens.length;
    final readingSize =
        size +
        switch (words) {
          <= 4 => 15.0,
          <= 7 => 10.0,
          <= 11 => 6.0,
          _ => 3.0,
        };
    final firstCard = _card(
      selected,
      data.first,
      data.nextFirst,
      readingSize,
      size,
      _prompt ? opening?.$1 : null,
    );
    final otherCard = _card(
      other,
      data.second,
      data.nextSecond,
      readingSize,
      size,
      _prompt ? opening?.$2 : null,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 610;
        final inline = wide && MediaQuery.textScalerOf(context).scale(16) <= 20;
        final embedded = count > 1 && data.repeated;
        final nav = Row(
          children: [
            IconButton(
              color: embedded ? RecallCover.gold : null,
              disabledColor: embedded ? Colors.white30 : null,
              tooltip: 'Previous comparison',
              onPressed: match == 0 ? null : () => _choose(selected, match - 1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Text(
                'Match ${match + 1} of $count',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: embedded ? RecallCover.ivory : palette.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              color: embedded ? RecallCover.gold : null,
              disabledColor: embedded ? Colors.white30 : null,
              tooltip: 'Next comparison',
              onPressed: match + 1 == count
                  ? null
                  : () => _choose(selected, match + 1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        );
        final pad = inline && (!data.repeated || embedded) ? 6.0 : 12.0;
        final tools = embedded
            ? SizedBox(width: inline ? 220 : null, child: nav)
            : controls;
        final narrow =
            MediaQuery.textScalerOf(context).scale(340) > box.maxWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (count > 1 && !embedded) nav,
            RecallCover(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, pad, inline ? 56 : 16, pad),
                child: data.repeated && !embedded
                    ? message
                    : inline
                    ? Row(
                        children: [
                          Expanded(child: message),
                          const SizedBox(width: 8),
                          if (embedded)
                            tools
                          else
                            Flexible(
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: tools,
                              ),
                            ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: EdgeInsets.only(right: narrow ? 8 : 34),
                            child: message,
                          ),
                          if (!embedded) const SizedBox(height: 6),
                          tools,
                        ],
                      ),
              ),
            ),
            SizedBox(height: wide ? 8 : 12),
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
            SizedBox(height: wide ? 12 : 16),
            Text(
              'Uthmani text · Word comparisons ignore vowel marks and pause signs.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.5, color: palette.muted),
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
        ? 'No words highlighted in this ayah.'
        : 'Highlighted words · ${words.join('، ')}';
  }

  Widget _card(
    VerseReference verse,
    ComparedText text,
    String? next,
    double size,
    double baseSize,
    String? opening,
  ) {
    final p = AppPalette.of(context);
    final (surah, ayah) = verse;
    final mushaf = widget.mushaf;
    final revealed = _revealed.contains(verse);
    final height = MediaQuery.sizeOf(context).height;
    final compact = height < 440;
    final minHeight = compact
        ? (height - 182).clamp(134.0, 222.0)
        : ((height - 290) / 2).clamp(
            156.0,
            text.tokens.length > 12 ? 238.0 : 272.0,
          );
    final showControls = next != null || _recall;
    final card = _cards.putIfAbsent(verse, GlobalKey.new);
    final answer = _answers.putIfAbsent(verse, GlobalKey.new);
    final nextWords = next == null ? const <int>[] : wordEnds(next);
    final hinted = _hinted.contains(verse);
    final hint = next != null && nextWords.length > 1 && hinted
        ? next.substring(0, nextWords.first)
        : null;
    final style = TextStyle(
      fontFamily: QuranArabicStyle.fontFamily('uthmani'),
      height: compact && next != null ? 1.75 : 1.85,
      fontSize: size,
      color: p.surfaceText,
    );
    final highlight = TextStyle(
      backgroundColor: p.isDark
          ? const Color(0xff514331)
          : const Color(0xfff2dda7),
      color: p.isDark ? Colors.white : const Color(0xff36200d),
    );
    return RecallPaper(
      key: card,
      minHeight: minHeight,
      child: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(16, 4, 16, 8)
            : const EdgeInsets.fromLTRB(18, 12, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${surahNameFromNumber(surah, mushaf ?? 'madani')}  ${reference(verse)}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                      color: p.accent,
                    ),
                  ),
                ),
                if (mushaf != null)
                  IconButton(
                    style: IconButton.styleFrom(
                      backgroundColor: p.accentSoft,
                      iconSize: 20,
                    ),
                    tooltip: 'Read ${reference(verse)} in context',
                    onPressed: () => Navigator.pop(context, verse),
                    icon: Icon(Icons.menu_book_rounded, color: p.accent),
                  ),
              ],
            ),
            Divider(color: p.border, height: compact ? 6 : 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: next != null && (revealed || hint != null)
                    ? 0
                    : (minHeight -
                              (compact ? 72 : 96) -
                              (showControls ? 58 : 0))
                          .clamp(0.0, double.infinity),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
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
                      key: next == null && revealed ? answer : null,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.center,
                      style: style,
                    ),
                    if (next == null) Semantics(label: _differentWords(text)),
                  ],
                  if (next == null &&
                      _recall &&
                      !revealed &&
                      opening != null) ...[
                    Text(
                      opening,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.center,
                      style: style,
                    ),
                  ],
                  if (next == null && _recall && !revealed && opening == null)
                    RecallSeal(color: p.gold, size: compact ? 64 : 84),
                ],
              ),
            ),
            if (next != null && !revealed && hint != null) ...[
              Divider(height: compact ? 4 : 16),
              Text(
                'First word · $surah:${ayah + 1}',
                style: TextStyle(color: p.gold, fontWeight: FontWeight.w600),
              ),
              Text(
                hint,
                key: answer,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.center,
                style: style.copyWith(fontSize: baseSize + (compact ? 5 : 10)),
              ),
            ],
            if (next != null && revealed) ...[
              Divider(height: compact ? 4 : 24),
              Text(
                '$surah:${ayah + 1}',
                style: TextStyle(color: p.gold, fontWeight: FontWeight.w600),
              ),
              Text(
                next,
                textAlign: TextAlign.center,
                key: answer,
                textDirection: TextDirection.rtl,
                style: style.copyWith(fontSize: baseSize + (compact ? 5 : 4)),
              ),
            ],
            if (showControls) ...[
              SizedBox(height: compact ? 4 : 10),
              LayoutBuilder(
                builder: (context, box) {
                  final revealButton = OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.accent,
                      backgroundColor: revealed ? null : p.accentSoft,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                    ),
                    onPressed: () => setState(() {
                      _hinted.remove(verse);
                      if (revealed) {
                        _revealed.remove(verse);
                        if (_focus == verse) _focus = null;
                      } else {
                        _revealed.add(verse);
                        _showAnswer(verse);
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
                        if (_focus == verse) _focus = null;
                      } else {
                        _hinted.add(verse);
                        _showAnswer(verse);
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
