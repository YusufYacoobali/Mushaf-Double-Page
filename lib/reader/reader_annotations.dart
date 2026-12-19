part of 'reader_screen.dart';

mixin _ReaderAnnotations on State<MyPDFViewer> {
  late final _audio = widget.audioController ?? QuranAudioController.instance;
  String get _mushaf;
  bool get _ayahHighlightingEnabled;

  ReadingProgress? _dailyWelcome;
  bool _recordingProgress = false;
  Timer? _welcomeTimer;
  List<Bookmark> _bookmarks = [];
  List<ReadingPosition> _positions = [];
  // The ayah currently highlighted on the page (tap selection / bookmark resume).
  int? _selPage;
  int _selSurah = 0;
  int _selAyah = 0;
  String? _savedHighlightIdentity;

  Future<void> _loadBookmarks() async {
    final edition = _mushaf;
    final bookmarks = await StorageManager.getBookmarks(edition);
    final positions = await StorageManager.getReadingPositions();
    if (!mounted || edition != _mushaf) return;
    _bookmarks = bookmarks;
    _positions = positions;
  }

  void _bookmarksChanged(
    List<Bookmark> bookmarks,
    List<ReadingPosition> positions,
  ) {
    if (!mounted) return;
    setState(() {
      _bookmarks = bookmarks;
      _positions = positions;
    });
  }

  Future<void> _recordProgress() async {
    if (_recordingProgress) return;
    _recordingProgress = true;
    try {
      final welcome = await ReadingProgressStore.recordReadingActivity();
      if (!mounted || welcome == null) return;
      setState(() => _dailyWelcome = welcome);
      _welcomeTimer?.cancel();
      _welcomeTimer = Timer(const Duration(seconds: 9), () {
        if (mounted) setState(() => _dailyWelcome = null);
      });
    } finally {
      _recordingProgress = false;
    }
  }

  void _forgetAyahSelection() {
    _selPage = null;
    _persistHighlight();
  }

  void _persistHighlight() {
    SavedReaderHighlight? saved;
    if (_ayahHighlightingEnabled) {
      if (_selPage != null) {
        saved = SavedReaderHighlight(
          mushaf: _mushaf,
          page: _selPage!,
          surah: _selSurah,
          ayah: _selAyah,
        );
      }
      final audio = _audio;
      if (saved == null &&
          !audio.preparing &&
          audio.hasActivePlayback &&
          audio.currentSurah != null &&
          audio.currentAyah != null) {
        final page = PageAyahIndex.pageOfAyah(
          audio.currentSurah!,
          audio.currentAyah!,
          mushaf: _mushaf,
        );
        if (page != null) {
          saved = SavedReaderHighlight(
            mushaf: _mushaf,
            page: page,
            surah: audio.currentSurah!,
            ayah: audio.currentAyah!,
          );
        }
      }
    }
    if (_savedHighlightIdentity == saved?.identity) return;
    _savedHighlightIdentity = saved?.identity;
    unawaited(
      ReaderHighlightPreferences.save(saved).catchError((Object error) {
        debugPrint('[READER] Could not save highlighted ayah: $error');
      }),
    );
  }

  /// Playback highlighting is independent of the contextual tap selection.
  List<Rect> _highlightFor(int logicalPage) {
    final audio = _audio;
    // While paused, show the ayah the reader explicitly picked for study.
    final followAudio =
        audio.hasActivePlayback && (audio.playing || _selPage == null);
    if (followAudio && audio.currentAyah == null) return const [];
    if (_ayahHighlightingEnabled &&
        !audio.preparing &&
        followAudio &&
        audio.currentSurah != null &&
        audio.currentAyah != null) {
      final rects = AyahRectIndex.rectsFor(
        logicalPage,
        audio.currentSurah!,
        audio.currentAyah!,
        mushaf: _mushaf,
      );
      if (rects.isNotEmpty) return rects;
    }
    if (_ayahHighlightingEnabled &&
        _selPage != null &&
        AyahRectIndex.supportsMushaf(_mushaf)) {
      return AyahRectIndex.rectsFor(
        logicalPage,
        _selSurah,
        _selAyah,
        mushaf: _mushaf,
      );
    }
    return const [];
  }

  /// Add or remove a single-ayah bookmark (toggled from the translation view).
  Future<bool> _toggleAyahBookmark(
    int surah,
    int ayah,
    int page,
    bool add,
  ) async {
    final edition = _mushaf;
    final before = _bookmarks;
    final next = [...before];
    setState(() {
      if (add) {
        final bookmarkPage =
            PageAyahIndex.containsAyah(page, surah, ayah, mushaf: edition)
            ? page
            : PageAyahIndex.pageOfAyah(surah, ayah, mushaf: _mushaf) ?? page;
        final b = Bookmark(
          pageNumber: bookmarkPage,
          mushaf: _mushaf,
          surahNumber: surah,
          ayah: ayah,
        );
        if (!next.any(b.sameAs)) next.add(b);
      } else {
        next.removeWhere(
          (x) => x.isAyah && x.surahNumber == surah && x.ayah == ayah,
        );
      }
      _bookmarks = next;
    });
    try {
      await StorageManager.saveBookmarks(next, mushaf: edition);
      return true;
    } catch (_) {
      if (!mounted || !identical(_bookmarks, next)) return false;
      setState(() => _bookmarks = before);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not save bookmark changes. Please try again.'),
        ),
      );
      return false;
    }
  }

  void _restoreHighlight(
    SavedReaderHighlight? savedHighlight,
    int maxFilePage,
  ) {
    _savedHighlightIdentity = savedHighlight?.identity;
    if (_ayahHighlightingEnabled &&
        savedHighlight != null &&
        savedHighlight.page <= maxFilePage &&
        AyahRectIndex.rectsFor(
          savedHighlight.page,
          savedHighlight.surah,
          savedHighlight.ayah,
          mushaf: _mushaf,
        ).isNotEmpty) {
      _selPage = savedHighlight.page;
      _selSurah = savedHighlight.surah;
      _selAyah = savedHighlight.ayah;
      _savedHighlightIdentity = savedHighlight.identity;
    }
  }
}
