import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_audio.dart' show quranAyahCounts;
import '../utils/juz_quarters.dart' show VerseReference;
import '../utils/preference_write.dart';

/// Civil dates use the same UTC-midnight representation as JourneyStats.
/// No page visits, timestamps or listening events are imported into this log.
class Passage {
  Passage(DateTime date, this.first, this.last)
    : day = civilDate(date),
      start = _ordinal(first),
      end = _ordinal(last) {
    if (start > end) throw const FormatException('Reversed ayah range');
  }

  final DateTime day;
  final VerseReference first, last;
  final int start, end;

  int get length => end - start + 1;
  VerseReference? get next {
    final (surah, ayah) = last;
    if (ayah < quranAyahCounts[surah - 1]) return (surah, ayah + 1);
    return surah == quranAyahCounts.length ? null : (surah + 1, 1);
  }

  static DateTime civilDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  static int _ordinal(VerseReference verse) {
    final (surah, ayah) = verse;
    if (surah < 1 ||
        surah > quranAyahCounts.length ||
        ayah < 1 ||
        ayah > quranAyahCounts[surah - 1]) {
      throw const FormatException('Invalid ayah');
    }
    var offset = ayah;
    for (var i = 0; i < surah - 1; i++) {
      offset += quranAyahCounts[i];
    }
    return offset;
  }

  List<int> _encode() => [
    day.year,
    day.month,
    day.day,
    first.$1,
    first.$2,
    last.$1,
    last.$2,
  ];

  static Passage _decode(Object? row) {
    if (row case [
      int y,
      int m,
      int d,
      int s,
      int a,
      int t,
      int b,
    ] when y >= 1 && y <= 9999 && m >= 1 && m <= 12 && d >= 1 && d <= 31) {
      final day = DateTime.utc(y, m, d);
      if (day.month == m) return Passage(day, (s, a), (t, b));
    }
    throw const FormatException('Invalid reading log entry');
  }
}

/// Preserve separate readings, including identical ranges on the same day.
/// Merge overlaps only for the count of distinct ayahs in the requested period.
({int unique, int rereads}) readingTotals(Iterable<Passage> entries) {
  final sorted = entries.toList()..sort((a, b) => a.start.compareTo(b.start));
  var through = 0, unique = 0, total = 0;
  for (final entry in sorted) {
    total += entry.length;
    if (entry.end <= through) continue;
    unique += entry.start > through ? entry.length : entry.end - through;
    through = entry.end;
  }
  return (unique: unique, rereads: total - unique);
}

class ReadingLog {
  ReadingLog._(this._source, List<Passage> rows)
    : entries = List.unmodifiable(rows);
  static const key = 'quran_reading_log_v1';
  // SharedPreferences optimistically changes its cache before the platform
  // acknowledges a write. Retry a rejected reload before trusting that cache.
  static SharedPreferences? _failedWrite;
  final String? _source;
  final List<Passage> entries;

  Passage? latest(DateTime through) {
    Passage? result;
    for (final row in entries) {
      if (!row.day.isAfter(through) &&
          (result == null || !row.day.isBefore(result.day))) {
        result = row;
      }
    }
    return result;
  }

  // Queue the comparison, the write and any rollback as a unit. A reopened
  // sheet must not read the optimistic cache while a write is still pending.
  static Future<void>? _pending;

  static Future<ReadingLog> _access(
    Future<ReadingLog> Function() action,
  ) async {
    final previous = _pending;
    final done = Completer<void>();
    _pending = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } finally {
      if (identical(_pending, done.future)) _pending = null;
      done.complete();
    }
  }

  static Future<ReadingLog> load({bool refresh = false}) => _access(() async {
    final prefs = await SharedPreferences.getInstance();
    if (refresh || identical(_failedWrite, prefs)) {
      await prefs.reload();
      _failedWrite = null;
    }
    final raw = prefs.get(key);
    if (raw == null) return ReadingLog._(null, []);
    if (raw is String) {
      final rows = jsonDecode(raw);
      if (rows is List) {
        return ReadingLog._(raw, rows.map(Passage._decode).toList());
      }
    }
    throw const FormatException('Invalid reading log');
  });

  /// The editor only closes after the platform acknowledges this exact change.
  /// A second, stale editor must not clobber a newer log.
  Future<ReadingLog> save(Passage? entry, {Passage? replacing}) =>
      _access(() async {
        final next = entries.toList();
        if (replacing == null) {
          next.add(entry!);
        } else if (entry == null) {
          next.removeAt(next.indexOf(replacing));
        } else {
          next[next.indexOf(replacing)] = entry;
        }
        final prefs = await SharedPreferences.getInstance();
        if (identical(_failedWrite, prefs)) await prefs.reload();
        if (prefs.get(key) != _source) throw StateError('Reading log changed');
        final encoded = jsonEncode(next.map((e) => e._encode()).toList());
        var saved = false;
        try {
          saved = await writePreference(
            prefs,
            () => prefs.setString(key, encoded),
          );
          if (!saved) throw StateError('Reading log save failed');
          return ReadingLog._(encoded, next);
        } finally {
          _failedWrite = saved ? null : prefs;
        }
      });
}
