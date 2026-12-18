import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/logic/mushaf_installer.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fixtures/mushaf_files.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  setUp(() async {
    documents = await Directory.systemTemp.createTemp('mushaf-install');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => documents.path,
    );
    SharedPreferences.setMockInitialValues({
      'madani_version3': 2,
      'CurrentPage1': 45,
      'bookmarks1': ['{"pageNumber":45,"mushaf":"madani"}'],
    });
  });
  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    await documents.delete(recursive: true);
  });

  test(
    'offload preserves bookmarks, position, audio and the active Mushaf',
    () async {
      final prefs = await SharedPreferences.getInstance();
      await StorageManager.saveCurrentPage(49, mushaf: 'madani');
      final audio = await File(
        '${documents.path}/audio/recitation.mp3',
      ).create(recursive: true);
      final active = await File(
        '${documents.path}/indopak_tajweed/1.webp',
      ).create(recursive: true);
      final pages = await Directory('${documents.path}/madani').create();
      await File('${pages.path}/1.webp').create();
      await expectLater(
        StorageManager.removeMushafDownload('indopak'),
        throwsStateError,
      );
      await expectLater(
        StorageManager.removeMushafDownload('../audio'),
        throwsArgumentError,
      );
      await StorageManager.removeMushafDownload('madani');
      expect(await pages.exists(), isFalse);
      expect(prefs.containsKey('madani_version3'), isFalse);
      expect(prefs.getInt('CurrentPage1_madani'), 49);
      expect(
        (await StorageManager.getBookmarks('madani')).single.pageNumber,
        45,
      );
      expect(await audio.exists(), isTrue);
      expect(await active.exists(), isTrue);
      expect(await StorageManager.getMushaf(), 'indopak_tajweed');
    },
  );

  test(
    'opens an existing edition and restores its files if a replacement fails',
    () async {
      final installed = writeTestMushaf(documents, 'madani');
      final first = File('${installed.path}/1.webp');
      final messages = <String>[];
      await StorageManager.ensureMushafDownloaded(
        'madani',
        2,
        onProgress: (p) => messages.add(p.message),
      );
      expect(messages, ['Checking local Mushaf']);
      final missing = Directory('${documents.path}/madani_pending');
      await expectLater(
        StorageManager.installMushafDirectory(missing, 'madani'),
        throwsA(isA<FileSystemException>()),
      );
      expect(await first.readAsBytes(), webpPixel);
      expect(await StorageManager.isMushafAvailable('madani'), isTrue);
      expect(await StorageManager.getCurrentPage(), 45);
      expect(
        (await StorageManager.getBookmarks('madani')).single.pageNumber,
        45,
      );
    },
  );

  test(
    'an installation flag and two endpoints cannot mask missing pages',
    () async {
      const id = 'madani_1441h_15';
      await StorageManager.markMushafDownloaded(id, 1);
      final folder = await Directory('${documents.path}/$id').create();
      for (final number in [1, 640]) {
        await File('${folder.path}/$number.webp').writeAsBytes(webpPixel);
      }
      expect(await StorageManager.isMushafUpToDate(id, 1), isTrue);
      expect(await StorageManager.isMushafAvailable(id), isFalse);

      // Stop at the first download event so no network request is needed.
      final downloading = StateError('repair requested');
      await expectLater(
        StorageManager.ensureMushafDownloaded(
          id,
          1,
          onProgress: (status) {
            if (status.message == 'Downloading Mushaf') throw downloading;
          },
        ),
        throwsA(same(downloading)),
      );
    },
  );

  test(
    'a missing, empty, invalid or truncated middle page needs repair',
    () async {
      final folder = writeTestMushaf(documents, 'madani');
      final page = File('${folder.path}/302.webp');
      await page.rename('${folder.path}/999.webp');
      expect(await StorageManager.isMushafAvailable('madani'), isFalse);
      for (final bytes in [
        <int>[],
        List<int>.filled(34, 1),
        webpPixel.sublist(0, 28),
      ]) {
        await page.writeAsBytes(bytes);
        expect(await StorageManager.isMushafAvailable('madani'), isFalse);
      }
      await page.writeAsBytes(webpPixel);
      expect(await StorageManager.isMushafAvailable('madani'), isTrue);
    },
  );

  test('rejects a damaged replacement before moving working pages', () async {
    final installed = writeTestMushaf(documents, 'madani');
    final pending = Directory('${documents.path}/madani_pending')..createSync();
    File('${pending.path}/1.webp').writeAsBytesSync(webpPixel);
    await expectLater(
      StorageManager.installMushafDirectory(pending, 'madani'),
      throwsStateError,
    );
    expect(await StorageManager.isMushafAvailable('madani'), isTrue);
    expect(await File('${installed.path}/222.webp').readAsBytes(), webpPixel);
    expect(Directory('${documents.path}/madani_backup').existsSync(), isFalse);
  });

  test(
    'rejects incomplete archives and duplicate page numbers before swapping',
    () async {
      final edition = MushafEdition.of('indopak_classic_13');
      final zip = File('${documents.path}/invalid.zip');
      final archive = Archive()
        ..addFile(ArchiveFile.bytes('first/1.webp', [1]))
        ..addFile(ArchiveFile.bytes('second/1.webp', [2]));
      await zip.writeAsBytes(ZipEncoder().encode(archive));
      await expectLater(
        MushafInstaller.verifyDownload(zip, edition),
        throwsStateError,
      );
      await expectLater(
        StorageManager.unzipMushaf(zip, edition.id),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('duplicate'),
          ),
        ),
      );
      expect(
        await Directory('${documents.path}/${edition.id}_pending').exists(),
        isFalse,
      );
      expect(await StorageManager.getMushaf(), 'indopak_tajweed');
    },
  );

  test(
    'stages numbered pages, checks completeness and installs the staged edition',
    () async {
      final archive = Archive();
      final zip = File('${documents.path}/quran_madani.zip');
      final count = StorageManager.expectedMushafPageCount('madani');
      for (var page = 1; page < count; page++) {
        archive.addFile(ArchiveFile.bytes('pages/$page.webp', webpPixel));
      }
      await zip.writeAsBytes(ZipEncoder().encode(archive));
      await expectLater(
        StorageManager.unzipMushaf(zip, 'madani'),
        throwsStateError,
      );
      expect(await StorageManager.isMushafAvailable('madani'), isFalse);
      archive.addFile(ArchiveFile.bytes('pages/$count.webp', webpPixel));
      await zip.writeAsBytes(ZipEncoder().encode(archive));
      final stage = await StorageManager.unzipMushaf(zip, 'madani');
      expect(stage.path, '${documents.path}/madani_pending');
      await StorageManager.validateMushafDirectory(stage, count);
      await StorageManager.installMushafDirectory(stage, 'madani');
      expect(
        await File('${documents.path}/madani/$count.webp').readAsBytes(),
        webpPixel,
      );
      expect(await StorageManager.isMushafAvailable('madani'), isTrue);
    },
  );
}
