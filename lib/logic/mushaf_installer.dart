import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../firebase_options.dart';
import '../models/mushaf_edition.dart';
import '../utils/cache.dart';

typedef MushafProgressCallback = void Function(MushafDownloadProgress progress);

class MushafDownloadProgress {
  final String message;
  final double? value;

  final Future<bool> Function()? cancel;

  const MushafDownloadProgress(this.message, [this.value, this.cancel]);
}

void _extractMushafZipInIsolate(List<Object?> args) {
  final zipPath = args[0] as String;
  final outputPath = args[1] as String;
  final expectedPageCount = args[2] as int;
  final sendPort = args[3] as SendPort;

  try {
    final count = _extractMushafZip(
      zipPath,
      outputPath,
      expectedPageCount,
      sendPort,
    );
    sendPort.send({'type': 'done', 'count': count});
  } catch (e, stackTrace) {
    sendPort.send({
      'type': 'error',
      'error': e.toString(),
      'stackTrace': stackTrace.toString(),
    });
  }
}

int _extractMushafZip(
  String zipPath,
  String outputPath,
  int expectedPageCount,
  SendPort sendPort,
) {
  final input = InputFileStream(zipPath);

  try {
    final archive = ZipDecoder().decodeStream(input);
    var count = 0;
    final seen = <int>{};

    for (final entry in archive) {
      if (!entry.isFile || !entry.name.endsWith('.webp')) continue;

      final name = entry.name.split('/').last.split('\\').last;
      final page = int.tryParse(name.split('.').first);
      if (page == null ||
          page < 1 ||
          page > expectedPageCount ||
          name != '$page.webp' ||
          !seen.add(page) ||
          entry.size == 0) {
        throw StateError('Invalid or duplicate Mushaf page: $name');
      }

      final output = OutputFileStream('$outputPath/$name');
      try {
        entry.writeContent(output);
        count++;
        if (count == expectedPageCount || count % 25 == 0) {
          sendPort.send({'type': 'progress', 'count': count});
        }
      } finally {
        output.closeSync();
      }
    }

    archive.clear();
    return count;
  } finally {
    input.closeSync();
  }
}

enum LocalMushaf { missing, damaged, ready }

/// Downloads an edition into staging, then swaps it into the reader's document directory.
abstract final class MushafInstaller {
  // The picker and startup recovery can inspect an edition concurrently.
  // Never classify a ZIP or staging folder in use as an abandoned download.
  static final _installs = <String, Future<void>>{};

  static Future<Directory> _pages(MushafEdition edition) async {
    final root = await getApplicationDocumentsDirectory();
    return Directory('${root.path}/${edition.id}');
  }

  static Future<void> ensureMushafDownloaded(
    String mushaf,
    int version, {
    MushafProgressCallback? onProgress,
    bool repair = false,
  }) async {
    final edition = MushafEdition.of(mushaf);
    final pages = await _pages(edition);
    return _installs.putIfAbsent(
      pages.path,
      () =>
          _ensure(edition, pages, version, onProgress, repair).whenComplete(() {
            _installs.remove(pages.path);
          }),
    );
  }

  static Future<void> _ensure(
    MushafEdition edition,
    Directory pages,
    int version,
    MushafProgressCallback? onProgress,
    bool repair,
  ) async {
    final mushaf = edition.id;
    onProgress?.call(const MushafDownloadProgress('Checking local Mushaf'));
    final state = await _check(edition, pages);
    if (!repair && state == LocalMushaf.ready) return;

    onProgress?.call(const MushafDownloadProgress('Downloading Mushaf', 0));
    final zipFile = await downloadMushafZip(mushaf, onProgress: onProgress);
    Directory? pending;

    try {
      onProgress?.call(const MushafDownloadProgress('Checking download'));
      await verifyDownload(zipFile, edition);
      onProgress?.call(const MushafDownloadProgress('Preparing pages', 0));
      pending = await unzipMushaf(zipFile, mushaf, onProgress: onProgress);

      onProgress?.call(const MushafDownloadProgress('Installing pages'));
      await installMushafDirectory(pending, mushaf);
      pending = null;
      await markMushafDownloaded(mushaf, version);

      onProgress?.call(const MushafDownloadProgress('Opening Mushaf', 1));
    } finally {
      await _discard(zipFile);
      if (pending != null) await _discard(pending);
    }
  }

