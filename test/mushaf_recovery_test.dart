import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:mushaf_two_page/utils/reader_highlight_preferences.dart';
import 'package:mushaf_two_page/pages/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/logic/mushaf_installer.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/models/mushaf_edition.dart';
import 'package:mushaf_two_page/pages/loading.dart';
import 'package:mushaf_two_page/pages/mushaf_picker.dart';
import 'package:mushaf_two_page/pages/welcome.dart';
import 'package:mushaf_two_page/utils/reader_glass.dart';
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
    'launch removes abandoned transfers even for inactive editions',
    () async {
      const inactive = 'indopak_tajweed';
      writeTestMushaf(docs, id);
      final zip = await File(
        '${docs.path}/quran_$inactive.zip',
      ).writeAsBytes([1]);
      final partial = await Directory(
        '${docs.path}/${inactive}_pending',
      ).create();
      await File('${partial.path}/1.webp').writeAsBytes(webpPixel);
      final zipOnly = await File(
        '${docs.path}/quran_madani_tajweed_15.zip',
      ).create();
      final unrelated = await File('${docs.path}/quran_notes.zip').create();

      await MushafInstaller.cleanupInterruptedDownloads();
      expect(await zip.exists(), isFalse);
      expect(await zipOnly.exists(), isFalse);
      expect(await partial.exists(), isFalse);
      expect(await unrelated.exists(), isTrue);
      expect(await StorageManager.localState(edition), LocalMushaf.ready);
      expect(
        await StorageManager.localState(MushafEdition.of(inactive)),
        LocalMushaf.missing,
      );
    },
  );

  test(
    'a valid backup after an interrupted swap opens without a download',
    () async {
      final folder = writeTestMushaf(docs, id);
      await folder.rename('${folder.path}_backup');
      final partial = await Directory('${folder.path}_pending').create();
      await File('${partial.path}/.edition').writeAsBytes([0xff]);
      final messages = <String>[];
      await StorageManager.ensureMushafDownloaded(
        id,
        1,
        onProgress: (p) => messages.add(p.message),
      );
      expect(messages, ['Checking local Mushaf']);
      expect(await StorageManager.isMushafAvailable(id), isTrue);
      expect(await partial.exists(), isFalse);
    },
  );

  test(
    'a completed staged copy wins over a broken install and survives a lost version flag',
    () async {
      final folder = writeTestMushaf(docs, id);
      final pending = await folder.rename('${folder.path}_pending');
      final archive = await File('${docs.path}/quran_$id.zip').create();
      await File('${pending.path}/.edition').writeAsString(edition.sha256);
      await folder.create();
      await File('${folder.path}/.edition').writeAsBytes([0xff]);
      await File('${folder.path}/1.webp').writeAsBytes([1]);
      SharedPreferences.setMockInitialValues({});
      final cleanup = MushafInstaller.cleanupInterruptedDownloads();
      expect(await StorageManager.localState(edition), LocalMushaf.ready);
      await cleanup;
      expect(await StorageManager.isMushafUpToDate(id, 1), isTrue);
      expect(await pending.exists(), isFalse);
      expect(await archive.exists(), isFalse);
    },
  );

  test(
    'a corrupt marker without a saved version still allows repair',
    () async {
      SharedPreferences.setMockInitialValues({});
      final folder = writeTestMushaf(docs, id);
      final marker = await File(
        '${folder.path}/.edition',
      ).writeAsBytes(List.filled(edition.sha256.length, 0xff));
      expect(await StorageManager.localState(edition), LocalMushaf.damaged);

      // Stop before Firebase and supply the replacement locally.
      final downloading = StateError('download started');
      await expectLater(
        StorageManager.ensureMushafDownloaded(
          id,
          edition.version,
          onProgress: (status) {
            if (status.message == 'Downloading Mushaf') throw downloading;
          },
        ),
        throwsA(same(downloading)),
      );
      final staging = await Directory('${docs.path}/staging').create();
      await StorageManager.installMushafDirectory(
        writeTestMushaf(staging, id),
        id,
      );
      expect(await marker.readAsString(), edition.sha256);
      expect(await StorageManager.localState(edition), LocalMushaf.ready);
      expect(await Directory('${folder.path}_backup').exists(), isFalse);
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
    expect(await StorageManager.getPageScalePortrait(), .70);
    expect(await StorageManager.getCurrentPage(), 45);
  });

  testWidgets(
    'Classic upgrades offline at launch only with a verified local 1441H',
    (tester) async {
      await tester.runAsync(() async {
        writeTestMushaf(docs, 'madani');
        writeTestMushaf(docs, id);
      });
      SharedPreferences.setMockInitialValues({
        'mushaf': 'madani',
        'madani_version3': 2,
        '${id}_version3': 1,
        'CurrentPage1': 300,
        'bookmarks1': [
          '{"mushaf":"madani","pageNumber":300,"note":"original"}',
          '{"mushaf":"madani","pageNumber":6,"surahNumber":2,"ayah":7}',
          '{"mushaf":"madani","pageNumber":624}',
          '{"mushaf":"$id","pageNumber":300}',
          '{"mushaf":"indopak_classic_11","pageNumber":14}',
          '{bad row',
        ],
        ReaderHighlightPreferences.storageKey: jsonEncode({
          'mushaf': 'madani',
          'page': 6,
          'surah': 2,
          'ayah': 7,
        }),
      });
      final prefs = await SharedPreferences.getInstance();
      final rows = prefs.getStringList('bookmarks1')!;
      await tester.pumpWidget(const MaterialApp(home: LoadingScreen()));
      await waitForWidget(tester, find.byType(MyPDFViewer));
      expect(await StorageManager.getMushaf(), id);
      expect(await StorageManager.getCurrentPage(), 300);
      expect(prefs.getInt('CurrentPage1'), 300);
      expect(File('${docs.path}/madani/624.webp').existsSync(), isTrue);
      expect(
        (await ReaderHighlightPreferences.load(id))?.identity,
        '$id:6:2:7',
      );
      expect(
        (await ReaderHighlightPreferences.load('madani'))?.identity,
        'madani:6:2:7',
      );
      expect(prefs.getStringList('bookmarks1')!.take(rows.length), rows);
      expect(await StorageManager.getBookmarks('madani'), hasLength(3));
      final books = await StorageManager.getBookmarks(id);
      expect(books.map((b) => b.pageNumber), [300, 6]);
      expect(books.last.ayah, 7);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      await prefs.reload();
      expect(await StorageManager.upgradeClassicIfReady(), isFalse);
      expect(await StorageManager.getBookmarks(id), hasLength(2));
      await StorageManager.saveBookmarks([], mushaf: id);
      expect(await StorageManager.getBookmarks(id), isEmpty);
      expect(await StorageManager.getBookmarks('madani'), hasLength(3));
      expect(prefs.getStringList('bookmarks1'), contains('{bad row'));
    },
  );

  test(
    'missing, damaged or ambiguous upgrades leave Classic and both positions alone',
    () async {
      writeTestMushaf(docs, 'madani');
      SharedPreferences.setMockInitialValues({
        'mushaf': 'madani',
        'madani_version3': 2,
        'CurrentPage1_madani': 603,
      });
      expect(await StorageManager.upgradeClassicIfReady(), isFalse);
      final pages = writeTestMushaf(docs, id);
      final last = File('${pages.path}/640.webp');
      last.deleteSync();
      await StorageManager.markMushafDownloaded(id, 1);
      expect(await StorageManager.upgradeClassicIfReady(), isFalse);
      expect(await StorageManager.getCurrentPage(), 603);
      last.writeAsBytesSync(webpPixel);
      for (final page in [1, 3, 608, 624]) {
        await StorageManager.saveCurrentPage(page);
        expect(await StorageManager.upgradeClassicIfReady(), isFalse);
        expect(await StorageManager.getCurrentPage(), page);
      }
      await StorageManager.saveCurrentPage(55, mushaf: id);
      await StorageManager.saveCurrentPage(603);
      expect(await StorageManager.upgradeClassicIfReady(), isFalse);
      expect(await StorageManager.getMushaf(), 'madani');
      expect(await StorageManager.getCurrentPage(), 603);
      expect(await StorageManager.saved1441Page(), 55);
      expect(await StorageManager.isMushafAvailable('madani'), isTrue);
    },
  );

  testWidgets(
    'Settings offers the independent 1441H position and retains Classic',
    (tester) async {
      await tester.runAsync(() async {
        writeTestMushaf(docs, 'madani');
        writeTestMushaf(docs, id);
      });
      SharedPreferences.setMockInitialValues({
        'mushaf': 'madani',
        'madani_version3': 2,
        '${id}_version3': 1,
        'CurrentPage1_madani': 603,
        'CurrentPage1_$id': 55,
      });
      await tester.pumpWidget(
        const MaterialApp(
          home: Settings(readerMushaf: 'madani', readerPage: 603),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Switch to Madani 1441H'));
      await waitForWidget(tester, find.text('Downloaded'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mushaf-madani_1441h_15')));
      await tester.pumpAndSettle();
      expect(find.text('Resume 1441H on page 52'), findsOneWidget);
      await tester.ensureVisible(find.text('Use this Mushaf'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use this Mushaf'));
      await waitForWidget(tester, find.text('Madani 1441H (15 lines)').last);
      for (
        var i = 0;
        i < 100 && find.byType(MushafPicker).evaluate().isNotEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.pumpAndSettle();
      expect(find.byType(MushafPicker), findsNothing);
      expect(await StorageManager.getMushaf(), id);
      expect(await StorageManager.getCurrentPage(), 55);
      expect(
        (await SharedPreferences.getInstance()).getInt('CurrentPage1_madani'),
        603,
      );
    },
  );

  test(
    'Classic covers and appendices resume on the nearest Quran page',
    () async {
      for (final (saved, expected) in [(1, 4), (607, 607), (624, 607)]) {
        SharedPreferences.setMockInitialValues({
          'mushaf': 'madani',
          'CurrentPage1_madani': saved,
        });
        await StorageManager.selectMushaf(id);
        expect(await StorageManager.getCurrentPage(), expected);
      }
    },
  );

  testWidgets(
    'inactive Classic can be removed but never selected or downloaded',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'mushaf': 'indopak_tajweed',
        'madani_version3': 2,
      });
      await t.runAsync(() async => writeTestMushaf(docs, 'madani'));
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(900, 1200);
      addTearDown(t.view.reset);
      await t.pumpWidget(
        const MaterialApp(home: MushafPicker(selected: 'indopak_tajweed')),
      );
      await t.tap(find.text('Madani'));
      final remove = find.text('Remove old Madani download');
      await waitForWidget(t, remove);
      expect(find.byKey(const ValueKey('mushaf-madani')), findsNothing);
      await t.tap(remove);
      await t.pumpAndSettle();
      expect(find.text('Use this Mushaf'), findsNothing);
      expect(find.textContaining('Download and use'), findsNothing);
      await t.tap(find.text('Remove download'));
      await t.pumpAndSettle();
      expect(find.textContaining('no longer available'), findsOneWidget);
      await t.tap(find.text('Remove'));
      await waitForWidget(t, find.textContaining('removed from this device'));
      expect(Directory('${docs.path}/madani').existsSync(), isFalse);
      expect(await StorageManager.getMushaf(), 'indopak_tajweed');
    },
  );

  testWidgets('installed 1441H replaces Classic offline at the legacy page', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'mushaf': 'madani',
      'CurrentPage1': 45,
      'madani_version3': 2,
      '${id}_version3': 1,
      'recent_surahs_madani':
          '{"current":{"surah":2,"page":45},"previous":{"surah":1,"page":4}}',
      ReaderHighlightPreferences.storageKey:
          '{"mushaf":"madani","page":45,"surah":2,"ayah":255}',
    });
    await t.runAsync(() async {
      writeTestMushaf(docs, 'madani');
      writeTestMushaf(docs, id);
    });
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    await waitForWidget(t, find.byType(MyPDFViewer));
    expect(await StorageManager.getMushaf(), id);
    expect(await StorageManager.getCurrentPage(), 45);
    expect(
      (await ReaderHighlightPreferences.load(id))?.identity,
      '$id:45:2:255',
    );
    final history = RecentSurahHistory(id);
    await history.load();
    expect(history.previous?.page, 4);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets(
    'a broken replacement never removes Classic or forces a download',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'mushaf': 'madani',
        'CurrentPage1_madani': 300,
        'madani_version3': 2,
        '${id}_version3': 1,
      });
      await t.runAsync(() async {
        writeTestMushaf(docs, 'madani');
        writeTestMushaf(docs, id);
        await File('${docs.path}/$id/44.webp').delete();
      });
      await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
      final later = find.text('Keep reading offline');
      await waitForWidget(t, later);
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Repair · 117 MB'), findsOneWidget);
      await t.ensureVisible(later);
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(later);
      await waitForWidget(t, find.byType(MyPDFViewer));
      expect(await StorageManager.getMushaf(), 'madani');
      expect(await StorageManager.getCurrentPage(), 300);
      expect(await StorageManager.madaniUpgradeDeferred, isTrue);
      expect(File('${docs.path}/madani/300.webp').existsSync(), isTrue);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
      await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
      await waitForWidget(t, find.byType(MyPDFViewer));
      expect(later, findsNothing);
      await t.pumpWidget(const SizedBox());
      await t.pumpAndSettle();
    },
  );

  testWidgets('a damaged 1441H can fall back to the only usable offline copy', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({
      'mushaf': id,
      'CurrentPage1_$id': 300,
      'CurrentPage1_madani': 624,
      'madani_version3': 2,
      '${id}_version3': 1,
      'bookmarks1': ['{"mushaf":"madani","pageNumber":624}'],
    });
    await t.runAsync(() async {
      writeTestMushaf(docs, 'madani');
      writeTestMushaf(docs, id);
      await File('${docs.path}/$id/44.webp').delete();
    });
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    final fallback = find.textContaining(
      'Continue offline with Madani Classic',
    );
    await waitForWidget(t, fallback);
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('mushaf-madani')), findsNothing);
    expect(find.text('Remove old Madani download'), findsNothing);
    expect(await StorageManager.getMushaf(), id);
    await t.ensureVisible(fallback);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(fallback);
    await waitForWidget(t, find.byType(MyPDFViewer));
    expect(await StorageManager.getMushaf(), 'madani');
    expect(await StorageManager.getCurrentPage(), 624);
    expect(await StorageManager.saved1441Page(), 300);
    expect(
      (await StorageManager.getBookmarks('madani')).single.pageNumber,
      624,
    );
    expect(File('${docs.path}/$id/300.webp').existsSync(), isTrue);
    expect(File('${docs.path}/madani/624.webp').existsSync(), isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets(
    'an incomplete Classic folder is never offered as offline recovery',
    (t) async {
      await t.runAsync(() async {
        writeTestMushaf(docs, 'madani');
        await File('${docs.path}/madani/44.webp').delete();
      });
      await StorageManager.markMushafDownloaded('madani', 2);
      await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
      await waitForWidget(t, find.text('Repair download'));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Continue offline with Madani Classic'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('mushaf-madani')), findsNothing);
      expect(await StorageManager.getMushaf(), id);
    },
  );

  testWidgets(
    'missing Classic offers the new download instead of repairing Classic',
    (t) async {
      SharedPreferences.setMockInitialValues({
        'mushaf': 'madani',
        'CurrentPage1': 624,
      });
      await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
      final action = find.text('Open Madani 1441H');
      await waitForWidget(t, action);
      expect(find.text('Repair download'), findsNothing);
      await t.tap(action);
      await t.pumpAndSettle();
      expect(find.text('Download and use · 117 MB'), findsOneWidget);
      expect(await StorageManager.getMushaf(), 'madani');
      expect(docs.listSync(), isEmpty);
    },
  );

  test('upgrading keeps both implicit and explicit reader choices', () async {
    SharedPreferences.setMockInitialValues({
      'mushaf': id,
      'quran_landscape_page_scale': .77,
      ReaderGlass.key: .82,
    });
    expect(await StorageManager.needsWelcome(returning: true), isFalse);
    expect(await StorageManager.getPageScalePortrait(), .8);
    expect(await StorageManager.getPageScaleLandscape(), .77);
    await ReaderGlass.load();
    expect(ReaderGlass.opacity.value, .82);
    expect(ReaderGlass.opacityFor(true).value, 1);
    expect(await StorageManager.needsWelcome(returning: false), isFalse);
  });

  testWidgets('the welcome spread moves over an opaque background', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    final canvas = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: canvas,
        child: const MaterialApp(home: LoadingScreen()),
      ),
    );
    await waitForWidget(t, find.byType(WelcomePage));
    await t.pumpAndSettle();
    final spread = find.byKey(const ValueKey('welcome-spread'));
    final start = t.getRect(spread);
    await t.tap(find.byKey(const ValueKey('welcome-continue')));
    await t.pump();

    // Settling first would miss the transparent frames between both screens.
    final box =
        canvas.currentContext!.findRenderObject() as RenderRepaintBoundary;
    var elapsed = 0;
    for (final ms in [25, 75, 150, 225, 325, 450]) {
      await t.pump(Duration(milliseconds: ms - elapsed));
      elapsed = ms;
      final alpha = await t.runAsync(() async {
        final image = await box.toImage();
        try {
          final pixels = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          return pixels!.getUint8(3);
        } finally {
          image.dispose();
        }
      });
      expect(alpha, 255, reason: 'background at ${ms}ms');
      if (ms == 150) {
        final moving = t.getRect(spread);
        expect(moving.width, inExclusiveRange(88, start.width));
        expect(moving.center.dy, lessThan(start.center.dy));
      }
      if (ms == 325) {
        final title = t.getRect(find.text('Choose your Mushaf'));
        expect(t.getRect(spread).bottom, lessThan(title.top));
      }
    }
    await t.pumpAndSettle();
    expect(find.byType(WelcomePage), findsNothing);
    final picker = find.byType(MushafPicker);
    expect(Navigator.of(t.element(picker)).canPop(), isFalse);
    expect(docs.listSync(), isEmpty);

    // The original loading route has been disposed when a download completes.
    await t.runAsync(() async => writeTestMushaf(docs, id));
    await StorageManager.markMushafDownloaded(id, edition.version);
    await StorageManager.startReading(edition);
    t.widget<MushafPicker>(picker).onOpened!();
    await waitForWidget(t, find.byType(MyPDFViewer));
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
  });

  testWidgets('reduced motion shows the picker immediately', (t) async {
    SharedPreferences.setMockInitialValues({});
    await t.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const LoadingScreen(),
      ),
    );
    await waitForWidget(t, find.byType(WelcomePage));
    final next = find.byKey(const ValueKey('welcome-continue'));
    await t.ensureVisible(next);
    await t.pump();
    await t.tap(next);
    await t.pump();
    await t.pump();
    expect(find.byType(WelcomePage), findsNothing);
    expect(find.text('Choose your Mushaf'), findsOneWidget);
    expect(t.widget<MushafPicker>(find.byType(MushafPicker)).entrance, isNull);
    await t.pumpAndSettle();
  });

  testWidgets('first launch welcomes once before previews and downloads', (
    t,
  ) async {
    SharedPreferences.setMockInitialValues({});
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: LoadingScreen()));
    await waitForWidget(t, find.byType(WelcomePage));
    await t.pumpAndSettle();
    expect(find.textContaining('10 editions'), findsOneWidget);
    expect(find.text('No ads. No paywalls. Ever.'), findsOneWidget);
    expect(find.byType(MushafPicker), findsNothing);
    expect(docs.listSync(), isEmpty);
    await t.tap(find.byKey(const ValueKey('welcome-continue')));
    await t.pumpAndSettle();
    expect(find.byType(WelcomePage), findsNothing);
    await t.pumpWidget(const SizedBox());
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
    expect(await StorageManager.getPageScalePortrait(), .70);
    expect(await StorageManager.getPageScaleLandscape(), .70);
    await ReaderGlass.load();
    expect(ReaderGlass.opacity.value, .65);
    expect(ReaderGlass.opacityFor(true).value, .65);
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
    await t.runAsync(() async {
      final folder = await Directory('${docs.path}/indopak_tajweed').create();
      await File('${folder.path}/.edition').writeAsBytes([0xff]);
    });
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
