import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';

import '../logic/audio_repository.dart';
import '../logic/quran_audio_controller.dart';
import '../models/quran_audio.dart';
import '../utils/audio_preferences.dart';

/// A foreground-only listening question. Never publish the answer to the
/// reader's cursor, listening history, media session or lock screen.
class QuizAudio extends ChangeNotifier with WidgetsBindingObserver {
  QuizAudio({
    QuranAudioController? reader,
    AudioRecordingRepository? repository,
    AudioPlayer Function()? createPlayer,
    Stream<void>? interruptions,
    Future<bool> Function(bool)? activateSession,
  }) : _readerOverride = reader,
       _repository = repository ?? AudioRepository(),
       _createPlayer = createPlayer ?? _player,
       _interruptions = interruptions,
       _activateSession = activateSession ?? _activate;

  static AudioPlayer _player() => AudioPlayer(
    maxSkipsOnError: 0,
    handleInterruptions: false,
    handleAudioSessionActivation: false,
  );

  static Future<bool> _activate(bool active) async =>
      (await AudioSession.instance).setActive(active);

  final QuranAudioController? _readerOverride;
  QuranAudioController get _reader =>
      _readerOverride ?? QuranAudioController.instance;
  final AudioRecordingRepository _repository;
  final AudioPlayer Function() _createPlayer;
  final Stream<void>? _interruptions;
  final Future<bool> Function(bool) _activateSession;

  _Attempt? _attempt;
  Future<void> _closing = Future.value();
  bool _disposed = false;
  String? _error;
  bool _completed = false;
  String? get error => _error;
  bool get completed => _completed;
  bool get isLoading => _attempt != null && !isPlaying;
  bool get isPlaying => _attempt?.started ?? false;

