import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Only the tint of glass displayed over a Quran page is adjustable.
/// Increase Contrast remembers its own adjustment.
abstract final class ReaderGlass {
  static const key = 'reader_glass_opacity';
  static const _contrastKey = 'reader_glass_high_contrast_opacity';
  static const minimum = .45;
  static const defaultOpacity = .65;
  static final _opacity = ValueNotifier<double>(defaultOpacity);
  static final _contrast = ValueNotifier<double>(defaultOpacity);
  static ValueListenable<double> get opacity => _opacity;
  static ValueListenable<double> opacityFor(bool highContrast) =>
      highContrast ? _contrast : _opacity;

  static double _validated(Object? value) => value is num && value.isFinite
      ? value.toDouble().clamp(minimum, 1.0)
      : defaultOpacity;

  static Future<void> preservePreviousDefaults(SharedPreferences prefs) async {
    if (!prefs.containsKey(key)) await prefs.setDouble(key, .60);
    if (!prefs.containsKey(_contrastKey)) {
      await prefs.setDouble(_contrastKey, 1);
    }
  }

  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    _opacity.value = _validated(prefs.get(key));
    _contrast.value = _validated(prefs.get(_contrastKey));
  }

  static Future<void> setOpacity(
    double value, {
    bool highContrast = false,
  }) async {
    final next = _validated(value);
    final setting = highContrast ? _contrast : _opacity;
    setting.value = next;
    final prefs = await SharedPreferences.getInstance();
    if (setting.value == next) {
      await prefs.setDouble(highContrast ? _contrastKey : key, next);
    }
  }
}
