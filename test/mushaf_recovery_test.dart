import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/loading.dart';
import 'package:mushaf_two_page/pages/mushaf_picker.dart';
import 'package:mushaf_two_page/reader/reader_screen.dart';
import 'package:mushaf_two_page/utils/cache.dart';
import 'package:mushaf_two_page/utils/page_ayah_index.dart';
import 'package:mushaf_two_page/utils/recent_surah_history.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fixtures/mushaf_files.dart';

Future<void> waitForWidget(WidgetTester t, Finder finder) async {
  for (var i = 0; i < 250 && finder.evaluate().isEmpty; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 30));
  }
  expect(finder, findsOneWidget);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  const id = 'madani_1441h_15';
  final edition = MushafEdition.of(id);
  late Directory docs;
  setUpAll(PageAyahIndex.load);
  setUp(() async {
    docs = await Directory.systemTemp.createTemp('mushaf-recovery');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => docs.path,
    );
    SharedPreferences.setMockInitialValues({'mushaf': id, '${id}_version3': 1});
  });
  tearDown(() async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
    await docs.delete(recursive: true);
  });

  test(
    'a valid backup after an interrupted swap opens without a download',
    () async {
      final folder = writeTestMushaf(docs, id);
      await folder.rename('${folder.path}_backup');
      final messages = <String>[];
      await StorageManager.ensureMushafDownloaded(
        id,
        1,
        onProgress: (p) => messages.add(p.message),
      );
      expect(messages, ['Checking local Mushaf']);
      expect(await StorageManager.isMushafAvailable(id), isTrue);
    },
  );

  test(
    'a completed staged copy wins over a broken install and survives a lost version flag',
    () async {
      final folder = writeTestMushaf(docs, id);
      final pending = await folder.rename('${folder.path}_pending');
      await File('${pending.path}/.edition').writeAsString(edition.sha256);
      await folder.create();
      await File('${folder.path}/1.webp').writeAsBytes([1]);
      SharedPreferences.setMockInitialValues({});
      expect(await StorageManager.localState(edition), LocalMushaf.ready);
      expect(await StorageManager.isMushafUpToDate(id, 1), isTrue);
      expect(await pending.exists(), isFalse);
    },
  );

  test(
    'same-length payload corruption with the original RIFF header fails validation',
    () async {
      final folder = writeTestMushaf(docs, id);
      final bad = Uint8List.fromList(webpPixel)
        ..fillRange(20, webpPixel.length, 0);
      await File('${folder.path}/44.webp').writeAsBytes(bad);
      expect(await StorageManager.localState(edition), LocalMushaf.damaged);
      expect(await StorageManager.isMushafAvailable(id), isFalse);
    },
  );

  test(
    'remapping an invalid page retains the correct side of split ayahs',
    () async {
      SharedPreferences.setMockInitialValues({
        'bookmarks1': [
          '{"pageNumber":4,"mushaf":"madani_1441h_15","surahNumber":2,"ayah":255}',
          '{"pageNumber":101,"mushaf":"indopak_classic_11","surahNumber":2,"ayah":282}',
          '{"mushaf":"indopak_classic_11","surahNumber":2,"ayah":282}',
        ],
      });
      expect((await StorageManager.getBookmarks(id)).single.pageNumber, 45);
      final saved = await StorageManager.getBookmarks('indopak_classic_11');
      expect(saved.map((b) => b.pageNumber), [101, 100]);
      await StorageManager.saveBookmarks(saved, mushaf: 'indopak_classic_11');
      expect((await StorageManager.getBookmarks(id)).single.pageNumber, 45);
    },
  );

  test(
    'last ayahs on a shared leaf survive restarting either original edition',
    () async {
      for (final (key, page, surah) in [
        ('indopak_tajweed', 70, 2),
        ('madani', 109, 4),
      ]) {
        final history = RecentSurahHistory(key);
        history.visit(page, surah: surah);
        await history.save();
        final restored = RecentSurahHistory(key);
        await restored.load();
        expect(restored.current?.surah, surah);
        expect(restored.current?.page, page);
      }
    },
  );

  test(
    'first choice starts with Al-Fatihah, including editions with covers',
    () async {
      for (final e in MushafEdition.all) {
        SharedPreferences.setMockInitialValues({});
        await StorageManager.startReading(e);
        expect(await StorageManager.getMushaf(), e.id);
        expect(await StorageManager.getCurrentPage(), e.firstAyahPage);
      }
    },
  );

  test('malformed reader settings cannot block opening a saved page', () async {
    SharedPreferences.setMockInitialValues({
      'mushaf': id,
      'CurrentPage1_$id': 45,
      'dark_mode': 1,
      'app_dark_mode': 'true',
      'quran_single_page_scale': 'large',
    });
    expect(await StorageManager.getDarkMode(), isFalse);
    expect(await StorageManager.getAppDarkMode(), isFalse);
    expect(await StorageManager.getPageScalePortrait(), 0.8);
    expect(await StorageManager.getCurrentPage(), 45);
  });

  testWidgets('a fresh launch offers previews before any download', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    await waitForWidget(t, find.text('Choose your Mushaf'));
    await t.pumpAndSettle();
    expect(find.text('In use'), findsNothing);
    await t.tap(find.text('Madani 1441H'));
    await t.pumpAndSettle();
    expect(find.textContaining('Download and use'), findsOneWidget);
    expect(find.textContaining('free space'), findsOneWidget);
    await t.ensureVisible(find.text('Cancel'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(await StorageManager.hasReadingHistory(), isFalse);
    expect(docs.listSync(), isEmpty);
  });

  testWidgets('returning readers bypass the picker and keep their page', (
    t,
  ) async {
    await t.runAsync(() async => writeTestMushaf(docs, id));
    await StorageManager.saveCurrentPage(45);
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    await waitForWidget(t, find.byType(MyPDFViewer));
    expect(find.byType(MushafPicker), findsNothing);
    expect(await StorageManager.getCurrentPage(), 45);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets('missing active edition offers an offline switch and repair', (
    t,
  ) async {
    await t.runAsync(() async => writeTestMushaf(docs, 'indopak_tajweed'));
    await StorageManager.markMushafDownloaded('indopak_tajweed', 1);
    await StorageManager.saveCurrentPage(300);
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    final offline = find.textContaining(
      'Continue offline with Indo-Pak Tajweed',
    );
    await waitForWidget(t, offline);
    expect(find.text('Repair download'), findsOneWidget);
    await t.tap(offline);
    await waitForWidget(t, find.byType(MyPDFViewer));
    expect(await StorageManager.getMushaf(), 'indopak_tajweed');
    expect(await StorageManager.getCurrentPage(), 415);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets('damaged inactive copies are removable', (t) async {
    await t.runAsync(() => Directory('${docs.path}/indopak_tajweed').create());
    await t.pumpWidget(const MaterialApp(home: MushafPicker(selected: id)));
    final first = find.byKey(const ValueKey('mushaf-indopak_tajweed'));
    await waitForWidget(
      t,
      find.descendant(of: first, matching: find.text('Needs repair')),
    );
    await t.tap(first);
    await t.pumpAndSettle();
    expect(find.text('Remove download'), findsOneWidget);
    expect(find.textContaining('Repair '), findsOneWidget);
  });

  testWidgets('decoder failures offer repair without interrupting the reader', (
    t,
  ) async {
    final bad = File('${docs.path}/bad.webp');
    await t.runAsync(() => bad.writeAsBytes([1, 2, 3]));
    int requests = 0;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: NotificationListener<PageRepairRequested>(
            onNotification: (_) {
              requests++;
              return true;
            },
            child: FittedBox(
              fit: BoxFit.fill,
              child: QuranPageCache.getPage(bad.path),
            ),
          ),
        ),
      ),
    );
    final action = find.text('Repair or switch Mushaf');
    await waitForWidget(t, action);
    expect(requests, 0);
    await t.tap(action);
    await t.pump();
    expect(requests, 1);
    expect(t.takeException(), isNull);
  });
}
