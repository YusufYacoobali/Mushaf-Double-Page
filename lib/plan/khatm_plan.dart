import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_audio.dart' show quranAyahCounts;
import '../utils/juz_quarters.dart';
import '../utils/preference_write.dart';

/// Inclusive ayah bounds for a day or a single quarter of a juz.
typedef ReadingRange = ({VerseReference first, VerseReference last});

/// Split the Quran at quarter-juz boundaries for a group or a daily plan.
/// [boundary] is an exclusive end rounded up, so the portions differ by
/// at most one quarter and even the final assignment includes whole ayahs.
class KhatmDivision {
  const KhatmDivision({required this.portions, required this.madani})
    : assert(portions >= 1 && portions <= quarters);

  static const quarters = 120;
  final int portions;
  final bool madani;

  int boundary(int number) => (number * quarters + portions - 1) ~/ portions;

  ReadingRange portion(int number) =>
      range(boundary(number - 1), boundary(number));

  VerseReference _start(int index) {
    final markers = madani ? madaniJuzQuarters : indopakJuzQuarters;
    return markers[index ~/ 4][index % 4];
  }

  ReadingRange range(int start, int end) {
    assert(start >= 0 && start < end && end <= quarters);
    final (s, a) = end == quarters
        ? (quranAyahCounts.length + 1, 1)
        : _start(end);
    return (
      first: _start(start),
      last: a > 1 ? (s, a - 1) : (s - 1, quranAyahCounts[s - 2]),
    );
  }
}

// A tab can be re-created while the previous tab is still saving.
// SharedPreferences exposes optimistic values before the host confirms
// them. Reads must wait for the write and its rollback, even after disposal.
Future<void>? _pending;
bool _needsReload = false;

Future<T> _access<T>(Future<T> Function(SharedPreferences) action) async {
  final previous = _pending;
  final done = Completer<void>();
  _pending = done.future;
  try {
    if (previous != null) await previous;
    final prefs = await SharedPreferences.getInstance();
    if (_needsReload) {
      // A failed write can coincide with a failed cache refresh.
      await prefs.reload();
      _needsReload = false;
    }
    return await action(prefs);
  } finally {
    if (identical(_pending, done.future)) _pending = null;
    done.complete();
  }
}

// A one-based index means that the last ayah read is also the total read.
final _surahEnds = (() {
  var count = 0;
  return [for (final length in quranAyahCounts) count += length];
})();

int _ordinal(VerseReference verse) {
  final (s, a) = verse;
  if (s < 1 ||
      s > quranAyahCounts.length ||
      a < 1 ||
      a > quranAyahCounts[s - 1]) {
    return 0;
  }
  return a + (s == 1 ? 0 : _surahEnds[s - 2]);
}

VerseReference _reference(int index) {
  final surah = _surahEnds.indexWhere((end) => end >= index) + 1;
  return (surah, index - (surah == 1 ? 0 : _surahEnds[surah - 2]));
}

int ayahsIn(ReadingRange range) =>
    _ordinal(range.last) - _ordinal(range.first) + 1;

// Build the two printed conventions once. A change of edition never shifts
// the boundaries of an existing plan.
final _ends = {
  for (final madani in [true, false])
    madani: [
      for (var q = 1; q <= KhatmDivision.quarters; q++)
        _ordinal(
          KhatmDivision(portions: 1, madani: madani).range(q - 1, q).last,
        ),
    ],
};

class KhatmPlan extends KhatmDivision {
  const KhatmPlan({required int days, required super.madani})
    : _through = const [],
      _snapshot = null,
      super(portions: days);
  const KhatmPlan._(int days, bool madani, this._through, [this._snapshot])
    : super(portions: days, madani: madani);

