import '../components/glass.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/surah_list.dart';
import 'juz_list.dart';
import 'go_to.dart';
import 'page_ayah_index.dart';
import 'juz_quarters.dart';
import '../models/mushaf_edition.dart';
import 'app_motion.dart';
import 'surah_mapper.dart';
import 'juz_mapper.dart';
import 'reader_layout.dart';

class SurahJuzNavigator {
  static void show({
    required BuildContext context,
    required void Function(int pageIndex) onJumpToPage,
    required String mushaf,
    int currentLogicalPage = 1,
    int? currentSurah,
    int? currentAyah,
    void Function(int surah, int ayah, int page)? onJumpToLeaf,
    void Function(int surah, int page)? onJumpToSurah,
    void Function(int surah, int ayah)? onJumpToAyah,
  }) {
    final sourceContext = context;
    final route = _NavigatorPanelRoute(
      reducedMotion: AppMotion.reduced(context),
      pageBuilder: (context, _, _) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final media = MediaQuery.of(context);
          final region = navigationRegion(
            size,
            EdgeInsets.zero,
            MediaQuery.displayFeaturesOf(context),
          );
          final window = sourceContext.mounted
              ? MediaQuery.sizeOf(sourceContext)
              : size;
          final width = navigatorPanelWidth(window, region);
          final panel = Rect.fromLTWH(
            region.right - width,
            region.top,
            width,
            region.height,
          );
          // Paint to the screen edges, but inset content only where this panel
          // actually touches an unsafe edge. Hinge boundaries remain separate.
          EdgeInsets localInsets(EdgeInsets insets) => EdgeInsets.fromLTRB(
            math.max(0, insets.left - panel.left),
            math.max(0, insets.top - panel.top),
            math.max(0, panel.right - (size.width - insets.right)),
            math.max(0, panel.bottom - (size.height - insets.bottom)),
          );
          return Stack(
            children: [
              Positioned.fromRect(
                rect: panel,
                child: MediaQuery(
                  data: media.copyWith(
                    size: Size(width, region.height),
                    padding: localInsets(media.padding),
                    viewPadding: localInsets(media.viewPadding),
                    displayFeatures: const [],
                  ),
                  child: _Panel(
                    onJumpToPage: onJumpToPage,
                    mushaf: mushaf,
                    currentLogicalPage: currentLogicalPage,
                    currentSurah: currentSurah,
                    currentAyah: currentAyah,
                    onJumpToLeaf: onJumpToLeaf,
                    onJumpToSurah: onJumpToSurah,
                    onJumpToAyah: onJumpToAyah,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    Navigator.of(context, rootNavigator: true).push(route);
  }
}

class _NavigatorPanelRoute extends RawDialogRoute<void> {
  _NavigatorPanelRoute({
    required bool reducedMotion,
    required super.pageBuilder,
  })
    // The original dialog used AppMotion.enter in both directions.
    : reverseTransitionDuration = reducedMotion
           ? Duration.zero
           : AppMotion.enter,
       super(
         transitionDuration: reducedMotion
             ? Duration.zero
             : const Duration(milliseconds: 300),
         anchorPoint: const Offset(double.maxFinite, 0),
         barrierDismissible: true,
         barrierLabel: 'Surah and Juz navigation',
         barrierColor: Colors.black54,
       );

  @override
  final Duration reverseTransitionDuration;
  late final CurvedAnimation _progress;

  @override
  void install() {
    super.install();
    _progress = CurvedAnimation(
      parent: animation!,
      curve: Curves.easeInOut,
      reverseCurve: AppMotion.curve,
    );
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) return child;
    return FadeTransition(
      opacity: _progress,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(.18, 0),
          end: Offset.zero,
        ).animate(_progress),
        child: child,
      ),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }
}

class _Panel extends StatefulWidget {
  final void Function(int pageIndex) onJumpToPage;
  final String mushaf;
  final int currentLogicalPage;
  final int? currentSurah;
  final int? currentAyah;
  final void Function(int surah, int ayah, int page)? onJumpToLeaf;
  final void Function(int surah, int page)? onJumpToSurah;
  final void Function(int surah, int ayah)? onJumpToAyah;

  const _Panel({
    required this.onJumpToPage,
    required this.mushaf,
    required this.currentLogicalPage,
    this.currentSurah,
    this.currentAyah,
    this.onJumpToLeaf,
    this.onJumpToSurah,
    this.onJumpToAyah,
  });

  @override
  State<_Panel> createState() => _PanelState();
}

class _PanelState extends State<_Panel> {
  int _index = 0;
  // The second tab measures every quarter. Defer that work until the first
  // visit, then keep both tabs alive so their scroll positions survive.
  bool _showJuz = false;
  final _scrollPositions = PageStorageBucket();

  Future<void> _goTo(int? surah) async {
    await PageAyahIndex.ensureLoaded(widget.mushaf);
    if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
    final target = await GoToDialog(
      mushaf: widget.mushaf,
      page: widget.currentLogicalPage,
      surah: surah,
      currentAyah: widget.currentAyah,
    ).open(context);
    if (!mounted || target == null || ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    Navigator.pop(context);
    if (target.ayah != null && widget.onJumpToLeaf != null) {
      widget.onJumpToLeaf!(target.surah!, target.ayah!, target.page);
    } else if (target.ayah != null && widget.onJumpToAyah != null) {
      widget.onJumpToAyah!(target.surah!, target.ayah!);
    } else if (target.surah != null && widget.onJumpToSurah != null) {
      widget.onJumpToSurah!(target.surah!, target.page);
    } else {
      widget.onJumpToPage(target.page);
    }
  }

  void _selectTab(int index) {
    if (index == _index) return;
    setState(() {
      _index = index;
      if (index == 1) _showJuz = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final surahs = surahsFromLogicalPage(
      widget.currentLogicalPage,
      widget.mushaf,
    ).where((s) => s.surah > 0);
    final currentSurah =
        widget.currentSurah ?? (surahs.isEmpty ? null : surahs.first.surah);
    final juz = getJuzRanges(
      widget.mushaf,
    ).where((j) => j.start <= widget.currentLogicalPage);

    final segments = PageAyahIndex.segmentsForPage(
      widget.currentLogicalPage,
      mushaf: widget.mushaf,
    );
    final segment =
        segments.where((s) => s.first == currentSurah).firstOrNull ??
        segments.firstOrNull;
    final selected = widget.currentAyah;
    final ayah =
        selected != null &&
            segment != null &&
            segment.first == currentSurah &&
            selected >= segment[1] &&
            selected <= segment[2]
        ? selected
        : segment?[1];
    final focus = segment == null || ayah == null
        ? null
        : (segment.first, ayah);
    final edition = MushafEdition.of(widget.mushaf);
    var currentJuz = juz.isEmpty ? null : juz.last.juz;
    // In some layouts a new juz begins halfway down the page. Use the
    // verse shown in the header even when no highlight is active.
    if (focus != null) {
      final starts = edition.isMadani ? madaniJuzQuarters : indopakJuzQuarters;
      currentJuz =
          starts.lastIndexWhere(
            (j) =>
                j.first.$1 < focus.$1 ||
                (j.first.$1 == focus.$1 && j.first.$2 <= focus.$2),
          ) +
          1;
    }
    final location = focus == null
        ? null
        : '${focus.$1}:${focus.$2} · p. ${edition.printedNumber(widget.currentLogicalPage)}';
    // Keep partial lines of enlarged text clear of the two fixed controls.
    final enlarged = MediaQuery.textScalerOf(context).scale(16) > 19;
    final compact = MediaQuery.sizeOf(context).height <= 440;
    final listGap = enlarged
        ? (compact ? 16.0 : 8.0)
        : compact
        ? 3.0
        : 6.0;

    return GlassPanel(
      readerOverlay: true,
      floating: true,
      radius: 28,
      child: ColoredBox(
        color: p.surface.withValues(alpha: .90),
        key: const ValueKey('surah-juz-panel'),
        child: SafeArea(
          minimum: const EdgeInsets.only(top: 12, bottom: 12),
          child: Column(
            key: const ValueKey('surah-juz-content'),
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 14, right: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Tooltip(
                        message: 'Go to ayah or page',
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: p.accentSoft,
                            foregroundColor: p.accent,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: () => _goTo(currentSurah),
                          child: Row(
                            children: [
                              Icon(
                                Icons.explore_outlined,
                                color: p.accent,
                                size: 25,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 44,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: Alignment.centerLeft,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          'Go to ayah or page',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        if (location != null)
                                          Text(
                                            'Here · $location',
                                            semanticsLabel:
                                                'Current location $location',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: p.surfaceMuted,
                                              fontSize: 12,
                                              letterSpacing: 0,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Icon(
                                Icons.arrow_forward_rounded,
                                color: p.accent,
                                size: 19,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close navigation',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              SizedBox(height: listGap),
              Expanded(
                child: PageStorage(
                  bucket: _scrollPositions,
                  child: IndexedStack(
                    index: _index,
                    children: [
                      SurahList(
                        key: const ValueKey("surah"),
                        widget.onJumpToPage,
                        mushaf: widget.mushaf,
                        onJump: widget.onJumpToPage,
                        currentSurah: focus?.$1 ?? currentSurah,
                        onJumpToSurah: widget.onJumpToSurah,
                      ),
                      if (!_showJuz)
                        const SizedBox.shrink()
                      else
                        JuzList(
                          key: const ValueKey("juz"),
                          onJump: widget.onJumpToPage,
                          mushaf: widget.mushaf,
                          currentJuz: currentJuz,
                          currentVerse: focus,
                          onJumpToAyah: widget.onJumpToAyah,
                          onJumpToSurah: widget.onJumpToSurah,
                        ),
                    ],
                  ),
                ),
              ),
              SizedBox(height: listGap),
              _BottomSelector(index: _index, onTap: _selectTab),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomSelector extends StatelessWidget {
  final int index;
  final void Function(int) onTap;

  const _BottomSelector({required this.index, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: palette.border.withValues(alpha: .44),
        borderRadius: BorderRadius.circular(30),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segmentWidth = constraints.maxWidth / 2;

          return Stack(
            children: [
              AnimatedAlign(
                duration: AppMotion.duration(context, false),
                curve: Curves.easeOutCubic,
                alignment: index == 0
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                child: Container(
                  width: segmentWidth,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.accent,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: palette.shadow,
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),

              Row(
                children: [
                  _item("Surah", 0, palette),
                  _item("Juz", 1, palette),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _item(String text, int i, AppPalette palette) {
    final selected = index == i;

    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: PressMotion(
          child: InkWell(
            onTap: () => onTap(i),
            borderRadius: BorderRadius.circular(22),
            child: SizedBox(
              height: 44,
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    text,
                    style: TextStyle(
                      color: selected ? palette.onAccent : palette.surfaceMuted,
                      fontSize: 15,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
