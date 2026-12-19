import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const paths = MethodChannel('plugins.flutter.io/path_provider');
  const sqlite = MethodChannel('com.tekartik.sqflite');
  databaseFactory = databaseFactorySqflitePlugin;

  for (final script in ['uthmani', 'indopak']) {
    test(
      '$script shares install and queries and retries every failed step',
      () async {
        final dir = await Directory.systemTemp.createTemp('arabic-text');
        addTearDown(() async {
          messenger.setMockMethodCallHandler(paths, null);
          messenger.setMockMethodCallHandler(sqlite, null);
          await dir.delete(recursive: true);
        });
        final file = File('${dir.path}/arabic_$script.db');
        final bytes = await File('assets/arabic-text/$script.db').readAsBytes();
        // Cover both a truncated legacy install and same-length stale content.
        final original = script == 'uthmani'
            ? bytes.sublist(0, 40)
            : (bytes.sublist(0)..last ^= 1);
        await file.writeAsBytes(original);
        final blocked = await Directory('${file.path}.installing').create();
        var pathsRead = 0, opens = 0, queries = 0;
        messenger.setMockMethodCallHandler(paths, (_) async {
          pathsRead++;
          return dir.path;
        });
        messenger.setMockMethodCallHandler(sqlite, (call) async {
          if (call.method == 'openDatabase') {
            expect(call.arguments['readOnly'], true);
            expect(call.arguments['path'], file.path);
            expect(listEquals(await file.readAsBytes(), bytes), isTrue);
            expect(await File(blocked.path).exists(), isFalse);
            opens++;
            if (opens == 1) throw PlatformException(code: 'unavailable');
            return {'id': 1};
          }
          if (call.method == 'query') {
            queries++;
            if (queries == 1) throw PlatformException(code: 'unavailable');
            final surah = call.arguments['arguments'].single;
            return {
              'columns': ['ayah', 'text'],
              'rows': [
                [1, '$script $surah'],
              ],
            };
          }
          return null;
        });

        Future<Map<int, String>> read(int s) =>
            ArabicTextManager.getSurah(s, source: script);
        await expectLater(
          Future.wait([read(1), read(2)]),
          throwsA(isA<FileSystemException>()),
        );
        expect(pathsRead, 1);
        expect(opens, 0);
        expect(listEquals(await file.readAsBytes(), original), isTrue);

        await blocked.delete();
        await expectLater(
          Future.wait([read(1), read(2)]),
          throwsA(isA<PlatformException>()),
        );
        expect(pathsRead, 2);
        expect(opens, 1);

        final marker = File('${file.path}.verified');
        expect(await marker.exists(), isTrue);
        final old = DateTime.utc(2000);
        await marker.setLastModified(old);
        if (script == 'indopak') {
          // The marker should not hide a changed file, even of the same size.
          await file.writeAsBytes(original);
          await file.setLastModified(old);
        }
        await expectLater(
          Future.wait([read(1), read(1)]),
          throwsA(isA<PlatformException>()),
        );
        expect(queries, 1);
        // A verified, unchanged database should skip verification and writes.
        expect(
          (await marker.lastModified()).toUtc() == old,
          script == 'uthmani',
        );

        final results = await Future.wait([read(1), read(2), read(1), read(2)]);
        expect(results.first[1], '$script 1');
        expect(results.last[1], '$script 2');
        expect(() => results.first[1] = 'edited', throwsUnsupportedError);
        expect(await read(1), results.first);
        expect(pathsRead, 3);
        expect(opens, 2);
        expect(queries, 3);
      },
    );
  }
}
