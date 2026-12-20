import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/preference_write.dart';
import 'quiz.dart';

/// Store the choices the learner made, independently of their passages.
/// QuizScope limits counts for the current round without changing these values.
class QuizPreferences {
  const QuizPreferences({
    this.mode = QuizMode.ayahs,
    this.questions = 5,
    this.following = 5,
    this.listen = false,
  });

  final QuizMode mode;
  final int questions, following;
  final bool listen;

  static const _key = 'memorisation.preferences.v1';

  // Counter taps can arrive faster than platform writes. Keep them ordered
  // across route disposal and wait for the last one when reopening the quiz.
  static Future<bool>? _pending;

  static Future<QuizPreferences> load() async {
    await _pending;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.get(_key);
    const defaults = QuizPreferences();
    if (raw is! String) return defaults;
    final Object? data;
    try {
      data = jsonDecode(raw);
    } on FormatException {
      return defaults;
    }
    if (data is! Map<String, dynamic>) return defaults;
    final savedMode = data['mode'];
    int count(Object? value, int fallback) =>
        value is int && value > 0 ? value : fallback;
    return QuizPreferences(
      mode: QuizMode.values.firstWhere(
        (mode) => mode.name == savedMode,
        orElse: () => defaults.mode,
      ),
      questions: count(data['questions'], defaults.questions),
      following: count(data['following'], defaults.following),
      listen: data['listen'] == true,
    );
  }

  Future<bool> save() {
    final write = _pending?.then((_) => _write()) ?? _write();
    _pending = write;
    return write.whenComplete(() {
      if (identical(_pending, write)) _pending = null;
    });
  }

  Future<bool> _write() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = jsonEncode({
        'mode': mode.name,
        'questions': questions,
        'following': following,
        'listen': listen,
      });
      return await writePreference(prefs, () => prefs.setString(_key, value));
    } catch (_) {
      return false;
    }
  }
}