  static Future<void> verifyDownload(File file, MushafEdition edition) async {
    final expected = edition.sha256;
    if (await file.length() != edition.bytes) {
      throw StateError('Incomplete download for ${edition.id}');
    }
    final path = file.path;
    final digest = await Isolate.run(
      () async => (await sha256.bind(File(path).openRead()).first).toString(),
    );
    if (digest != expected) {
      throw StateError('Mushaf download did not match the edition');
    }
  }

  static Future<bool> isMushafUpToDate(String mushaf, int version) async {
    final prefs = await SharedPreferences.getInstance();

    final savedVersion = prefs.get('${mushaf}_version3');

    return savedVersion == version;
  }

  static Future<bool> _valid(Directory directory, int count) async {
    try {
      await validateMushafDirectory(directory, count);
      return true;
    } on StateError {
      return false;
    } on FileSystemException {
      return false;
    }
  }

  static Future<bool> isMushafAvailable(String mushaf) async {
    final edition = MushafEdition.of(mushaf);
    return _valid(await _pages(edition), edition.fileCount);
  }

  static Future<void> _discard(FileSystemEntity item) async {
    try {
      if (await item.exists()) await item.delete(recursive: item is Directory);
    } on FileSystemException {
      // Cleanup must not block opening a good copy. Retry on the next launch.
    }
  }

  /// An interrupted download may belong to an edition the reader never opens.
  /// Check only known leftovers, without walking every installed book.
  static Future<void> cleanupInterruptedDownloads() async {
    try {
      final root = await getApplicationDocumentsDirectory();
      final paths = await root
          .list(followLinks: false)
          .map((e) => e.path)
          .toSet();
      for (final edition in MushafEdition.all) {
        final id = edition.id;
        final pages = '${root.path}/$id';
        if (_installs.containsKey(pages)) continue;
        if (paths.contains('${root.path}/quran_$id.zip') ||
            paths.contains('${pages}_pending') ||
            paths.contains('${pages}_backup')) {
          try {
            await _check(edition, Directory(pages));
          } catch (_) {
            // An inaccessible edition should not prevent cleaning the others.
          }
        }
      }
    } catch (_) {
      // Documents may be temporarily inaccessible during startup.
    }
  }

  static Future<LocalMushaf> localState(MushafEdition edition) async {
    final pages = await _pages(edition);
    final install = _installs[pages.path];
    if (install != null) {
      try {
        await install;
        return LocalMushaf.ready;
      } catch (_) {
        // A failed repair can leave a usable previous copy.
      }
    }
    return _check(edition, pages);
  }

  // Only one check may move a backup. Repairs also join any pending check.
  static final _checks = <String, Future<LocalMushaf>>{};
  static Future<LocalMushaf> _check(MushafEdition edition, Directory pages) =>
      _checks.putIfAbsent(
        pages.path,
        () => _inspect(edition, pages).whenComplete(() {
          _checks.remove(pages.path);
        }),
      );

  static Future<LocalMushaf> _inspect(
    MushafEdition edition,
    Directory pages,
  ) async {
    final id = edition.id;
    await _discard(File('${pages.parent.path}/quran_$id.zip'));
    final backup = Directory('${pages.path}_backup');
    final pending = Directory('${pages.path}_pending');
    final current = await isMushafUpToDate(id, edition.version);
    final count = edition.fileCount;
    final [live, hasBackup, hasPending] = await Future.wait([
      pages.exists(),
      backup.exists(),
      pending.exists(),
    ]);

    // A stamp is written only after validating the staged directory. It also
    // covers process death after the swap but before updating preferences.
    Future<bool> stamped(Directory d) async {
      final marker = File('${d.path}/.edition');
      try {
        return await marker.exists() &&
            await marker.length() == edition.sha256.length &&
            await marker.readAsString() == edition.sha256;
      } on FileSystemException {
        // An unreadable marker cannot prove a complete installation.
        return false;
      } on FormatException {
        return false;
      }
    }

    if (live &&
        (current || await stamped(pages)) &&
        await _valid(pages, count)) {
      if (hasPending) await _discard(pending);
      if (hasBackup) await _discard(backup);
      if (!current) await markMushafDownloaded(id, edition.version);
      return LocalMushaf.ready;
    }
    if (hasPending && await stamped(pending) && await _valid(pending, count)) {
      await installMushafDirectory(pending, id);
      await markMushafDownloaded(id, edition.version);
      return LocalMushaf.ready;
    }
    if (hasPending) await _discard(pending);
    if (hasBackup &&
        (current || await stamped(backup)) &&
        await _valid(backup, count)) {
      // Restore the verified copy before asking for any network access.
      if (live) await pages.delete(recursive: true);
      await backup.rename(pages.path);
      QuranPageCache.evictDirectory(pages);
      await markMushafDownloaded(id, edition.version);
      return LocalMushaf.ready;
    }
    return live || hasBackup || current
        ? LocalMushaf.damaged
        : LocalMushaf.missing;
  }

