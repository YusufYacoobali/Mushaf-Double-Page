import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import 'app_motion.dart';
import 'app_palette.dart';
import 'juz_mapper.dart';
import 'juz_quarters.dart';
import 'surah_mapper.dart';
import '../models/mushaf_edition.dart';
import 'page_ayah_index.dart';

class JuzList extends StatefulWidget {
  const JuzList({
    super.key,
    required this.onJump,
    required this.mushaf,
    this.currentJuz,
    this.currentVerse,
    this.onJumpToSurah,
    this.onJumpToAyah,
  });

  final void Function(int) onJump;
  final void Function(int surah, int page)? onJumpToSurah;
  final void Function(int surah, int ayah)? onJumpToAyah;
  final String mushaf;
  final int? currentJuz;
  final VerseReference? currentVerse;

  @override
  State<JuzList> createState() => _JuzListState();
}

class _JuzListState extends State<JuzList> with SingleTickerProviderStateMixin {
  int? expanded;
  final _openSection = GlobalKey();

  // Keep the tapped Juz and its divisions together if the viewport permits it.
  void _revealQuarters() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final section = _openSection.currentContext;
      if (!mounted || expanded == null || section == null) return;
      final scroll = Scrollable.of(section);
      final viewport = scroll.context.findRenderObject()! as RenderBox;
      final box = section.findRenderObject()! as RenderBox;
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top >= 0 && top + box.size.height <= viewport.size.height) return;
      if (scroll.position.isScrollingNotifier.value) return;
      Scrollable.ensureVisible(
        section,
        alignment: box.size.height <= viewport.size.height ? .5 : 0,
        duration: AppMotion.duration(context, false),
        curve: AppMotion.curve,
      );
    });
  }

  static const fractions = ['¼', '½', '¾'];

  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 250),
    value: 1,
  );
  // Snapshot the visible heights on each tap so even a rapid reversal is continuous.
  var _start = List<double>.filled(30, 0);

  double _openness(int index) {
    final target = expanded == index + 1 ? 1.0 : 0.0;
    return _start[index] +
        (target - _start[index]) * AppMotion.curve.transform(_motion.value);
  }

  void _toggle(int juz) {
    setState(() {
      _start = List.generate(30, _openness);
      expanded = expanded == juz ? null : juz;
      if (AppMotion.reduced(context)) {
        _motion.value = 1;
        if (expanded != null) _revealQuarters();
      } else {
        _motion.forward(from: 0).then((_) {
          if (mounted && expanded != null) _revealQuarters();
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) _motion.value = 1;
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  List<VerseReference> _quarters(int juz) =>
      (MushafEdition.of(widget.mushaf).isMadani
      ? madaniJuzQuarters
      : indopakJuzQuarters)[juz - 1];

  String _reference(int juz, int quarter) {
    final (surah, ayah) = _quarters(juz)[quarter - 1];
    return '${surahNameFromNumber(surah, widget.mushaf)} · $surah:$ayah';
  }

  int? _printed(int juz, int quarter) {
    final (s, a) = _quarters(juz)[quarter - 1];
    final page = PageAyahIndex.pageOfAyah(s, a, mushaf: widget.mushaf);
    return page == null
        ? null
        : PageAyahIndex.printedPage(page, mushaf: widget.mushaf);
  }

  int? _currentQuarter(int juz) {
    final verse = widget.currentVerse;
    if (verse == null || juz != widget.currentJuz) return null;
    return _quarters(juz).lastIndexWhere(
          (start) =>
              start.$1 < verse.$1 ||
              (start.$1 == verse.$1 && start.$2 <= verse.$2),
        ) +
        1;
  }

  Future<void> jump(int juz, int quarter) async {
    final exact = widget.onJumpToAyah;
    if (exact != null) {
      final (surah, ayah) = _quarters(juz)[quarter - 1];
      Navigator.pop(context);
      exact(surah, ayah);
      return;
    }
    await PageAyahIndex.ensureLoaded(widget.mushaf);
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    final target = juzDestination(juz, quarter, widget.mushaf);
    Navigator.pop(context);
    final jumpToSurah = widget.onJumpToSurah;
    if (jumpToSurah == null) {
      widget.onJump(target.page);
    } else {
      jumpToSurah(target.surah, target.page);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width =
            constraints.maxWidth - NavigationListView.listPadding.horizontal;
        final badge = NavTile.badgeSize(context);
        final headers = List.generate(
          30,
          (i) => NavTile.extentFor(
            context,
            width,
            'Juz ${i + 1}',
            englishTitle: _reference(i + 1, 1),
            hasButton: true,
            badge: badge,
          ),
        );
        final childrenHeight = List.generate(30, (i) {
          double height = 0;
          for (var q = 0; q < fractions.length; q++) {
            height += NavTile.extentFor(
              context,
              width - 16,
              '${fractions[q]} Juz',
              badge: badge,
              englishTitle: _reference(i + 1, q + 2),
              printedPage: _printed(i + 1, q + 2),
            );
          }
          return height;
        });
        return AnimatedBuilder(
          animation: _motion,
          builder: (context, _) => NavigationListView(
            storageKey: 'juz-${widget.mushaf}',
            itemCount: headers.length,
            initialIndex: (widget.currentJuz ?? 1) - 1,
            itemExtentBuilder: (context, width, index) =>
                headers[index] + _openness(index) * childrenHeight[index],
            itemBuilder: (context, index) => _section(index),
          ),
        );
      },
    );
  }

  Widget _section(int index) {
    final p = AppPalette.of(context);
    final juz = index + 1;
    final open = expanded == juz;
    final progress = _openness(index);
    return Column(
      key: open ? _openSection : null,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NavTile(
          number: juz,
          title: 'Juz $juz',
          englishTitle: _reference(juz, 1),
          selected: juz == widget.currentJuz,
          onTap: () => jump(juz, 1),
          trailing: SizedBox(
            width: 48,
            height: 48,
            child: IconButton(
              padding: EdgeInsets.zero,
              tooltip: '${open ? "Hide" : "Show"} quarters of Juz $juz',
              icon: Transform.rotate(
                angle: math.pi * progress,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: juz == widget.currentJuz
                        ? Colors.white.withValues(alpha: .12)
                        : open
                        ? p.accentSoft
                        : p.border.withValues(alpha: .38),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(5),
                    child: Icon(
                      Icons.expand_more,
                      color: juz == widget.currentJuz
                          ? AppPalette.champagne
                          : p.accent,
                    ),
                  ),
                ),
              ),
              onPressed: () => _toggle(juz),
            ),
          ),
        ),
        if (progress > 0)
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: ExcludeFocus(
                  excluding: !open,
                  child: ExcludeSemantics(
                    excluding: !open,
                    child: IgnorePointer(
                      ignoring: !open,
                      child: Opacity(
                        opacity: progress,
                        child: _quarterRows(juz),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _quarterRows(int juz) {
    final p = AppPalette.of(context);
    final active = _currentQuarter(juz);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < fractions.length; i++)
          Stack(
            alignment: Alignment.centerLeft,
            children: [
              Positioned(
                left: 7,
                top: 0,
                bottom: 0,
                child: ColoredBox(
                  color: p.accent.withValues(alpha: .4),
                  child: const SizedBox(width: 1),
                ),
              ),
              if (active == i + 2)
                Positioned(
                  left: 3,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(left: 16),
                child: NavTile(
                  number: i + 2,
                  badgeText: fractions[i],
                  title: '${fractions[i]} Juz',
                  englishTitle: _reference(juz, i + 2),
                  printedPage: _printed(juz, i + 2),
                  selected: active == i + 2,
                  onTap: () => jump(juz, i + 2),
                ),
              ),
            ],
          ),
      ],
    );
  }
}
