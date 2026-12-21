import 'dart:io';

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show StereoCorrection;

/// Probe the original during normal queue preparation. Repeats and recovery
/// share the decision, including when a native output fails over to just_audio.
class RecordingStereoProbe {
  static const _channel = MethodChannel('quran/pcm');
  final _recent = <(String, int, DateTime), Future<StereoCorrection?>>{};

  Future<StereoCorrection> inspect(String path) async {
    late final FileStat stat;
    try {
      stat = await File(path).stat();
    } on FileSystemException {
      return StereoCorrection.original;
    }
    if (stat.type != FileSystemEntityType.file) {
      return StereoCorrection.original;
    }
    final key = (path, stat.size, stat.modified);
    final decision = _recent.remove(key) ?? _measure(path);
    _recent[key] = decision;
    if (_recent.length > 16) _recent.remove(_recent.keys.first);
    final result = await decision;
    // A decoder failure is not a measurement of the file. Allow a later
    // play to probe again without evicting a newer in-flight measurement.
    if (result == null && identical(_recent[key], decision)) {
      _recent.remove(key);
    }
    return result ?? StereoCorrection.original;
  }

  void forget(String path) => _recent.removeWhere((key, _) => key.$1 == path);

  Future<StereoCorrection?> _measure(String path) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final result = await _channel.invokeMethod<Object>(
          'needsStereoCorrection',
          {'path': path},
        );
        // Android returns a boolean. iOS also distinguishes mixed polarity.
        switch (result) {
          case true || 'inverted':
            return StereoCorrection.inverted;
          case false || 'original':
            return StereoCorrection.original;
          case 'leftOnly':
            return StereoCorrection.leftOnly;
        }
      } on MissingPluginException {
        return null;
      } on PlatformException {
        // Retry a transient read once, then allow original playback.
      }
    }
    return null;
  }
}
