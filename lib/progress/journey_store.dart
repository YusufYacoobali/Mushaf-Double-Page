import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/preference_write.dart';

class JourneyStats {
  const JourneyStats({
    this.pagesOpened = 0,
    this.ayahsListened = 0,
    this.translationsRead = 0,
    this.readingSeconds = 0,
    this.listeningSeconds = 0,
    this.appSeconds = 0,
    this.activityDates = const {},
    this.surahsListened = 0,
    this.uniqueAyahs = 0,
    this.bestStreak = 0,
    this.currentStreak = 0,
    this.saveFailed = false,
    this.since,
  });
  final int pagesOpened, ayahsListened, translationsRead, readingSeconds;
  final int listeningSeconds,
      appSeconds,
      surahsListened,
      uniqueAyahs,
      bestStreak,
      currentStreak;
  final bool saveFailed;
  final DateTime? since;

  /// UTC midnights represent local calendar dates, never instants to convert.
  final Set<DateTime> activityDates;
  int get activeDays => activityDates.length;
}

/// Device-local totals. Serialized updates prevent simultaneous audio/reading
/// activity from overwriting one another. No historical totals are invented.
abstract final class JourneyStore {
  static const storageKey = 'quran_journey_v1';
  static Future<void>? _pending;
  static SharedPreferences? _failedWrite;

