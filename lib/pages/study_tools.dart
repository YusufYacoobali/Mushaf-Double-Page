import 'package:flutter/material.dart';

import '../bridges/page_bridges.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/translation/lesson_bar.dart';
import '../components/translation/mushaf_companion.dart';
import '../duas/duas_page.dart';
import '../parallels/verse_parallels.dart';
import '../plan/khatm_cover.dart';
import '../plan/khatm_page.dart';
import '../plan/khatm_plan.dart';
import '../practice/practice_page.dart';
import '../practice/practice_progress.dart';
import '../reflections/reflections_page.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';

class StudyTarget {
  const StudyTarget(this.surah, this.ayah, {this.page, this.through});

  /// Follow the selected leaf and keep a reading end until it is passed.
  factory StudyTarget.fromCompanion(
    (int, int, int) target,
    VerseReference? end,
  ) {
    final (s, a, page) = target;
    final within = end != null && (s < end.$1 || (s == end.$1 && a <= end.$2));
    return StudyTarget(s, a, page: page, through: within ? end : null);
  }

  final int surah, ayah;
  final int? page;
  final VerseReference? through;
}

/// Keep the exact scan when a verse spans two leaves.
/// The caller decides whether to open the scan or the offline text reader.
class StudyTools extends StatefulWidget {
  const StudyTools({
    super.key,
    required this.mushaf,
    this.scanPage,
    this.through,
    required this.surah,
    required this.ayah,
  });

  final String mushaf;
  final int? scanPage;
  final VerseReference? through;
  final int surah;
  final int ayah;

  @override
  State<StudyTools> createState() => _StudyToolsState();
}

class _StudyToolsState extends State<StudyTools> {
  late Future<String> _plan = KhatmPage.summary();

  late Future<PracticeProgress> _progress = PracticeProgress.load();
  late Future<LessonList> _lesson = LessonList.load();

  Future<void> _companion({bool lesson = false}) async {
    final page =
        widget.scanPage ??
        PageAyahIndex.pageOfAyah(
          widget.surah,
          widget.ayah,
          mushaf: widget.mushaf,
        );
    if (page == null) return;
    final target = await MushafCompanion.show(
      context,
      mushaf: widget.mushaf,
      verse: (widget.surah, widget.ayah),
      page: page,
      textOnly: widget.scanPage == null,
      lesson: lesson,
    );
    if (mounted && target != null) {
      Navigator.pop(context, StudyTarget.fromCompanion(target, widget.through));
    } else if (mounted && lesson) {
      setState(() {
        _lesson = LessonList.load();
      });
    }
  }