  static Future<void> markMushafDownloaded(String mushaf, int version) async {
    final prefs = await SharedPreferences.getInstance();

    await prefs.setInt('${mushaf}_version3', version);
  }

  static Future<File> downloadMushafZip(
    String mushaf, {
    MushafProgressCallback? onProgress,
  }) async {
    // An offline reader does not depend on Firebase initialisation.
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }
    final ref = FirebaseStorage.instance.ref().child(
      MushafEdition.of(mushaf).storagePath,
    );

    final dir = await getApplicationDocumentsDirectory();

    final file = File('${dir.path}/quran_$mushaf.zip');

    final task = ref.writeToFile(file);
    onProgress?.call(
      MushafDownloadProgress('Downloading Mushaf', 0, task.cancel),
    );
    final subscription = task.snapshotEvents.listen(
      (snapshot) {
        final totalBytes = snapshot.totalBytes;
        if (totalBytes <= 0) return;

        final value = snapshot.bytesTransferred / totalBytes;
        final percent = (value * 100).clamp(0, 100).round();

        onProgress?.call(
          MushafDownloadProgress(
            'Downloading Mushaf $percent%',
            value,
            task.cancel,
          ),
        );
      },
      onError: (Object _) {
        // The awaited task below reports the same error, including cancellation.
      },
    );

    try {
      await task;
    } catch (_) {
      await _discard(file);
      rethrow;
    } finally {
      await subscription.cancel();
    }

