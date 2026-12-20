import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../app.dart';
import '../components/adaptive_quran_pages.dart';
import '../components/audio_modal.dart';
import '../components/glass.dart';
import '../components/bookmark_modal.dart';
import '../components/nav_bar_icon.dart';
import '../components/reader_audio_controls.dart';
import '../components/reader_dock.dart';
import '../components/reader_location.dart';
import '../components/reader_opening.dart';
import '../components/translation_modal.dart';
import '../logic/quran_audio_controller.dart';
import '../logic/storage_manager.dart';
import '../models/bookmark.dart';
import '../models/reading_position.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart';
import '../pages/mushaf_picker.dart';
import '../pages/page_view.dart';
import '../pages/settings.dart';
import '../pages/study_tools.dart';
import '../progress/daily_reading_card.dart';
import '../progress/journey_tracking.dart';
import '../progress/reading_progress_store.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/audio_page_follower.dart';
import '../utils/audio_preferences.dart';
import '../utils/audio_vertical_follower.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/cache.dart';
import '../utils/ios_device_idiom.dart';
import '../utils/ios_display_regions.dart';
import '../utils/navigator.dart';
import '../utils/page_ayah_index.dart';
import '../utils/reader_geometry_probe.dart';
import '../utils/reader_glass.dart';
import '../utils/reader_highlight_preferences.dart';
import '../utils/reader_layout.dart';
import '../utils/reader_paging.dart';
import '../utils/recent_surah_history.dart';
import '../utils/surah_mapper.dart' as surah_mapper;
import '../utils/surah_summary_manager.dart';
import '../utils/translation_manager.dart';
import '../utils/translation_preferences.dart';

part 'reader_annotations.dart';
part 'reader_overlays.dart';

class MyPDFViewer extends StatefulWidget {
  const MyPDFViewer({super.key, this.audioController});

  final QuranAudioController? audioController;

  @override
  State<MyPDFViewer> createState() => _MyPDFViewerState();
}

