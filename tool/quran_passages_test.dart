// Real-corpus audit. Run from the project root with Python 3 on PATH:
// flutter test --no-pub tool/quran_passages_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/duas/quran_duas.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/parallels/parallel_index.dart';

// Independent forward edit-distance pass. A highlighted substitution costs
// two words (one deletion plus one insertion). Compare against the UI's LCS.
int _distance(List<String> a, List<String> b) {
  var previous = List.generate(b.length + 1, (i) => i);
  for (int i = 0; i < a.length; i++) {
    final row = [i + 1];
    for (int j = 0; j < b.length; j++) {
      final above = previous[j + 1], left = row[j];
      row.add(a[i] == b[j] ? previous[j] : 1 + (above < left ? above : left));
    }
    previous = row;
  }
  return previous.last;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, dynamic> data;
  setUpAll(() async {
    final run = await Process.run('python3', [
      '-B',
      'tool/read_quran_passages.py',
    ]);
    expect(run.exitCode, 0, reason: '${run.stderr}');
    data = jsonDecode(run.stdout as String) as Map<String, dynamic>;
  });

  test('each prayer is the exact reviewed span in both Arabic scripts', () {
    final duas = DuaTopic.values.expand((t) => t.duas).toList();
    expect(duas, hasLength(139));
    final scripts = data['duas'] as List;
    expect(scripts, hasLength(2));
    for (final expected in scripts.cast<Map<String, dynamic>>()) {
      expect(expected.keys.toSet(), duas.map((d) => d.reference).toSet());
      for (final d in duas) {
        final record = expected[d.reference] as List;
        final full = (record[1] as List).cast<String>();
        expect(d.excerptFirst, record.first, reason: d.id);
        expect(d.last - d.first + 1, full.length, reason: d.id);
        expect(
          [
            for (var n = d.excerptFirst; n <= d.excerptLast; n++)
              d.excerptAyah(n, full[n - d.first]),
          ],
          record[2],
          reason: d.reference,
        );
      }
    }
  });

  test(
    'every Similar ayahs list shows the full, ordered Uthmani text',
    () async {
      final index = await ParallelIndex.load();
      final verses = data['verses'] as Map<String, dynamic>;
      final corpus = <int, Map<int, String>>{};
      for (var s = 1; s <= quranAyahCounts.length; s++) {
        corpus[s] = {
          for (var a = 1; a <= quranAyahCounts[s - 1]; a++)
            a: (verses['$s:$a'] as List).first as String,
        };
      }
      int lists = 0, cards = 0;
      for (final s in corpus.keys) {
        for (final a in corpus[s]!.keys) {
          final source = (s, a);
          final matches = index.matches(source);
          final group = await index.comparison(source, (s) async => corpus[s]!);
          final reason = reference(source);
          if (matches.isEmpty) {
            expect(group, isEmpty, reason: reason);
            continue;
          }
          lists++;
          cards += group.length;
          expect(
            group.map((card) => card.verse),
            unorderedEquals([source, ...matches]),
            reason: reason,
          );
          var last = 0;
          for (final card in group) {
            final (surah, ayah) = card.verse;
            // Each surah has fewer than 1000 ayahs. Check numeric order
            // independently of the comparison's sorting implementation.
            final position = surah * 1000 + ayah;
            expect(position, greaterThan(last), reason: reason);
            last = position;
            final original = corpus[surah]![ayah]!;
            expect(original.trim(), isNotEmpty, reason: reason);
            expect(
              card.spans.map((span) => span.text).join(),
              original,
              reason: '$reason / ${reference(card.verse)}',
            );
            if (card.opening case final hint?) {
              expect(original, startsWith(hint), reason: reason);
              expect(hint, isNot(original), reason: reason);
            }
          }
        }
      }
      expect(lists, 1733);
      expect(cards, 1733 + 4398);
    },
  );

  test(
    'all Uthmani tokens, comparison spans, continuation bounds and minimal edits',
    () async {
      final index = await ParallelIndex.load();
      final verses = data['verses'] as Map<String, dynamic>;
      final raw = <(int, int), String>{};
      for (var s = 1; s <= 114; s++) {
        for (var a = 1; a <= quranAyahCounts[s - 1]; a++) {
          final row = verses['$s:$a'] as List;
          final text = row.first as String;
          raw[(s, a)] = text;
          expect(ComparedText(text).tokens, row.last, reason: '$s:$a');
        }
      }
      expect(raw.length, 6236);
      int pairs = 0, repeats = 0;
      for (final entry in raw.entries) {
        final (s, a) = entry.key;
        for (final (t, b) in index.matches(entry.key)) {
          final (x, y) = ComparedText.align(entry.value, raw[(t, b)]!);
          final reason = '$s:$a / $t:$b';
          List<String> retained(ComparedText verse) {
            final spans = verse.spans.toList();
            expect(
              spans.map((span) => span.text).join(),
              verse.text,
              reason: reason,
            );
            for (final span in spans.where((s) => s.different)) {
              expect(
                ComparedText(span.text).tokens,
                hasLength(1),
                reason: reason,
              );
            }
            return spans
                .where((s) => !s.different)
                .expand((s) => ComparedText(s.text).tokens)
                .toList();
          }

          final common = retained(x);
          expect(common, retained(y), reason: reason);
          expect(common.length, greaterThanOrEqualTo(2), reason: reason);
          final cost = [
            ...x.spans,
            ...y.spans,
          ].where((s) => s.different).length;
          expect(cost, _distance(x.tokens, y.tokens), reason: reason);
          if (listEquals(x.tokens, y.tokens)) {
            expect(cost, 0, reason: reason);
            final left = ComparedText(raw[(s, a + 1)]!);
            final right = ComparedText(raw[(t, b + 1)]!);
            expect(
              listEquals(left.tokens, right.tokens),
              isFalse,
              reason: reason,
            );
            repeats++;
          } else {
            expect(cost, greaterThan(0), reason: reason);
          }
          pairs++;
        }
      }
      expect(pairs, greaterThan(2000));
      expect(repeats, greaterThan(500));
    },
  );
}
