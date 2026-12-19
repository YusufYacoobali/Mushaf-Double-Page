import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/preference_write.dart';

/// Save whole divisions independently of the reader location. Juz boundaries
/// are resolved in the active edition each time a quiz is prepared.
class MemorisationSelection {
  MemorisationSelection({Set<int> surahs = const {}, Set<int> juz = const {}})
    : surahs = Set.unmodifiable(surahs),
      juz = Set.unmodifiable(juz);

  final Set<int> surahs, juz;
  bool get isEmpty => surahs.isEmpty && juz.isEmpty;

  // One atomic preference keeps both tabs in sync, even on a failed save.
  static const _key = 'memorisation.selection.v1';

  static Future<MemorisationSelection> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.get(_key);
    if (saved is! String) return MemorisationSelection();
    final Object? data;
    try {
      data = jsonDecode(saved);
    } on FormatException {
      return MemorisationSelection();
    }
    if (data is! Map<String, dynamic>) return MemorisationSelection();
    Set<int> ids(Object? values, int max) {
      if (values is! List) return {};
      return values
          .whereType<int>()
          .where((id) => id >= 1 && id <= max)
          .toSet();
    }

    return MemorisationSelection(
      surahs: ids(data['surahs'], 114),
      juz: ids(data['juz'], 30),
    );
  }

  Future<bool> save() async {
    final prefs = await SharedPreferences.getInstance();
    final value = jsonEncode({
      'surahs': surahs.toList()..sort(),
      'juz': juz.toList()..sort(),
    });
    return writePreference(prefs, () => prefs.setString(_key, value));
  }
}