    return file;
  }

  static int expectedMushafPageCount(String mushaf) =>
      MushafEdition.of(mushaf).fileCount;

  static Future<Directory> unzipMushaf(
    File zipFile,
    String mushaf, {
    MushafProgressCallback? onProgress,
  }) async {
    final dir = await getApplicationDocumentsDirectory();

    final outputDir = Directory('${dir.path}/${mushaf}_pending');
    final expectedPageCount = expectedMushafPageCount(mushaf);

    if (outputDir.existsSync()) {
      await outputDir.delete(recursive: true);
    }
    await outputDir.create(recursive: true);

    try {
      final count = await _extractMushafZipWithProgress(
        zipFile.path,
        outputDir.path,
        expectedPageCount,
        onProgress: onProgress,
      );
      validateExtractedPageCount(count, expectedPageCount);
      return outputDir;
    } catch (_) {
      if (await outputDir.exists()) await outputDir.delete(recursive: true);
      rethrow;
    }
  }

  static Future<int> _extractMushafZipWithProgress(
    String zipPath,
    String outputPath,
    int expectedPageCount, {
    MushafProgressCallback? onProgress,
  }) async {
    final receivePort = ReceivePort();
    final completer = Completer<int>();

    final isolate = await Isolate.spawn(_extractMushafZipInIsolate, [
      zipPath,
      outputPath,
      expectedPageCount,
      receivePort.sendPort,
    ]);

    late final StreamSubscription subscription;
    subscription = receivePort.listen((message) {
      if (message is! Map) return;

      switch (message['type']) {
        case 'progress':
          final count = message['count'] as int;
          final value = (count / expectedPageCount).clamp(0.0, 1.0);
          onProgress?.call(
            MushafDownloadProgress(
              'Preparing pages $count/$expectedPageCount',
              value,
            ),
          );
          break;
        case 'done':
          if (!completer.isCompleted) {
            completer.complete(message['count'] as int);
          }
          break;
        case 'error':
          if (!completer.isCompleted) {
            completer.completeError(
              StateError(message['error'] as String),
              StackTrace.fromString(message['stackTrace'] as String),
            );
          }
          break;
      }
    });

    try {
      return await completer.future;
    } finally {
      isolate.kill(priority: Isolate.immediate);
      await subscription.cancel();
      receivePort.close();
    }
  }

  static void validateExtractedPageCount(int files, int expectedPageCount) {
    if (files < expectedPageCount) {
      throw StateError(
        'Downloaded mushaf is incomplete: $files/$expectedPageCount pages',
      );
    }
  }

  // Check the first frame signature too. A valid container alone does not
  // imply that the image data survived. Later decode errors are handled in
  // the reader rather than decoding every page during cold start.
  static bool _validFrame(ByteData data) {
    final size = data.getUint32(16, Endian.little);
    switch (data.getUint32(12)) {
      case 0x56503820: // VP8 key frame
        return size >= 10 &&
            data.getUint8(20).isEven &&
            data.getUint16(23) == 0x9d01 &&
            data.getUint8(25) == 0x2a &&
            data.getUint16(26, Endian.little) & 0x3fff != 0 &&
            data.getUint16(28, Endian.little) & 0x3fff != 0;
      case 0x5650384c: // VP8L
        return size >= 5 &&
            data.getUint8(20) == 0x2f &&
            data.getUint8(24) & 0xe0 == 0;
      case 0x56503858: // VP8X
        return size == 10 &&
            data.getUint32(20) & 0xc1ffffff == 0 &&
            data.getUint32(4, Endian.little) >= 30;
      default:
        return false;
    }
  }

  static Future<void> validateMushafDirectory(
    Directory mushafDir,
    int expectedPageCount,
  ) async {
    final path = mushafDir.path;
    // Keep filesystem work off the UI isolate. Reading only the header of
    // each expected file avoids decoding hundreds of MB at every launch.
    await Isolate.run(() {
      if (FileSystemEntity.typeSync(path, followLinks: false) !=
          FileSystemEntityType.directory) {
        throw FileSystemException('Missing Mushaf directory', path);
      }
      final header = Uint8List(30);
      final data = ByteData.sublistView(header);
      for (var page = 1; page <= expectedPageCount; page++) {
        final file = File('$path/$page.webp');
        if (FileSystemEntity.typeSync(file.path, followLinks: false) !=
            FileSystemEntityType.file) {
          throw StateError('Missing Mushaf page $page');
        }
        final input = file.openSync();
        try {
          final length = input.lengthSync();
          if (input.readIntoSync(header) != header.length ||
              data.getUint32(0) != 0x52494646 || // RIFF
              data.getUint32(8) != 0x57454250 || // WEBP
              data.getUint32(4, Endian.little) + 8 != length ||
              data.getUint32(16, Endian.little) + 20 > length ||
              !_validFrame(data)) {
            throw StateError('Damaged Mushaf page $page');
          }
        } finally {
          input.closeSync();
        }
      }
    });
  }

  static Future<void> installMushafDirectory(
    Directory pendingDir,
    String mushaf,
  ) async {
    final dir = await getApplicationDocumentsDirectory();

    final mushafDir = Directory('${dir.path}/$mushaf');
    final backupDir = Directory('${dir.path}/${mushaf}_backup');

    // A failed repair must leave the current pages and any backup intact.
    final edition = MushafEdition.of(mushaf);
    await validateMushafDirectory(pendingDir, edition.fileCount);
    await File(
      '${pendingDir.path}/.edition',
    ).writeAsString(edition.sha256, flush: true);
    if (backupDir.existsSync() && mushafDir.existsSync()) {
      await backupDir.delete(recursive: true);
    }

    if (mushafDir.existsSync()) {
      await mushafDir.rename(backupDir.path);
    }

    try {
      await pendingDir.rename(mushafDir.path);
    } catch (_) {
      if (!mushafDir.existsSync() && backupDir.existsSync()) {
        await backupDir.rename(mushafDir.path);
      }
      rethrow;
    }
    QuranPageCache.evictDirectory(mushafDir);
    // Cleanup failure must never roll back a complete installation.
    await _discard(backupDir);
  }
}
