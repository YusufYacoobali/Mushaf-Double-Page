import 'package:flutter/material.dart';

import '../bridges/page_bridges.dart';
import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../duas/duas_page.dart';
import '../parallels/verse_parallels.dart';
import '../plan/khatm_cover.dart';
import '../plan/khatm_page.dart';
import '../plan/khatm_plan.dart';
import '../practice/practice_page.dart';
import '../reflections/reflections_page.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';

class StudyTarget {
  const StudyTarget(this.surah, this.ayah, {this.page, this.through});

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
    required this.surah,
    required this.ayah,
  });

  final String mushaf;
  final int? scanPage;
  final int surah;
  final int ayah;

  @override
  State<StudyTools> createState() => _StudyToolsState();
}

class _StudyToolsState extends State<StudyTools> {
  late Future<String> _plan = KhatmPage.summary();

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
      MaterialPageRoute(builder: (_) => KhatmPage(mushaf: widget.mushaf)),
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
    return AdaptiveSurface(
      maxWidth: 620,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Study tools'),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 32),
          children: [
            _PlanCover(summary: _plan, onTap: _openPlan),
            const SizedBox(height: 18),
            GlassPanel(
              floating: true,
              child: Column(
                children: [
                  _Tool(
                    icon: Icons.auto_stories_outlined,
                    title: 'Memorisation',
                    detail:
                        'Start at $name ${widget.surah}:${widget.ayah} or review a passage.',
                    onTap: () => _open(
                      PracticePage(
                        surah: widget.surah,
                        ayah: widget.ayah,
                        mushaf: widget.mushaf,
                      ),
                    ),
                  ),
                  const Divider(indent: 76),
                  if (widget.scanPage != null) ...[
                    _Tool(
                      icon: Icons.menu_book_outlined,
                      title: 'Page turns',
                      detail:
                          'Recall the next page from the last lines of your Mushaf.',
                      onTap: _turn,
                    ),
                    const Divider(indent: 76),
                  ],
                  _Tool(
                    icon: Icons.compare_rounded,
                    title: 'Similar ayahs',
                    detail:
                        'Compare repeated phrases and practise what comes next.',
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
                  const Divider(indent: 76),
                  _Tool(
                    icon: Icons.draw_outlined,
                    title: 'Reflections',
                    detail:
                        'Write and revisit your private notes on each ayah.',
                    onTap: () => _open(
                      ReflectionsPage(
                        surah: widget.surah,
                        ayah: widget.ayah,
                        mushaf: widget.mushaf,
                      ),
                    ),
                  ),
                  const Divider(indent: 76),
                  _Tool(
                    icon: Icons.volunteer_activism_outlined,
                    title: 'Quranic duas',
                    detail:
                        'Find a supplication by topic and save your favourites.',
                    onTap: () => _open(DuasPage(mushaf: widget.mushaf)),
                  ),
                ],
              ),
            ),
          ],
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
          padding: const EdgeInsets.fromLTRB(16, 20, 12, 20),
          child: Row(
            children: [
              GlassIcon(icon, size: 44),
              const SizedBox(width: 15),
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
                        fontSize: 14,
                        height: 1.46,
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