  Future<void> _turn() async {
    final target = await Navigator.push<(int, int, int)>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            PageBridges(mushaf: widget.mushaf, page: widget.scanPage!),
      ),
    );
    if (mounted && target != null) {
      Navigator.pop(
        context,
        StudyTarget(target.$1, target.$2, page: target.$3),
      );
    }
  }

  Future<void> _open(Widget page) async {
    final target = await Navigator.push<(int, int)>(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (!mounted) return;
    if (page is PracticePage) {
      setState(() {
        _progress = PracticeProgress.load();
      });
    }
    if (target != null) {
      Navigator.pop(
        context,
        StudyTarget(target.$1, target.$2, page: widget.scanPage),
      );
    }
  }

  Future<void> _openPlan() async {
    final range = await Navigator.push<ReadingRange>(
      context,
      MaterialPageRoute(
        builder: (_) => KhatmPage(
          mushaf: widget.mushaf,
          currentAyah: (widget.surah, widget.ayah),
        ),
      ),
    );
    if (!mounted) return;
    if (range != null) {
      Navigator.pop(
        context,
        StudyTarget(range.first.$1, range.first.$2, through: range.last),
      );
    } else {
      setState(() {
        _plan = KhatmPage.summary();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = surahNameFromNumber(widget.surah, widget.mushaf);
    final ref = '${widget.surah}:${widget.ayah}';
    final cover = _PlanCover(summary: _plan, onTap: _openPlan);
    final tools = [
      FutureBuilder<PracticeProgress>(
        future: _progress,
        builder: (_, snapshot) {
          final current = snapshot.data?.passage;
          final review =
              snapshot.data?.review.values.fold<int>(
                0,
                (count, ayahs) => count + ayahs.length,
              ) ??
              0;
          final detail = [
            if (current != null)
              'Resume at ${current.surah}:${current.current}'
            else
              'Start at $name $ref',
            if (review != 0) '$review to review',
          ].join('  ·  ');
          return _Tool(
            icon: Icons.auto_stories_outlined,
            title: 'Memorisation',
            detail: detail,
            onTap: () => _open(
              PracticePage(
                surah: widget.surah,
                ayah: widget.ayah,
                mushaf: widget.mushaf,
              ),
            ),
          );
        },
      ),
      if (widget.scanPage != null)
        _Tool(
          icon: Icons.menu_book_outlined,
          title: 'Page turns',
          detail: 'Recite what comes after a turn.',
          onTap: _turn,
        ),
      _Tool(
        icon: Icons.compare_rounded,
        title: 'Similar ayahs',
        detail: 'Compare repeated phrases.',
        onTap: () => _open(
          VerseParallels(
            mushaf: widget.mushaf,
            start: (widget.surah, widget.ayah),
            page:
                widget.scanPage ??
                PageAyahIndex.pageOfAyah(
                  widget.surah,
                  widget.ayah,
                  mushaf: widget.mushaf,
                ),
          ),
        ),
      ),
      _Tool(
        icon: Icons.draw_outlined,
        title: 'Reflections',
        detail: 'Keep a note with its ayah.',
        onTap: () => _open(
          ReflectionsPage(
            surah: widget.surah,
            ayah: widget.ayah,
            mushaf: widget.mushaf,
          ),
        ),
      ),
      _Tool(
        icon: Icons.volunteer_activism_outlined,
        title: 'Quranic duas',
        detail: 'Read supplications by topic.',
        onTap: () => _open(DuasPage(mushaf: widget.mushaf)),
      ),
    ];
    final companion = _Tool(
      icon: Icons.chrome_reader_mode_outlined,
      title: 'Mushaf & meaning',
      detail: 'Tap a line to follow its translation.',
      onTap: _companion,
    );

    final lesson = FutureBuilder<LessonList>(
      future: _lesson,
      builder: (_, snapshot) {
        final saved = snapshot.data?.stops;
        final last = saved?.lastOrNull?.verse;
        return _Tool(
          icon: Icons.groups_2_outlined,
          title: 'Follow a lesson',
          detail: last == null
              ? 'Keep ayahs in lesson order.'
              : '${saved!.length} kept  ·  Last added ${last.$1}:${last.$2}',
          onTap: () => _companion(lesson: true),
        );
      },
    );
    Widget group(List<Widget> children) => GlassPanel(
      floating: true,
      child: Column(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const Divider(indent: 72),
            child,
          ],
        ],
      ),
    );
    return AdaptiveSurface(
      maxWidth: 980,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Study tools', subtitle: '$name · $ref'),
        body: LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 660;
            if (!wide) {
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                children: [
                  cover,
                  const SizedBox(height: 14),
                  group([
                    if (widget.scanPage != null) companion,
                    lesson,
                    ...tools,
                  ]),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 9,
                  child: ListView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(16, 6, 8, 24),
                    children: [
                      cover,
                      const SizedBox(height: 14),
                      group([if (widget.scanPage != null) companion, lesson]),
                    ],
                  ),
                ),
                Expanded(
                  flex: 11,
                  child: ListView(
                    primary: false,
                    padding: const EdgeInsets.fromLTRB(8, 6, 16, 24),
                    children: [group(tools)],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final IconData icon;
  final String title, detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return MergeSemantics(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            MediaQuery.sizeOf(context).height < 480 ? 7 : 14,
            10,
            MediaQuery.sizeOf(context).height < 480 ? 7 : 14,
          ),
          child: Row(
            children: [
              GlassIcon(icon, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: p.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -.4,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail,
                      style: TextStyle(
                        color: p.isDark ? p.muted : const Color(0xff615a50),
                        fontSize: 13,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 21, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlanCover extends StatelessWidget {
  const _PlanCover({required this.onTap, required this.summary});
  final VoidCallback onTap;
  final Future<String> summary;

  @override
  Widget build(BuildContext context) {
    const gold = Color(0xffefd398);
    return PressMotion(
      child: Material(
        borderRadius: BorderRadius.circular(26),
        clipBehavior: Clip.antiAlias,
        child: KhatmCover(
          child: InkWell(
            onTap: onTap,
            child: Stack(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 66, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.calendar_month_outlined,
                        color: gold,
                        size: 26,
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Khatm plan',
                        style: TextStyle(
                          fontSize: 26,
                          height: 1.2,
                          letterSpacing: -.9,
                          color: Color(0xfffff9ed),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 7),
                      FutureBuilder<String>(
                        future: summary,
                        builder: (_, snapshot) => Text(
                          snapshot.data ?? 'Read on your own or with a group.',
                          style: const TextStyle(
                            color: Color(0xffe8eee9),
                            height: 1.45,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Positioned(
                  right: 18,
                  bottom: 22,
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: gold,
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 21,
                      color: Color(0xff132f2d),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