  static Map<String, dynamic> _read(SharedPreferences prefs) {
    final raw = prefs.get(storageKey);
    final data = raw is String ? jsonDecode(raw) : raw ?? <String, dynamic>{};
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Invalid Journey record');
    }
    // Import the original two keys without changing or removing them. Future
    // writes keep the day, streak and history in a single atomic snapshot.
    data['streak'] ??= prefs.get('reading_streak') ?? 0;
    data['lastActive'] ??= prefs.get('reading_last_active');
    data['bestStreak'] ??= data['streak'];
    for (final key in const [
      'pages',
      'listens',
      'translations',
      'readingSeconds',
      'listeningSeconds',
      'appSeconds',
      'bestStreak',
      'streak',
    ]) {
      final value = data[key];
      if (value != null && (value is! int || value < 0)) {
        throw FormatException('Invalid Journey count for $key');
      }
    }
    for (final key in const ['days', 'surahs', 'ayahs']) {
      if (data[key] != null && data[key] is! List) {
        throw FormatException('Invalid Journey list for $key');
      }
    }
    for (final key in const ['lastActive', 'since']) {
      if (data[key] != null && data[key] is! String) {
        throw FormatException('Invalid Journey date for $key');
      }
    }
    return data;
  }

  static Future<bool> _update(
    void Function(Map<String, dynamic>) change, {
    bool Function(Map<String, dynamic>)? skip,
  }) {
    final operation = (_pending ?? Future<void>.value())
        .then((_) async {
          final prefs = await SharedPreferences.getInstance();
          // A rejected platform save may also have failed to refresh the
          // optimistic cache. Never build on that unconfirmed snapshot.
          if (identical(_failedWrite, prefs)) await prefs.reload();
          final data = _read(prefs);
          if (skip?.call(data) == true) return true;
          data.putIfAbsent('since', () => DateTime.now().toIso8601String());
          change(data);
          var saved = false;
          try {
            saved = await writePreference(
              prefs,
              () => prefs.setString(storageKey, jsonEncode(data)),
            );
            return saved;
          } finally {
            _failedWrite = saved ? null : prefs;
          }
        })
        .catchError((Object error) {
          // Background tracking must never interrupt reading or playback.
          // In particular, don't overwrite damaged local data with zeroes.
          debugPrint(
            '[JOURNEY] Could not save activity (${error.runtimeType})',
          );
          return false;
        });
    _pending = operation;
    return operation.whenComplete(() {
      if (identical(_pending, operation)) _pending = null;
    });
  }

  static void _add(Map<String, dynamic> data, String key, int amount) =>
      data[key] = (data[key] as int? ?? 0) + amount;
  static void _include(Map<String, dynamic> data, String key, String value) =>
      data[key] = {...data[key] as List? ?? [], value}.toList();

  static String _dayKey(DateTime date) =>
      '${date.year}-${date.month}-${date.day}';

  static String _yesterday(DateTime current) =>
      _dayKey(DateTime.utc(current.year, current.month, current.day - 1));

  static void _includeDay(Map<String, dynamic> data, String day, int streak) {
    _include(data, 'days', day);
    if (streak > (data['bestStreak'] as int)) data['bestStreak'] = streak;
  }

  static Future<void> recordDay({DateTime? now, int streak = 0}) {
    final day = _dayKey(now ?? DateTime.now());
    return _update((data) => _includeDay(data, day, streak));
  }

  /// Reader and audio callbacks can coincide. Check and advance the streak
  /// inside the same serialized update as all other Journey events.
  static Future<int?> recordActivity(DateTime current) async {
    final today = _dayKey(current);
    int? newStreak;
    final saved = await _update(
      (data) {
        final last = data['lastActive'];
        if (last != today) {
          newStreak = last == _yesterday(current)
              ? (data['streak'] as int) + 1
              : 1;
          data['streak'] = newStreak;
          data['lastActive'] = today;
        }
        _includeDay(data, today, data['streak'] as int);
      },
      skip: (data) =>
          data['lastActive'] == today &&
          (data['days'] as List?)?.contains(today) == true,
    );
    return saved ? newStreak : null;
  }

  static Future<void> recordPages(int count) => count <= 0
      ? Future.value()
      : _update((data) => _add(data, 'pages', count));
  static Future<void> recordTranslation() =>
      _update((data) => _add(data, 'translations', 1));
  static Future<void> recordListen(String verse) => _update((data) {
    _add(data, 'listens', 1);
    _include(data, 'ayahs', verse);
    _include(data, 'surahs', verse.split(':').first);
  });
  static Future<void> recordTime({
    int reading = 0,
    int listening = 0,
    int app = 0,
  }) => reading <= 0 && listening <= 0 && app <= 0
      ? Future.value()
      : _update((data) {
          if (reading > 0) _add(data, 'readingSeconds', reading);
          if (listening > 0) _add(data, 'listeningSeconds', listening);
          if (app > 0) _add(data, 'appSeconds', app);
        });

  // The original keys have unpadded days and months, e.g. 2026-1-2.
  static DateTime? _parseDay(String value) {
    final parts = value.split('-');
    if (parts.length != 3) return null;
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null ||
        year < 1 ||
        year > 9999 ||
        month == null ||
        month < 1 ||
        month > 12 ||
        day == null ||
        day < 1 ||
        day > 31) {
      return null;
    }
    final date = DateTime.utc(year, month, day);
    return date.month == month ? date : null;
  }

  static Future<JourneyStats> load({
    DateTime? now,
    bool refresh = false,
  }) async {
    await _pending;
    final prefs = await SharedPreferences.getInstance();
    if (refresh || identical(_failedWrite, prefs)) await prefs.reload();
    final d = _read(prefs);
    final today = now ?? DateTime.now();
    final last = d['lastActive'];
    final active = last == _dayKey(today) || last == _yesterday(today);
    return JourneyStats(
      currentStreak: active ? d['streak'] as int : 0,
      saveFailed: identical(_failedWrite, prefs),
      pagesOpened: d['pages'] as int? ?? 0,
      ayahsListened: d['listens'] as int? ?? 0,
      translationsRead: d['translations'] as int? ?? 0,
      readingSeconds: d['readingSeconds'] as int? ?? 0,
      listeningSeconds: d['listeningSeconds'] as int? ?? 0,
      appSeconds: d['appSeconds'] as int? ?? 0,
      activityDates: Set.unmodifiable(
        (d['days'] as List? ?? []).whereType<String>().map(_parseDay).nonNulls,
      ),
      surahsListened: (d['surahs'] as List? ?? []).length,
      uniqueAyahs: (d['ayahs'] as List? ?? []).length,
      bestStreak: d['bestStreak'] as int,
      since: DateTime.tryParse(d['since'] as String? ?? ''),
    );
  }
}
