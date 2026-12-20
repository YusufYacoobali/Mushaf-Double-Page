import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/translation/mushaf_companion.dart';
import '../duas/duas_page.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../practice/ayah_grid.dart';
import '../practice/practice_page.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/surah_list.dart';
import '../utils/surah_mapper.dart';
import 'tasbeeh.dart';

/// Returned only when the reader explicitly asks to open a verse in context.
class StudyTarget {
  const StudyTarget(this.surah, this.ayah, {this.page});

  final int surah, ayah;
  // Preserve the chosen leaf when an ayah spans more than one printed page.
  final int? page;
}

class StudyTools extends StatelessWidget {
  const StudyTools({super.key, required this.mushaf});
  final String mushaf;

  static Future<StudyTarget?> show(
    BuildContext context, {
    required String mushaf,
  }) => Navigator.push<StudyTarget>(
    context,
    MaterialPageRoute(builder: (_) => StudyTools(mushaf: mushaf)),
  );

  Future<void> _companion(BuildContext context) async {
    final verse = await Navigator.push<(int, int)>(
      context,
      MaterialPageRoute(builder: (_) => _ChoosePassage(mushaf: mushaf)),
    );
    if (verse == null || !context.mounted) return;
    final position = CompanionPosition.at(mushaf, verse);
    if (position == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This passage could not be located in this Mushaf.'),
        ),
      );
      return;
    }
    final target = await MushafCompanion.show(
      context,
      mushaf: mushaf,
      verse: verse,
      page: position.page,
    );
    if (context.mounted && target != null) {
      Navigator.pop(
        context,
        StudyTarget(target.$1, target.$2, page: target.$3),
      );
    }
  }

  Future<void> _practice(BuildContext context) async {
    final target = await Navigator.push<(int, int, int)>(
      context,
      MaterialPageRoute(
        builder: (_) => PracticePage(mushaf: mushaf, scansAvailable: true),
      ),
    );
    if (context.mounted && target != null) {
      Navigator.pop(
        context,
        StudyTarget(target.$1, target.$2, page: target.$3),
      );
    }
  }

  Future<void> _duas(BuildContext context) async {
    final target = await Navigator.push<(int, int)>(
      context,
      MaterialPageRoute(builder: (_) => DuasPage(mushaf: mushaf)),
    );
    if (context.mounted && target != null) {
      Navigator.pop(context, StudyTarget(target.$1, target.$2));
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 700,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(context, 'Study tools'),
      body: Builder(
        builder: (context) {
          final p = AppPalette.of(context);
          final size = MediaQuery.sizeOf(context);
          final compact = size.height < 480;
          final paired =
              compact &&
              size.width >= 620 &&
              MediaQuery.textScalerOf(context).scale(14) <= 17;
          final gap = SizedBox(height: compact ? 10 : 14);
          Widget tool(
            IconData icon,
            String title,
            String detail,
            VoidCallback open,
          ) => GlassPanel(
            child: InkWell(
              onTap: open,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: compact ? 12 : 19,
                ),
                child: Row(
                  children: [
                    GlassIcon(icon, size: 42, color: p.accent),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: p.surfaceText,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            detail,
                            style: TextStyle(
                              color: p.surfaceMuted,
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.chevron_right_rounded, color: p.surfaceMuted),
                  ],
                ),
              ),
            ),
          );
          Widget pair(Widget first, Widget second) => paired
              ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: first),
                      const SizedBox(width: 12),
                      Expanded(child: second),
                    ],
                  ),
                )
              : Column(children: [first, gap, second]);
          return ListView(
            padding: EdgeInsets.fromLTRB(16, compact ? 4 : 14, 16, 24),
            children: [
              pair(
                tool(
                  Icons.menu_book_rounded,
                  'Mushaf & meaning',
                  'Read any ayah alongside its translation.',
                  () => _companion(context),
                ),
                tool(
                  Icons.hearing_rounded,
                  'Memorisation',
                  'Practise ayahs, page turns or a mix of both.',
                  () => _practice(context),
                ),
              ),
              gap,
              pair(
                tool(
                  Icons.auto_stories_outlined,
                  'Quranic duas',
                  'Find a prayer by topic and read it in context.',
                  () => _duas(context),
                ),
                tool(
                  Icons.touch_app_outlined,
                  'Tasbeeh',
                  'Choose a dhikr and continue your count.',
                  () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(builder: (_) => const TasbeehPage()),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _ChoosePassage extends StatelessWidget {
  const _ChoosePassage({required this.mushaf});
  final String mushaf;

  Future<void> _chooseAyah(BuildContext context, SurahRange surah) async {
    final ayah = await showDialog<int>(
      context: context,
      animationStyle: AppMotion.style(context),
      builder: (ctx) => Dialog(
        clipBehavior: Clip.antiAlias,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      surah.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
            ),
            Flexible(
              child: AyahGrid(
                first: 1,
                last: quranAyahCounts[surah.surah - 1],
                selected: 1,
              ),
            ),
          ],
        ),
      ),
    );
    if (context.mounted && ayah != null) {
      Navigator.pop(context, (surah.surah, ayah));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AdaptiveSurface(
      maxWidth: 700,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Choose a surah'),
        body: SurahChoices(
          mushaf: mushaf,
          onSelected: (s) => _chooseAyah(context, s),
        ),
      ),
    );
  }
}
