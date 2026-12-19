import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only the tint of glass displayed over a Quran page is adjustable.
abstract final class ReaderGlass {
  static const key = 'reader_glass_opacity';
  static const minimum = .45;
  static const defaultOpacity = .60;
  static final _opacity = ValueNotifier<double>(defaultOpacity);
  static ValueListenable<double> get opacity => _opacity;

  static double _validated(Object? value) => value is num && value.isFinite
      ? value.toDouble().clamp(minimum, 1.0)
      : defaultOpacity;

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _opacity.value = _validated(prefs.get(key));
  }

  static Future<void> setOpacity(double value) async {
    final next = _validated(value);
    _opacity.value = next;
    final prefs = await SharedPreferences.getInstance();
    if (_opacity.value == next) await prefs.setDouble(key, next);
  }
}
