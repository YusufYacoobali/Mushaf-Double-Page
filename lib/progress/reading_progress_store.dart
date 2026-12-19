import 'journey_store.dart';

/// The user's current consecutive-day Quran reading streak.
class ReadingProgress {
  final int streak;

  const ReadingProgress({required this.streak});
}

/// Persists only daily reading activity.
class ReadingProgressStore {
  /// An encouragement belongs only to the first successful activity that day.
  static Future<ReadingProgress?> recordReadingActivity({DateTime? now}) async {
    final streak = await JourneyStore.recordActivity(now ?? DateTime.now());
    return streak == null ? null : ReadingProgress(streak: streak);
  }

  static Future<ReadingProgress> load({DateTime? now}) async {
    final stats = await JourneyStore.load(now: now);
    return ReadingProgress(streak: stats.currentStreak);
  }
}
