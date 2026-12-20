import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/juz_quarters.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'parallel_index.dart';

class VerseParallels extends StatefulWidget {
  const VerseParallels({
    super.key,
    required this.start,
    this.mushaf,
    this.loadSurah = ArabicTextManager.getSurah,
  });

  final VerseReference start;
  final String? mushaf;
  final Future<Map<int, String>> Function(int surah) loadSurah;

  @override
  State<VerseParallels> createState() => _VerseParallelsState();
}

typedef _Span = ({String text, bool different});

typedef _Entry = ({
  VerseReference verse,
  List<_Span> spans,
  String? next,
  String? opening,
});

class _VerseParallelsState extends State<VerseParallels> {
  ParallelIndex? _index;
  Future<List<_Entry>>? _entries;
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
    if (_orientation != orientation && _focus != null) {
      _showAnswer(_focus!, afterRotation: true);
    }
    _orientation = orientation;
  }

  // Keep the answer and its controls together if possible. On a tall ayah,
  // show its beginning and allow scrolling through the rest.
  void _showAnswer(VerseReference verse, {bool afterRotation = false}) {
    _focus = verse;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _focus != verse || !_scroll.hasClients) return;
      final card = _cards[verse]?.currentContext;
      final answer = _answers[verse]?.currentContext;
      if (card == null || answer == null) {
        // A change between one and two columns can move the current card
        // outside the lazy viewport. Seek to its row, then align precisely.
        if (afterRotation) {
          final matches = _index!.matches(widget.start);
          final fraction = (matches.indexOf(verse) + 1) / matches.length;
          _scroll.jumpTo(_scroll.position.maxScrollExtent * fraction);
          _showAnswer(verse);
        }
        return;
      }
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

  bool _recall = false;
  bool _prompt = false;
  final _hinted = <VerseReference>{};
  final _revealed = <VerseReference>{};

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<List<_Entry>> _load() async {
    final source = widget.start;
    final load = widget.loadSurah;
    final index = _index ??= await ParallelIndex.load();
    final matches = index.matches(source);
    if (matches.isEmpty) return const [];

    // Many matches can belong to the same surah. Read it just once, including
    // the continuations, and never mix a partial result with the previous list.
    final surahs = {source.$1, for (final v in matches) v.$1};
    final verses = Map.fromEntries(
      await Future.wait(surahs.map((s) async => MapEntry(s, await load(s)))),
    );
    String read(VerseReference verse, {int offset = 0}) {
      final text = verses[verse.$1]?[verse.$2 + offset];
      if (text == null || text.trim().isEmpty) throw StateError('Missing ayah');
      return text;
    }

    final original = read(source);
    final comparisons = <_Entry>[];
    final sourceChanges = <int>{};
    String? nextSource;
    String? sourceOpening;
    for (final verse in matches) {
      final (left, right) = ComparedText.align(original, read(verse));
      final same = listEquals(left.tokens, right.tokens);
      String? next;
      String? opening;
      if (same) {
        nextSource ??= read(source, offset: 1);
        next = read(verse, offset: 1);
        if (listEquals(
          ComparedText(nextSource).tokens,
          ComparedText(next).tokens,
        )) {
          throw StateError('The continuation does not match the index');
        }
      } else {
        // Each alternative is compared with the source. The source itself
        // highlights each word that differs in at least one comparison.
        int offset = 0;
        for (final span in left.spans) {
          if (span.different) sourceChanges.add(offset);
          offset += span.text.length;
        }
        final hint = ComparedText.commonOpening(left, right);
        if (hint != null) {
          opening = hint.$2;
          if (sourceOpening == null || hint.$1.length < sourceOpening.length) {
            sourceOpening = hint.$1;
          }
        }
      }
      comparisons.add((
        verse: verse,
        // Identical refrains only need printing once. Preserve even small
        // differences in vocalisation and pause marks verbatim.
        spans: right.text == original ? <_Span>[] : right.spans.toList(),
        next: next,
        opening: opening,
      ));
    }
    return [
      (
        verse: source,
        spans: _sourceSpans(original, sourceChanges).toList(),
        next: nextSource,
        opening: sourceOpening,
      ),
      ...comparisons,
    ];
  }

  Iterable<_Span> _sourceSpans(String text, Set<int> changes) sync* {
    var offset = 0;
    for (final word in ComparedText(text).words) {
      if (!changes.contains(word.start)) continue;
      if (offset < word.start) {
        yield (text: text.substring(offset, word.start), different: false);
      }
      yield (text: word[0]!, different: true);
      offset = word.end;
    }
    if (offset < text.length) {
      yield (text: text.substring(offset), different: false);
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 920,
    child: FutureBuilder(
      future: _entries ??= _load(),
      builder: (context, result) {
        final entries = result.data ?? const <_Entry>[];
        final count = entries.length - 1;
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            'Similar ayahs',
            subtitle: count < 1
                ? null
                : '${reference(widget.start)} · $count ${count == 1 ? 'match' : 'matches'}',
          ),
          body: result.connectionState != ConnectionState.done
              ? const Center(child: CircularProgressIndicator())
              : result.hasError
              ? Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      _entries = null;
                    }),
                    child: const Text('Could not open the text. Try again'),
                  ),
                )
              : entries.isEmpty
              ? const Center(child: Text('No close match for this ayah.'))
              : FutureBuilder(
                  future: _size,
                  builder: (context, size) =>
                      _list(context, entries, size.data ?? 22),
                ),
        );
      },
    ),
  );

  Widget _list(BuildContext context, List<_Entry> entries, double size) {
    final palette = AppPalette.of(context);
    final compact = MediaQuery.sizeOf(context).height < 440;
    final width = MediaQuery.sizeOf(context).width - 32;
    final wide =
        width >= 610 && MediaQuery.textScalerOf(context).scale(16) <= 20;
    // The original is full-width above a grid of matches. A single pair
    // still fits side-by-side on a landscape phone.
    final lead = wide && entries.length > 2 ? 1 : 0;
    final columns = wide ? 2 : 1;
    final rows = lead + ((entries.length - lead) / columns).ceil();
    final variants = entries.where((e) => e.next == null).length;
    Widget card(int i) {
      final entry = entries[i];
      return _card(
        entry.verse,
        entry.spans,
        entry.next,
        size,
        _prompt ? entry.opening : null,
        labelRepeat: variants > 0 && entry.spans.isEmpty,
      );
    }

    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.fromLTRB(16, compact ? 0 : 8, 16, 32),
      itemCount: rows + 2,
      itemBuilder: (_, i) {
        if (i == 0) return _instructions(context, entries, wide);
        if (i == rows + 1) {
          return Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              '${variants > 2 ? 'Gold on ${reference(widget.start)} marks words that change in at least one match. Each match is compared with this ayah.\n' : ''}'
              'Uthmani text checked against Tanzil. The app compares wording, ignoring vowel marks and pause signs. Meanings can differ.',
              style: TextStyle(fontSize: 13, height: 1.5, color: palette.text),
            ),
          );
        }
        final row = i - 1;
        final first = row < lead ? row : lead + (row - lead) * columns;
        return Padding(
          padding: EdgeInsets.only(top: compact ? 8 : 12),
          child: !wide || row < lead || first == entries.length - 1
              ? card(first)
              : Row(
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: card(first)),
                    const SizedBox(width: 12),
                    Expanded(child: card(first + 1)),
                  ],
                ),
        );
      },
    );
  }

  Widget _instructions(BuildContext context, List<_Entry> entries, bool wide) {
    final palette = AppPalette.of(context);
    final variants = entries.where((e) => e.next == null);
    final repeated = variants.isEmpty;
    final paired = entries.length == 2;
    final complete =
        _recall && variants.every((e) => _revealed.contains(e.verse));
    final instruction = repeated
        ? 'What follows each repeated ayah?'
        : !_recall || complete
        ? 'Gold marks changes in wording or order.'
        : _prompt
        ? 'Continue each opening from memory.'
        : paired
        ? 'Recite both ayahs from memory.'
        : 'Recite the missing ayahs from memory.';
    final message = Text(
      instruction,
      style: TextStyle(
        color: palette.text,
        fontWeight: FontWeight.w500,
        height: 1.4,
      ),
    );
    final controls = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(
            foregroundColor: palette.onAccent,
            backgroundColor: palette.accent,
            minimumSize: const Size(48, 40),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          ),
          onPressed: () {
            setState(() {
              _focus = null;
              _recall = !_recall || complete;
              _prompt = false;
              for (final entry in variants) {
                _revealed.remove(entry.verse);
              }
            });
          },
          icon: Icon(
            !_recall
                ? Icons.visibility_off_outlined
                : complete
                ? Icons.replay_rounded
                : Icons.visibility_outlined,
            size: 18,
          ),
          label: Text(
            !_recall
                ? 'Test my recall'
                : complete
                ? 'Try again'
                : paired
                ? 'Show both'
                : 'Show all',
            textAlign: TextAlign.center,
          ),
        ),
        if (_recall && !complete && variants.any((e) => e.opening != null))
          TextButton(
            style: TextButton.styleFrom(foregroundColor: palette.accent),
            onPressed: () => setState(() => _prompt = !_prompt),
            child: Text(_prompt ? 'Hide openings' : 'Show openings'),
          ),
      ],
    );
    return GlassPanel(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 16,
          vertical: wide && !repeated ? 6 : 12,
        ),
        child: repeated
            ? message
            : wide
            ? Row(
                children: [
                  Expanded(child: message),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: controls,
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [message, const SizedBox(height: 6), controls],
              ),
      ),
    );
  }

  String _differentWords(List<_Span> spans) {
    final words = spans
        .where((span) => span.different)
        .map((span) => span.text);
    return words.isEmpty
        ? 'No words highlighted in this ayah.'
        : 'Highlighted words · ${words.join('، ')}';
  }

  Widget _card(
    VerseReference verse,
    List<_Span> spans,
    String? next,
    double size,
    String? opening, {
    required bool labelRepeat,
  }) {
    final p = AppPalette.of(context);
    final (surah, ayah) = verse;
    final mushaf = widget.mushaf;
    final revealed = _revealed.contains(verse);
    final compact = MediaQuery.sizeOf(context).height < 440;
    final card = _cards.putIfAbsent(verse, GlobalKey.new);
    final answer = _answers.putIfAbsent(verse, GlobalKey.new);
    final nextWords = next == null
        ? const <RegExpMatch>[]
        : ComparedText(next).words;
    final hinted = _hinted.contains(verse);
    final hint = next != null && nextWords.length > 1 && hinted
        ? next.substring(0, nextWords[1].start).trimRight()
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
      key: card,
      decoration: BoxDecoration(
        color: p.surfaceRaised,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: p.border),
      ),
      child: Padding(
        padding: compact
            ? const EdgeInsets.fromLTRB(18, 4, 18, 8)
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
            if (labelRepeat)
              Text(
                'Same wording as ${reference(widget.start)}',
                style: TextStyle(color: p.surfaceMuted, fontSize: 14),
              ),
            if (spans.isNotEmpty && (next != null || !_recall || revealed)) ...[
              Text.rich(
                TextSpan(
                  children: [
                    for (final run in spans)
                      TextSpan(
                        text: run.text,
                        style: run.different ? highlight : null,
                      ),
                  ],
                ),
                key: next == null && revealed ? answer : null,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: style,
              ),
              if (next == null || spans.any((s) => s.different))
                Semantics(label: _differentWords(spans)),
            ],
            if (next == null && _recall && !revealed && opening != null) ...[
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
                key: answer,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: style,
              ),
            ],
            if (next != null && revealed) ...[
              Divider(height: compact ? 10 : 24),
              Text('$surah:${ayah + 1}', style: TextStyle(color: p.accent)),
              Text(
                next,
                key: answer,
                textDirection: TextDirection.rtl,
                style: style,
              ),
            ],
            if (next != null || _recall) ...[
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
