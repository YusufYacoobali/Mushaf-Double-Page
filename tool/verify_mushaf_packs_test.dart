// Run with flutter test tool/verify_mushaf_packs_test.dart
// --dart-define=MUSHAF_PACKS=<directory containing catalog.json>.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/mushaf_installer.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/utils/juz_mapper.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/surah_mapper.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const root = String.fromEnvironment('MUSHAF_PACKS');
  const channel = MethodChannel('plugins.flutter.io/path_provider');

  const originals = String.fromEnvironment('ORIGINAL_MUSHAF_PACKS');
  for (final edition in MushafEdition.all) {
    if (edition.includeCovers && originals.isEmpty) continue;
    final id = edition.id;
    test(
      'verify, extract and navigate $id',
      () async {
        final dir = await Directory.systemTemp.createTemp(
          'mushaf-verification',
        );
        binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (_) async => dir.path,
        );
        addTearDown(() async {
          binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          );
          await dir.delete(recursive: true);
        });
        final zip = edition.includeCovers
            ? File(
                '$originals/${id == 'madani' ? 'madani' : 'quran_indopak_tajweed'}.zip',
              )
            : File('$root/packs/quran_$id.zip');
        expect(await zip.length(), edition.bytes);
        await MushafInstaller.verifyDownload(zip, edition);
        final staged = await MushafInstaller.unzipMushaf(zip, id);
        await MushafInstaller.installMushafDirectory(staged, id);
        expect(await MushafInstaller.isMushafAvailable(id), isTrue);
        if (edition.includeCovers) return;
        final preview = await rootBundle.load(edition.preview);
        final sample = File(
          '${dir.path}/$id/${edition.firstAyahPage + 2}.webp',
        );
        expect(
          await sample.readAsBytes(),
          preview.buffer.asUint8List(
            preview.offsetInBytes,
            preview.lengthInBytes,
          ),
        );
        await PageAyahIndex.ensureLoaded(id);
        final nav =
            jsonDecode(
                  await File('$root/maps/${id}_navigation.json').readAsString(),
                )
                as Map;
        for (final start in nav['surahStarts']) {
          expect(pageFromSurah(start['surah'], id), start['filePage']);
        }
        for (final start in nav['juzStarts']) {
          expect(pageFromJuz(start['juz'], id), start['filePage']);
          for (final q in start['appQuarterAnchors']) {
            final dest = juzDestination(start['juz'], q['quarter'], id);
            expect(dest.page, q['filePage']);
            expect(dest.surah, q['surah']);
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 4)),
    );
  }
}
