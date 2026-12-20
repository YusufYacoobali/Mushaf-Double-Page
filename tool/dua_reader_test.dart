// Run with flutter test --no-pub tool/dua_reader_test.dart.
// Python reads both real SQLite assets. Stub only the platform transport.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/duas/dua_reading.dart';
import 'package:mushaf_two_page/duas/quran_duas.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:mushaf_two_page/utils/translation_manager.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:sqflite/sqflite.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final duas = DuaTopic.values.expand((topic) => topic.duas).toList();
  final sources = TranslationManager.sources.keys.toList();
  late List<Map<String, dynamic>> readings;
  late Directory dir;
  late SharedPreferences prefs;

  setUpAll(() async {
    SharedPreferencesStorePlatform.instance =
        InMemorySharedPreferencesStore.empty();
    prefs = await SharedPreferences.getInstance();
    await prefs.setString('font_size', 'Large');
    final data = await Process.run('python3', [
      '-B',
      'tool/read_quran_passages.py',
    ]);
    expect(data.exitCode, 0, reason: '${data.stderr}');
    readings = (jsonDecode(data.stdout)['duas'] as List)
        .cast<Map<String, dynamic>>();
    dir = await Directory.systemTemp.createTemp('duas-reader');
    databaseFactory = databaseFactorySqflitePlugin;
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => dir.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('com.tekartik.sqflite'),
      (call) async {
        if (call.method == 'openDatabase') {
          return {
            'id': (call.arguments['path'] as String).contains('indopak')
                ? 2
                : 1,
          };
        }
        if (call.method != 'query') return null;
        final int surah = call.arguments['arguments'][0];
        final table = readings[call.arguments['id'] - 1];
        final rows = <int, String>{};
        for (final dua in duas.where((d) => d.surah == surah)) {
          final full = (table[dua.reference][1] as List).cast<String>();
          for (var i = 0; i < full.length; i++) {
            rows[dua.first + i] = full[i];
          }
        }
        return {
          'columns': ['ayah', 'text'],
          'rows': [
            for (final e in rows.entries) [e.key, e.value],
          ],
        };
      },
    );
    for (final source in sources) {
      await TranslationManager.loadSource(source);
    }
    for (final script in ['uthmani', 'indopak']) {
      for (final surah in duas.map((d) => d.surah).toSet()) {
        await ArabicTextManager.getSurah(surah, source: script);
      }
    }
  });
  tearDownAll(() => dir.delete(recursive: true));

  for (final (script, size) in [
    ('uthmani', const Size(390, 844)),
    ('indopak', const Size(844, 390)),
  ]) {
    testWidgets(
      'all readings and full passages render in $script',
      (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = size;
        addTearDown(t.view.reset);
        await prefs.setString('arabic_script', script);
        final table = readings[script == 'uthmani' ? 0 : 1];
        final theme = AppPalette.emerald.toThemeData();
        for (final (index, dua) in duas.indexed) {
          final record = table[dua.reference] as List;
          final source = sources[index % sources.length];
          await t.pumpWidget(
            MaterialApp(
              theme: theme,
              home: DuaReading(
                key: ValueKey(dua.id),
                dua: dua,
                surahName: 'Surah ${dua.surah}',
                collection: 'All',
                sequence: '${index + 1} of ${duas.length}',
                favourite: const SizedBox.shrink(),
                source: source,
                onSourceChanged: (_) {},
                next: () {},
                previous: () {},
              ),
            ),
          );
          await t.pumpAndSettle();
          void check(List expected) {
            final arabic = t
                .widgetList<Text>(find.byType(Text))
                .where((t) => t.textDirection == TextDirection.rtl)
                .map((t) => t.data);
            expect(arabic, expected, reason: dua.reference);
            expect(
              find.byType(SelectableText),
              findsNWidgets(expected.length),
              reason: source,
            );
            expect(t.takeException(), isNull);
          }

          check(record[2] as List);
          if (dua.isExcerpt) {
            final full = find.text(
              dua.first == dua.last ? 'Full ayah' : 'Full ayahs',
            );
            await t.ensureVisible(full);
            await t.pumpAndSettle();
            await t.tap(full);
            await t.pumpAndSettle();
            check(record[1] as List);
          } else {
            expect(find.text('Dua excerpt'), findsNothing);
          }
        }
      },
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}
