import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/components/audio_modal.dart';
import 'package:mushaf_two_page/logic/quran_audio_controller.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/arabic_text_manager.dart';
import 'package:mushaf_two_page/utils/audio_library.dart';
import 'package:mushaf_two_page/utils/audio_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'audio_test_fixtures.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  const libraryKey = 'flutter.recitation_library_v1';
  final disk = <String, Object>{};

  // Round-trip through the platform codec so tests exercise the actual
  // preferences cache, including the list type returned after a cold start.
  setUp(() {
    SharedPreferences.resetStatic();
    disk.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') return disk;
      if (call.method.startsWith('set')) {
        disk[call.arguments['key'] as String] =
            call.arguments['value'] as Object;
        return true;
      }
      throw UnsupportedError(call.method);
    });
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    SharedPreferences.resetStatic();
  });

  test(
    'cold start keeps valid recitations among mixed platform values',
    () async {
      final first = plan(count: null);
      final second = plan(queue: [114, 113, 112]);
      expect(await AudioLibrary.save([first, second]), isTrue);
      final rows = disk[libraryKey] as List;
      disk[libraryKey] = <Object?>[rows.first, null, 7, 'broken', rows.last];
      SharedPreferences.resetStatic();
      final restored = await AudioLibrary.load();
      expect(restored, hasLength(2));
      expect(AudioLibrary.same(restored.first, first), isTrue);
      expect(AudioLibrary.same(restored.last, second), isTrue);
    },
  );

  test(
    'rejected removal and failed addition restore the last saved library',
    () async {
      final saved = plan(queue: [3, 1]);
      expect(await AudioLibrary.save([saved]), isTrue);
      var reject = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAll') return disk;
        if (call.method != 'setStringList') throw UnsupportedError(call.method);
        if (reject) return false;
        throw PlatformException(code: 'unavailable');
      });

      expect(await AudioLibrary.save([]), isFalse);
      expect(
        AudioLibrary.same((await AudioLibrary.load()).single, saved),
        isTrue,
      );
      reject = false;
      await expectLater(
        AudioLibrary.save([plan(), saved]),
        throwsA(isA<PlatformException>()),
      );
      expect(
        AudioLibrary.same((await AudioLibrary.load()).single, saved),
        isTrue,
      );
    },
  );

  test(
    'saved setups preserve infinite repeats and exact order, skipping damaged entries',
    () async {
      final range = plan(
        from: 1,
        to: 2,
        count: null,
        repeat: AudioRepeatMode.ayah,
      );
      final queue = plan(queue: [2, 3, 1]);
      final another = plan(queue: [2, 1, 3]);
      await AudioLibrary.save([range, queue, another, queue]);
      final prefs = await SharedPreferences.getInstance();
      const key = 'recitation_library_v1';
      final rows = prefs.getStringList(key)!;
      final data = jsonDecode(rows.last) as Map<String, dynamic>;
      await prefs.setStringList(key, [
        'xxx',
        jsonEncode({
          ...data,
          'queue': [1, 115],
        }),
        jsonEncode({
          ...data,
          'queue': [1, 1],
        }),
        jsonEncode({...data, 'reciter': 'missing'}),
        jsonEncode({...data, 'surah': 0}),
        jsonEncode({...data, 'count': 8}),
        jsonEncode({...data, 'to': 999}),
        ...rows,
      ]);
      final results = await AudioLibrary.load();
      expect(results, hasLength(3));
      expect(AudioLibrary.same(results.first, range), isTrue);
      expect(results.first.repeatCount, isNull);
      expect(results[1].surahQueue, [2, 3, 1]);
      expect(results[2].surahQueue, [2, 1, 3]);
    },
  );

  late FakePlayer player;
  late ControlledRepository repository;
  late QuranAudioController controller;

  Future<void> render(
    WidgetTester t, {
    double scale = 1,
    Size size = const Size(390, 844),
  }) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = size;
    addTearDown(t.view.reset);
    player = FakePlayer();
    repository = ControlledRepository();
    controller = QuranAudioController.forTesting(
      player: player,
      repository: repository,
      resolveIntroduction: fixtureIntroduction,
    );
    await t.pumpWidget(
      MaterialApp(
        theme: AppPalette.blackDark.toThemeData(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: AudioModal(
            controller: controller,
            initialSurah: 2,
            initialFromAyah: 5,
            initialToAyah: 7,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.tap(find.byTooltip('Close').last);
    await t.pumpAndSettle();
  }

  Future<void> finish(WidgetTester t) async {
    await t.pumpWidget(const SizedBox.shrink());
    await controller.stop();
    controller.dispose();
    expect(t.takeException(), isNull);
  }

  Future<void> tap(WidgetTester t, String label) async {
    final finder = find.text(label).first;
    await t.ensureVisible(finder);
    await t.pumpAndSettle();
    await t.tap(finder);
    await t.pumpAndSettle();
  }

  testWidgets('rotate mid-range, commit, restore and remove a practice setup', (
    t,
  ) async {
    await render(t);
    await tap(t, 'Ayah range');
    await tap(t, '2');
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    await tap(t, '6');
    await tap(t, 'Use ayahs 2–6');
    await tap(t, 'Each ayah');
    await tap(t, '3×');
    await tap(t, 'Saved');
    await tap(t, 'Save current setup');
    expect((await AudioLibrary.load()).single.fromAyah, 2);
    await close(t);
    await tap(t, 'Use current page');
    await tap(t, '1×');
    await tap(t, 'Play');
    expect(player.starts, 1);
    await tap(t, 'Saved');
    await t.tap(find.byTooltip('Remove Al-Baqarah · Ayahs 2–6'));
    await t.pumpAndSettle();
    expect(await AudioLibrary.load(), isEmpty);
    await tap(t, 'Undo removal');
    await tap(t, 'Al-Baqarah · Ayahs 2–6');
    expect(player.starts, 1);
    expect(controller.plan!.fromAyah, 5);
    final restored = await AudioPreferences.load();
    expect(restored!.repeatCount, 3);
    expect(restored.repeatMode, AudioRepeatMode.ayah);
    expect(restored.toAyah, 6);
    await tap(t, 'Play selection');
    expect(controller.plan!.fromAyah, 2);
    expect(player.starts, 2);
    await finish(t);
  });

  testWidgets('rotation keeps queue edits, order and selected tab', (t) async {
    await render(t);
    await tap(t, 'Queue');
    await tap(t, '1. Al-Fatiha');
    await tap(t, 'Play order · 2');
    t.view.physicalSize = const Size(844, 390);
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Move Al-Fatiha up'));
    await t.pumpAndSettle();
    t.view.physicalSize = const Size(390, 844);
    await t.pumpAndSettle();
    expect(find.byTooltip('Move Al-Baqarah up').hitTestable(), findsOneWidget);
    await tap(t, 'Save queue · 2 surahs');
    expect((await AudioPreferences.load())!.surahQueue, [1, 2]);
    await tap(t, 'Queue');
    await tap(t, '2. Al-Baqarah');
    await close(t);
    expect((await AudioPreferences.load())!.surahQueue, [1, 2]);
    expect(player.starts, 0);
    await finish(t);
  });

  testWidgets('cancel offline save without stopping playback', (t) async {
    await render(t);
    final gate = repository.gates['2:7'] = Completer<void>();
    await tap(t, 'Play');
    expect(controller.offlineDownloading, isTrue);
    await t.tap(find.byTooltip('Cancel saving offline'));
    gate.complete();
    await t.pumpAndSettle();
    expect(controller.offlineDownloading, isFalse);
    expect(controller.playing, isTrue);
    await finish(t);
  });

  testWidgets(
    'large text on small phones keeps every sheet usable through rotation',
    (t) async {
      const portrait = Size(320, 568);
      await render(t, scale: 2, size: portrait);
      for (final label in [
        'Saved',
        'Reciter',
        '2. Al-Baqarah',
        'Ayah range',
        'Listen & recall',
        'Queue',
      ]) {
        await tap(t, label);
        t.view.physicalSize = const Size(568, 320);
        await t.pumpAndSettle();
        expect(find.byTooltip('Close').last.hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull, reason: label);
        t.view.physicalSize = portrait;
        await t.pumpAndSettle();
        await close(t);
      }
      await tap(t, 'Play');
      await tap(t, 'Pause');
      await finish(t);
    },
  );

  test('reopening mid-write cannot expose a rejected removal', () async {
    final saved = plan(queue: [2, 3, 1]);
    expect(await AudioLibrary.save([saved]), isTrue);
    final gate = Completer<bool>();
    final started = Completer<void>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'getAll') return disk;
      if (call.method != 'setStringList') throw UnsupportedError(call.method);
      started.complete();
      return gate.future;
    });
    final pending = AudioLibrary.save([]);
    await started.future;
    final reopened = AudioLibrary.load();
    await Future<void>.delayed(Duration.zero);
    gate.complete(false);
    expect(await pending, isFalse);
    expect(AudioLibrary.same((await reopened).single, saved), isTrue);
  });

  testWidgets(
    'fresh playback runs once and remains controllable during edits',
    (t) async {
      await render(t);
      await tap(t, 'Play');
      expect(controller.plan!.repeatCount, 1);
      await tap(t, '3×');
      await tap(t, 'Pause');
      expect(controller.paused, isTrue);
      await tap(t, 'Discard edits');
      expect((await AudioPreferences.load())!.repeatCount, 1);
      await t.tap(find.byTooltip('Restart ayah'));
      await t.pumpAndSettle();
      expect(player.seeks, 1);
      expect(controller.paused, isTrue);
      await tap(t, 'Resume');
      await t.tap(find.byTooltip('Next ayah'));
      await t.pumpAndSettle();
      expect(controller.currentItem!.ayah, 6);
      await finish(t);
    },
  );

  testWidgets('explicit repeat preferences survive the new once default', (
    t,
  ) async {
    disk['flutter.audio_selection_configured'] = true;
    disk['flutter.audio_repeat_count'] = 10;
    disk['flutter.audio_repeat_mode'] = 'ayah';
    expect((await AudioPreferences.load())!.repeatCount, 10);
    disk['flutter.audio_infinite_repeat'] = true;
    SharedPreferences.resetStatic();
    await render(t);
    expect(find.text('Each ayah loops until you tap Next'), findsOneWidget);
    await tap(t, 'Play');
    expect(controller.plan!.repeatCount, isNull);
    await t.tap(find.byTooltip('Next ayah'));
    await t.pumpAndSettle();
    expect(controller.currentItem!.ayah, 6);
    await finish(t);
  });

  testWidgets(
    'quick selection advances by the passage length and can narrow to one ayah',
    (t) async {
      await render(t);
      await tap(t, 'Ayah range');
      await t.tap(find.byTooltip('Next passage'));
      await t.pumpAndSettle();
      expect(find.text('Use ayahs 8–10'), findsOneWidget);
      await t.tap(find.byTooltip('Only ayah 8'));
      await t.pumpAndSettle();
      await tap(t, 'Use ayah 8');
      final prefs = (await AudioPreferences.load())!;
      expect(prefs.fromAyah, 8);
      expect(prefs.toAyah, 8);
      await finish(t);
    },
  );

  testWidgets(
    'recall waits for every repeat, rotates and reviews only marked ayahs',
    (t) async {
      await render(t);
      await tap(t, 'Listen & recall');
      await tap(t, '3 times');
      await tap(t, 'Start practice');
      Future<void> listen(int ayah) async {
        expect(controller.plan!.repeatCount, 3);
        expect(controller.plan!.fromAyah, ayah);
        expect(controller.plan!.toAyah, ayah);
        for (var i = 0; i < 3; i++) {
          expect(find.text('Your turn'), findsNothing);
          player.advance();
          await t.pumpAndSettle();
        }
        expect(find.text('Your turn'), findsOneWidget);
        expect(controller.playing, isFalse);
      }

      await listen(5);
      await tap(t, 'Mark for review');
      t.view.physicalSize = const Size(844, 390);
      await t.pumpAndSettle();
      expect(find.text('Marked'), findsOneWidget);
      await tap(t, 'Listen to next ayah');
      await listen(6);
      await tap(t, 'Listen to next ayah');
      await listen(7);
      await tap(t, 'Finish round');
      await tap(t, 'Review marked · 1');
      await listen(5);
      await tap(t, 'Finish round');
      await tap(t, 'Listen to whole passage');
      expect(controller.plan!.repeatCount, 1);
      expect(controller.plan!.fromAyah, 5);
      expect(controller.plan!.toAyah, 7);
      expect(controller.playing, isTrue);
      expect(await AudioPreferences.load(), isNull);
      await finish(t);
    },
  );

  testWidgets(
    'interruptions do not count as recall and exit only stops owned playback',
    (t) async {
      await render(t);
      await tap(t, 'Listen & recall');
      await tap(t, 'Start practice');
      await controller.pause();
      await t.pumpAndSettle();
      expect(find.text('Your turn'), findsNothing);
      await controller.stop();
      await t.pumpAndSettle();
      expect(find.text('Your turn'), findsNothing);
      await tap(t, 'Listen again');
      await close(t);
      expect(controller.hasActivePlayback, isFalse);
      await tap(t, 'Listen & recall');
      await tap(t, 'Start practice');
      final replacement = plan();
      await controller.playPlan(replacement);
      await t.pumpAndSettle();
      expect(find.text('Your turn'), findsNothing);
      await close(t);
      expect(controller.plan, same(replacement));
      expect(controller.playing, isTrue);
      await finish(t);
    },
  );

  testWidgets('recall does not count a separate opening as the first ayah', (
    t,
  ) async {
    await render(t);
    await tap(t, 'Surah');
    await tap(t, 'Listen & recall');
    await tap(t, 'Start practice');
    expect(controller.isIntroduction, isTrue);
    player.advance();
    await t.pumpAndSettle();
    expect(controller.currentItem!.ayah, 1);
    expect(find.text('Your turn'), findsNothing);
    player.advance();
    await t.pumpAndSettle();
    expect(find.text('Your turn'), findsOneWidget);
    await close(t);
    await finish(t);
  });

  testWidgets('reveal respects the passage and hides the text on replay', (
    t,
  ) async {
    // Verbatim from assets/arabic-text/uthmani.db. Only stub the SQLite host.
    const verse =
        'أُو۟لَـٰٓئِكَ عَلَىٰ هُدًى مِّن رَّبِّهِمْ ۖ وَأُو۟لَـٰٓئِكَ هُمُ ٱلْمُفْلِحُونَ';
    final dir = Directory.systemTemp.createTempSync('audio-recall-');
    addTearDown(() => dir.deleteSync(recursive: true));
    databaseFactory = databaseFactorySqflitePlugin;
    const paths = MethodChannel('plugins.flutter.io/path_provider');
    const sqlite = MethodChannel('com.tekartik.sqflite');
    messenger.setMockMethodCallHandler(paths, (_) async => dir.path);
    messenger.setMockMethodCallHandler(sqlite, (call) async {
      if (call.method == 'openDatabase') return {'id': 1};
      if (call.method == 'query') {
        return {
          'columns': ['ayah', 'text'],
          'rows': [
            [5, verse],
          ],
        };
      }
      return null;
    });
    await t.runAsync(() => ArabicTextManager.getSurah(2));
    await render(t, scale: 2, size: const Size(320, 568));
    await tap(t, 'Listen & recall');
    await tap(t, 'Start practice');
    player.advance();
    await t.pumpAndSettle();
    expect(find.text(verse), findsNothing);
    await tap(t, 'Reveal ayah');
    expect(find.text(verse), findsOneWidget);
    t.view.physicalSize = const Size(568, 320);
    await t.pumpAndSettle();
    expect(find.text(verse), findsOneWidget);
    await tap(t, 'Hide ayah');
    expect(find.text(verse), findsNothing);
    await tap(t, 'Reveal ayah');
    await tap(t, 'Replay');
    expect(find.text(verse), findsNothing);
    expect(controller.playing, isTrue);
    await close(t);
    await finish(t);
  });

  testWidgets(
    'media Previous preserves the prompt through completion and dismissal',
    (t) async {
      await render(t);
      await tap(t, 'Listen & recall');
      await tap(t, 'Start practice');
      final firstSession = controller.playbackSessionId;
      await controller.seekPrevious();
      await t.pumpAndSettle();
      expect(controller.playbackSessionId, isNot(firstSession));
      expect(find.text('Listen again'), findsNothing);
      player.advance();
      await t.pumpAndSettle();
      expect(find.text('Your turn'), findsOneWidget);
      await tap(t, 'Replay');
      await controller.seekPrevious();
      await t.pumpAndSettle();
      expect(controller.playing, isTrue);
      await close(t);
      expect(controller.hasActivePlayback, isFalse);
      await finish(t);
    },
  );
}
