import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/progress/reading_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger = binding.defaultBinaryMessenger;
  test(
    'reopened log waits for a rejected edit and recovers the saved range',
    () async {
      SharedPreferences.resetStatic();
      final started = Completer<void>();
      final release = Completer<void>();
      final values = <String, Object>{
        'flutter.${ReadingLog.key}': '[[2025,12,27,2,1,2,4]]',
      };
      var rejectRead = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAll') {
          if (rejectRead) {
            rejectRead = false;
            throw PlatformException(code: 'offline');
          }
          return values;
        }
        if (call.method != 'setString') throw UnsupportedError(call.method);
        if (!started.isCompleted) {
          started.complete();
          await release.future;
          rejectRead = true;
          return false;
        }
        values[call.arguments['key'] as String] =
            call.arguments['value'] as String;
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        SharedPreferences.resetStatic();
      });

      final initial = await ReadingLog.load();
      final failed = expectLater(
        initial.save(null, replacing: initial.entries.single),
        throwsStateError,
      );
      await started.future;
      var loaded = false;
      final reopened = ReadingLog.load().whenComplete(() => loaded = true);
      await Future<void>.delayed(Duration.zero);
      expect(loaded, isFalse);
      release.complete();
      await failed;
      final restored = await reopened;
      expect(restored.entries.single.last, (2, 4));
      final next = Passage(DateTime(2025, 12, 28), (2, 5), (2, 7));
      await restored.save(next);
      final saved = await ReadingLog.load(refresh: true);
      expect(saved.entries, hasLength(2));
      expect(saved.entries.last.next, (2, 8));
    },
  );
}
