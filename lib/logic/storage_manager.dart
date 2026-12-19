import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, listEquals;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/bookmark.dart';
import '../models/reading_position.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../utils/cache.dart';
import '../utils/page_ayah_index.dart';
import '../utils/reader_glass.dart';
import '../utils/preference_write.dart';
import 'mushaf_installer.dart';

export 'mushaf_installer.dart'
    show MushafDownloadProgress, MushafProgressCallback, LocalMushaf;

/// Reader preferences and bookmarks, with the original installation API for callers.
class StorageManager {
  /// Preference keys
  static const _kCurrentPageKey = 'CurrentPage1';
  static const _kBookmarkKey = 'bookmarks1';
  static const _positionsKey = 'reading_positions_v1';
  static const _madaniDeferredKey = 'madani_1441_upgrade_deferred';
  static const _darkModeKey = 'dark_mode';
  static const _appDarkModeKey = 'app_dark_mode';
  static const _ayahHighlightingKey = 'ayah_highlighting_enabled';
  static const _pageScalePortraitKey = 'quran_single_page_scale';
  static const _pageScaleLandscapeKey = 'quran_landscape_page_scale';
  static const _welcomeKey = 'reader_welcome_complete';
  static const defaultPageScale = .70;

  /// Previous versions applied these values without writing a preference.
  /// Freeze them once during an upgrade, before changing the fresh defaults.
  static Future<bool> needsWelcome({required bool returning}) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.get(_welcomeKey) == true) return false;
    if (!returning) return true;
    if (!prefs.containsKey(_pageScalePortraitKey)) {
      await prefs.setDouble(_pageScalePortraitKey, .80);
    }
    if (!prefs.containsKey(_pageScaleLandscapeKey)) {
      await prefs.setDouble(_pageScaleLandscapeKey, .90);
    }
    await ReaderGlass.preservePreviousDefaults(prefs);
    await prefs.setBool(_welcomeKey, true);
    return false;
  }

  static Future<void> completeWelcome() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_welcomeKey, true);
  }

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
    final moved = prefs.get(_pageKey(id)) != page;
    await prefs.setInt(_pageKey(id), page);
    if (moved && prefs.containsKey(_originKey(id))) {
      await prefs.remove(_originKey(id));
    }
  }

  static Future<int> getCurrentPage() async {
    final prefs = await SharedPreferences.getInstance();
    final edition = MushafEdition.of(await getMushaf());
    // Only older builds saved a single file number for the original scans.
    final legacy = edition.includeCovers ? prefs.get(_kCurrentPageKey) : null;
    final saved = prefs.get(_pageKey(edition.id));
    final page = saved is int
        ? saved
        : legacy is int
        ? legacy
        : edition.firstPage;
    return page.clamp(edition.firstPage, edition.lastPage);
  }

  static Future<bool> get madaniUpgradeDeferred async =>
      (await SharedPreferences.getInstance()).get(_madaniDeferredKey) == true;

  static Future<void> deferMadaniUpgrade() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_madaniDeferredKey, true);
  }

  static Future<int?> saved1441Page() async {
    final prefs = await SharedPreferences.getInstance();
    final edition = MushafEdition.of(MushafEdition.replacementId);
    final page = prefs.get(_pageKey(edition.id));
    return page is int && page >= edition.firstPage && page <= edition.lastPage
        ? page
        : null;
  }

  /// Never download in the background or replace an independent 1441H
  /// position. Opening a previously selected Classic copy must work offline.
  static Future<bool> upgradeClassicIfReady() async {
    const from = MushafEdition.classicId;
    const to = MushafEdition.replacementId;
    if (await getMushaf() != from) return false;
    final prefs = await SharedPreferences.getInstance();
    final page = prefs.get(_pageKey(from)) ?? prefs.get(_kCurrentPageKey);
    if (page is! int ||
        !MushafEdition.sameMadaniPage(from, to, page) ||
        prefs.containsKey(_pageKey(to)) ||
        await localState(MushafEdition.of(to)) != LocalMushaf.ready) {
      return false;
    }
    await selectMushaf(to, source: from, page: page);
    return true;
  }

  /// The picker and first-run upgrade prompt use the same validated switch.
  static Future<void> switchFromClassic({
    required bool resume,
    int? page,
  }) async {
    final edition = MushafEdition.of(MushafEdition.replacementId);
    if (await localState(edition) != LocalMushaf.ready) {
      throw StateError('1441H is not installed');
    }
    if (resume && await saved1441Page() != null) {
      await getBookmarks(edition.id);
      await saveMushaf(edition.id);
      return;
    }
    await selectMushaf(edition.id, source: MushafEdition.classicId, page: page);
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
    if (target.id == MushafEdition.replacementId) {
      await _importClassicBookmarks(prefs);
      // Older versions stored only a shared file number. Keep Classic's
      // original location even after the global selection changes.
      if (from.legacy &&
          !prefs.containsKey(_pageKey(from.id)) &&
          !await writePreference(
            prefs,
            () => prefs.setInt(_pageKey(from.id), current),
          )) {
        throw StateError('Could not preserve the Classic page');
      }
    }
    // The destination can have its own saved place. Publish the selection
    // last and undo any partial writes if switching fails.
    final pageKey = _pageKey(target.id);
    final originKey = _originKey(target.id);
    final before = {
      pageKey: prefs.get(pageKey),
      originKey: prefs.get(originKey),
      'mushaf': prefs.get('mushaf'),
    };
    try {
      if (!await prefs.setInt(pageKey, mapped)) {
        throw StateError('Could not save the new reading position');
      }
      if (!await prefs.setStringList(originKey, [
        '$mapped',
        origin.id,
        '$originPage',
      ])) {
        throw StateError('Could not save the original reading position');
      }
      await saveMushaf(target.id);
    } catch (_) {
      await _restoreSelection(prefs, before);
      rethrow;
    }
  }

  static Future<void> _restoreSelection(
    SharedPreferences prefs,
    Map<String, Object?> before,
  ) async {
    // A setter updates the cache even when its platform write is rejected.
    // Read back what actually changed before issuing compensating writes.
    try {
      await prefs.reload();
    } catch (_) {
      // Still try to restore all changed keys from the in-memory snapshot.
    }
    for (final MapEntry(:key, :value) in before.entries) {
      final current = prefs.get(key);
      if (current == value ||
          current is List && value is List && listEquals(current, value)) {
        continue;
      }
      try {
        final restored = await writePreference(
          prefs,
          () => switch (value) {
            null => prefs.remove(key),
            int n => prefs.setInt(key, n),
            String s => prefs.setString(key, s),
            List rows => prefs.setStringList(key, rows.cast<String>()),
            bool b => prefs.setBool(key, b),
            double d => prefs.setDouble(key, d),
            _ => Future.value(false),
          },
        );
        if (!restored) debugPrint('Could not restore $key after switching');
      } catch (error) {
        // Try the remaining keys and report the original switch failure.
        debugPrint('Could not restore $key after switching: $error');
      }
    }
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
    return value is Map<String, dynamic> ? _bookmarkFromMap(value) : null;
  }

  static Bookmark? _bookmarkFromMap(Map<String, dynamic> value) {
    final id = value['mushaf'] ?? 'indopak_tajweed';
    final edition = id is String ? MushafEdition.find(id) : null;
    if (edition == null) return null;
    final rawPage = value['pageNumber'];
    int? page =
        rawPage is int &&
            rawPage >= edition.firstPage &&
            rawPage <= edition.lastPage
        ? rawPage
        : null;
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
    // Prefer the actual leaf when a verse spans more than one page.
    // Only repair coordinates in the edition whose index is available.
    if (surah is int &&
        ayah is int &&
        PageAyahIndex.supportsMushaf(edition.id)) {
      final matches =
          page != null &&
          PageAyahIndex.containsAyah(page, surah, ayah, mushaf: edition.id);
      if (!matches) {
        page = PageAyahIndex.pageOfAyah(surah, ayah, mushaf: edition.id);
      }
    }
    if (page == null) return null;
    final name = page == rawPage ? value['surah'] : null;
    final label = value['name'];
    return Bookmark(
      pageNumber: page,
      mushaf: edition.id,
      surahNumber: surah as int?,
      ayah: ayah as int?,
      surah: name is String ? name : null,
      name: label is String && label.trim().isNotEmpty ? label.trim() : null,
    );
  }

  static Future<void> saveBookmarks(
    List<Bookmark> bookmarks, {
    String? mushaf,
  }) async {
    final id = mushaf ?? bookmarks.firstOrNull?.mushaf;
    if (id == null) return;
    final target = MushafEdition.of(id).id;
    if (!PageAyahIndex.supportsMushaf(target)) {
      await PageAyahIndex.ensureLoaded(target);
    }
    final prefs = await SharedPreferences.getInstance();
    // Leave other editions and unreadable entries untouched. Reading and
    // updating a healthy bookmark must never depend on decoding every row.
    await _writeRows(prefs, _kBookmarkKey, [
      for (final row in _storedBookmarks(prefs))
        if (_readBookmark(row)?.mushaf != target) row,
      for (final bookmark in bookmarks) jsonEncode(bookmark.toMap()),
    ]);
  }

  static Future<void> _writeRows(
    SharedPreferences prefs,
    String key,
    List<String> rows,
  ) async {
    try {
      if (!await prefs.setStringList(key, rows)) {
        throw StateError('Could not save reading locations');
      }
    } catch (_) {
      await prefs.reload();
      rethrow;
    }
  }

  static ReadingPosition? _readPosition(String row) {
    try {
      final value = jsonDecode(row);
      if (value is! Map<String, dynamic>) return null;
      final id = value['id'], name = value['label'];
      if (id is! String ||
          id.isEmpty ||
          name is! String ||
          name.trim().isEmpty) {
        return null;
      }
      final origin = _bookmarkFromMap(value);
      if (origin == null || !origin.isAyah) return null;
      return ReadingPosition(
        id: id,
        name: name.trim(),
        colour: PositionColour.values.firstWhere(
          (colour) => colour.name == value['colour'],
          orElse: () => PositionColour.teal,
        ),
        origin: origin,
      );
    } on FormatException {
      return null;
    }
  }

  static Iterable<String> _positionRows(SharedPreferences prefs) {
    final rows = prefs.get(_positionsKey);
    return rows is List ? rows.whereType<String>() : const [];
  }

  static Future<List<ReadingPosition>> getReadingPositions() async {
    final prefs = await SharedPreferences.getInstance();
    final ids = <String>{};
    return _positionRows(prefs)
        .map(_readPosition)
        .whereType<ReadingPosition>()
        .where((position) => ids.add(position.id))
        .toList();
  }

  static Future<void> saveReadingPositions(
    List<ReadingPosition> positions,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await _writeRows(prefs, _positionsKey, [
      for (final row in _positionRows(prefs))
        if (_readPosition(row) == null) row,
      for (final position in positions) jsonEncode(position.toMap()),
    ]);
  }

  // Append copies in one write. Leave Classic rows, cover-only locations,
  // unknown attributes and other editions byte-for-byte intact. A retry after
  // interruption merges by bookmark identity. A completed import never
  // recreates bookmarks that the reader later deletes from 1441H.
  static Future<void> _importClassicBookmarks(SharedPreferences prefs) async {
    const done = 'madani_1441h_bookmarks_imported_v1';
    const from = MushafEdition.classicId;
    const to = MushafEdition.replacementId;
    if (prefs.get(done) == true || !prefs.containsKey(_kBookmarkKey)) return;
    await PageAyahIndex.ensureLoaded(from);
    await PageAyahIndex.ensureLoaded(to);
    final stored = prefs.get(_kBookmarkKey);
    if (stored is! List || stored.any((entry) => entry is! String)) return;
    final rows = stored.cast<String>();
    final existing = rows
        .map(_readBookmark)
        .whereType<Bookmark>()
        .where((b) => b.mushaf == to)
        .toList();
    final copies = <String>[];
    var found = false;
    for (final row in rows) {
      final old = _readBookmark(row);
      if (old == null || old.mushaf != from) continue;
      found = true;
      if (!MushafEdition.sameMadaniPage(from, to, old.pageNumber) ||
          existing.any(old.sameAs)) {
        continue;
      }
      final item = jsonDecode(row) as Map<String, dynamic>;
      item['mushaf'] = to;
      item['pageNumber'] = old.pageNumber;
      copies.add(jsonEncode(item));
      existing.add(old);
    }
    if (!found) return;
    try {
      if (copies.isNotEmpty &&
          !await prefs.setStringList(_kBookmarkKey, [...rows, ...copies])) {
        throw StateError('Could not copy Classic bookmarks');
      }
      if (!await prefs.setBool(done, true)) {
        throw StateError('Could not mark Classic bookmarks imported');
      }
    } catch (_) {
      // SharedPreferences updates its in-memory view before writing to disk.
      await prefs.reload();
      rethrow;
    }
  }

  static Future<List<Bookmark>> getBookmarks(String currentMushaf) async {
    final prefs = await SharedPreferences.getInstance();
    final id = MushafEdition.of(currentMushaf).id;
    await PageAyahIndex.ensureLoaded(id);
    if (id == MushafEdition.replacementId) {
      // Existing 1441H readers can open offline even if storage is full.
      try {
        await _importClassicBookmarks(prefs);
      } catch (error) {
        debugPrint('Classic bookmark copy deferred: $error');
      }
    }
    return _storedBookmarks(prefs)
        .map(_readBookmark)
        .whereType<Bookmark>()
        .where((bookmark) => bookmark.mushaf == id)
        .toList();
  }

  static Future<bool> getDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_darkModeKey);
    return value is bool ? value : false;
  }

  static Future<void> _saveAppearance(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!await writePreference(prefs, () => prefs.setBool(key, value))) {
      throw StateError('Could not save appearance preference');
    }
  }

  static Future<void> saveDarkMode(bool value) =>
      _saveAppearance(_darkModeKey, value);

  static Future<bool> getAppDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_appDarkModeKey);
    return value is bool ? value : false;
  }

  static Future<void> saveAppDarkMode(bool value) =>
      _saveAppearance(_appDarkModeKey, value);

  static Future<bool> getAyahHighlightingEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_ayahHighlightingKey);
    return value is bool ? value : true;
  }

  static Future<void> saveAyahHighlightingEnabled(bool value) =>
      _saveAppearance(_ayahHighlightingKey, value);

  static Future<bool> getFitPortraitText() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get('reader_fit_portrait_text');
    return value is bool ? value : true;
  }

  static Future<void> saveFitPortraitText(bool value) =>
      _saveAppearance('reader_fit_portrait_text', value);

  static Future<bool> getControlsArrowOnly() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get('reader_controls_arrow_only');
    return value is bool ? value : false;
  }

  static Future<void> saveControlsArrowOnly(bool value) =>
      _saveAppearance('reader_controls_arrow_only', value);

  static Future<bool> getReaderWhiteBackground() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get('reader_white_background');
    return value is bool ? value : false;
  }

  static Future<void> saveReaderWhiteBackground(bool value) =>
      _saveAppearance('reader_white_background', value);

  static Future<void> savePageScalePortrait(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_pageScalePortraitKey, value.clamp(0.7, 1.0));
  }

  static Future<double> getPageScalePortrait() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_pageScalePortraitKey);
    return value is num && value.isFinite
        ? value.toDouble().clamp(0.7, 1.0)
        : defaultPageScale;
  }

  static Future<void> savePageScaleLandscape(double value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_pageScaleLandscapeKey, value.clamp(0.6, 1.0));
  }

  static Future<double> getPageScaleLandscape() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(_pageScaleLandscapeKey);
    return value is num && value.isFinite
        ? value.toDouble().clamp(0.6, 1.0)
        : defaultPageScale;
  }

  /// Called only after a first installation has completed. Existing readers
  /// keep their previous page, including a cover, when repairing an edition.
  static Future<void> startReading(MushafEdition edition) async {
    await saveCurrentPage(edition.firstAyahPage, mushaf: edition.id);
    await saveMushaf(edition.id);
  }

  static Future<void> saveMushaf(String mushaf) async {
    final prefs = await SharedPreferences.getInstance();
    try {
      if (!await prefs.setString('mushaf', mushaf)) {
        throw StateError('Could not save the selected Mushaf');
      }
    } catch (_) {
      await prefs.reload();
      rethrow;
    }
  }

  static Future<bool> hasReadingHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final id = await getMushaf();
    return prefs.containsKey('mushaf') ||
        prefs.containsKey(_kCurrentPageKey) ||
        prefs.containsKey(_pageKey(id)) ||
        prefs.containsKey('${id}_version3');
  }

  static Future<String> getMushaf() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.get('mushaf');
    return MushafEdition.find(saved is String ? saved : '')?.id ??
        'indopak_tajweed';
  }

  static Future<void> ensureMushafDownloaded(
    String mushaf,
    int version, {
    MushafProgressCallback? onProgress,
    bool repair = false,
  }) => MushafInstaller.ensureMushafDownloaded(
    mushaf,
    version,
    onProgress: onProgress,
    repair: repair,
  );
  static Future<LocalMushaf> localState(MushafEdition edition) =>
      MushafInstaller.localState(edition);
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
    if (await getMushaf() == id) {
      throw StateError('Switch to another Mushaf before removing this one.');
    }
    for (final suffix in ['_backup', '_pending', '']) {
      final folder = Directory('${pages.path}$suffix');
      final type = await FileSystemEntity.type(folder.path, followLinks: false);
      if (type == FileSystemEntityType.directory) {
        await folder.delete(recursive: true);
      } else if (type != FileSystemEntityType.notFound) {
        throw StateError('Unexpected Mushaf directory');
      }
    }
    final zip = File('${documents.path}/quran_$id.zip');
    if (await zip.exists()) await zip.delete();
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
