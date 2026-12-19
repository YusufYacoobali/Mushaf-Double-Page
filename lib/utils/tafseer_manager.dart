import 'bundled_database.dart';

class TafseerManager {
  static const Map<String, String> sources = {
    'Tafseer Ibn Kathir': 'en-tafisr-ibn-kathir.db',
    'Maarif ul Quran – Mufti Shafi': 'en-tafsir-maarif-ul-quran.db',
    'Tafseer Al-Jalalayn': 'tafsir-al-jalalayn.db',
    'Abridged Explanation': 'abridged-explanation-of-the-quran.db',
    'Tafseer Ibn Kathir (Urdu)': 'tafseer-ibn-e-kaseer-urdu.db',
    'Al-Mokhtasar (Hindi)': 'hindi-mokhtasar.db',
  };

  static final Map<String, Map<int, Map<int, String>>> _cache = {};

  static Future<Map<int, String>> getSurah(int surah, String source) async {
    _cache[source] ??= {};
    if (_cache[source]!.containsKey(surah)) return _cache[source]![surah]!;

    final filename = sources[source]!;
    final db = await BundledDatabase.open(
      assetPath: 'assets/tafseer/$filename',
      fileName: 'tafseer_$filename',
    );
    final rows = await db.rawQuery(
      'SELECT ayah_key, text FROM tafsir WHERE ayah_key LIKE ?',
      ['$surah:%'],
    );

    final sorted = List<Map<String, Object?>>.from(rows)
      ..sort((a, b) {
        final aAyah =
            int.tryParse((a['ayah_key'] as String).split(':').last) ?? 0;
        final bAyah =
            int.tryParse((b['ayah_key'] as String).split(':').last) ?? 0;
        return aAyah.compareTo(bAyah);
      });

    final Map<int, String> result = {};
    for (final row in sorted) {
      final ayah =
          int.tryParse((row['ayah_key'] as String).split(':').last) ?? 0;
      result[ayah] = _stripHtml(
        row['text'] as String? ?? '',
        urdu: source.contains('Urdu'),
      );
    }

    _cache[source]![surah] = result;
    return result;
  }

  static String _stripHtml(String html, {required bool urdu}) {
    final plain = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(
          RegExp(r'</(p|div|h[1-6]|li)>', caseSensitive: false),
          '\n\n',
        )
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&nbsp;', ' ');
    // Urdu prose is already RTL. Splitting on Arabic runs would turn words
    // around punctuation or single-letter words into unrelated paragraphs.
    if (urdu) return plain.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
    return plain
        // sentence boundary before capital letter → paragraph break
        .replaceAllMapped(RegExp(r'\. ([A-Z])'), (m) => '.\n\n${m.group(1)}')
        // Urdu/Arabic full stop
        .replaceAll('۔ ', '۔\n\n')
        // single newlines → paragraph break
        .replaceAll(RegExp(r'\n(?!\n)'), '\n\n')
        // isolate Arabic phrases (2+ Arabic chars, possibly multi-word) as own paragraphs
        .replaceAllMapped(
          RegExp(r'[؀-ۿﭐ-﷿ﹰ-﻿]{2,}(?:[ \t]+[؀-ۿﭐ-﷿ﹰ-﻿]{2,})*'),
          (m) => '\n\n${m.group(0)}\n\n',
        )
        // normalize excess blank lines
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
  }
}
