import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bookmark.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../utils/cache.dart';
import '../utils/page_ayah_index.dart';
import 'mushaf_installer.dart';

export 'mushaf_installer.dart'
    show MushafDownloadProgress, MushafProgressCallback;

/// Reader preferences and bookmarks, with the original installation API for callers.
class StorageManager {
  /// Preference keys
  static const _kCurrentPageKey = 'CurrentPage1';
  static const _kBookmarkKey = 'bookmarks1';
  static const _darkModeKey = 'dark_mode';
  static const _appDarkModeKey = 'app_dark_mode';
  static const _ayahHighlightingKey = 'ayah_highlighting_enabled';
  static const _pageScalePortraitKey = 'quran_single_page_scale';
  static const _pageScaleLandscapeKey = 'quran_landscape_page_scale';

  static String _pageKey(String id) => '${_kCurrentPageKey}_$id';

  static String _originKey(String id) => 'reading_origin_v1_$id';

  static Future<void> saveCurrentPage(
    int page, {
    int? maxPage,
    String? mushaf,
  }) async {
    if (page < 1 || (maxPage != null && page > maxPage)) return;
    final id = MushafEdition.of(mushaf ?? await getMushaf()).id;
    final prefs = await SharedPreferences.getInstance();
    final moved = prefs.getInt(_pageKey(id)) != page;
    await prefs.setInt(_pageKey(id), page);
    if (moved && prefs.containsKey(_originKey(id))) {
      await prefs.remove(_originKey(id));
    }
  }

  static Future<int> getCurrentPage() async {
    final prefs = await SharedPreferences.getInstance();
    final edition = MushafEdition.of(await getMushaf());
    // Only older builds saved a single file number for the original scans.
    final legacy = edition.includeCovers
        ? prefs.getInt(_kCurrentPageKey)
        : null;
    final page =
        prefs.getInt(_pageKey(edition.id)) ?? legacy ?? edition.firstPage;
    return page.clamp(edition.firstPage, edition.lastPage);
  }

  /// Keep the original page across edition changes. A new layout may start
  /// earlier, and even the same ayah can span two pages. Reusing the origin
  /// preserves the exact leaf on return, including after an app restart.
  static Future<void> selectMushaf(
    String id, {
    String? source,
    int? page,
  }) async {
    final from = MushafEdition.of(source ?? await getMushaf());
    final target = MushafEdition.of(id);
    final current = page ?? await getCurrentPage();
    final prefs = await SharedPreferences.getInstance();
    var origin = from;
    var originPage = current;
    final saved = prefs.get(_originKey(from.id));
    if (saved case [String mapped, String originalId, String originalPage]) {
      final edition = MushafEdition.find(originalId);
      final number = int.tryParse(originalPage);
      if (mapped == '$current' &&
          edition != null &&
          number != null &&
          number >= edition.firstPage &&
          number <= edition.lastPage) {
        origin = edition;
        originPage = number;
      }
    }
    await PageAyahIndex.ensureLoaded(origin.id);
    await PageAyahIndex.ensureLoaded(target.id);
    final mapped = PageAyahIndex.correspondingPage(
      originPage,
      from: origin.id,
      to: target.id,
    );
    // Write both pieces before publishing the new selection. The mapped
    // page guard above also rejects a stale origin after a partial write.
    await prefs.setInt(_pageKey(target.id), mapped);
    await prefs.setStringList(_originKey(target.id), [
      '$mapped',
      origin.id,
      '$originPage',
    ]);
    await saveMushaf(target.id);
  }

  static Iterable<String> _storedBookmarks(SharedPreferences prefs) {
    final rows = prefs.get(_kBookmarkKey);
    return rows is List ? rows.whereType<String>() : const <String>[];
  }

  /// Treat each bookmark independently. Older page bookmarks may omit
  /// the edition or display name. A verse bookmark needs both coordinates.
  static Bookmark? _readBookmark(String raw) {
    final Object? value;
    try {
      value = jsonDecode(raw);
    } on FormatException {
      return null;
    }
    if (value is! Map<String, dynamic>) return null;
    final id = value['mushaf'] ?? 'indopak_tajweed';
    final edition = id is String ? MushafEdition.find(id) : null;
    final page = value['pageNumber'];
    if (edition == null ||
        page is! int ||
        page < edition.firstPage ||
        page > edition.lastPage) {
      return null;
    }
    final surah = value['surahNumber'];
    final ayah = value['ayah'];
    if (surah != null &&
        (surah is! int || surah < 1 || surah > quranAyahCounts.length)) {
      return null;
    }
    if (ayah != null &&
        (surah is! int ||
            ayah is! int ||
            ayah < 1 ||
            ayah > quranAyahCounts[surah - 1])) {
      return null;
    }
    final name = value['surah'];
    return Bookmark(
      pageNumber: page,
      mushaf: edition.id,
      surahNumber: surah as int?,
      ayah: ayah as int?,
      surah: name is String ? name : null,
    );
  }

