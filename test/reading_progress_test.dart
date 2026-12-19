import 'package:flutter_test/flutter_test.dart';
import 'package:mushaf_two_page/progress/reading_progress_store.dart';
import 'package:mushaf_two_page/progress/journey_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'simultaneous listening and reading increment only once across a leap day',
    () async {
      SharedPreferences.setMockInitialValues({
        'reading_streak': 8,
        'reading_last_active': '2024-2-28',
      });
      final day = DateTime(2024, 2, 29, 23, 59);
      final results = await Future.wait([
        for (var i = 0; i < 12; i++)
          ReadingProgressStore.recordReadingActivity(now: day),
      ]);
      expect(results.nonNulls.single.streak, 9);
      final next = DateTime(2024, 3, 1);
      await Future.wait([
        JourneyStore.recordPages(2),
        ReadingProgressStore.recordReadingActivity(now: next),
        JourneyStore.recordListen('1:7'),
        ReadingProgressStore.recordReadingActivity(now: next),
      ]);
      final stats = await JourneyStore.load(now: next, refresh: true);
      expect(stats.currentStreak, 10);
      expect(stats.bestStreak, 10);
      expect(stats.pagesOpened, 2);
      expect(stats.ayahsListened, 1);
      expect(stats.activityDates, {
        DateTime.utc(2024, 2, 29),
        DateTime.utc(2024, 3, 1),
      });
    },
  );

  test('first reading activity starts a day streak', () async {
    SharedPreferences.setMockInitialValues({});
    await ReadingProgressStore.recordReadingActivity(
      now: DateTime(2026, 7, 20),
    );

    expect(
      (await ReadingProgressStore.load(now: DateTime(2026, 7, 20))).streak,
      1,
    );
  });

  test('same-day activity does not inflate the streak', () async {
    SharedPreferences.setMockInitialValues({});
    final day = DateTime(2026, 7, 20);
    await ReadingProgressStore.recordReadingActivity(now: day);
    await ReadingProgressStore.recordReadingActivity(
      now: day.add(const Duration(hours: 6)),
    );

    expect(
      (await ReadingProgressStore.load(now: DateTime(2026, 7, 20))).streak,
      1,
    );
  });

  test('consecutive reading days extend the streak', () async {
    SharedPreferences.setMockInitialValues({});
    await ReadingProgressStore.recordReadingActivity(
      now: DateTime(2026, 7, 20),
    );
    await ReadingProgressStore.recordReadingActivity(
      now: DateTime(2026, 7, 21),
    );

    expect(
      (await ReadingProgressStore.load(now: DateTime(2026, 7, 21))).streak,
      2,
    );
  });

  test('a missed day restarts the streak', () async {
    SharedPreferences.setMockInitialValues({});
    await ReadingProgressStore.recordReadingActivity(
      now: DateTime(2026, 7, 20),
    );
    await ReadingProgressStore.recordReadingActivity(
      now: DateTime(2026, 7, 22),
    );

    expect(
      (await ReadingProgressStore.load(now: DateTime(2026, 7, 22))).streak,
      1,
    );
  });
  test(
    'daily encouragement is returned only on the first activity that day',
    () async {
      SharedPreferences.setMockInitialValues({});
      final day = DateTime(2026, 9, 14);
      expect(
        (await ReadingProgressStore.recordReadingActivity(now: day))!.streak,
        1,
      );
      expect(
        await ReadingProgressStore.recordReadingActivity(now: day),
        isNull,
      );
      expect(
        (await ReadingProgressStore.recordReadingActivity(
          now: DateTime(2026, 9, 15),
        ))!.streak,
        2,
      );
    },
  );
}
