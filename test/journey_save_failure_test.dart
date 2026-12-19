import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/progress/journey_store.dart';
import 'package:mushaf_two_page/progress/reading_progress_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/shared_preferences');
  final messenger = binding.defaultBinaryMessenger;

  test(
    'a rejected save cannot publish a partial or duplicate streak',
    () async {
      SharedPreferences.resetStatic();
      final saved = <String, Object>{
        'flutter.reading_last_active': '2026-12-31',
        'flutter.reading_streak': 4,
        'flutter.${JourneyStore.storageKey}': '{"pages":8}',
      };
      var rejectWrites = true;
      var refuseNextRead = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'getAll') {
          if (refuseNextRead) {
            refuseNextRead = false;
            throw PlatformException(code: 'offline');
          }
          return saved;
        }
        if (call.method != 'setString') throw UnsupportedError(call.method);
        if (rejectWrites) {
          refuseNextRead = true;
          return false;
        }
        saved[call.arguments['key'] as String] =
            call.arguments['value'] as String;
        return true;
      });
      addTearDown(() {
        messenger.setMockMethodCallHandler(channel, null);
        SharedPreferences.resetStatic();
      });
      final date = DateTime(2027, 1, 1);
      await JourneyStore.recordPages(1);
      expect(
        await ReadingProgressStore.recordReadingActivity(now: date),
        isNull,
      );
      final before = await JourneyStore.load(now: date);
      expect(before.saveFailed, isTrue);
      expect(before.pagesOpened, 8);
      expect(before.currentStreak, 4);
      expect(before.activeDays, 0);
      rejectWrites = false;
      expect(
        (await ReadingProgressStore.recordReadingActivity(now: date))!.streak,
        5,
      );
      final after = await JourneyStore.load(now: date, refresh: true);
      expect(after.saveFailed, isFalse);
      expect(after.pagesOpened, 8);
      expect(after.currentStreak, 5);
      expect(after.activeDays, 1);
    },
  );
}