  static Future<void> saveBookmarks(
    List<Bookmark> bookmarks, {
    String? mushaf,
  }) async {
    final id = mushaf ?? bookmarks.firstOrNull?.mushaf;
    if (id == null) return;
    final target = MushafEdition.of(id).id;
    final prefs = await SharedPreferences.getInstance();
    // Leave other editions and unreadable entries untouched. Reading and
    // updating a healthy bookmark must never depend on decoding every row.
    await prefs.setStringList(_kBookmarkKey, [
      for (final row in _storedBookmarks(prefs))
        if (_readBookmark(row)?.mushaf != target) row,
      for (final bookmark in bookmarks) jsonEncode(bookmark.toMap()),
    ]);
  }

  static Future<List<Bookmark>> getBookmarks(String currentMushaf) async {
    final prefs = await SharedPreferences.getInstance();
    final id = MushafEdition.of(currentMushaf).id;
    return _storedBookmarks(prefs)
        .map(_readBookmark)
        .whereType<Bookmark>()
        .where((bookmark) => bookmark.mushaf == id)
        .toList();
  }

  static Future<bool> getDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_darkModeKey) ?? false;
  }

  static Future<void> saveDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_darkModeKey, value);
  }

  static Future<bool> getAppDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_appDarkModeKey) ?? false;
  }

  static Future<void> saveAppDarkMode(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_appDarkModeKey, value);
  }

  static Future<bool> getAyahHighlightingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_ayahHighlightingKey) ?? true;
  }

  static Future<void> saveAyahHighlightingEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_ayahHighlightingKey, value);
  }

  static Future<bool> getFitPortraitText() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('reader_fit_portrait_text') ?? true;
  }

  static Future<void> saveFitPortraitText(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reader_fit_portrait_text', value);
  }

  static Future<bool> getControlsArrowOnly() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('reader_controls_arrow_only') ?? false;
  }

  static Future<void> saveControlsArrowOnly(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reader_controls_arrow_only', value);
  }

  static Future<bool> getReaderWhiteBackground() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('reader_white_background') ?? false;
  }

  static Future<void> saveReaderWhiteBackground(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('reader_white_background', value);
  }

  static Future<void> savePageScalePortrait(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_pageScalePortraitKey, value.clamp(0.7, 1.0));
  }

  static Future<double> getPageScalePortrait() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getDouble(_pageScalePortraitKey) ?? 0.8).clamp(0.7, 1.0);
  }

  static Future<void> savePageScaleLandscape(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_pageScaleLandscapeKey, value.clamp(0.6, 1.0));
  }

  static Future<double> getPageScaleLandscape() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getDouble(_pageScaleLandscapeKey) ?? 0.9).clamp(0.6, 1.0);
  }

  static Future<void> saveMushaf(String mushaf) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('mushaf', mushaf);
  }

  static Future<String> getMushaf() async {
    final prefs = await SharedPreferences.getInstance();
    return MushafEdition.find(prefs.getString('mushaf') ?? '')?.id ??
        'indopak_tajweed';
  }

  static Future<void> ensureMushafDownloaded(
    String mushaf,
    int version, {
    MushafProgressCallback? onProgress,
  }) => MushafInstaller.ensureMushafDownloaded(
    mushaf,
    version,
    onProgress: onProgress,
  );
  static Future<bool> isMushafUpToDate(String mushaf, int version) =>
      MushafInstaller.isMushafUpToDate(mushaf, version);
  static Future<bool> isMushafAvailable(String mushaf) =>
      MushafInstaller.isMushafAvailable(mushaf);

  /// Only the local WebP pages and installation flag belong to the download.
  /// The source pack, audio, bookmarks and per-edition progress are independent.
  static Future<void> removeMushafDownload(String mushaf) async {
    final id = MushafEdition.of(mushaf).id;
    final documents = await getApplicationDocumentsDirectory();
    final pages = Directory('${documents.path}/$id');
    final prefs = await SharedPreferences.getInstance();
    final type = await FileSystemEntity.type(pages.path, followLinks: false);
    if (await getMushaf() == id) {
      throw StateError('Switch to another Mushaf before removing this one.');
    }
    if (type == FileSystemEntityType.directory) {
      await pages.delete(recursive: true);
    } else if (type != FileSystemEntityType.notFound) {
      throw StateError('Unexpected Mushaf directory');
    }
    QuranPageCache.evictDirectory(pages);
    await prefs.remove('${id}_version3');
  }

  static Future<void> markMushafDownloaded(String mushaf, int version) =>
      MushafInstaller.markMushafDownloaded(mushaf, version);
  static Future<File> downloadMushafZip(
    String mushaf, {
    MushafProgressCallback? onProgress,
  }) => MushafInstaller.downloadMushafZip(mushaf, onProgress: onProgress);
  static int expectedMushafPageCount(String mushaf) =>
      MushafInstaller.expectedMushafPageCount(mushaf);
  static Future<Directory> unzipMushaf(
    File zipFile,
    String mushaf, {
    MushafProgressCallback? onProgress,
  }) => MushafInstaller.unzipMushaf(zipFile, mushaf, onProgress: onProgress);
  static void validateExtractedPageCount(int files, int expectedPageCount) =>
      MushafInstaller.validateExtractedPageCount(files, expectedPageCount);
  static Future<void> validateMushafDirectory(
    Directory mushafDir,
    int expectedPageCount,
  ) => MushafInstaller.validateMushafDirectory(mushafDir, expectedPageCount);
  static Future<void> installMushafDirectory(
    Directory pendingDir,
    String mushaf,
  ) => MushafInstaller.installMushafDirectory(pendingDir, mushaf);
}
