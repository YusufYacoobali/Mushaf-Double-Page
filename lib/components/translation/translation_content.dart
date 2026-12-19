import '../../models/quran_audio.dart' show quranAyahCounts, quranSurahs;
import '../../utils/arabic_text_manager.dart';
import '../../utils/page_ayah_index.dart';
import '../../utils/surah_mapper.dart';
import '../../utils/tafseer_manager.dart';
import '../../utils/translation_manager.dart';
import '../../utils/translation_preferences.dart';

sealed class TranslationEntry {
  const TranslationEntry();
}

class TranslationHeader extends TranslationEntry {
  const TranslationHeader(this.range);
  final SurahRange range;
}

class TranslationAyah extends TranslationEntry {
  const TranslationAyah({
    required this.surah,
    required this.ayah,
    required this.arabic,
    required this.translations,
    required this.tafseers,
  });
  final int surah;
  final int ayah;
  final String arabic;
  final Map<String, String> translations;
  final Map<String, String> tafseers;

  String get reference => '$surah:$ayah';

  /// The original plain body, without attribution. Use [citation] for exports.
  String get textForSharing =>
      [...translations.values, ...tafseers.values].join('\n\n');

  /// Keep commentary distinct from the ayah and include it only by request.
  String citation({required bool includeArabic, bool includeTafsir = false}) =>
      [
        'Quran $reference · ${quranSurahs[surah - 1].name}',
        if (includeArabic && arabic.trim().isNotEmpty) arabic,
        for (final source in translations.entries)
          if (source.value.trim().isNotEmpty)
            '${source.value}\n— ${source.key}',
        if (includeTafsir)
          for (final source in tafseers.entries)
            if (source.value.trim().isNotEmpty)
              'Tafsir · ${source.key}\n${source.value}',
      ].join('\n\n');
}

class TranslationContentLoader {
  const TranslationContentLoader(this.preferences);
  final TranslationPreferencesData preferences;

  Future<void> _loadSources() async {
    for (final source in preferences.translations) {
      await TranslationManager.loadSource(source);
    }
  }

  Future<List<TranslationEntry>> loadPage(
    String mushaf,
    List<int> pages,
  ) async {
    await _loadSources();
    final ranges = getSurahRanges(mushaf);
    final items = <TranslationEntry>[];
    for (final [surah, first, last] in PageAyahIndex.segmentsForPages(
      pages,
      mushaf: mushaf,
    )) {
      final range = ranges.firstWhere(
        (r) => r.surah == surah,
        orElse: () => ranges.first,
      );
      items.add(TranslationHeader(range));
      items.addAll(
        await _loadAyahs(surah, ayahs: [for (var a = first; a <= last; a++) a]),
      );
    }
    return items;
  }

  Future<List<TranslationEntry>> loadSurah(SurahRange surah) async {
    await _loadSources();
    return [TranslationHeader(surah), ...await _loadAyahs(surah.surah)];
  }

  Future<List<TranslationAyah>> _loadAyahs(
    int surah, {
    List<int>? ayahs,
  }) async {
    final translations = {
      for (final source in preferences.translations)
        source: TranslationManager.getSurah(surah, source: source),
    };
    final tafseers = {
      for (final source in preferences.tafseers)
        source: await TafseerManager.getSurah(surah, source),
    };
    final arabic = preferences.showArabic
        ? await ArabicTextManager.getSurah(
            surah,
            source: preferences.arabicScript,
          )
        : const <int, String>{};
    // Missing translation rows must never hide an ayah in whole-surah mode.
    final numbers =
        ayahs ?? [for (var n = 1; n <= quranAyahCounts[surah - 1]; n++) n];
    return [
      for (final number in numbers)
        TranslationAyah(
          surah: surah,
          ayah: number,
          arabic: arabic[number] ?? '',
          translations: {
            for (final source in translations.entries)
              source.key: source.value[number] ?? '',
          },
          tafseers: {
            for (final source in tafseers.entries)
              source.key: source.value[number] ?? '',
          },
        ),
    ];
  }
}
