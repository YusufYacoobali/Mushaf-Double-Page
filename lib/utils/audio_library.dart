import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_audio.dart';
import 'preference_write.dart';

/// A saved setup describes what to play. It is independent of both the
/// reader's current page and the cache of downloaded recordings.
abstract final class AudioLibrary {
  static const _key = 'recitation_library_v1';

  // SharedPreferences updates the in-memory cache before the disk confirms
  // the write. A reopened library must not read a pending removal or addition.
  static Future<void>? _pending;

  static Future<List<AudioPlaybackPlan>> load() async {
    final prefs = await SharedPreferences.getInstance();
    while (_pending != null) {
      await _pending!;
    }
    final raw = prefs.get(_key);
    // Platform channels can decode a string list as List<Object?>. Salvage
    // valid entries even when another value in the list is unreadable.
    if (raw is! List) return [];
    final results = <AudioPlaybackPlan>[];
    for (final entry in raw.whereType<String>()) {
      try {
        final plan = _read(jsonDecode(entry));
        if (plan != null && !results.any((other) => same(plan, other))) {
          results.add(plan);
        }
      } on FormatException {
        // Ignore only the damaged entry. Never substitute another reciter.
      }
    }
    return results;
  }

  static bool same(AudioPlaybackPlan a, AudioPlaybackPlan b) =>
      a.sourceMode == b.sourceMode &&
      a.repeatMode == b.repeatMode &&
      a.reciter.id == b.reciter.id &&
      a.repeatCount == b.repeatCount &&
      (a.sourceMode == AudioSourceMode.playlist
          ? a.effectiveSurahs.join(',') == b.effectiveSurahs.join(',')
          : a.matches(b));

  static AudioPlaybackPlan? _read(dynamic data) {
    if (data case {
      'reciter': String id,
      'surah': int surah,
      'from': int start,
      'to': int end,
      'mode': String modeName,
      'repeat': String repeatName,
      'count': final count,
      'queue': List queue,
    }) {
      final reciter = quranReciters.where((r) => r.id == id).firstOrNull;
      final mode = AudioSourceMode.values.asNameMap()[modeName];
      final repeat = AudioRepeatMode.values.asNameMap()[repeatName];
      if (reciter == null ||
          mode == null ||
          repeat == null ||
          (count != null &&
              (count is! int || ![1, 3, 5, 10].contains(count))) ||
          surah < 1 ||
          surah > quranAyahCounts.length ||
          start < 1 ||
          end < start ||
          end > quranAyahCounts[surah - 1] ||
          queue.any((s) => s is! int || s < 1 || s > quranAyahCounts.length) ||
          queue.toSet().length != queue.length ||
          (mode == AudioSourceMode.playlist && queue.isEmpty)) {
        return null;
      }
      return AudioPlaybackPlan(
        reciter: reciter,
        surah: surah,
        fromAyah: start,
        toAyah: end,
        sourceMode: mode,
        repeatMode: repeat,
        repeatCount: count as int?,
        surahQueue: List<int>.unmodifiable(queue),
      );
    }
    return null;
  }

  static Future<bool> save(List<AudioPlaybackPlan> plans) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      final prefs = await SharedPreferences.getInstance();
      final rows = [
        for (final plan in plans)
          jsonEncode({
            'reciter': plan.reciter.id,
            'surah': plan.surah,
            'from': plan.fromAyah,
            'to': plan.toAyah,
            'mode': plan.sourceMode.name,
            'repeat': plan.repeatMode.name,
            'count': plan.repeatCount,
            'queue': plan.sourceMode == AudioSourceMode.playlist
                ? plan.effectiveSurahs
                : const <int>[],
          }),
      ];
      return await writePreference(
        prefs,
        () => prefs.setStringList(_key, rows),
      );
    } finally {
      if (identical(_pending, done.future)) _pending = null;
      done.complete();
    }
  }
}
