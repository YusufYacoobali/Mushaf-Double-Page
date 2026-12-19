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
  String excerpt(String query) {
    final term = _normalise(query);
    if (term.isEmpty || body.length < 90) return body;
    final offset = _normalise(body).indexOf(term);
    if (offset < 40) return body;
    final words = RegExp(r'[^\s-]+').allMatches(body);
    int start = 0, position = 0;
    for (final word in words) {
      if (position > offset - 25) break;
      start = word.start;
      position += _normalise(word[0]!).length + 1;
    }
    return start == 0 ? body : '… ${body.substring(start)}';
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
