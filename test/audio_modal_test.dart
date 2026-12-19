import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mushaf_two_page/components/audio_modal.dart';
import 'package:mushaf_two_page/logic/quran_audio_controller.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/utils/audio_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'audio_playback_test.dart'
    show FakePlayer, ControlledRepository, plan, fixtureIntroduction;
import 'package:mushaf_two_page/logic/audio_repository.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform Play forwards the selected recording to just_audio',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        try {
          for (final (reciter, surah, ayah, invert) in [
            ('abdullah_juhany', 112, 2, true),
            ('abdullah_juhany', 1, 1, false),
            ('alafasy', 112, 2, false),
          ]) {
            SharedPreferences.setMockInitialValues({
              'audio_selection_configured': true,
              'audio_reciter': reciter,
              'audio_repeat_count': 1,
            });
            final player = FakePlayer();
            final repository = ControlledRepository()
              ..invertedFiles.add('/audio/$reciter/112-2.mp3');
            final controller = QuranAudioController.forTesting(
              player: player,
              repository: repository,
              resolveIntroduction: fixtureIntroduction,
            );
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: AudioModal(
                    controller: controller,
                    initialSurah: surah,
                    initialFromAyah: ayah,
                    initialToAyah: ayah,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            await tester.ensureVisible(find.text('Play'));
            await tester.tap(find.text('Play'));
            await tester.pumpAndSettle();
            expect(player.starts, 1);
            final source = player.sequence.single as ProgressiveAudioSource;
            expect(source.uri, Uri.file('/audio/$reciter/$surah-$ayah.mp3'));
            expect(source.options?.invertRightChannel ?? false, invert);
            await tester.pumpWidget(const SizedBox.shrink());
            await controller.stop();
            controller.dispose();
          }
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  testWidgets(
    'scope and continuous repeat survive rotation and Stop is a labelled icon',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final player = FakePlayer();
      final controller = QuranAudioController.forTesting(
        player: player,
        repository: ControlledRepository(),
      );
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AudioModal(
              controller: controller,
              initialSurah: 2,
              initialFromAyah: 255,
              initialToAyah: 257,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Whole passage'), findsOneWidget);
      expect(find.text('Each ayah'), findsOneWidget);
      final infinity = find.text('∞');
      expect(
        tester.widget<Text>(infinity).style!.fontSize!,
        greaterThan(tester.widget<Text>(find.text('10x')).style!.fontSize!),
      );
      expect(
        tester.widget<Text>(infinity).semanticsLabel,
        'Repeat continuously',
      );
      await tester.tap(find.text('Each ayah'));
      await tester.tap(infinity);
      await tester.pumpAndSettle();
      final prefs = await AudioPreferences.load();
      expect(prefs!.repeatMode, AudioRepeatMode.ayah);
      expect(prefs.repeatCount, isNull);
      expect(player.starts, 0);
      tester.view.physicalSize = const Size(568, 320);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Play'));
      await tester.tap(find.text('Play'));
      await tester.pumpAndSettle();
      expect(controller.plan!.repeatMode, AudioRepeatMode.ayah);
      expect(controller.plan!.repeatCount, isNull);
      expect(find.text('Stop'), findsNothing);
      expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
      final stop = find.byTooltip('Stop audio');
      await tester.ensureVisible(stop);
      await tester.tap(stop);
      await tester.pumpAndSettle();
      expect(controller.hasActivePlayback, isFalse);
      await tester.ensureVisible(find.text('Whole passage'));
      await tester.tap(find.text('Whole passage'));
      await tester.pumpAndSettle();
      expect(
        (await AudioPreferences.load())!.repeatMode,
        AudioRepeatMode.range,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets('Salah Bukhatir can be selected and restored', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final controller = QuranAudioController.forTesting(
      player: FakePlayer(),
      resolveIntroduction: fixtureIntroduction,
      prepareSources: (_) async => [
        AudioSource.uri(Uri.parse('https://example.test/fixture.mp3')),
      ],
    );
    Widget modal() => MaterialApp(
      home: Scaffold(body: AudioModal(controller: controller, initialSurah: 1)),
    );
    await tester.pumpWidget(modal());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButton<Reciter>));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Salah Bukhatir'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Salah Bukhatir').hitTestable());
    await tester.pumpAndSettle();
    expect((await AudioPreferences.load())!.reciterId, 'salah_bukhatir');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(modal());
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<DropdownButton<Reciter>>(find.byType(DropdownButton<Reciter>))
          .value!
          .name,
      'Salah Bukhatir',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await controller.stop();
  });

  for (final active in [false, true]) {
    testWidgets(
      'surah queue stays available from a single ayah, active=$active',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        SharedPreferences.setMockInitialValues({});
        await AudioPreferences.save(
          AudioPreferencesData(
            reciterId: quranReciters.first.id,
            surah: 2,
            fromAyah: 1,
            toAyah: 10,
            repeatCount: 3,
            repeatMode: AudioRepeatMode.range,
            sourceMode: AudioSourceMode.playlist,
            surahQueue: [2, 1],
          ),
        );
        final player = FakePlayer();
        final controller = QuranAudioController.forTesting(
          player: player,
          resolveIntroduction: fixtureIntroduction,
          prepareSources: (_) async => [
            AudioSource.uri(Uri.parse('https://example.test/fixture.mp3')),
          ],
        );
        if (active) {
          await controller.playPlan(
            AudioPlaybackPlan(
              reciter: quranReciters.first,
              surah: 2,
              fromAyah: 7,
              toAyah: 7,
              repeatCount: 1,
              repeatMode: AudioRepeatMode.range,
              sourceMode: AudioSourceMode.range,
            ),
          );
        }
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AudioModal(
                controller: controller,
                initialSurah: 2,
                initialFromAyah: 7,
                initialToAyah: 7,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Ayah 7-7'), findsOneWidget);
        expect(find.text('Ayah range'), findsOneWidget);
        final source = find.byType(DropdownButton<AudioSourceMode>);
        expect(source, findsOneWidget);
        expect(
          tester.getCenter(source).dy,
          closeTo(tester.getCenter(find.text('Ayah 7-7')).dy, 1),
        );
        expect(tester.getRect(source).bottom, lessThan(568));
        await tester.tap(source);
        await tester.pumpAndSettle();
        expect(find.text('Full surah').hitTestable(), findsOneWidget);
        await tester.tap(find.text('Surah queue').hitTestable());
        await tester.pumpAndSettle();
        expect(find.text('Your listening queue'), findsOneWidget);
        expect(find.text('1. Al-Baqarah'), findsWidgets);
        expect(find.text('2. Al-Fatiha'), findsOneWidget);
        // Dismissing queue editing must keep the highlighted single-ayah mode.
        Navigator.of(tester.element(find.text('Your listening queue'))).pop();
        await tester.pumpAndSettle();
        expect(find.text('Ayah 7-7'), findsOneWidget);
        await tester.tap(source);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Surah queue').hitTestable());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save queue · 2 surahs'));
        await tester.pumpAndSettle();
        final saved = await AudioPreferences.load();
        expect(saved!.sourceMode, AudioSourceMode.playlist);
        expect(saved.surahQueue, [2, 1]);
        expect(find.text('2 surahs · Edit'), findsOneWidget);
        expect(find.text('Whole queue'), findsOneWidget);
        // Selecting a mode edits the plan without interrupting or starting audio.
        expect(player.starts, active ? 1 : 0);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await controller.stop();
      },
    );
  }
  testWidgets(
    'failed introduction continues without a prompt after modal reopening',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repository = ControlledRepository();
      repository.remainingFailures['112:bismillah'] = 10;
      repository.failures['112:bismillah'] = const AudioFailure(
        AudioFailureKind.missing,
        'Missing introduction',
      );
      final controller = QuranAudioController.forTesting(
        player: FakePlayer(),
        resolveIntroduction: fixtureIntroduction,
        repository: repository,
      );
      await controller.playPlan(plan(from: 1));
      Widget modal() => MaterialApp(
        home: Scaffold(
          body: AudioModal(controller: controller, initialSurah: 112),
        ),
      );
      await tester.pumpWidget(modal());
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(find.textContaining('Bismillah is unavailable'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(modal());
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(find.textContaining('Bismillah is unavailable'), findsOneWidget);
      expect(controller.currentAyah, 1);
      expect(controller.error, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await controller.stop();
      controller.dispose();
    },
  );
}
