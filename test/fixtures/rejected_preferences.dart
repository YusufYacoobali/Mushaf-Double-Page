import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

/// Simulates a rejected platform write, optionally still visible in memory.
class RejectingPreferences extends InMemorySharedPreferencesStore {
  RejectingPreferences(Map<String, Object> values, {this.cacheRejected = false})
    : super.withData(
        values.map((key, value) => MapEntry('flutter.$key', value)),
      );

  final bool cacheRejected;
  final rejected = <String>{};

  void install() {
    SharedPreferences.setMockInitialValues({});
    SharedPreferencesStorePlatform.instance = this;
  }

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    final refuse = rejected.contains(key.substring('flutter.'.length));
    if (!refuse || cacheRejected) {
      await super.setValue(valueType, key, value);
    }
    return !refuse;
  }
}
