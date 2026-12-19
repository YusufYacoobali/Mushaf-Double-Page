import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences changes its cache before the platform acknowledges a
/// write. Refresh it after a rejection so reopening a screen uses saved data.
Future<bool> writePreference(
  SharedPreferences prefs,
  Future<bool> Function() write,
) async {
  var saved = false;
  try {
    saved = await write();
    return saved;
  } finally {
    if (!saved) {
      try {
        await prefs.reload();
      } catch (_) {
        // Preserve the original failure if the platform also refuses reads.
      }
    }
  }
}
