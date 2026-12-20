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

final _pendingReaderWrites = <String, Future<void>>{};

/// Closing Settings can trigger a read before the last switch has saved.
/// Only wait on that key. The caller of the write handles any failure.
Future<Object?> readReaderPreference(String key) async {
  final prefs = await SharedPreferences.getInstance();
  await _pendingReaderWrites[key]?.catchError((Object _) {});
  return prefs.get(key);
}

/// Keep page turns and slider changes ordered. A rejected write must finish
/// restoring the old value before the next change takes its snapshot.
Future<void> saveReaderPreference<T extends Object>(
  SharedPreferences prefs,
  String key,
  T value,
  Future<bool> Function(String, T) set,
) {
  final pending = _pendingReaderWrites[key];
  Future<void> save() async {
    if (pending != null) {
      // Each caller handles its own failure. Later saves can still succeed.
      await pending.catchError((Object _) {});
    }
    final before = prefs.get(key);
    if (await writePreference(prefs, () => set(key, value))) return;

    // Android can retain the new value in native memory even after commit()
    // returns false. Restore both caches if reloading echoed the failed write.
    if (prefs.get(key) == value && before != value) {
      if (before is T) {
        await set(key, before);
      } else {
        await prefs.remove(key);
      }
    }
    throw StateError('Could not save $key');
  }

  final operation = _pendingReaderWrites[key] = save();
  return operation.whenComplete(() {
    if (identical(_pendingReaderWrites[key], operation)) {
      _pendingReaderWrites.remove(key);
    }
  });
}