class _MyPDFViewerState extends State<MyPDFViewer>
    with WidgetsBindingObserver, _ReaderAnnotations {
  @override
  String _mushaf = 'indopak_tajweed';

  late Directory _docDir;
  ReaderPaging? _paging;

  bool _ready = false;
  bool _showingSaveError = false;
  int _pageRevision = 0;
  bool _isIPad = false;
  StreamSubscription<dynamic>? _displayRegionSubscription;
  bool _androidCoverDock = false;
  IosDisplayRegions _iosDisplayRegions = IosDisplayRegions.fromEvent(null);
  bool _singlePage = true;
  bool _bottomDock = true;
  @override
  bool _ayahHighlightingEnabled = true;
  bool _readerWhite = false;
  bool _controlsArrowOnly = false;
  bool _fitPortraitText = true;
  bool _audioWasActive = false;
  bool _audioFollowScheduled = false;
  final _audioPageFollower = AudioPageFollower();
  late final AudioVerticalFollower _audioVerticalFollower;
  final _readerDockKey = GlobalKey();
  final _readerDockGeometryKey = GlobalKey();
  bool get _readerVisible =>
      mounted &&
      _ready &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      (WidgetsBinding.instance.lifecycleState == null ||
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed);

  double _pageScalePortrait = StorageManager.defaultPageScale;
  double _pageScaleLandscape = StorageManager.defaultPageScale;

  /// 🔑 single source of truth
  int _logicalPage = 1;

  bool _isScrollbarVisible = true;
  bool _dockPinned = false;
  bool _selectionKeptOpenOnUnfold = false;
  Timer? _hideScrollbarTimer;

  late RecentSurahHistory _surahHistory;

  // -------------------------
  // Init
  // -------------------------

  @override
  void initState() {
    super.initState();
    _audioVerticalFollower = AudioVerticalFollower(
      canFollow: () => _readerVisible && _audio.audible,
      obstructions: () {
        if (!_isScrollbarVisible && !_dockPinned) return const [];
        final dock = _readerDockGeometryKey.currentContext?.findRenderObject();
        return dock is RenderBox && dock.hasSize && dock.attached
            ? [
                MatrixUtils.transformRect(
                  dock.getTransformTo(null),
                  Offset.zero & dock.size,
                ),
              ]
            : const [];
      },
    );
    // Android owns status-bar visibility in MainActivity, including app resume.
    if (!Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    WidgetsBinding.instance.addObserver(this);
    _audio.addListener(_audioChanged);
    _init();
  }

  Future<void> _init() async {
    // Resolve the native device family before exposing the reader, avoiding
    // a brief two-page iPad layout or a page-mode change after first paint.
    _isIPad = await IosDeviceIdiom.isIPad();
    if (defaultTargetPlatform == TargetPlatform.iOS && !_isIPad) {
      _displayRegionSubscription =
          const EventChannel(
            'mushaf_two_page/display_regions',
          ).receiveBroadcastStream().listen((event) {
            if (mounted) {
              setState(
                () => _iosDisplayRegions = IosDisplayRegions.fromEvent(event),
              );
            }
          }, onError: (Object _) {});
    }
    if (Platform.isAndroid) {
      _displayRegionSubscription =
          const EventChannel(
            'mushaf_two_page/folded_cover',
          ).receiveBroadcastStream().listen(
            (event) {
              if (mounted && _androidCoverDock != (event == true)) {
                setState(() => _androidCoverDock = event == true);
              }
            },
            onError: (Object _) {
              if (mounted && _androidCoverDock) {
                setState(() => _androidCoverDock = false);
              }
            },
          );
    }
    _docDir = await getApplicationDocumentsDirectory();
    _mushaf = await StorageManager.getMushaf();
    await Future.wait([
      ReaderGlass.load(),
      PageAyahIndex.ensureLoaded(_mushaf),
      AyahRectIndex.ensureLoaded(_mushaf),
    ]);
    _surahHistory = RecentSurahHistory(_mushaf);
    await _surahHistory.load();
    await _loadBookmarks();

    _readerWhite = await StorageManager.getReaderWhiteBackground();
    _fitPortraitText = await StorageManager.getFitPortraitText();
    _controlsArrowOnly = await StorageManager.getControlsArrowOnly();
    _isScrollbarVisible = !_controlsArrowOnly;
    _pageScalePortrait = await StorageManager.getPageScalePortrait();
    _pageScaleLandscape = await StorageManager.getPageScaleLandscape();
    _ayahHighlightingEnabled =
        await StorageManager.getAyahHighlightingEnabled();

    _logicalPage = await StorageManager.getCurrentPage();

    if (!mounted) return;
    _paging = ReaderPaging.forEdition(_edition, _logicalPage)
      ..configure(ReaderPageMode.single);

    if (_isScrollbarVisible) _startHideScrollbarTimer();
    _recordSurahVisit();
    final savedHighlight = await ReaderHighlightPreferences.load(_mushaf);
    if (!mounted) return;
    _restoreHighlight(savedHighlight, maxFilePage);
    setState(() => _ready = true);
    // Optional reading tools must not delay the first page.
    unawaited(
      SurahSummaryManager.load().catchError((Object error) {
        debugPrint('Could not preload surah summaries: $error');
      }),
    );
    _audioChanged();
    _persistHighlight();
    _recordProgress();
  }

  @override
  void dispose() {
    _welcomeTimer?.cancel();
    _displayRegionSubscription?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _audio.removeListener(_audioChanged);
    _audioVerticalFollower.dispose();
    _hideScrollbarTimer?.cancel();
    _paging?.dispose();
    if (!Platform.isAndroid) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _audioVerticalFollower.invalidate();
    if (state == AppLifecycleState.resumed && _ready) _recordProgress();
    if (state != AppLifecycleState.resumed && _ready) _persistHighlight();
  }

  void _recordSurahVisit({int? surah}) {
    if (_surahHistory.visit(
      _firstVisiblePage,
      pagesPerView: _singlePage ? 1 : 2,
      surah: surah,
    )) {
      unawaited(_surahHistory.save());
    }
  }

  void _jumpToReadingPage(int page, {int? surah}) {
    _audioVerticalFollower.invalidate();
    final logical = page.clamp(_edition.firstPage, maxFilePage);
    _forgetAyahSelection();
    // A direct jump commits synchronously, including bookmark highlight resume.
    unawaited(_paging!.goTo(logical));
    _didCommitPage(logical, surah: surah);
  }

  void _didCommitPage(int page, {int? surah, bool recordActivity = true}) {
    if (!mounted) return;
    setState(() {
      _logicalPage = page;
      if (_selPage != null && !_paging!.visiblePages.contains(_selPage)) {
        // A continuation on the next leaf is still the selected ayah.
        final continuation = _paging!.visiblePages
            .where(
              (p) => AyahRectIndex.rectsFor(
                p,
                _selSurah,
                _selAyah,
                mushaf: _mushaf,
              ).isNotEmpty,
            )
            .firstOrNull;
        if (continuation == null) {
          _forgetAyahSelection();
          if (_isScrollbarVisible && !_audioWasActive) {
            _startHideScrollbarTimer();
          }
        } else {
          _selPage = continuation;
          _persistHighlight();
        }
      }
      _recordSurahVisit(surah: surah);
    });
    _saveReaderPreference(
      StorageManager.saveCurrentPage(
        page,
        maxPage: maxFilePage,
        mushaf: _mushaf,
      ),
      'Could not save your reading position.',
    );
    if (recordActivity) unawaited(_recordProgress());
  }

  // Keep page turns and zoom responsive. Repeated taps must not queue warnings.
  Future<void> _saveReaderPreference(Future<void> write, String message) async {
    try {
      await write;
    } catch (_) {
      if (!mounted || !_readerVisible || _showingSaveError) return;
      _showingSaveError = true;
      await ScaffoldMessenger.of(context)
          .showSnackBar(
            SnackBar(
              content: Text(message),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 3),
            ),
          )
          .closed;
      _showingSaveError = false;
    }
  }

  void _increaseScale() => _adjustScale(0.05);
  void _decreaseScale() => _adjustScale(-0.05);

  void _adjustScale(double delta) {
    _audioVerticalFollower.invalidate();
    setState(() {
      if (_singlePage) {
        _pageScalePortrait = (_pageScalePortrait + delta).clamp(
          QuranPageView.minPageScalePortrait,
          QuranPageView.maxPageScalePortrait,
        );
      } else {
        _pageScaleLandscape = (_pageScaleLandscape + delta).clamp(
          QuranPageView.minPageScaleLandscape,
          QuranPageView.maxPageScaleLandscape,
        );
      }
    });
    _saveReaderPreference(
      _singlePage
          ? StorageManager.savePageScalePortrait(_pageScalePortrait)
          : StorageManager.savePageScaleLandscape(_pageScaleLandscape),
      'Could not save your zoom.',
    );
  }

  MushafEdition get _edition => MushafEdition.of(_mushaf);
  int get maxFilePage => _edition.lastPage;

  int get _firstVisiblePage => _paging!.pagesFor(_logicalPage).first;

  String imagePath(int logicalPage) {
    final filePage = logicalPage.clamp(_edition.firstPage, maxFilePage);
    return '${_docDir.path}/$_mushaf/$filePage.webp';
  }

  // -------------------------
  // UI helpers
  // -------------------------

  void _startHideScrollbarTimer() {
    _hideScrollbarTimer?.cancel();
    if (_dockPinned) return;
    _hideScrollbarTimer = Timer(const Duration(seconds: 10), () {
      // An explicitly hidden dock stays hidden, but the timer must not remove
      // the playback controls while a recitation is running.
      if (_audio.playing) return;
      if (mounted) setState(() => _isScrollbarVisible = false);
    });
  }

  void _onScreenTap() {
    // Clear the selection independently of whether taps can reveal controls.
    if (_selPage != null) {
      setState(_forgetAyahSelection);
      if (!_dockPinned && _isScrollbarVisible && !_audioWasActive) {
        _startHideScrollbarTimer();
      }
      return;
    }

    if (_controlsArrowOnly || _dockPinned) return;

    setState(() {
      _isScrollbarVisible = !_isScrollbarVisible;
    });

    if (_isScrollbarVisible) {
      _startHideScrollbarTimer();
    } else {
      _hideScrollbarTimer?.cancel();
    }
  }

  void _audioChanged() {
    if (mounted && _ready) {
      final audio = _audio;
      if (audio.hasActivePlayback) {
        _hideScrollbarTimer?.cancel();
        if (!_audioWasActive && !_controlsArrowOnly) {
          _isScrollbarVisible = true;
        }
      } else if (_audioWasActive && _isScrollbarVisible && _selPage == null) {
        _startHideScrollbarTimer();
      }
      _audioWasActive = audio.hasActivePlayback;
      _persistHighlight();
      setState(() {});
      _scheduleAudioPageFollow();
    }
  }

  void _scheduleAudioPageFollow() {
    if (_audioFollowScheduled) return;
    _audioFollowScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _audioFollowScheduled = false;
      final paging = _paging;
      if (!mounted || !_ready || paging == null) return;
      _audioPageFollower.followReader(
        audio: _audio,
        paging: paging,
        vertical: _audioVerticalFollower,
        visible: _readerVisible,
        animate: !AppMotion.reduced(context),
        mushaf: _mushaf,
        onCommit: (page, changedSpread) =>
            _didCommitPage(page, recordActivity: changedSpread),
      );
    });
  }

  @override
  void _forgetAyahSelection() {
    super._forgetAyahSelection();
    if (_selectionKeptOpenOnUnfold) {
      _selectionKeptOpenOnUnfold = false;
      if (_isScrollbarVisible && !_audioWasActive) _startHideScrollbarTimer();
    }
  }

  void _highlightAyah(int page, int surah, int ayah) {
    if (!_ayahHighlightingEnabled) return;
    _selectionKeptOpenOnUnfold = false;
    if (!_controlsArrowOnly) _hideScrollbarTimer?.cancel();
    setState(() {
      _selPage = page;
      _selSurah = surah;
      _selAyah = ayah;
      if (!_controlsArrowOnly) _isScrollbarVisible = true;
    });
    _persistHighlight();
  }

  /// A tap on either page layout selects the ayah under the finger; a tap away
  /// from Quran text clears the selection or toggles the reader toolbar.
  void _onPageTap(int page, double nx, double ny) {
    if (_ayahHighlightingEnabled && AyahRectIndex.supportsMushaf(_mushaf)) {
      final hit = AyahRectIndex.hitTest(page, nx, ny, mushaf: _mushaf);
      if (hit != null) {
        if (_selPage != null &&
            _selSurah == hit.surah &&
            _selAyah == hit.ayah) {
          _hideScrollbarTimer?.cancel();
          setState(() {
            _forgetAyahSelection();
            if (!_dockPinned) _isScrollbarVisible = false;
          });
          return;
        }
        _highlightAyah(page, hit.surah, hit.ayah);
        return;
      }
    }
    _onScreenTap();
  }

  void _readTarget(StudyTarget target) {
    final leaf = target.page;
    final page =
        leaf != null &&
            PageAyahIndex.containsAyah(
              leaf,
              target.surah,
              target.ayah,
              mushaf: _mushaf,
            )
        ? leaf
        : PageAyahIndex.pageOfAyah(target.surah, target.ayah, mushaf: _mushaf);
    if (page == null) return;
    _jumpToReadingPage(page, surah: target.surah);
    _highlightAyah(page, target.surah, target.ayah);
  }

  Future<void> _openSettings() async {
    final target = await Navigator.push<Object?>(
      context,
      MaterialPageRoute(
        builder: (settingsContext) => Settings(
          readerMushaf: _mushaf,
          readerPage: _logicalPage,
          onStudyTools: () async {
            await MyApp.of(settingsContext)?.reloadTheme();
            final edition = await StorageManager.getMushaf();
            await PageAyahIndex.ensureLoaded(edition);
            if (!settingsContext.mounted ||
                ModalRoute.isCurrentOf(settingsContext) != true) {
              return;
            }
            final result = await StudyTools.show(
              settingsContext,
              mushaf: edition,
            );
            if (result != null && settingsContext.mounted) {
              Navigator.pop(settingsContext, result);
            }
          },
        ),
      ),
    );

    if (!mounted) return;

    await MyApp.of(context)?.reloadTheme();

    _readerWhite = await StorageManager.getReaderWhiteBackground();
    _fitPortraitText = await StorageManager.getFitPortraitText();
    final ayahHighlighting = await StorageManager.getAyahHighlightingEnabled();
    final arrowOnly = await StorageManager.getControlsArrowOnly();
    if (!mounted) return;
    setState(() {
      if (arrowOnly && !_controlsArrowOnly) {
        _isScrollbarVisible = false;
        _hideScrollbarTimer?.cancel();
      }
      _controlsArrowOnly = arrowOnly;
      _ayahHighlightingEnabled = ayahHighlighting;
      if (!ayahHighlighting) {
        _forgetAyahSelection();
      }
    });

    await _refreshEdition();
    if (mounted && target is StudyTarget) _readTarget(target);
  }

  Future<void> _repairPage() async {
    if (!_readerVisible) return;
    final choice = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/mushafs'),
        builder: (_) => MushafPicker(
          selected: _mushaf,
          readerMushaf: _mushaf,
          readerPage: _logicalPage,
          repairEdition: _edition,
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == _mushaf) {
      // A repaired file has the same path, but its failed image stream must
      // be discarded, including both offstage neighbours.
      setState(() => _pageRevision++);
    } else {
      await _refreshEdition();
    }
  }

  Future<void> _refreshEdition() async {
    final mushaf = await StorageManager.getMushaf();
    if (!mounted) return;
    if (mushaf != _mushaf) {
      _audioVerticalFollower.invalidate();
      await PageAyahIndex.ensureLoaded(mushaf);
      await AyahRectIndex.ensureLoaded(mushaf);
      final page = await StorageManager.getCurrentPage();
      final bookmarks = await StorageManager.getBookmarks(mushaf);
      final samePage = MushafEdition.sameMadaniPage(_mushaf, mushaf, page);
      final highlight = samePage
          ? await ReaderHighlightPreferences.load(mushaf)
          : null;
      if (!mounted) return;
      setState(() {
        _mushaf = mushaf;
        _bookmarks = bookmarks;
        _logicalPage = page;
        _paging!.switchEdition(_edition, page);
        if (samePage) {
          _selPage = null;
          _restoreHighlight(highlight, maxFilePage);
        } else {
          _forgetAyahSelection();
        }
      });
      _scheduleAudioPageFollow();
      _surahHistory = RecentSurahHistory(_mushaf);
      await _surahHistory.load();
      if (!mounted) return;
      _recordSurahVisit();
    }

    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready) {
      return const ReaderOpening();
    }

    final darkMode = MyApp.of(context)?.darkMode ?? false;
    final palette = AppPalette.of(context);

    return Scaffold(
      backgroundColor: _readerWhite ? Colors.white : Colors.black,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final display = View.of(context).display;
          final layout = ReaderLayout.resolve(
            size: constraints.biggest,
            displaySize: display.size / display.devicePixelRatio,
            padding: MediaQuery.paddingOf(context),
            displayFeatures: [
              ...MediaQuery.displayFeaturesOf(context),
              if (!_isIPad) ..._iosDisplayRegions.forSize(constraints.biggest),
            ],
            pageAspectRatio: QuranPageView.aspectRatioForMushaf(_mushaf),
            preserveLegacyIPadPortrait: _isIPad,
            foldedCover: !_isIPad && _iosDisplayRegions.closed,
            androidCoverDock: _androidCoverDock,
            nativeCoverStrip: _iosDisplayRegions.matches(constraints.biggest)
                ? _iosDisplayRegions.coverStrip
                : null,
            coverObstructions: _iosDisplayRegions.coverObstructions,
            iosPhoneWidePortrait:
                Theme.of(context).platform == TargetPlatform.iOS && !_isIPad,
          );
          final pinned = layout.foldedDockRegion != null;
          if (_dockPinned != pinned) {
            _dockPinned = pinned;
            _selectionKeptOpenOnUnfold = !pinned && _selPage != null;
            if (pinned) {
              _hideScrollbarTimer?.cancel();
            } else if (_isScrollbarVisible &&
                _selPage == null &&
                !_audioWasActive) {
              _startHideScrollbarTimer();
            }
          }
          _paging!.configure(layout.pageMode);
          _singlePage = layout.singlePage;
          _bottomDock = layout.bottomDock;
          _logicalPage = _paging!.focusedPage;
          final audioControls = _readerAudioControls(palette);
          final overlay = layout.controlsRegion;
          return ReaderActivity(
            layoutIdentity: layout.pageMode,
            pages: [
              for (final p in _paging!.visiblePages)
                if (PageAyahIndex.surahsOnPage(p, mushaf: _mushaf).isNotEmpty)
                  '$_mushaf:$p',
            ],
            child: ReaderGeometryProbe(
              layout: layout,
              zoom: layout.singlePage
                  ? _pageScalePortrait
                  : _pageScaleLandscape,
              focusedPage: _paging!.focusedPage,
              visiblePages: _paging!.visiblePages,
              edition: _mushaf,
              navigationKey: _readerDockGeometryKey,
              native: _iosDisplayRegions,
              isIPad: _isIPad,
              settled: () => _paging!.settled,
              child: Stack(
                children: [
                  if (_isScrollbarVisible && _dailyWelcome == null)
                    ReaderLocation(
                      layout: layout,
                      scale: _pageScalePortrait,
                      edition: _edition,
                      page: _logicalPage,
                      onWhite: _readerWhite,
                      selected: _selPage == _logicalPage
                          ? (_selSurah, _selAyah)
                          : null,
                    ),
                  NotificationListener<PageRepairRequested>(
                    onNotification: (_) {
                      unawaited(_repairPage());
                      return true;
                    },
                    child: AdaptiveQuranPages(
                      key: ValueKey(_pageRevision),
                      verticalFollower: _audioVerticalFollower,
                      mushaf: _mushaf,
                      paging: _paging!,
                      layout: layout,
                      singleScale: _pageScalePortrait,
                      fitPortraitText: _fitPortraitText,
                      spreadScale: _pageScaleLandscape,
                      imagePath: imagePath,
                      isDarkMode: darkMode,
                      aspectRatio: QuranPageView.aspectRatioForMushaf(_mushaf),
                      highlightFor: _highlightFor,
                      highlightColor: palette.accent.withValues(alpha: .26),
                      onTap: _onPageTap,
                      onBackgroundTap: _onScreenTap,
                      onFocus: (page) => _didCommitPage(
                        page,
                        surah: PageAyahIndex.surahsOnPage(
                          page,
                          mushaf: _mushaf,
                        ).firstOrNull,
                        recordActivity: false,
                      ),
                      onPageChanged: _didCommitPage,
                    ),
                  ),
                  Positioned.fromRect(
                    rect: overlay.deflate(16),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 480,
                          maxHeight: overlay.height * .5,
                        ),
                        child: MotionSwitcher(
                          alignment: Alignment.topCenter,
                          offset: const Offset(0, -.12),
                          child: _dailyWelcome == null
                              ? const SizedBox.shrink(
                                  key: ValueKey('no-welcome'),
                                )
                              : DailyReadingCard(
                                  key: const ValueKey('daily-welcome'),
                                  streak: _dailyWelcome!.streak,
                                  compact: true,
                                  onClose: () =>
                                      setState(() => _dailyWelcome = null),
                                ),
                        ),
                      ),
                    ),
                  ),
                  ReaderDockOverlay(
                    layout: layout,
                    cameraOnLeft: _iosDisplayRegions.cameraOnLeftFor(
                      constraints.biggest,
                    ),
                    child: ReaderDock(
                      key: _readerDockKey,
                      geometryKey: _readerDockGeometryKey,
                      contextControls:
                          audioControls ??
                          (_selPage == null
                              ? null
                              : _buildAyahContextRow(palette)),
                      placement: layout.dockPlacement,
                      expanded: pinned || _isScrollbarVisible,
                      pinned: pinned,
                      onToggle: () {
                        setState(
                          () => _isScrollbarVisible = !_isScrollbarVisible,
                        );
                        if (_isScrollbarVisible) _startHideScrollbarTimer();
                      },
                      palette: palette,
                      zoom: _readerZoom(palette),
                      actions: _readerActions(palette),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
