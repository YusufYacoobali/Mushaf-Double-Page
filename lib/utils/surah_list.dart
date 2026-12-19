import 'package:flutter/material.dart';
import 'package:mushaf_two_page/utils/surah_mapper.dart';

import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import 'page_ayah_index.dart';

class SurahList extends StatelessWidget {
  final void Function(int pageIndex) onJump;
  final String mushaf;
  final int? currentSurah;
  final void Function(int surah, int page)? onJumpToSurah;

  const SurahList(
    void Function(int pageIndex) onJumpToPage, {
    super.key,
    required this.onJump,
    required this.mushaf,
    this.currentSurah,
    this.onJumpToSurah,
  });

  @override
  Widget build(BuildContext context) => SurahChoices(
    mushaf: mushaf,
    currentSurah: currentSurah,
    onSelected: (surah) {
      Navigator.pop(context);
      final page = pageFromSurah(surah.surah, mushaf);
      if (onJumpToSurah != null) {
        onJumpToSurah!(surah.surah, page);
      } else {
        onJump(page);
      }
    },
  );
}

/// Shared by the reader, Study and the independent passage chooser.
/// The caller decides whether a selection moves the reader.
class SurahChoices extends StatelessWidget {
  const SurahChoices({
    super.key,
    required this.mushaf,
    required this.onSelected,
    this.currentSurah,
    this.activeSurahs,
  });

  final String mushaf;
  final ValueChanged<SurahRange> onSelected;
  final int? currentSurah;
  final Set<int>? activeSurahs;

  @override
  Widget build(BuildContext context) {
    final surahs = getSurahRanges(mushaf).where((s) => s.surah > 0).toList();

    int? printed(SurahRange s) {
      final page = PageAyahIndex.pageForSurah(s.surah, mushaf: mushaf);
      return page == null
          ? null
          : PageAyahIndex.printedPage(page, mushaf: mushaf);
    }

    final badge = NavTile.badgeSize(context);
    return NavigationListView(
      storageKey: 'surahs-$mushaf',
      itemCount: surahs.length,
      initialIndex: surahs.indexWhere((s) => s.surah == currentSurah),
      itemExtentBuilder: (context, width, index) => NavTile.extentFor(
        context,
        width,
        surahs[index].name,
        badge: badge,
        englishTitle: surahs[index].english,
        printedPage: printed(surahs[index]),
      ),
      itemBuilder: (_, i) {
        final surah = surahs[i];

        return NavTile(
          number: surah.surah,
          title: surah.name,
          englishTitle: surah.english,
          printedPage: printed(surah),
          showStart: true,
          selected:
              activeSurahs?.contains(surah.surah) ??
              surah.surah == currentSurah,
          onTap: () => onSelected(surah),
        );
      },
    );
  }
}
