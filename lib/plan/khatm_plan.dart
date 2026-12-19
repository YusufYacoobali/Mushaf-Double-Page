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

/// Reading days are numbered sessions. A break never advances the plan.
/// Keep the original division convention even when switching editions, since
/// a printed juz marker may start at a different ayah in another Mushaf.
class KhatmPlan extends KhatmDivision {
  const KhatmPlan({required int days, required super.madani})
    : _checkpoints = const [],
      super(portions: days);

  const KhatmPlan._(int days, bool madani, this._checkpoints)
    : super(portions: days, madani: madani);

  static const _key = 'khatm_plan_v1';

  // The cumulative number of quarters after each explicit action. This keeps
  // undo precise for both a single quarter and the rest of a reading day.
  final List<int> _checkpoints;

  int get days => portions;
  int get read => _checkpoints.isEmpty ? 0 : _checkpoints.last;
  bool get complete => read == KhatmDivision.quarters;
  int get day => complete ? days : (read * days ~/ KhatmDivision.quarters) + 1;
  int get dayStart => boundary(day - 1);
  int get dayEnd => boundary(day);

  KhatmPlan markRead({bool wholeDay = false}) {
    if (complete) return this;
    return KhatmPlan._(days, madani, [
      ..._checkpoints,
      wholeDay ? dayEnd : read + 1,
    ]);
  }

  KhatmPlan undo() => read == 0
      ? this
      : KhatmPlan._(
          days,
          madani,
          _checkpoints.sublist(0, _checkpoints.length - 1),
        );

  static Future<KhatmPlan?> load() async {
    final stored = (await SharedPreferences.getInstance()).get(_key);
    if (stored is! String) return null;
    try {
      final data = jsonDecode(stored);
      if (data case {'days': int days, 'madani': bool madani, 'read': List log}
          when days >= 1 &&
              days <= KhatmDivision.quarters &&
              log.length <= KhatmDivision.quarters) {
        final checkpoints = <int>[];
        final plan = KhatmPlan._(days, madani, checkpoints);
        for (final next in log) {
          if (next is! int ||
              plan.complete ||
              (next != plan.read + 1 && next != plan.dayEnd)) {
            return null;
          }
          checkpoints.add(next);
        }
        return plan;
      }
    } on FormatException {
      return null;
    }
    return null;
  }

  static Future<bool> save(KhatmPlan? plan) async {
    final prefs = await SharedPreferences.getInstance();
    if (plan == null) return writePreference(prefs, () => prefs.remove(_key));
    return writePreference(
      prefs,
      () => prefs.setString(
        _key,
        jsonEncode({
          'days': plan.days,
          'madani': plan.madani,
          'read': plan._checkpoints,
        }),
      ),
    );
  }
}

/// Confirmations are numbered assignments, not reader identities. The
/// convention and count stay fixed while any of them are marked complete.
class GroupPlan extends KhatmDivision {
  const GroupPlan({required super.portions, required super.madani})
    : checked = const {},
      assert(portions >= 2 && portions <= 30);

  GroupPlan._(int readers, bool madani, Set<int> marked)
    : checked = Set.unmodifiable(marked),
      super(portions: readers, madani: madani);

  static const _key = 'group_khatm_v1';
  final Set<int> checked;

  GroupPlan toggle(int number) {
    RangeError.checkValueInInterval(number, 1, portions);
    final marks = {...checked};
    if (!marks.add(number)) marks.remove(number);
    return GroupPlan._(portions, madani, marks);
  }

  // A tab can be re-created while the previous tab is still saving.
  // SharedPreferences exposes optimistic values before the host confirms
  // them. Reads must wait for the write and its rollback, even after disposal.
  static Future<void>? _pending;
  static bool _needsReload = false;

  static Future<T> _access<T>(
    Future<T> Function(SharedPreferences) action,
  ) async {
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
      if (jsonDecode(data)
          case {'readers': int n, 'madani': bool madani, 'checked': List marks}
          when n >= 2 &&
              n <= 30 &&
              marks.length <= n &&
              marks.every((v) => v is int && v >= 1 && v <= n)) {
        return GroupPlan._(n, madani, marks.cast<int>().toSet());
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
        }),
      ),
    );
    _needsReload = !saved;
    return saved;
  });
}
