import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import 'activity_calendar.dart';
import 'app_time_tracker.dart';
import 'daily_reading_card.dart';
import 'journey_store.dart';

class ProgressPage extends StatefulWidget {
  const ProgressPage({super.key});
  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  JourneyStats? _stats;
  bool _loadFailed = false;
  late final DateTime _today;
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _today = DateTime.utc(now.year, now.month, now.day);
    _month = DateTime.utc(now.year, now.month);
    _load();
  }

  Future<void> _load() async {
    final refresh = _loadFailed;
    if (refresh) setState(() => _loadFailed = false);
    try {
      await AppTimeTracker.instance.flush();
      final stats = await JourneyStore.load(refresh: refresh);
      if (mounted) setState(() => _stats = stats);
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Widget _loadError() => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.history_rounded, size: 40),
          const SizedBox(height: 16),
          const Text(
            'We couldn’t read your saved Journey. Your history has not been reset.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) =>
      AdaptiveSurface(child: Builder(builder: _buildScaffold));

  Widget _buildScaffold(BuildContext context) {
    final stats = _stats;
    final palette = AppPalette.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Your Quran Journey',
        actions: [
          IconButton(
            tooltip: 'About these numbers',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showInfo(context),
          ),
        ],
      ),
      body: _loadFailed
          ? _loadError()
          : stats == null
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth > 650;
                  final calendar = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ActivityCalendar(
                        dates: stats.activityDates,
                        today: _today,
                        month: _month,
                        onMonthChanged: (month) =>
                            setState(() => _month = month),
                      ),
                      const SizedBox(height: 14),
                      GlassPanel(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 18,
                            horizontal: 20,
                          ),
                          child: Row(
                            children: [
                              _streakFigure(
                                palette,
                                stats.currentStreak,
                                'Current streak',
                              ),
                              Container(
                                width: 1,
                                height: 40,
                                color: palette.accent.withValues(alpha: .3),
                              ),
                              _streakFigure(
                                palette,
                                stats.bestStreak,
                                'Best streak',
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                  final totals = _Totals(stats: stats);
                  final quote = DailyReadingCard(
                    compact: true,
                    streak: stats.currentStreak,
                  );
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (stats.saveFailed)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 16),
                          child: Text(
                            'Some recent activity couldn’t be saved. Showing saved totals.',
                          ),
                        ),
                      if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  calendar,
                                  const SizedBox(height: 14),
                                  quote,
                                ],
                              ),
                            ),
                            const SizedBox(width: 18),
                            Expanded(child: totals),
                          ],
                        )
                      else ...[
                        calendar,
                        const SizedBox(height: 24),
                        totals,
                        const SizedBox(height: 16),
                        quote,
                      ],
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: () => Navigator.popUntil(
                          context,
                          (route) => route.isFirst,
                        ),
                        icon: const Icon(Icons.menu_book_outlined),
                        label: const Text(
                          'Return to the Quran',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _streakFigure(AppPalette palette, int days, String label) => Expanded(
    child: MergeSemantics(
      child: Column(
        children: [
          Text(
            '$days ${days == 1 ? 'day' : 'days'}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.text,
              fontSize: 23,
              letterSpacing: -.6,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.text.withValues(alpha: .8),
              fontSize: 13,
            ),
          ),
        ],
      ),
    ),
  );

  void _showInfo(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.style(context),
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppPalette.of(context).surface,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'About these numbers',
                    style: TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.5,
                    ),
                  ),
                ),
                const CloseButton(),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (ctx, box) {
                final pair =
                    box.maxWidth > 530 &&
                    MediaQuery.textScalerOf(ctx).scale(16) < 21;
                final width = pair ? (box.maxWidth - 24) / 2 : box.maxWidth;
                final p = AppPalette.of(ctx);
                return Wrap(
                  spacing: 24,
                  runSpacing: 18,
                  children: [
                    for (final (icon, label, text) in const [
                      (
                        Icons.calendar_today_outlined,
                        'Active days',
                        'Gold marks days you opened the reader or listened to an ayah. The ring marks today. A streak counts consecutive active days.',
                      ),
                      (
                        Icons.auto_stories_outlined,
                        'Reader',
                        'Page visits include pages you revisit. A translation counts after about two seconds on screen.',
                      ),
                      (
                        Icons.headphones_rounded,
                        'Listening',
                        'An ayah counts after 90% plays. Replays count again. Distinct ayahs and surahs count each reference once.',
                      ),
                      (
                        Icons.schedule_rounded,
                        'Time',
                        'Listening can overlap with reading or continue in the background. App time counts only when the app is in front.',
                      ),
                    ])
                      SizedBox(
                        width: width,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(icon, color: p.accent, size: 19),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(text, style: const TextStyle(height: 1.4)),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _Totals extends StatelessWidget {
  const _Totals({required this.stats});
  final JourneyStats stats;

  String _number(int value) => value.toString().replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
    (match) => '${match[1]},',
  );
  String _time(int seconds) {
    if (seconds < 60) return '${seconds}s';
    if (seconds < 3600) return '${seconds ~/ 60}m';
    return '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final since = stats.since;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 5),
          child: Text(
            'All activity',
            style: TextStyle(
              color: p.text,
              fontWeight: FontWeight.w600,
              fontSize: 21,
              letterSpacing: -.5,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 5),
          child: Text(
            since == null
                ? 'On this device'
                : 'On this device since ${MaterialLocalizations.of(context).formatShortDate(since)}',
            style: TextStyle(fontSize: 13, color: p.text.withValues(alpha: .8)),
          ),
        ),
        const SizedBox(height: 14),
        _group(context, Icons.auto_stories_outlined, 'Reader', [
          ('Pages opened', _number(stats.pagesOpened)),
          ('Time in reader', _time(stats.readingSeconds)),
          ('Translations viewed', _number(stats.translationsRead)),
        ]),
        const SizedBox(height: 12),
        _group(context, Icons.headphones_rounded, 'Listening', [
          ('Listening time', _time(stats.listeningSeconds)),
          ('Ayah plays', _number(stats.ayahsListened)),
          ('Distinct ayahs', _number(stats.uniqueAyahs)),
          ('Distinct surahs', _number(stats.surahsListened)),
        ]),
        const SizedBox(height: 12),
        _group(context, Icons.calendar_today_outlined, 'App use', [
          ('Active days', _number(stats.activeDays)),
          ('Total app time', _time(stats.appSeconds)),
        ]),
      ],
    );
  }

  Widget _group(
    BuildContext context,
    IconData icon,
    String heading,
    List<(String, String)> figures,
  ) {
    final p = AppPalette.of(context);
    final large = MediaQuery.textScalerOf(context).scale(16) > 21;
    final accent = p.isDark ? p.accent : const Color(0xff195044);
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 21, color: accent),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    heading,
                    style: TextStyle(
                      color: accent,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final (label, value) in figures)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: MergeSemantics(child: _figure(p, label, value, large)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _figure(AppPalette p, String label, String value, bool large) {
    final title = Text(
      label,
      style: TextStyle(color: p.text.withValues(alpha: .85), fontSize: 14),
    );
    final number = Text(
      value,
      style: TextStyle(
        color: p.text,
        fontSize: 18,
        fontWeight: FontWeight.w600,
        letterSpacing: -.4,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    return large
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, number],
          )
        : Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 12),
              Flexible(
                flex: 2,
                child: Align(alignment: Alignment.centerRight, child: number),
              ),
            ],
          );
  }
}
