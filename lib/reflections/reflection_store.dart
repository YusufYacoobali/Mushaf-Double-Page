import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/quran_audio.dart' show quranAyahCounts, quranSurahs;

void _checkVerse(int surah, int ayah) {
  if (surah < 1 ||
      surah > quranAyahCounts.length ||
      ayah < 1 ||
      ayah > quranAyahCounts[surah - 1]) {
    throw ArgumentError('Invalid verse reference');
  }
}

class Reflection {
  Reflection._(this.surah, this.ayah, this.body, this.updated) {
    _checkVerse(surah, ayah);
  }

  final int surah;
  final int ayah;
  final String body;
  final DateTime updated;

  factory Reflection._read(Map<String, Object?> row) => Reflection._(
    row['surah'] as int,
    row['ayah'] as int,
    row['body'] as String,
    DateTime.fromMillisecondsSinceEpoch(row['updated'] as int),
  );

  String get reference => '$surah:$ayah';
  late final _index = _normalise(
    '${quranSurahs[surah - 1].name} ${quranSurahs[surah - 1].english} $body',
  );

  static final _marks = RegExp(r'[\u0640\u064B-\u065F\u0670]');
  static final _digits = RegExp(r'[٠-٩۰-۹]');
  static final _reference = RegExp(r'^(\d+)\s*:\s*(\d+)$');
  static final _spaces = RegExp(r'[\s-]+');

  // Only the search index is folded. Preserve the reader's words verbatim.
  static String _normalise(String value) => value
      .toLowerCase()
      .replaceAll(_marks, '')
      .replaceAllMapped(
        _digits,
        (digit) => (digit[0]!.codeUnitAt(0) & 15).toString(),
      )
      .replaceAll(_spaces, ' ')
      .trim();

  /// Keep a match deep in a long reflection visible. Work on word
  /// boundaries in the original text so diacritics and emoji stay intact.
  ({String before, String match, String after}) excerpt(String query) {
    final plain = (before: body, match: '', after: '');
    final term = _normalise(query);
    if (term.isEmpty || _reference.hasMatch(term)) return plain;
    final offset = _normalise(body).indexOf(term);
    if (offset < 0) return plain;
    final words = RegExp(r'[^\s-]+').allMatches(body);
    int start = 0, position = 0;
    int? hit;
    for (final word in words) {
      final length = _normalise(word[0]!).length;
      if (length == 0) continue;
      if (body.length >= 90 && offset >= 40 && position <= offset - 25) {
        start = word.start;
      }
      position += length;
      if (position > offset) hit ??= word.start;
      if (hit != null && position >= offset + term.length) {
        // Leave room for the match even in a short, many-line note.
        if (body.substring(start, hit).split('\n').length > 3) start = hit;
        return (
          before: '${start == 0 ? '' : '… '}${body.substring(start, hit)}',
          match: body.substring(hit, word.end),
          after: body.substring(word.end),
        );
      }
      position++;
    }
    return plain;
  }

  static List<Reflection> search(List<Reflection> entries, String query) {
    final term = _normalise(query);
    if (term.isEmpty) return entries;
    final match = _reference.firstMatch(term);
    if (match != null) {
      final surah = int.tryParse(match[1]!);
      final ayah = int.tryParse(match[2]!);
      return entries.where((r) => r.surah == surah && r.ayah == ayah).toList();
    }
    return entries
        .where((r) => r.reference.startsWith(term) || r._index.contains(term))
        .toList();
  }
}

/// Journal entries belong to an ayah across all editions. Keep them apart from
/// replaceable Mushaf downloads, bundled content and reader preferences.
abstract final class ReflectionStore {
  static Future<Database> _open() async {
    final dir = await getApplicationSupportDirectory();
    return openDatabase(
      '${dir.path}/reflections.db',
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE reflections (
          surah INTEGER NOT NULL,
          ayah INTEGER NOT NULL,
          body TEXT NOT NULL,
          updated INTEGER NOT NULL,
          PRIMARY KEY (surah, ayah)
        )
      '''),
    );
  }

  static Future<List<Reflection>> all() async {
    final rows = await (await _open()).query(
      'reflections',
      orderBy: 'updated DESC, surah, ayah',
    );
    return rows.map(Reflection._read).toList();
  }

  static const _where = 'surah = ? AND ayah = ?';

  static Future<Reflection?> get(int surah, int ayah) async {
    _checkVerse(surah, ayah);
    final rows = await (await _open()).query(
      'reflections',
      where: _where,
      whereArgs: [surah, ayah],
    );
    return rows.isEmpty ? null : Reflection._read(rows.single);
  }

  static Future<void> save(int surah, int ayah, String body) async {
    _checkVerse(surah, ayah);
    if (body.trim().isEmpty) throw ArgumentError('Empty reflection');
    final db = await _open();
    await db.insert('reflections', {
      'surah': surah,
      'ayah': ayah,
      'body': body,
      'updated': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  static Future<void> delete(int surah, int ayah) async {
    _checkVerse(surah, ayah);
    final db = await _open();
    await db.delete('reflections', where: _where, whereArgs: [surah, ayah]);
  }
}
