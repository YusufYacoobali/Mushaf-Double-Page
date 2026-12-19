import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

/// A read-only SQLite asset shared by features on the app isolate.
/// Only use this for copies of bundled data, never for user-created data.
abstract final class BundledDatabase {
  static final _databases = <String, Future<Database>>{};

  static Future<Database> open({
    required String assetPath,
    required String fileName,
  }) => _databases.putIfAbsent(fileName, () async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      await _install(file, assetPath);
      return await openDatabase(file.path, readOnly: true);
    } catch (_) {
      _databases.remove(fileName);
      rethrow;
    }
  });

  // Increment when shipping new versions of the bundled databases.
  static const _version = 1;

  static Future<void> _install(File file, String assetPath) async {
    String stamp(FileStat stat) =>
        '$_version:$assetPath:${stat.size}:${stat.modified.microsecondsSinceEpoch}';
    final marker = File('${file.path}.verified');
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.file && await marker.exists()) {
      try {
        if (await marker.readAsString() == stamp(stat)) return;
      } on FileSystemException {
        // A missing or unreadable marker only means we must recheck.
      } on FormatException {
        // A damaged marker must never prevent opening a valid copy.
      }
    }

    final bytes = Uint8List.sublistView(await rootBundle.load(assetPath));
    if (!await _matches(file, bytes)) {
      // An interrupted copy must never become the database. Reuse the
      // staging name so the next launch can replace an abandoned write.
      final stage = File('${file.path}.installing');
      try {
        await stage.writeAsBytes(bytes, flush: true);
        await stage.rename(file.path);
      } finally {
        if (await stage.exists()) await stage.delete();
      }
    }
    try {
      await marker.writeAsString(stamp(await file.stat()));
    } on FileSystemException {
      // Keep a complete database readable even on a full device.
    }
  }

  // Check legacy copies and updated assets in chunks to avoid allocating a
  // second full tafseer database in memory. Verified copies skip this work.
  static Future<bool> _matches(File file, Uint8List bytes) async {
    if (!await file.exists() || await file.length() != bytes.length) {
      return false;
    }
    var offset = 0;
    await for (final chunk in file.openRead()) {
      final end = offset + chunk.length;
      if (end > bytes.length ||
          !listEquals(chunk, Uint8List.sublistView(bytes, offset, end))) {
        return false;
      }
      offset = end;
    }
    return offset == bytes.length;
  }
}