  static const _key = 'khatm_plan_v1';
  final List<int> _through;
  final String? _snapshot;
  int get days => portions;
  int get readAyahs => _through.isEmpty ? 0 : _through.last;
  int get read => _completed(readAyahs);
  int _completed(int index) {
    final ends = _ends[madani]!;
    var low = 0, high = ends.length;
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (ends[middle] <= index) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  int _end(int quarters) => quarters == 0 ? 0 : _ends[madani]![quarters - 1];
  bool get complete => readAyahs == _surahEnds.last;
  int get day => complete ? days : (read * days ~/ KhatmDivision.quarters) + 1;
  int get dayStart => boundary(day - 1);
  int get dayEnd => boundary(day);
  int get remainingToday => _end(dayEnd) - readAyahs;
  int get remainingPart => complete ? 0 : _end(read + 1) - readAyahs;
  int get todayTotal => _end(dayEnd) - _end(dayStart);
  double get quarterProgress => complete
      ? read.toDouble()
      : read + (readAyahs - _end(read)) / (_end(read + 1) - _end(read));
  ReadingRange? get remaining => complete
      ? null
      : (first: _reference(readAyahs + 1), last: _reference(_end(dayEnd)));

  bool canMark(VerseReference verse) {
    final index = _ordinal(verse);
    return index > readAyahs && index <= _end(dayEnd);
  }

  KhatmPlan markThrough(VerseReference verse) {
    if (!canMark(verse)) {
      throw ArgumentError.value(
        verse,
        'verse',
        'Outside the unread part of this day',
      );
    }
    return KhatmPlan._(days, madani, [..._through, _ordinal(verse)]);
  }

  KhatmPlan markRead({bool wholeDay = false}) => complete
      ? this
      : markThrough(_reference(_end(wholeDay ? dayEnd : read + 1)));

  KhatmPlan undo() => _through.isEmpty
      ? this
      : KhatmPlan._(days, madani, _through.sublist(0, _through.length - 1));

  static Future<KhatmPlan?> load({bool throwOnInvalid = false}) =>
      _access((prefs) async {
        final data = prefs.get(_key);
        if (data == null) return null;
        final plan = data is String ? _decode(data) : null;
        if (plan == null && throwOnInvalid) {
          throw const FormatException('Unreadable personal plan');
        }
        return plan;
      });

  static KhatmPlan? _decode(String stored) {
    try {
      final data = jsonDecode(stored);
      if (data case {
        'days': int days,
        'madani': bool madani,
      } when days >= 1 && days <= KhatmDivision.quarters) {
        final through = <int>[];
        final plan = KhatmPlan._(days, madani, through, stored);
        final legacy = !data.containsKey('through');
        final log = data[legacy ? 'read' : 'through'];
        if (log is! List || log.length > _surahEnds.last) return null;
        for (final value in log) {
          if (value is! int || plan.complete) return null;
          if (legacy && value != plan.read + 1 && value != plan.dayEnd) {
            return null;
          }
          final position = legacy ? plan._end(value) : value;
          if (position <= plan.readAyahs || position > plan._end(plan.dayEnd)) {
            return null;
          }
          through.add(position);
        }
        return plan;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static int _revision = 0;

  /// Serialize the comparison with the write. A reader sheet opened before a
  /// reset, an undo or a second checkmark must never replace newer progress.
  static Future<bool> replace(KhatmPlan? previous, KhatmPlan? next) =>
      _access((prefs) async {
        if (previous != null && previous._snapshot == null ||
            prefs.get(_key) != previous?._snapshot) {
          throw const StalePlan();
        }
        return _write(prefs, next);
      });

  /// Never clear a valid plan that appeared while a repair dialog was open.
  static Future<bool> clearUnreadable() => _access((prefs) async {
    final data = prefs.get(_key);
    if (data == null || (data is String && _decode(data) != null)) {
      throw const StalePlan();
    }
    return _write(prefs, null);
  });

  static Future<bool> save(KhatmPlan? plan) =>
      _access((prefs) => _write(prefs, plan));

  static Future<bool> _write(SharedPreferences prefs, KhatmPlan? plan) async {
    _needsReload = true;
    final saved = await writePreference(
      prefs,
      () => plan == null
          ? prefs.remove(_key)
          : prefs.setString(
              _key,
              jsonEncode({
                'days': plan.days,
                'madani': plan.madani,
                'through': plan._through,
                'revision':
                    '${DateTime.now().microsecondsSinceEpoch}-${++_revision}',
              }),
            ),
    );
    _needsReload = !saved;
    return saved;
  }
}

class StalePlan implements Exception {
  const StalePlan();
}

/// Confirmations are numbered assignments, not reader identities. The
/// Once shared, keep the same division even before the first confirmation
/// or after undoing the last one. Only starting a new group releases it.
class GroupPlan extends KhatmDivision {
  const GroupPlan({required super.portions, required super.madani})
    : checked = const {},
      mine = null,
      assigned = false,
      assert(portions >= 2 && portions <= 30);

  GroupPlan._(
    int readers,
    bool madani,
    Set<int> marked,
    this.mine,
    this.assigned,
  ) : checked = Set.unmodifiable(marked),
      super(portions: readers, madani: madani);

  static const _key = 'group_khatm_v1';
  final Set<int> checked;
  final int? mine;
  final bool assigned;

  GroupPlan assign() => GroupPlan._(portions, madani, checked, mine, true);

  GroupPlan pin(int? number) {
    if (number != null) RangeError.checkValueInInterval(number, 1, portions);
    return GroupPlan._(portions, madani, checked, number, assigned);
  }

  GroupPlan toggle(int number) {
    RangeError.checkValueInInterval(number, 1, portions);
    final marks = {...checked};
    if (!marks.add(number)) marks.remove(number);
    return GroupPlan._(portions, madani, marks, mine, true);
  }

  /// A missing group can start with the default division. Editors must
  /// distinguish it from unreadable progress before offering to replace it.
  static Future<GroupPlan?> load({bool throwOnInvalid = false}) =>
      _access((prefs) async {
        final data = prefs.get(_key);
        if (data == null) return null;
        final circle = data is String ? _decode(data) : null;
        if (circle == null && throwOnInvalid) {
          throw const FormatException('Unreadable group reading');
        }
        return circle;
      });

  static GroupPlan? _decode(String data) {
    try {
      final record = jsonDecode(data);
      if (record
          case {'readers': int n, 'madani': bool madani, 'checked': List marks}
          when n >= 2 &&
              n <= 30 &&
              marks.length <= n &&
              marks.every((v) => v is int && v >= 1 && v <= n)) {
        final pin = record['mine'];
        return GroupPlan._(
          n,
          madani,
          marks.cast<int>().toSet(),
          pin is int && pin >= 1 && pin <= n ? pin : null,
          marks.isNotEmpty || record['assigned'] == true,
        );
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<bool> save() => _access((prefs) async {
    _needsReload = true;
    final saved = await writePreference(
      prefs,
      () => prefs.setString(
        _key,
        jsonEncode({
          'readers': portions,
          'madani': madani,
          'checked': checked.toList()..sort(),
          if (mine != null) 'mine': mine,
          if (assigned) 'assigned': true,
        }),
      ),
    );
    _needsReload = !saved;
    return saved;
  });
}
