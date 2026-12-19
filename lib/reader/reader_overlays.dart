part of 'reader_screen.dart';

extension _ReaderOverlays on _MyPDFViewerState {
  Future<void> _playAyah(int surah, int ayah) async {
    // Stop retains the old plan for replay. A new selection should use
    // the reciter most recently chosen in Recitation.
    final session = _audio.playbackSessionId;
    final activePlan = _audio.hasActivePlayback ? _audio.plan : null;
    final saved = activePlan == null ? await AudioPreferences.load() : null;
    if (!_readerVisible || session != _audio.playbackSessionId) return;
    final reciter =
        activePlan?.reciter ??
        quranReciters.firstWhere(
          (candidate) => candidate.id == saved?.reciterId,
          orElse: () => quranReciters.first,
        );
    await _audio.playPlan(
      AudioPlaybackPlan(
        reciter: reciter,
        surah: surah,
        fromAyah: ayah,
        toAyah: ayah,
        repeatCount: 1,
        repeatMode: AudioRepeatMode.range,
        sourceMode: AudioSourceMode.range,
      ),
    );
  }

  Widget _buildAyahContextRow(AppPalette palette) {
    final page = _selPage;
    if (page == null) return const SizedBox.shrink();
    final name = surah_mapper.surahNameFromNumber(_selSurah, _mushaf);
    final bookmarked = _bookmarks.any(
      (b) => b.isAyah && b.surahNumber == _selSurah && b.ayah == _selAyah,
    );

    return ReaderAudioControls(
      portrait: _bottomDock,
      reference: '$_selSurah:$_selAyah',
      title: '$_selSurah:$_selAyah · $name',
      subtitle: 'Selected ayah',
      palette: palette,
      playing: false,
      playbackActive: false,
      onPlayPause: () => _playAyah(_selSurah, _selAyah),
      onPrevious: () {},
      onNext: () {},
      onStop: null,
      onSettings: _showAudioModal,
      selection: ReaderAudioSelection(
        reference: '$_selSurah:$_selAyah',
        onClear: _onScreenTap,
        bookmarked: bookmarked,
        onReflect: () => editReflection(
          context,
          mushaf: _mushaf,
          surah: _selSurah,
          ayah: _selAyah,
        ),
        onPractice: () => Navigator.push<void>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                PracticePage(mushaf: _mushaf, surah: _selSurah, ayah: _selAyah),
          ),
        ),
        onTools: () async {
          final target = await Navigator.push<StudyTarget>(
            context,
            MaterialPageRoute(
              builder: (_) => StudyTools(
                mushaf: _mushaf,
                scanPage: page,
                through: _through,
                surah: _selSurah,
                ayah: _selAyah,
              ),
            ),
          );
          if (mounted && target != null) _readTarget(target);
        },
        onBookmark: () =>
            _toggleAyahBookmark(_selSurah, _selAyah, page, !bookmarked),
        onTranslate: () => _showAyahTranslation(_selSurah, _selAyah),
      ),
    );
  }

  Future<void> _showAyahTranslation(int surah, int ayah) async {
    final preferences = await TranslationPreferences.load();
    final sources = preferences.translations
        .where(TranslationManager.sources.containsKey)
        .toList();
    if (sources.isEmpty) sources.add('Saheeh International');

    await Future.wait(sources.map(TranslationManager.loadSource));
    if (!mounted || !_readerVisible) return;

    final translations = <(String, String)>[
      for (final source in sources)
        (
          source,
          TranslationManager.getSurah(surah, source: source)[ayah] ?? '',
        ),
    ].where((entry) => entry.$2.trim().isNotEmpty).toList();
    final palette = AppPalette.of(context);
    final name = surah_mapper.surahNameFromNumber(surah, _mushaf);

    final translationsSeen = <String>{};
    final open = await showModalBottomSheet<bool>(
      sheetAnimationStyle: AppMotion.style(context),
      context: context,
      barrierColor: Colors.transparent,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      // Modal useSafeArea excludes the bottom system navigation inset.
      builder: (ctx) => SafeArea(
        top: false,
        child: Padding(
          padding:
              MediaQuery.sizeOf(ctx).width >= 800 &&
                  MediaQuery.sizeOf(ctx).height < 500
              ? const EdgeInsets.fromLTRB(24, 0, 24, 8)
              : const EdgeInsets.fromLTRB(10, 0, 10, 8),
          child: GlassPanel(
            key: const ValueKey('ayah-translation-panel'),
            floating: true,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(ctx).height * .48,
              ),
              child: Material(
                color: palette.surfaceRaised,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 14, 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '$name  •  $surah:$ayah',
                              style: AppPalette.heading(
                                18,
                                color: palette.text,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Mushaf & meaning',
                            onPressed: () => Navigator.pop(ctx, true),
                            icon: Icon(
                              Icons.chrome_reader_mode_outlined,
                              color: palette.accent,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close translation',
                            onPressed: () => Navigator.pop(ctx),
                            icon: Icon(
                              Icons.close_rounded,
                              color: palette.muted,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      if (translations.isEmpty)
                        Text(
                          'Translation unavailable.',
                          style: TextStyle(color: palette.muted, fontSize: 14),
                        )
                      else
                        for (
                          var index = 0;
                          index < translations.length;
                          index++
                        ) ...[
                          if (index > 0)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Divider(height: 1, color: palette.border),
                            ),
                          Text(
                            translations[index].$1,
                            style: TextStyle(
                              color: palette.gold,
                              fontSize: 13.5,
                              fontVariations: const [
                                FontVariation('wght', 630),
                              ],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 5),
                          TranslationExposure(
                            verse: '$surah:$ayah',
                            seen: translationsSeen,
                            child: Text(
                              translations[index].$2,
                              textDirection:
                                  translations[index].$1.contains('Urdu')
                                  ? TextDirection.rtl
                                  : TextDirection.ltr,
                              style: TextStyle(
                                color: palette.text,
                                fontFamily:
                                    translations[index].$1.contains('Urdu')
                                    ? 'NotoNaskh'
                                    : 'Inter',
                                fontSize:
                                    (switch (preferences.fontSize) {
                                      'Small' => 14.0,
                                      'Large' => 19.0,
                                      _ => 16.0,
                                    }) +
                                    (translations[index].$1.contains('Urdu')
                                        ? 3
                                        : 0),
                                height: translations[index].$1.contains('Urdu')
                                    ? 1.75
                                    : 1.55,
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                          ),
                        ],
                      KhatmCheckpoint(verse: (surah, ayah)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    if (open != true || !mounted) return;
    final target = await MushafCompanion.show(
      context,
      mushaf: _mushaf,
      verse: (surah, ayah),
      page: _selPage ?? _logicalPage,
    );
    if (!mounted || target == null) return;
    _readTarget(StudyTarget.fromCompanion(target, _through));
  }

  Future<void> _showTranslationModal() async {
    final requestedPage = _selPage ?? _logicalPage;
    final viewStartPage = _paging!.pagesFor(requestedPage).first;
    // Indexed mushafs show the exact ayahs on the current physical page;
    // unindexed editions fall back to the surah(s) that page belongs to.
    final bool hasContent;
    if (PageAyahIndex.supportsMushaf(_mushaf)) {
      hasContent = PageAyahIndex.hasPage(_mushaf, viewStartPage);
    } else {
      final surahs = surah_mapper.surahsFromLogicalPage(viewStartPage, _mushaf);
      hasContent = surahs.any((s) => s.surah > 0);
    }
    if (!hasContent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No translation for this page'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final target = await TranslationModal.show(
      context,
      logicalPage: viewStartPage,
      mushaf: _mushaf,
      // Landscape shows a two-page spread (this page + the next).
      pagesPerView: _singlePage ? 1 : 2,
      through: _through,
      bookmarkedAyahs: {
        for (final b in _bookmarks.where((b) => b.isAyah))
          '${b.surahNumber}:${b.ayah}',
      },
      onToggleAyahBookmark: _toggleAyahBookmark,
      focusSurah: _selPage == null ? null : _selSurah,
      focusAyah: _selPage == null ? null : _selAyah,
      focusPage: _selPage,
    );
    if (mounted && target != null) _readTarget(target);
  }

  void _showAudioModal() {
    // Pre-select the indexed current page's (or landscape spread's) dominant
    // surah and ayah range so playback defaults to "this page".
    if (PageAyahIndex.supportsMushaf(_mushaf)) {
      final pages = _paging!.pagesFor(_logicalPage);
      final segments = PageAyahIndex.segmentsForPages(pages, mushaf: _mushaf);
      if (segments.isNotEmpty) {
        // The surah occupying the most ayahs on the page best represents it.
        final dominant = segments.reduce(
          (a, b) => (b[2] - b[1]) > (a[2] - a[1]) ? b : a,
        );
        AudioModal.show(
          context,
          initialSurah: dominant[0],
          initialFromAyah: dominant[1],
          initialToAyah: dominant[2],
        );
        return;
      }
    }

    final surahs = surah_mapper.surahsFromLogicalPage(_logicalPage, _mushaf);
    final pageSurahs = surahs.where((s) => s.surah > 0).toList();
    final initialSurah = pageSurahs.isEmpty ? 1 : pageSurahs.first.surah;
    AudioModal.show(context, initialSurah: initialSurah);
  }

  // -------------------------
  // Build
  // -------------------------

  List<Widget> _readerActions(AppPalette palette) => [
    barIcon(
      icon: Icons.headphones_rounded,
      palette: palette,
      compact: !_bottomDock,
      onPressed: _showAudioModal,
    ),
    barIcon(
      icon: Icons.manage_search_rounded,
      palette: palette,
      compact: !_bottomDock,
      onPressed: _showTranslationModal,
    ),
    barIcon(
      icon: Icons.menu_book_outlined,
      palette: palette,
      compact: !_bottomDock,
      onPressed: () {
        final selected = _selPage;
        final here =
            selected != null && _paging!.visiblePages.contains(selected);
        SurahJuzNavigator.show(
          context: context,
          currentLogicalPage: here ? selected : _logicalPage,
          currentSurah: here
              ? _selSurah
              : PageAyahIndex.hasPage(_mushaf, _logicalPage)
              ? _surahHistory.current?.surah
              : null,
          currentAyah: here ? _selAyah : null,
          onJumpToLeaf: (surah, ayah, page) =>
              _readTarget(StudyTarget(surah, ayah, page: page)),
          onJumpToAyah: (surah, ayah) => _readTarget(StudyTarget(surah, ayah)),
          onJumpToSurah: (surah, page) =>
              _jumpToReadingPage(page, surah: surah),
          onJumpToPage: (page) {
            _jumpToReadingPage(page);
          },
          mushaf: _mushaf,
        );
      },
    ),
    barIcon(
      icon: Icons.bookmarks_rounded,
      palette: palette,
      compact: !_bottomDock,
      onPressed: () {
        final selected = _selPage;
        final useSelection =
            selected != null && _paging!.visiblePages.contains(selected);
        final page = useSelection ? selected : _logicalPage;
        BookmarksModal(
          bookmarks: _bookmarks,
          positions: _positions,
          page: Bookmark(pageNumber: page, mushaf: _mushaf),
          anchor: ReadingPosition.anchor(
            mushaf: _mushaf,
            page: page,
            surah: useSelection ? _selSurah : null,
            ayah: useSelection ? _selAyah : null,
          ),
          previousSurah: _surahHistory.previous,
          onJumpToPreviousSurah: (visit) =>
              _jumpToReadingPage(visit.page, surah: visit.surah),
          onChanged: _bookmarksChanged,
          onJumpToBookmark: (b) {
            _jumpToReadingPage(b.pageNumber, surah: b.surahNumber);
            if (b.isAyah) {
              _highlightAyah(b.pageNumber, b.surahNumber!, b.ayah!);
            }
          },
        ).show(context);
      },
    ),
    barIcon(
      icon: Icons.settings,
      palette: palette,
      compact: !_bottomDock,
      onPressed: _openSettings,
    ),
  ];

  Widget? _readerAudioControls(AppPalette palette) {
    final controller = _audio;
    final plan = controller.plan;
    if (plan == null || !controller.hasActivePlayback) {
      return null;
    }
    final ayah = controller.currentAyah;
    final surah = controller.currentSurah ?? plan.surah;
    final repeat = controller.currentRepeat;
    final actionSurah = _selPage == null ? surah : _selSurah;
    final actionAyah = _selPage == null ? ayah : _selAyah;
    final actionPage =
        _selPage ??
        (actionAyah == null
            ? null
            : PageAyahIndex.pageOfAyah(
                actionSurah,
                actionAyah,
                mushaf: _mushaf,
              ));
    final differentSelection =
        _selPage != null && (actionSurah != surah || actionAyah != ayah);
    final bookmarked = _bookmarks.any(
      (b) => b.isAyah && b.surahNumber == actionSurah && b.ayah == actionAyah,
    );
    return ReaderAudioControls(
      portrait: _bottomDock,
      palette: palette,
      title: differentSelection
          ? '$actionSurah:$actionAyah · Selected'
          : ayah == null
          ? controller.currentItem?.label ?? plan.surahInfo.name
          : '$surah:$ayah · ${quranSurahs[surah - 1].name}',
      reference: ayah == null ? '$surah' : '$surah:$ayah',
      subtitle:
          '${controller.statusLabel} · ${differentSelection ? 'Playing $surah:$ayah · ' : ''}${plan.reciter.name}${repeat == null ? '' : ' · $repeat/${plan.repeatLabel}'}',
      playing: controller.playing,
      paused: controller.paused,
      preparingLabel: controller.preparing && !controller.paused
          ? controller.statusLabel
          : null,
      onPrevious: controller.seekPrevious,
      onPlayPause: controller.togglePlayPause,
      onNext: controller.seekNext,
      onStop: controller.stop,
      onSettings: _showAudioModal,
      selection: actionAyah == null || actionPage == null
          ? null
          : ReaderAudioSelection(
              reference: '$actionSurah:$actionAyah',
              bookmarked: bookmarked,
              onBookmark: () => _toggleAyahBookmark(
                actionSurah,
                actionAyah,
                actionPage,
                !bookmarked,
              ),
              onTranslate: () => _showAyahTranslation(actionSurah, actionAyah),
              onPlaySelected: differentSelection
                  ? () => _playAyah(actionSurah, actionAyah)
                  : null,
            ),
    );
  }

  Widget _readerZoom(AppPalette palette) => ReaderZoom(
    portrait: _bottomDock,
    palette: palette,
    scale: _singlePage ? _pageScalePortrait : _pageScaleLandscape,
    minimum: _singlePage
        ? QuranPageView.minPageScalePortrait
        : QuranPageView.minPageScaleLandscape,
    onDecrease: _decreaseScale,
    onIncrease: _increaseScale,
    onScale: (scale) {
      _startHideScrollbarTimer();
      _adjustScale(
        scale - (_singlePage ? _pageScalePortrait : _pageScaleLandscape),
      );
    },
  );
}
