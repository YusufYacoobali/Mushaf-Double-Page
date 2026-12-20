import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Support reports use a single iOS release identifier on every platform.
class IosRelease {
  const IosRelease._(this.version, this.build);

  final String version;
  final String build;

  static const _channel = MethodChannel('mushaf_two_page/device');
  // Android's Play versionCode can differ. Supply --dart-define=IOS_RELEASE=2.0.0+38
  // if rebuilding this revision against another App Store build.
  static const _source = IosRelease._('2.0.0', '38');
  static final _format = RegExp(r'^(\d+(?:\.\d+){0,2})\+(\d+(?:\.\d+){0,2})$');

  static IosRelease? _parse(String? value) {
    final match = _format.firstMatch(value?.trim() ?? '');
    return match == null ? null : IosRelease._(match[1]!, match[2]!);
  }

  static Future<IosRelease> load() async {
    const configured = String.fromEnvironment('IOS_RELEASE');
    final fallback = _parse(configured) ?? _source;
    if (defaultTargetPlatform != TargetPlatform.iOS) return fallback;

    // The signing workflow assigns the build number after checkout.
    try {
      final release = await _channel.invokeMethod<String>('iosRelease');
      return _parse(release) ?? fallback;
    } on MissingPluginException {
      return fallback;
    } on PlatformException {
      return fallback;
    }
  }
}
