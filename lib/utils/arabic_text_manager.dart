import 'bundled_database.dart';

class ArabicTextManager {
  static final _cache = <(String, int), Map<int, String>>{};
  static final _loading = <(String, int), Future<Map<int, String>>>{};

  static Future<Map<int, String>> getSurah(
    int surah, {
    String source = 'uthmani',
  }) async {
    final script = source == 'indopak' ? 'indopak' : 'uthmani';
    final key = (script, surah);
    final saved = _cache[key];
    if (saved != null) return saved;
    return _loading.putIfAbsent(key, () async {
      try {
        final db = await BundledDatabase.open(
          assetPath: 'assets/arabic-text/$script.db',
          fileName: 'arabic_$script.db',
        );
        final rows = await db.query(
          'verses',
          columns: ['ayah', 'text'],
          where: 'surah = ?',
          whereArgs: [surah],
          orderBy: 'ayah',
        );
        return _cache[key] = Map<int, String>.unmodifiable({
          for (final row in rows) row['ayah'] as int: row['text'] as String,
        });
      } finally {
        _loading.remove(key);
      }
    });
  }
}