  static const _busy = 'Stop the reader’s recitation before playing the clip.';
  static const _unavailable = 'Could not play this clip. Try again.';
  static const _interrupted = 'Playback interrupted. Play the clip again.';

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _interrupt();
  }

  void _readerChanged() {
    if (_reader.hasActivePlayback || _reader.preparing) {
      _finish(_attempt, error: _busy);
    }
  }

  void _interrupt() => _finish(_attempt, error: _interrupted);

  /// A second call is an explicit replay or a new question. Each attempt owns
  /// its native player so late decoder callbacks cannot pass a later question.
  Future<void> play(int surah, int ayah) async {
    if (_disposed) return;
    _release();
    _completed = false;
    _error = null;
    final attempt = _attempt = _Attempt();
    WidgetsBinding.instance.addObserver(this);
    _reader.addListener(_readerChanged);
    _readerChanged();
    if (attempt != _attempt) return;
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _interrupt();
      return;
    }
    if (surah < 1 ||
        surah > quranAyahCounts.length ||
        ayah < 1 ||
        ayah > quranAyahCounts[surah - 1]) {
      _finish(attempt, error: _unavailable);
      return;
    }
    notifyListeners();
    if (attempt != _attempt) return;

    try {
      final interruptions = _interruptions;
      if (interruptions != null) {
        attempt.events.add(interruptions.listen((_) => _interrupt()));
      } else {
        final session = await AudioSession.instance;
        if (attempt != _attempt) return;
        attempt.events
          ..add(session.becomingNoisyEventStream.listen((_) => _interrupt()))
          ..add(
            session.interruptionEventStream.listen((event) {
              // Headphones, phone calls and audio focus loss never auto-resume.
              if (event.begin) _interrupt();
            }),
          );
      }
      final prefs = await AudioPreferences.load();
      if (attempt != _attempt) return;
      final reciter =
          quranReciters.where((r) => r.id == prefs?.reciterId).firstOrNull ??
          quranReciters.first;

      // Only the numbered EveryAyah file. No separate opening, repeat
      // preference, surrounding ayahs, or automatic offline queue.
      final path = await _repository.recording(
        reciter,
        QuranAudioItem(surah: surah, ayah: ayah),
        attempt.token,
      );
      if (attempt != _attempt) return;
      final correction =
          reciter.id == 'abdullah_juhany' &&
              !kIsWeb &&
              (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.iOS)
          ? await _repository.stereoCorrection(path)
          : StereoCorrection.original;
      await _closing;
      if (attempt != _attempt) return;

      final player = attempt.player = _createPlayer();
      attempt.events
        ..add(
          player.errorStream.listen(
            (_) => _finish(attempt, error: _unavailable),
          ),
        )
        ..add(
          player.playerStateStream.listen((state) {
            if (attempt != _attempt) return;
            if (state.processingState == ProcessingState.completed) {
              _finish(attempt, error: attempt.started ? null : _unavailable);
            } else if (state.playing && !attempt.started) {
              attempt.started = true;
              notifyListeners();
            } else if (!state.playing && attempt.started) {
              _interrupt();
            }
          }),
        );
      final duration = await player
          .setAudioSources([
            if (correction != StereoCorrection.original)
              ProgressiveAudioSource(
                Uri.file(path),
                options: ProgressiveAudioSourceOptions(
                  stereoCorrection: correction,
                ),
              )
            else
              AudioSource.uri(Uri.file(path)),
          ])
          .timeout(const Duration(seconds: 20));
      if (attempt != _attempt) return;
      attempt.deadline = Timer(
        (duration ?? const Duration(minutes: 10)) + const Duration(seconds: 30),
        () => _finish(attempt, error: _unavailable),
      );
      // Request focus separately so a denied or interrupted request cannot
      // mark the clip as heard. just_audio otherwise emits playing beforehand.
      final activation = attempt.activation = _activateSession(true);
      final granted = await activation;
      if (attempt != _attempt) return;
      if (!granted) {
        _interrupt();
        return;
      }
      // just_audio's play future lasts until playback stops. Only the native
      // completion event means the learner actually heard the full clip.
      unawaited(
        player.play().catchError((Object _) {
          _finish(attempt, error: _unavailable);
        }),
      );
    } catch (error) {
      _finish(
        attempt,
        error:
            error is AudioFailure && error.kind == AudioFailureKind.connectivity
            ? 'Connect to download this clip, then try again.'
            : _unavailable,
      );
    }
  }

  void _finish(_Attempt? attempt, {String? error}) {
    if (attempt == null || attempt != _attempt) return;
    _release();
    _error = error;
    _completed = error == null;
    notifyListeners();
  }

  void _release() {
    final attempt = _attempt;
    if (attempt == null) return;
    _attempt = null;
    WidgetsBinding.instance.removeObserver(this);
    _reader.removeListener(_readerChanged);
    attempt.deadline?.cancel();
    attempt.token.cancel();
    for (final event in attempt.events) {
      unawaited(event.cancel());
    }
    final player = attempt.player;
    if (player != null) _closing = _close(player, attempt.activation);
  }

  Future<void> _close(AudioPlayer player, Future<bool>? activation) async {
    // Let an in-flight player-state callback unwind before stop emits idle.
    await Future<void>.value();
    try {
      await player.stop();
    } catch (_) {
      // Release the native resources even if the decoder already failed.
    }
    await player.dispose().catchError((Object _) {});
    // Give other apps back audio focus on completion, unless regular reading
    // has taken over the shared audio session during this question.
    if (activation == null) return;
    try {
      if (await activation &&
          !_reader.hasActivePlayback &&
          !_reader.preparing) {
        await _activateSession(false);
      }
    } catch (_) {
      // The platform may have already revoked focus.
    }
  }

  Future<void> stop() {
    if (!_disposed && (_attempt != null || _completed || _error != null)) {
      _release();
      _completed = false;
      _error = null;
      notifyListeners();
    }
    return _closing;
  }

  @override
  void dispose() {
    _disposed = true;
    _release();
    super.dispose();
  }
}

class _Attempt {
  final token = CancelToken();
  final events = <StreamSubscription<dynamic>>[];
  AudioPlayer? player;
  Timer? deadline;
  Future<bool>? activation;
  bool started = false;
}
