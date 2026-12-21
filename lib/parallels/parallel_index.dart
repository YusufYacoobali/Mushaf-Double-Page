import 'dart:convert';

import 'package:flutter/services.dart';

import '../utils/juz_quarters.dart';

String reference(VerseReference verse) => '${verse.$1}:${verse.$2}';

typedef ComparisonSpan = ({String text, bool different});

typedef ParallelAyah = ({
  VerseReference verse,
  List<ComparisonSpan> spans,
  String? opening,
});

/// A small index of textual parallels, never a source of Quran text.
class ParallelIndex {
  ParallelIndex._(this._entries);
  final Map<VerseReference, List<VerseReference>> _entries;

  List<VerseReference> matches(VerseReference verse) =>
      _entries[verse] ?? const [];

  /// Build every card from its own text. The selected ayah remains the
  /// comparison baseline regardless of where it appears in Quran order.
  Future<List<ParallelAyah>> comparison(
    VerseReference source,
    Future<Map<int, String>> Function(int surah) load,
  ) async {
    final matches = this.matches(source);
    if (matches.isEmpty) return const [];

    // Several matches can belong to the same surah. Read it just once.
    final surahs = {source.$1, for (final v in matches) v.$1};
    final verses = Map.fromEntries(
      await Future.wait(surahs.map((s) async => MapEntry(s, await load(s)))),
    );
    String read(VerseReference verse) {
      final text = verses[verse.$1]?[verse.$2];
      if (text == null || text.trim().isEmpty) throw StateError('Missing ayah');
      return text;
    }

    final original = read(source);
    final comparisons = <ParallelAyah>[];
    final sourceChanges = <int>{};
    String? sourceOpening;
    for (final verse in matches) {
      final (left, right) = ComparedText.align(original, read(verse));
      // Each alternative is compared with the source. The source itself
      // highlights each word that differs in at least one comparison.
      int offset = 0;
      for (final span in left.spans) {
        if (span.different) sourceChanges.add(offset);
        offset += span.text.length;
      }
      final hint = ComparedText.commonOpening(left, right);
      if (hint != null &&
          (sourceOpening == null || hint.$1.length < sourceOpening.length)) {
        sourceOpening = hint.$1;
      }
      // Keep each reference's own text, even when the words repeat.
      comparisons.add((
        verse: verse,
        spans: right.spans.toList(),
        opening: hint?.$2,
      ));
    }
    comparisons.add((
      verse: source,
      spans: _sourceSpans(original, sourceChanges).toList(),
      opening: sourceOpening,
    ));
    comparisons.sort((a, b) {
      final surah = a.verse.$1.compareTo(b.verse.$1);
      return surah != 0 ? surah : a.verse.$2.compareTo(b.verse.$2);
    });
    return comparisons;
  }

  Iterable<ComparisonSpan> _sourceSpans(String text, Set<int> changes) sync* {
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

  static Future<ParallelIndex>? _loading;
  static Future<ParallelIndex> load() => _loading ??= _read();

  static Future<ParallelIndex> _read() async {
    try {
      final raw = await rootBundle.loadString(
        'assets/arabic-text/verse_parallels.json',
      );
      final data = jsonDecode(raw) as Map<String, dynamic>;
      VerseReference parse(String key) {
        final parts = key.split(':');
        return (int.parse(parts.first), int.parse(parts.last));
      }

      return ParallelIndex._({
        for (final e in data.entries)
          parse(e.key): [
            for (final key in e.value as List) parse(key as String),
          ],
      });
    } catch (_) {
      _loading = null;
      rethrow;
    }
  }
}

/// Compare only lexical tokens. Keep the original whitespace, diacritics and
/// pause signs in the display string, including those attached to a word.
class ComparedText {
  ComparedText(this.text);
  final String text;
  static final _marks = RegExp(r'[\u0640\u064B-\u0653\u0670\u06D6-\u06ED]');
  static final _word = RegExp(r'\S+');
  static String fold(String word) => word
      .replaceAll(_marks, '')
      .replaceAll('\u0654', 'ء')
      .replaceAll('ٱ', 'ا');

  late final words = _word
      .allMatches(text)
      .where((m) => fold(m[0]!).isNotEmpty)
      .toList();
  late final tokens = words.map((m) => fold(m[0]!)).toList();
  final _common = <int>{};

  /// Span boundaries are computed on whole words, never inside a ligature.
  Iterable<ComparisonSpan> get spans sync* {
    var last = 0;
    for (var i = 0; i < words.length; i++) {
      if (_common.contains(i)) continue;
      final match = words[i];
      if (last < match.start) {
        yield (text: text.substring(last, match.start), different: false);
      }
      yield (text: match[0]!, different: true);
      last = match.end;
    }
    if (last < text.length) {
      yield (text: text.substring(last), different: false);
    }
  }

  /// A recall prompt stops before the first differing lexical word. Use the
  /// source offsets on each side so the original marks are kept. A complete
  /// verse is never used as a hint, even when one is a prefix of the other.
  static (String, String)? commonOpening(ComparedText a, ComparedText b) {
    var i = 0;
    while (i < a.tokens.length &&
        i < b.tokens.length &&
        a.tokens[i] == b.tokens[i]) {
      i++;
    }
    if (i == 0 || i == a.tokens.length || i == b.tokens.length) return null;
    return (
      a.text.substring(0, a.words[i].start).trimRight(),
      b.text.substring(0, b.words[i].start).trimRight(),
    );
  }

  /// Longest common subsequence aligns words after insertions and skips.
  static (ComparedText, ComparedText) align(String first, String second) {
    final a = ComparedText(first), b = ComparedText(second);
    final m = a.tokens.length, n = b.tokens.length;
    final lengths = List.generate(m + 1, (_) => List.filled(n + 1, 0));
    for (int i = m - 1; i >= 0; i--) {
      for (int j = n - 1; j >= 0; j--) {
        final below = lengths[i + 1][j], right = lengths[i][j + 1];
        lengths[i][j] = a.tokens[i] == b.tokens[j]
            ? 1 + lengths[i + 1][j + 1]
            : below > right
            ? below
            : right;
      }
    }
    int i = 0, j = 0;
    while (i < m && j < n) {
      if (a.tokens[i] == b.tokens[j]) {
        a._common.add(i++);
        b._common.add(j++);
      } else if (lengths[i + 1][j] >= lengths[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return (a, b);
  }
}
