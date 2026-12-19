// Real-corpus audit. Run from the project root with Python 3 on PATH:
// flutter test --no-pub tool/quiz_passages_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/practice/quiz.dart';
import 'package:mushaf_two_page/utils/juz_quarters.dart';

typedef _Text = Map<int, Map<int, String>>;

// Use each database's actual strings, including the Indo-Pak verse endings.
Future<_Text> _read(String script) async {
  final result = await Process.run('python3', [
    '-B',
    '-c',
    "import json,sys; sys.path.insert(0, 'tool'); "
        "from read_quran_passages import read; print(json.dumps(read(sys.argv[1])))",
    script,
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  final rows = jsonDecode(result.stdout as String) as Map;
  return {
    for (var s = 1; s <= 114; s++)
      s: {
        for (var a = 1; a <= quranAyahCounts[s - 1]; a++)
          a: rows['$s:$a'] as String,
      },
  };
}

// An independent cross-check for cues pronounced alike despite differences
// in Arabic spelling, including the long alif at 3:182 and 8:51.
Map<(int, int), String> _spokenCues() {
  final result = <(int, int), String>{};
  final tags = RegExp('<[^>]+>');
  final separators = RegExp('[^a-z]');
  for (final line in File(
    'assets/translations/en.transliteration.txt',
  ).readAsLinesSync()) {
    final columns = line.split('|');
    if (columns.length < 3) continue;
    final key = (int.parse(columns[0]), int.parse(columns[1]));
    result[key] = columns[2]
        .replaceAll(tags, '')
        .toLowerCase()
        .replaceAll(separators, '');
  }
  expect(result, hasLength(6236));
  return result;
}

void main() {
  late Map<(int, int), String> spoken;
  setUpAll(() => spoken = _spokenCues());

  for (final script in ['uthmani', 'indopak']) {
    group(script, () {
      late _Text text;
      setUpAll(() async {
        text = await _read(script);
      });

      test('hints follow printed Juz and leave at least one word hidden', () {
        final words = RegExp(r'\S+');
        final letter = RegExp('[ء-غف-يٱ]');
        final divisions = script == 'uthmani'
            ? madaniJuzQuarters
            : indopakJuzQuarters;
        final starts = {for (final row in divisions) row.first};
        int juz = 0, single = 0, two = 0;
        for (final chapter in text.entries) {
          for (final verse in chapter.value.entries) {
            final ref = (chapter.key, verse.key);
            if (starts.contains(ref)) juz++;
            final cue = QuizPrompt(surah: ref.$1, start: ref.$2, following: 1);
            expect(
              cue.juzNumber(madani: script == 'uthmani'),
              juz,
              reason: '$ref',
            );

            // Check every ayah as the proposed hint source. Standalone
            // pause signs, rub ornaments and verse numbers are not words.
            final raw = verse.value;
            final pieces = words
                .allMatches(raw)
                .where((m) => letter.hasMatch(m[0]!))
                .take(3)
                .toList();
            final opening = cue.openingWords(raw);
            expect(pieces, isNotEmpty);
            if (pieces.length == 1) {
              single++;
              expect(opening, isNull, reason: '$ref');
            } else {
              if (pieces.length == 2) two++;
              final allowed = [
                for (final word in pieces.take(pieces.length - 1))
                  raw.substring(pieces.first.start, word.end),
              ];
              expect(allowed, contains(opening), reason: '$ref');
            }
          }
        }
        expect((juz, single, two), (30, 28, 176));
        const cue = QuizPrompt(surah: 1, start: 1, following: 1);
        expect(cue.openingWords('۞ ۚ ۝١٣'), isNull);
      });

      test('a mixed five-question round covers both surahs and Juz 26–30', () {
        final seen = <int>{};
        for (final madani in [true, false]) {
          final scope = QuizScope(
            surahs: {2, 36},
            juz: {26, 27, 28, 29, 30},
            following: 5,
            questions: 5,
            madani: madani,
          );
          // Juz 26 starts at 46:1 in both editions. The last five Juz
          // contribute 1,726 ayahs on top of Al-Baqarah and Ya-Sin.
          expect(scope.verseCount, 286 + 83 + 1726);
          expect(scope.available, 1757);
          expect(scope.neededSurahs, {
            2,
            36,
            for (int s = 46; s <= 114; s++) s,
          });
          for (var seed = 0; seed < 8; seed++) {
            final round = scope.prompts(text, random: Random(seed));
            expect(round, hasLength(5));
            expect(round.map((q) => q.surah), containsAll([2, 36]));
            expect(round.any((p) => p.surah >= 46), isTrue);
            for (final q in round) {
              expect(scope.neededSurahs, contains(q.surah));
              expect(q.following, min(5, text[q.surah]!.length - 1));
              expect(text[q.surah], contains(q.last));
              seen.add(q.surah);
            }
          }
        }
        expect(seen.length, greaterThan(5));
      });

      test('Juz 1 and 3 exclude the gap and respect the printed boundary', () {
        for (final madani in [true, false]) {
          final scope = QuizScope(
            surahs: {},
            juz: {1, 3},
            following: 5,
            questions: 6236,
            madani: madani,
          );
          final end = madani ? 92 : 91;
          expect(scope.verseCount, 7 + 141 + 34 + end);
          final prompts = scope.prompts(text, random: Random(7));
          expect(prompts, isNotEmpty);
          for (final q in prompts) {
            expect(
              switch (q.surah) {
                1 => q.last <= 7,
                2 => q.last <= 141 || q.start >= 253,
                3 => q.last <= end,
                _ => false,
              },
              isTrue,
              reason: '${q.surah}:${q.start}–${q.last}',
            );
          }
        }
      });

      test('whole Quran prompts have unique transliterated cues', () {
        final scope = QuizScope(
          // A matching Juz already covers each of these whole surahs.
          surahs: {2, 36, 55, 108},
          juz: {for (int j = 1; j <= 30; j++) j},
          following: 5,
          questions: 6236,
          madani: script == 'uthmani',
        );
        expect(scope.verseCount, 6236);
        expect(scope.available, 5683);
        final counts = <String, int>{};
        for (final (s, a) in spoken.keys) {
          final length = text[s]!.length;
          if (a + min(5, length - 1) > length) continue;
          counts.update(spoken[(s, a)]!, (n) => n + 1, ifAbsent: () => 1);
        }
        final prompts = scope.prompts(text, random: Random(27));
        // 255 of the 5,683 legal starts are ambiguous in the bundled text.
        expect(prompts, hasLength(5428));
        final seen = <(int, int)>{};
        for (final q in prompts) {
          final ref = (q.surah, q.start);
          expect(seen.add(ref), isTrue);
          expect(counts[spoken[ref]], 1, reason: 'Ambiguous cue $ref');
          expect(q.start, greaterThanOrEqualTo(1));
          expect(q.last, lessThanOrEqualTo(text[q.surah]!.length));
        }
        expect(seen, contains((108, 1)));
      });
    });
  }
}
