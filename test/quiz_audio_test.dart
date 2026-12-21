import 'dart:async';

import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mushaf_two_page/logic/audio_repository.dart';
import 'package:mushaf_two_page/logic/quran_audio_controller.dart';
import 'package:mushaf_two_page/models/quran_audio.dart';
import 'package:mushaf_two_page/practice/quiz_audio.dart';
import 'package:mushaf_two_page/utils/audio_preferences.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'audio_test_fixtures.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late QuranAudioController reader;
  late FakePlayer music;
  late ControlledRepository clips;
  late StreamController<void> interruptions;
  late List<FakePlayer> players;
  late QuizAudio quiz;
  late List<bool> focus;
  late Future<bool> Function(bool) activate;
  late FakePlayer Function() create;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    music = FakePlayer();
    reader = QuranAudioController.forTesting(
      player: music,
      repository: ControlledRepository(),
      resolveIntroduction: fixtureIntroduction,
    );
    interruptions = StreamController<void>.broadcast(sync: true);
    clips = ControlledRepository();
    players = [];
    create = FakePlayer.new;
    focus = [];
    activate = (_) async => true;
    quiz = QuizAudio(
      reader: reader,
      activateSession: (active) {
        focus.add(active);
        return activate(active);
      },
      repository: clips,
      createPlayer: () {
        final player = create();
        players.add(player);
        return player;
      },
      interruptions: interruptions.stream,
    );
  });

  tearDown(() async {
    await quiz.stop();
    quiz.dispose();
    await interruptions.close();
    await reader.stop();
    reader.dispose();
  });

  test(
    'only one numbered file, with saved reciter and no reader transitions',
    () async {
      final reciter = quranReciters[2];
      await AudioPreferences.save(
        AudioPreferencesData(
          reciterId: reciter.id,
          surah: 2,
          fromAyah: 2,
          toAyah: 50,
          repeatCount: null,
          repeatMode: AudioRepeatMode.ayah,
          sourceMode: AudioSourceMode.playlist,
          surahQueue: [2, 1],
        ),
      );
      var readerEvents = 0;
      reader.addListener(() => readerEvents++);
      await quiz.play(112, 1);
      expect(clips.requested, ['${reciter.id}/112:1']);
      final player = players.single;
      expect(player.starts, 1);
      expect(quiz.isPlaying, isTrue);
      expect(quiz.completed, isFalse);
      expect(player.loopMode, LoopMode.off);
      final source = player.sequence.single as UriAudioSource;
      expect(source.uri, Uri.file('/audio/${reciter.id}/112-1.mp3'));
      expect(source.tag, isNull);
      player.complete();
      await flush();
      expect(quiz.completed, isTrue);
      expect(quiz.isPlaying, isFalse);
      expect(player.starts, 1);
      expect(player.states.isClosed, isTrue);
      expect(focus, [true, false]);
      expect(interruptions.hasListener, isFalse);

      await quiz.play(112, 1);
      expect(quiz.completed, isFalse);
      expect(players, hasLength(2));
      expect(players.last.starts, 1);
      expect(readerEvents, 0);
      expect(reader.plan, isNull);
      expect(reader.currentVerse, isNull);
      expect(reader.currentMediaItem, isNull);
      final prefs = await AudioPreferences.load();
      expect(prefs!.surahQueue, [2, 1]);
      expect(prefs.repeatCount, isNull);
    },
  );

  test(
    'replay replaces a playing cue and reveal stops its replacement',
    () async {
      await quiz.play(36, 22);
      final original = players.single;
      expect(original.playing, isTrue);

      final replay = quiz.play(36, 22);
      original.complete();
      await replay;
      expect(original.stops, 1);
      expect(original.states.isClosed, isTrue);
      expect(players, hasLength(2));
      expect(players.last.starts, 1);
      expect(clips.requested.last, clips.requested.first);
      expect(quiz.isPlaying, isTrue);
      expect(quiz.completed, isFalse);

      await quiz.stop();
      expect(players.last.stops, 1);
      expect(players.last.states.isClosed, isTrue);
      expect(quiz.isPlaying, isFalse);
      expect(quiz.completed, isFalse);
      expect(focus, [true, false, true, false]);
    },
  );

  test(
    'reveal during rapid replay cancels pending copies of the same cue',
    () async {
      final gate = clips.gates['36:22'] = Completer<void>();
      final loading = quiz.play(36, 22);
      await flush();
      final replay = quiz.play(36, 22);
      await flush();
      await quiz.stop();
      expect(clips.cancelled, hasLength(2));
      expect(clips.cancelled.every((token) => token.isCancelled), isTrue);
      gate.complete();
      await Future.wait([loading, replay]);
      expect(players, isEmpty);
      expect(quiz.isLoading, isFalse);
      expect(quiz.error, isNull);
      expect(focus, isEmpty);
    },
  );

  test(
    'reader playback and a paused session keep their original place',
    () async {
      final passage = plan();
      await reader.playPlan(passage);
      final session = reader.playbackSessionId;
      for (final paused in [false, true]) {
        if (paused) await reader.pause();
        await quiz.play(2, 255);
        expect(quiz.error, contains('Stop'));
        expect(reader.plan, same(passage));
        expect(reader.playbackSessionId, session);
        expect(reader.paused, paused);
        expect(reader.currentAyah, 2);
        expect(players, isEmpty);
        expect(clips.requested, isEmpty);
      }
      expect(music.starts, 1);
    },
  );

  test(
    'reader starting during a question takes priority and remains active',
    () async {
      await quiz.play(2, 255);
      await reader.playPlan(plan());
      await flush();
      expect(players.single.stops, 1);
      expect(quiz.error, isNotNull);
      expect(quiz.completed, isFalse);
      await quiz.stop();
      expect(reader.currentAyah, 2);
      expect(reader.playing, isTrue);
      expect(focus, [true], reason: 'Reader owns the audio session now');
    },
  );

  test(
    'cancelled download cannot start a stale question or replace the next one',
    () async {
      final gate = clips.gates['2:255'] = Completer<void>();
      final loading = quiz.play(2, 255);
      await flush();
      expect(quiz.isLoading, isTrue);
      await quiz.play(1, 1);
      expect(clips.cancelled.first.isCancelled, isTrue);
      gate.complete();
      await loading;
      expect(players.single.starts, 1);
      expect(quiz.error, isNull);
      expect(quiz.isPlaying, isTrue);
      expect(quiz.completed, isFalse);
      final item = players.single.sequence.single as UriAudioSource;
      expect(item.uri.path, endsWith('/1-1.mp3'));
    },
  );

  test(
    'focus denial or leaving during focus acquisition never plays audio',
    () async {
      activate = (_) async => false;
      await quiz.play(1, 1);
      await flush();
      expect(quiz.error, isNotNull);
      expect(players.single.starts, 0);
      expect(focus, [true]);

      final gate = Completer<bool>();
      activate = (active) async => active ? gate.future : true;
      final loading = quiz.play(1, 1);
      await flush();
      expect(quiz.isLoading, isTrue);
      final closing = quiz.stop();
      gate.complete(true);
      await Future.wait([loading, closing]);
      expect(players.last.starts, 0);
      expect(focus, [true, true, false]);
      expect(quiz.completed, isFalse);
    },
  );

  test('Juhany correction follows the same file check as the reader', () async {
    SharedPreferences.setMockInitialValues({
      'audio_selection_configured': true,
      'audio_reciter': 'abdullah_juhany',
    });
    clips.invertedFiles.add('/audio/abdullah_juhany/112-2.mp3');
    clips.leftOnlyFiles.add('/audio/abdullah_juhany/6-94.mp3');
    try {
      for (final os in [TargetPlatform.android, TargetPlatform.iOS]) {
        debugDefaultTargetPlatformOverride = os;
        for (final ayah in [2, 3]) {
          await quiz.play(112, ayah);
          final source = players.last.sequence.single as ProgressiveAudioSource;
          expect(source.options?.invertRightChannel ?? false, ayah == 2);
          expect(players.last.starts, 1);
        }
      }
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      await quiz.play(6, 94);
      final mixed = players.last.sequence.single as ProgressiveAudioSource;
      expect(mixed.options?.stereoCorrection, StereoCorrection.leftOnly);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('closing during native decoding prevents late playback', () async {
    final gate = Completer<void>();
    create = () => FakePlayer()..loadGate = gate;
    final loading = quiz.play(9, 1);
    await flush();
    expect(quiz.isLoading, isTrue);
    await quiz.stop();
    gate.complete();
    await loading;
    expect(players.single.states.isClosed, isTrue);
    expect(players.single.starts, 0);
    expect(quiz.error, isNull);
    expect(quiz.completed, isFalse);
  });

  test(
    'focus loss, backgrounding and headphone removal require a new tap',
    () async {
      await quiz.play(1, 1);
      interruptions.add(null);
      await flush();
      expect(quiz.error, isNotNull);
      expect(players.last.states.isClosed, isTrue);
      expect(quiz.completed, isFalse);
      await quiz.play(1, 1);
      quiz.didChangeAppLifecycleState(AppLifecycleState.inactive);
      quiz.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await flush();
      expect(quiz.isPlaying, isFalse);
      expect(quiz.completed, isFalse);
      expect(players, hasLength(2));
      expect(players.last.stops, 1);
    },
  );

  test('blocked or unavailable clips never disclose their answer', () async {
    await quiz.play(114, 7);
    expect(clips.requested, isEmpty);
    clips.remainingFailures['2:255'] = 1;
    clips.failures['2:255'] = const AudioFailure(
      AudioFailureKind.connectivity,
      'Al-Baqarah · 2:255 unavailable',
    );
    await quiz.play(2, 255);
    expect(quiz.error, contains('Connect'));
    expect(quiz.error, isNot(contains('255')));
    expect(quiz.error, isNot(contains('Baqarah')));
    expect(quiz.isLoading, isFalse);
    expect(quiz.completed, isFalse);
    await quiz.play(2, 255);
    players.single.fail();
    expect(quiz.completed, isFalse);
    expect(quiz.error, isNotNull);
    expect(quiz.isPlaying, isFalse);
  });

  test(
    'disposal cancels outstanding work without waiting for a network reply',
    () async {
      final gate = clips.gates['2:255'] = Completer<void>();
      final other = QuizAudio(
        reader: reader,
        repository: clips,
        createPlayer: () => fail('Late decoder'),
        interruptions: interruptions.stream,
      );
      final loading = other.play(2, 255);
      await flush();
      other.dispose();
      expect(clips.cancelled.single.isCancelled, isTrue);
      expect(interruptions.hasListener, isFalse);
      gate.complete();
      await loading;
    },
  );
}
