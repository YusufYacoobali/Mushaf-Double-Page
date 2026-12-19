import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../pages/study_tools.dart';
import '../parallels/parallel_index.dart';
import '../parallels/verse_parallels.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/go_to.dart';
import '../utils/juz_quarters.dart';
import '../utils/page_ayah_index.dart';
import '../utils/preference_write.dart';
import '../utils/surah_mapper.dart';
import '../utils/tafseer_manager.dart';
import '../utils/translation_manager.dart';
import '../utils/translation_preferences.dart';
import 'adaptive_surface.dart';
import 'glass.dart';
import 'navigation_list_view.dart';
import 'translation/surah_summary_sheet.dart';
import 'translation/translation_ayah_row.dart';
import 'translation/translation_content.dart';
import 'translation/translation_settings_sheet.dart';

typedef SaveAyahBookmark =
    Future<bool> Function(int surah, int ayah, int page, bool add);

class TranslationModal extends StatefulWidget {
  static const _textLocationKey = 'text_reader_location_v2';
  final bool textOnly;
  final VerseReference? through;
  final int logicalPage;
  final String mushaf;

  /// Physical pages shown together in the reader (2 in landscape spreads, else
  /// 1). The modal aggregates translation for the whole view.
  final int pagesPerView;

  /// Currently bookmarked ayahs as `'surah:ayah'` keys, and a callback to
  /// toggle one (add == true to add, false to remove).
  final Set<String> bookmarkedAyahs;
  final SaveAyahBookmark? onToggleAyahBookmark;

  /// Optional ayah opened from a reader-page selection. Its card is emphasised
  /// and scrolled into view once the page data has loaded.
  final int? focusSurah;
  final int? focusAyah;
  // In a spread a single ayah can be visible on both leaves.
  final int? focusPage;

  const TranslationModal({
    super.key,
    required this.logicalPage,
    required this.mushaf,
    this.pagesPerView = 1,
    this.textOnly = false,
    this.through,
    this.bookmarkedAyahs = const {},
    this.onToggleAyahBookmark,
    this.focusSurah,
    this.focusAyah,
    this.focusPage,
  }) : assert(
         (focusSurah == null) == (focusAyah == null),
         'focusSurah and focusAyah must be supplied together',
       );

  /// The text reader uses only bundled assets. Scans, first-launch state,
  /// saved positions and edition preferences remain untouched.
  static Future<void> readWithoutDownload(BuildContext context) async {
    final edition = MushafEdition.of(MushafEdition.replacementId);
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.get('text_reader_page_v1');
    var page = saved is int
        ? saved.clamp(edition.firstAyahPage, edition.lastAyahPage)
        : edition.firstAyahPage;
    int? surah, ayah;
    // Keep a single atomic position. A page may contain several surahs.
    final location = prefs.get(_textLocationKey);
    if (location is String) {
      final fields = location.split(':').map(int.tryParse).toList();
      if (fields.firstOrNull case final int candidate
          when candidate >= edition.firstAyahPage &&
              candidate <= edition.lastAyahPage) {
        page = candidate;
        if (fields case [_, final int s, final int a]
            when s > 0 &&
                s <= quranAyahCounts.length &&
                a > 0 &&
                a <= quranAyahCounts[s - 1]) {
          surah = s;
          ayah = a;
        }
      }
    }
    if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/text-reader'),
        // Reader messages must not cover the welcome screen after Back.
        builder: (_) => ScaffoldMessenger(
          child: TranslationModal(
            logicalPage: page,
            mushaf: edition.id,
            textOnly: true,
            focusSurah: surah,
            focusAyah: ayah,
          ),
        ),
      ),
    );
  }

  static Future<StudyTarget?> show(
    BuildContext context, {
    required int logicalPage,
    required String mushaf,
    int pagesPerView = 1,
    VerseReference? through,
    Set<String> bookmarkedAyahs = const {},
    SaveAyahBookmark? onToggleAyahBookmark,
    int? focusSurah,
    int? focusAyah,
    int? focusPage,
  }) {
    return Navigator.push<StudyTarget>(
      context,
      MaterialPageRoute(
        builder: (_) => TranslationModal(
          logicalPage: logicalPage,
          mushaf: mushaf,
          pagesPerView: pagesPerView,
          through: through,
          bookmarkedAyahs: bookmarkedAyahs,
          onToggleAyahBookmark: onToggleAyahBookmark,
          focusSurah: focusSurah,
          focusAyah: focusAyah,
          focusPage: focusPage,
        ),
      ),
    );
  }

  @override
  State<TranslationModal> createState() => _TranslationModalState();
}

class _TranslationModalState extends State<TranslationModal> {
  TranslationPreferencesData _preferences = const TranslationPreferencesData(
    translations: ['Saheeh International'],
    tafseers: ['Tafseer Ibn Kathir'],
    showArabic: true,
    fontSize: 'Medium',
    arabicScript: 'uthmani',
  );
  bool _loading = true;
  List<TranslationEntry> _items = [];
  final Set<int> _collapsedSurahs = {};
  final Set<String> _collapsedTrans = {};
  final Set<String> _collapsedTafseers = {};
  final Set<String> _bookmarkedAyahs = {}; // 'surah:ayah' keys
  bool _savingBookmark = false;
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _rows = <TranslationAyah, GlobalKey>{};
  VerseReference? _displayAnchor;
  late int? _focusSurah = widget.focusSurah;
  late int? _focusAyah = widget.focusAyah;
  late int? _focusPage = widget.focusPage;
  late VerseReference? _through = widget.through;
  final _seenTafseers = <String>{};
  ParallelIndex? _parallels;
  bool _failed = false;
  int _loadNumber = 0;
  final _translationsSeen = <String>{};

  // Page mode (Indo-Pak): show exactly the ayahs printed on the current view.
  // The view is one page in portrait, or a two-page spread in landscape, with
  // [_logicalPage] as its first (lowest-numbered) page.
  late bool _pageMode;
  late String _mushaf;
  late int _logicalPage;
  late int _pagesPerView;

  // Surah mode (fallback for mushafs without a layout map): paginate one surah.
  int _currentPage = 0;
  static const int _pageSize = 20;
  late SurahRange _activeSurah;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  List<TranslationAyah> get _allAyahs =>
      _items.whereType<TranslationAyah>().toList();

  int get _totalPages => (_allAyahs.length / _pageSize).ceil().clamp(1, 99999);

  /// The list rendered by the builder (headers + ayahs), honouring collapsed
  /// surahs. In page mode `_items` already holds just the current page.
  List<TranslationEntry> get _visibleItems {
    if (_pageMode) {
      return [
        for (final item in _items)
          if (item is! TranslationAyah ||
              !_collapsedSurahs.contains(item.surah))
            item,
      ];
    }
    final ayahs = _allAyahs;
    final start = _currentPage * _pageSize;
    if (start >= ayahs.length) return [];
    return [
      TranslationHeader(_activeSurah),
      if (!_collapsedSurahs.contains(_activeSurah.surah))
        ...ayahs.skip(start).take(_pageSize),
    ];
  }

  @override
  void initState() {
    super.initState();
    _mushaf = widget.mushaf;
    _logicalPage = widget.logicalPage;
    _pagesPerView = widget.pagesPerView;
    _bookmarkedAyahs.addAll(widget.bookmarkedAyahs);
    _pageMode = PageAyahIndex.supportsMushaf(_mushaf);
    final ranges = getSurahRanges(_mushaf);
    final surahs = _pageMode
        ? [
            for (final surah in PageAyahIndex.surahsOnPage(
              _logicalPage,
              mushaf: _mushaf,
            ))
              ranges.firstWhere((range) => range.surah == surah),
          ]
        : surahsFromLogicalPage(_logicalPage, _mushaf);
    _activeSurah = surahs.isNotEmpty
        ? surahs.first
        : ranges.firstWhere((r) => r.surah >= 1, orElse: () => ranges.first);
    _initFromPrefs();
    ParallelIndex.load()
        .then((index) {
          if (mounted) setState(() => _parallels = index);
        })
        .catchError((Object error) {
          debugPrint('Comparison index unavailable: $error');
        });
  }

  Future<void> _initFromPrefs() async {
    try {
      final preferences = await TranslationPreferences.load();
      final translations = preferences.translations
          .where(TranslationManager.sources.containsKey)
          .toList();
      if (translations.isEmpty) translations.add('Saheeh International');
      final tafseers = preferences.tafseers
          .where(TafseerManager.sources.containsKey)
          .toList();

      _preferences = TranslationPreferencesData(
        translations: translations,
        tafseers: tafseers,
        showArabic: preferences.showArabic,
        fontSize:
            const ['Small', 'Medium', 'Large'].contains(preferences.fontSize)
            ? preferences.fontSize
            : 'Medium',
        arabicScript: preferences.arabicScript,
      );
      await PageAyahIndex.ensureLoaded(_mushaf);
      if (!mounted) return;
      _pageMode = PageAyahIndex.supportsMushaf(_mushaf);
      await _load();
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _load({int? restorePage, VerseReference? anchor}) async {
    if (!mounted) return;
    final number = ++_loadNumber;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final loader = TranslationContentLoader(_preferences);
      final items = _pageMode
          ? await loader.loadPage(_mushaf, _viewPages)
          : await loader.loadSurah(_activeSurah);
      if (!mounted || number != _loadNumber) return;
      // Long commentaries stay one tap away. Respect each manual expansion.
      for (final verse in items.whereType<TranslationAyah>()) {
        for (final source in verse.tafseers.keys) {
          final key = '${verse.surah}:${verse.ayah}:$source';
          if (_seenTafseers.add(key)) _collapsedTafseers.add(key);
        }
      }
      setState(() {
        _rows.clear();
        _displayAnchor = anchor;
        _items = items;
        _loading = false;
        if (!_pageMode) {
          _currentPage = restorePage != null
              ? restorePage.clamp(0, (_allAyahs.length / _pageSize).ceil() - 1)
              : 0;
        }
      });
      if (_anchorIndex < 0) _scrollToTop();
      // A display-only reload can hide the pinned surah. It must never
      // overwrite the saved location with the first expanded surah.
      if (widget.textOnly && restorePage == null) _rememberTextPage().ignore();
    } catch (_) {
      if (!mounted || number != _loadNumber) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<bool> _rememberTextPage() async {
    final first = _visibleItems.whereType<TranslationAyah>().firstOrNull;
    if (first == null) return false;
    final page = _pageMode
        ? _logicalPage
        : PageAyahIndex.pageOfAyah(first.surah, first.ayah, mushaf: _mushaf);
    if (page == null) return false;
    final location = _focusedItemIndex >= 0
        ? '$page:$_focusSurah:$_focusAyah'
        : '$page';
    try {
      final prefs = await SharedPreferences.getInstance();
      return await writePreference(
        prefs,
        () => prefs.setString(TranslationModal._textLocationKey, location),
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _resumeHere(TranslationAyah verse) async {
    setState(() {
      _displayAnchor = null;
      _focusPage = _logicalPage;
      _focusSurah = verse.surah;
      _focusAyah = verse.ayah;
      _through = _endFor(verse);
    });
    final saved = await _rememberTextPage();
    if (!mounted || _focusSurah != verse.surah || _focusAyah != verse.ayah) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            saved
                ? 'Reading position saved at ${verse.reference}'
                : 'Couldn’t save your place. Tap the pin to try again.',
          ),
        ),
      );
  }

  void _read(StudyTarget target) {
    if (!widget.textOnly) {
      Navigator.pop<StudyTarget>(context, target);
      return;
    }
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
    _through = target.through;
    _focusSurah = target.surah;
    _focusAyah = target.ayah;
    _focusPage = page;
    _logicalPage = page;
    _pageMode = true;
    _collapsedSurahs.clear();
    _load();
  }

  // Returning from a translation to the same reading keeps its end marker.
  VerseReference? _endFor(TranslationAyah verse) {
    final end = _through;
    if (end == null ||
        verse.surah > end.$1 ||
        (verse.surah == end.$1 && verse.ayah > end.$2)) {
      return null;
    }
    return end;
  }

  // Sample on demand. No scroll listener, no changing the saved position
  // when browsing. Skip slivers of the preceding ayah left above the text.
  TranslationAyah? get _readingAyah {
    TranslationAyah? nearest;
    double? distance;
    for (final entry in _rows.entries) {
      final box = entry.value.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) continue;
      final height = viewport.paintBounds.height;
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      final bottom = top + box.size.height;
      if (bottom <= 0 || top >= height) continue;
      final line = height * .2;
      final gap = (line - line.clamp(top, bottom)).abs();
      if (distance == null || gap < distance) {
        distance = gap;
        nearest = entry.key;
      }
    }
    if (nearest != null) return nearest;
    final index = _anchorIndex;
    return index >= 0
        ? _visibleItems[index] as TranslationAyah
        : _visibleItems.whereType<TranslationAyah>().firstOrNull;
  }

  int? _pageFor(int surah, int ayah) {
    if (_pageMode) {
      final leaf = _focusPage;
      if (leaf != null &&
          surah == _focusSurah &&
          ayah == _focusAyah &&
          _viewPages.contains(leaf) &&
          PageAyahIndex.containsAyah(leaf, surah, ayah, mushaf: _mushaf)) {
        return leaf;
      }
      for (final page in _viewPages) {
        if (PageAyahIndex.containsAyah(page, surah, ayah, mushaf: _mushaf)) {
          return page;
        }
      }
    }
    return PageAyahIndex.pageOfAyah(surah, ayah, mushaf: _mushaf);
  }

  Future<void> _tools() async {
    final first = _readingAyah;
    final surah = first?.surah ?? _headerSurah.surah;
    final ayah = first?.ayah ?? 1;
    final page = _pageFor(surah, ayah);
    final target = await Navigator.push<StudyTarget>(
      context,
      MaterialPageRoute(
        builder: (_) => StudyTools(
          mushaf: _mushaf,
          scanPage: widget.textOnly ? null : page,
          through: first == null ? null : _endFor(first),
          surah: surah,
          ayah: ayah,
        ),
      ),
    );
    if (mounted && target != null) _read(target);
  }

  Future<void> _compare(TranslationAyah ayah) async {
    final target = await Navigator.push<(int, int)>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            VerseParallels(start: (ayah.surah, ayah.ayah), mushaf: _mushaf),
      ),
    );
    if (mounted && target != null) {
      _read(
        StudyTarget(target.$1, target.$2, page: _pageFor(target.$1, target.$2)),
      );
    }
  }

  /// Logical pages making up the current view (1 in portrait, up to 2 in a
  /// landscape spread), dropping any with no ayahs (e.g. a trailing cover page).
  List<int> get _viewPages {
    final pages = <int>[];
    for (var i = 0; i < _pagesPerView; i++) {
      final p = _logicalPage + i;
      if (PageAyahIndex.segmentsForPage(p, mushaf: _mushaf).isNotEmpty) {
        pages.add(p);
      }
    }
    return pages.isEmpty ? [_logicalPage] : pages;
  }

  /// Segments across the whole view, merged per surah so an ayah straddling a
  /// page break appears once.
  List<List<int>> _viewSegments() =>
      PageAyahIndex.segmentsForPages(_viewPages, mushaf: _mushaf);

  SurahRange _rangeForSurah(int surah) {
    final ranges = getSurahRanges(_mushaf);
    return ranges.firstWhere(
      (r) => r.surah == surah,
      orElse: () => ranges.first,
    );
  }

  /// Use the focused surah when several share a page.
  SurahRange get _headerSurah {
    if (_focusSurah != null && _focusedItemIndex >= 0) {
      return _rangeForSurah(_focusSurah!);
    }
    if (_pageMode) {
      final segs = _viewSegments();
      if (segs.isNotEmpty) return _rangeForSurah(segs.first[0]);
    }
    return _activeSurah;
  }

  void _showSummary(SurahRange surah) {
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.style(context),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          SurahSummarySheet(surah: surah, fontSize: _preferences.fontSize),
    );
  }

  void _showSettings() {
    final current = _readingAyah;
    final atStart =
        !_scrollController.hasClients ||
        (_scrollController.offset == 0 && _displayAnchor == null);
    showModalBottomSheet(
      sheetAnimationStyle: AppMotion.style(context),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => TranslationSettingsSheet(
        initial: _preferences,
        onApply: (value) async {
          if (!mounted) return;
          final page = _currentPage;
          setState(() => _preferences = value);
          _load(
            restorePage: page,
            anchor: atStart || current == null
                ? null
                : (current.surah, current.ayah),
          );
          if (!await TranslationPreferences.save(value) && mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Settings applied here. Couldn’t save them for next time.',
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Future<void> _showSurahPicker() async {
    final all = getSurahRanges(_mushaf).where((s) => s.surah >= 1).toList();
    final currentSurahs = _pageMode
        ? _viewSegments().map((s) => s[0]).toSet()
        : {_activeSurah.surah};
    final palette = AppPalette.of(context);
    final selected = _readingAyah?.surah ?? _headerSurah.surah;
    final jump = await showModalBottomSheet<bool>(
      sheetAnimationStyle: AppMotion.style(context),
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final size = MediaQuery.sizeOf(sheetContext);
        final compact =
            size.width < 355 ||
            MediaQuery.textScalerOf(sheetContext).scale(14) > 17;
        return GlassSheet(
          height: size.height * (size.height < 490 ? .94 : .78),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Container(
                    width: 40,
                    height: 5,
                    decoration: BoxDecoration(
                      color: palette.border,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 10, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Select Surah',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (PageAyahIndex.supportsMushaf(_mushaf))
                        Tooltip(
                          message: 'Go to ayah or page',
                          child: compact
                              ? IconButton(
                                  icon: const Icon(Icons.near_me_outlined),
                                  onPressed: () =>
                                      Navigator.pop(sheetContext, true),
                                )
                              : FilledButton.icon(
                                  icon: const Icon(
                                    Icons.near_me_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Go to'),
                                  onPressed: () =>
                                      Navigator.pop(sheetContext, true),
                                ),
                        ),
                      IconButton(
                        tooltip: 'Close surah list',
                        onPressed: () => Navigator.pop(sheetContext),
                        icon: Icon(Icons.close_rounded, color: palette.muted),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: palette.border),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      // Fit whole rows on common phone sizes. Leave the natural
                      // height to ListTile when scaled labels may wrap.
                      final usable =
                          box.maxHeight -
                          NavigationListView.listPadding.vertical;
                      final rows = (usable / 72).round().clamp(1, all.length);
                      final extent = (usable / rows).clamp(66.0, 88.0);
                      return NavigationListView(
                        storageKey: 'study-surahs',
                        initialIndex: all.indexWhere(
                          (s) => s.surah == selected,
                        ),
                        itemExtentBuilder: compact ? null : (_, _, _) => extent,
                        itemCount: all.length,
                        itemBuilder: (_, i) {
                          final s = all[i];
                          final active = currentSurahs.contains(s.surah);
                          return Material(
                            color: active
                                ? palette.accentSoft
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(18),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              selected: active,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                if (widget.textOnly) {
                                  _read(StudyTarget(s.surah, 1));
                                  return;
                                }
                                _focusPage = _focusSurah = _focusAyah = null;
                                // The top selector is a strict single-surah selector.
                                // Page mode may initially contain several surahs when
                                // they are genuinely printed in the current view, but
                                // choosing here must not inherit neighbouring surahs
                                // from the selected surah's first printed page.
                                setState(() {
                                  _through = null;
                                  _pageMode = false;
                                  _activeSurah = s;
                                  _currentPage = 0;
                                  _collapsedSurahs.clear();
                                });
                                _load();
                              },
                              leading: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: active
                                      ? palette.accent
                                      : palette.surface,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: active
                                        ? palette.accent
                                        : palette.border,
                                  ),
                                ),
                                child: Center(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      '${s.surah}',
                                      style: TextStyle(
                                        color: active
                                            ? palette.onAccent
                                            : palette.muted,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              title: Text(
                                s.name,
                                style: TextStyle(
                                  color: palette.text,
                                  fontSize: 15,
                                  fontWeight: active
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              subtitle: Text(
                                s.english,
                                maxLines: compact ? null : 1,
                                overflow: compact
                                    ? null
                                    : TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.muted,
                                  fontSize: 12,
                                ),
                              ),
                              trailing: active
                                  ? Icon(
                                      Icons.check_rounded,
                                      color: palette.accent,
                                      size: 18,
                                    )
                                  : null,
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (jump == true && mounted) await _jump();
  }

  Future<void> _jump() async {
    final visible = _readingAyah;
    final selected = visible?.surah ?? _headerSurah.surah;
    final ayah = visible?.ayah;
    final page = _pageFor(selected, ayah ?? 1) ?? _logicalPage;
    final target = await GoToDialog(
      mushaf: _mushaf,
      page: page,
      surah: selected,
      currentAyah: ayah,
    ).open(context);
    if (!mounted || target == null) return;
    _focusSurah = target.surah;
    _focusAyah = target.ayah;
    _focusPage = target.page;
    _logicalPage = target.page;
    _pageMode = true;
    _through = null;
    _collapsedSurahs.clear();
    await _load();
  }

  Widget _buildPageNav(AppPalette palette, {bool toolbar = false}) {
    final String title;
    final String subtitle;
    final bool onFirst;
    final bool onLast;
    if (_pageMode) {
      final view = _viewPages;
      final firstPrinted = PageAyahIndex.printedPage(
        view.first,
        mushaf: _mushaf,
      );
      final lastPrinted = PageAyahIndex.printedPage(view.last, mushaf: _mushaf);
      onFirst = _logicalPage <= PageAyahIndex.firstContentPageFor(_mushaf);
      onLast = view.last >= PageAyahIndex.lastContentPageFor(_mushaf);
      title = firstPrinted == lastPrinted
          ? 'Page $firstPrinted of ${PageAyahIndex.lastPrintedNumber(_mushaf)}'
          : 'Pages $firstPrinted–$lastPrinted of ${PageAyahIndex.lastPrintedNumber(_mushaf)}';
      subtitle = _through != null
          ? 'Read through ${_through!.$1}:${_through!.$2}'
          : _pageSubtitle();
    } else {
      final ayahCount = _allAyahs.length;
      onFirst = _currentPage == 0;
      onLast = (_currentPage + 1) * _pageSize >= ayahCount;
      final displayStart = _currentPage * _pageSize + 1;
      final displayEnd = ((_currentPage + 1) * _pageSize).clamp(0, ayahCount);
      title = 'Page ${_currentPage + 1} of $_totalPages';
      subtitle = '$displayStart-$displayEnd of $ayahCount ayahs';
    }
    return Container(
      padding: toolbar
          ? const EdgeInsets.symmetric(horizontal: 6)
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      margin: toolbar
          ? const EdgeInsets.symmetric(horizontal: 14)
          : const EdgeInsets.fromLTRB(12, 4, 12, 10),
      decoration: glassDecoration(palette, radius: 30),
      child: Row(
        children: [
          _navBtn(Icons.chevron_left_rounded, !onLast, _goToNextPage, palette),
          Expanded(
            child: Tooltip(
              message: 'Go to ayah or printed page',
              child: InkWell(
                onTap: PageAyahIndex.supportsMushaf(_mushaf)
                    ? _jump
                    : _showSurahPicker,
                borderRadius: BorderRadius.circular(20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              title,
                              maxLines:
                                  toolbar ||
                                      MediaQuery.sizeOf(context).height < 400
                                  ? 1
                                  : 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.text,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            Icons.near_me_outlined,
                            size: 15,
                            color: palette.accent,
                          ),
                        ],
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: palette.muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _navBtn(
            Icons.chevron_right_rounded,
            !onFirst,
            _goToPreviousPage,
            palette,
          ),
        ],
      ),
    );
  }

  /// One-line summary of the surah(s) and ayah range in the current view.
  String _pageSubtitle() {
    final segs = _viewSegments();
    return segs
        .map((seg) {
          final name = _rangeForSurah(seg[0]).name;
          final range = seg[1] == seg[2] ? '${seg[1]}' : '${seg[1]}–${seg[2]}';
          return '$name $range';
        })
        .join('   •   ');
  }

  void _goToNextPage() {
    if (_pageMode) {
      if (_viewPages.last >= PageAyahIndex.lastContentPageFor(_mushaf)) return;
      if (_through case (int s, int a)) {
        if (_viewPages.any(
          (p) => PageAyahIndex.containsAyah(p, s, a, mushaf: _mushaf),
        )) {
          _through = null;
        }
      }
      _focusPage = _focusSurah = _focusAyah = null;
      setState(() => _logicalPage += _pagesPerView);
      _load();
      return;
    }
    final ayahCount = _allAyahs.length;
    final next = _currentPage + 1;
    if (next * _pageSize >= ayahCount) return;
    setState(() => _currentPage = next);
    _scrollToTop();
  }

  void _goToPreviousPage() {
    if (_pageMode) {
      if (_logicalPage <= PageAyahIndex.firstContentPageFor(_mushaf)) return;
      _focusPage = _focusSurah = _focusAyah = null;
      setState(
        () => _logicalPage = (_logicalPage - _pagesPerView).clamp(
          PageAyahIndex.firstContentPageFor(_mushaf),
          PageAyahIndex.lastContentPageFor(_mushaf),
        ),
      );
      _load();
      return;
    }
    if (_currentPage == 0) return;
    setState(() => _currentPage--);
    _scrollToTop();
  }

  void _scrollToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(0);
    });
  }

  int get _focusedItemIndex => _indexOf(_focusSurah, _focusAyah);

  int get _anchorIndex => _displayAnchor == null
      ? _focusedItemIndex
      : _indexOf(_displayAnchor!.$1, _displayAnchor!.$2);

  int _indexOf(int? focusSurah, int? focusAyah) {
    if (focusSurah == null || focusAyah == null) return -1;
    return _visibleItems.indexWhere(
      (item) =>
          item is TranslationAyah &&
          item.surah == focusSurah &&
          item.ayah == focusAyah,
    );
  }

  /// A sliver centre anchors the selected verse exactly, even after a
  /// multi-page tafsir. Previous verses remain scrollable above the anchor.
  Widget _list(List<TranslationEntry> items, IndexedWidgetBuilder builder) {
    const padding = EdgeInsets.fromLTRB(12, 4, 12, 22);
    final index = _anchorIndex;
    if (index <= 0) {
      return ListView.builder(
        controller: _scrollController,
        padding: padding,
        itemCount: items.length,
        itemBuilder: builder,
      );
    }
    final anchor = ValueKey(_displayAnchor ?? (_focusSurah, _focusAyah));
    return CustomScrollView(
      key: anchor,
      center: anchor,
      controller: _scrollController,
      slivers: [
        SliverPadding(
          padding: padding.copyWith(bottom: 0),
          sliver: SliverList.builder(
            itemCount: index,
            itemBuilder: (ctx, i) => builder(ctx, index - 1 - i),
          ),
        ),
        SliverPadding(
          key: anchor,
          padding: padding,
          sliver: SliverList.builder(
            itemCount: items.length - index,
            itemBuilder: (ctx, i) => builder(ctx, i + index),
          ),
        ),
      ],
    );
  }

  Widget _navBtn(
    IconData icon,
    bool enabled,
    VoidCallback onTap,
    AppPalette palette,
  ) {
    return IconButton(
      tooltip: icon == Icons.chevron_left_rounded
          ? 'Next page'
          : 'Previous page',
      padding: EdgeInsets.zero,
      onPressed: enabled ? onTap : null,
      icon: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: enabled
              ? palette.accent.withValues(alpha: .12)
              : palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: enabled
                ? palette.accent.withValues(alpha: .35)
                : palette.border,
          ),
        ),
        child: Icon(
          icon,
          color: enabled ? palette.accent : palette.muted.withValues(alpha: .4),
          size: 22,
        ),
      ),
    );
  }

  Future<void> _toggleAyahBookmark(int surah, int ayah) async {
    final save = widget.onToggleAyahBookmark;
    if (save == null || _savingBookmark) return;
    final key = '$surah:$ayah';
    final adding = !_bookmarkedAyahs.contains(key);
    final destination = _pageFor(surah, ayah) ?? pageFromSurah(surah, _mushaf);
    setState(() => _savingBookmark = true);
    try {
      if (await save(surah, ayah, destination, adding)) {
        if (adding) {
          _bookmarkedAyahs.add(key);
        } else {
          _bookmarkedAyahs.remove(key);
        }
      }
    } finally {
      if (mounted) setState(() => _savingBookmark = false);
    }
  }

  // Adds/removes a key from a Set and triggers a rebuild.
  void _toggle<T>(Set<T> set, T key) {
    setState(() {
      if (set.contains(key)) {
        set.remove(key);
      } else {
        set.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) =>
      AdaptiveSurface(maxWidth: 1100, child: Builder(builder: _buildScaffold));

  Widget _buildScaffold(BuildContext context) {
    final palette = AppPalette.of(context);

    final items = _visibleItems;
    final singleSurah =
        items.whereType<TranslationHeader>().length == 1 &&
        items.first is TranslationHeader &&
        (items.first as TranslationHeader).range.surah > 0;
    final compact =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final heading = _headerSurah;
    final size = MediaQuery.sizeOf(context);
    final toolbar = size.width >= 680 && !compact && !_loading && !_failed;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        leadingWidth: 64,
        leading: const Center(
          child: GlassPanel(radius: 24, child: BackButton()),
        ),
        titleSpacing: 0,
        centerTitle: false,
        toolbarHeight:
            (MediaQuery.textScalerOf(context).scale(20) +
                    MediaQuery.textScalerOf(context).scale(12) +
                    16)
                .clamp(56.0, 104.0),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(color: palette.muted),
        title: Semantics(
          button: true,
          label: 'Choose surah',
          child: GestureDetector(
            onTap: _loading ? null : _showSurahPicker,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        heading.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: palette.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        heading.english,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: palette.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: palette.muted,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (toolbar)
            SizedBox(
              width: (size.width * .44).clamp(300.0, 380.0),
              height: 48,
              child: _buildPageNav(palette, toolbar: true),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: compact
                ? GlassPanel(
                    radius: 24,
                    child: IconButton(
                      tooltip: 'Study tools',
                      onPressed: _loading ? null : _tools,
                      icon: const Icon(Icons.grid_view_rounded),
                    ),
                  )
                : TextButton.icon(
                    onPressed: _loading ? null : _tools,
                    icon: const Icon(Icons.grid_view_rounded, size: 18),
                    label: const Text('Tools'),
                    style: TextButton.styleFrom(
                      foregroundColor: palette.onAccent,
                      backgroundColor: palette.accent,
                      minimumSize: const Size(48, 44),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: GlassPanel(
              radius: 24,
              child: IconButton(
                tooltip: 'Translation settings',
                onPressed: _loading ? null : _showSettings,
                icon: Icon(Icons.tune_rounded, color: palette.muted, size: 22),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _failed
            ? Center(
                child: TextButton.icon(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Could not open this page. Try again'),
                ),
              )
            : _loading
            ? Center(
                child: CircularProgressIndicator(
                  color: palette.accent,
                  strokeWidth: 2.5,
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onHorizontalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (velocity < -200) {
                          _goToNextPage();
                        } else if (velocity > 200) {
                          _goToPreviousPage();
                        }
                      },
                      child: Scrollbar(
                        controller: _scrollController,
                        thumbVisibility: true,
                        interactive: true,
                        radius: const Radius.circular(10),
                        thickness: 6,
                        child: _list(items, (context, index) {
                          final item = items[index];

                          if (item case TranslationHeader(:final range)) {
                            return Padding(
                              padding: EdgeInsets.fromLTRB(
                                2,
                                toolbar ? 2 : 12,
                                2,
                                6,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 4,
                                    height: 34,
                                    decoration: BoxDecoration(
                                      color: palette.accent,
                                      borderRadius: BorderRadius.circular(99),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          singleSurah
                                              ? 'Surah ${range.surah}'
                                              : range.name,
                                          style: TextStyle(
                                            color: palette.text,
                                            fontSize: 18,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          singleSurah
                                              ? '${quranAyahCounts[range.surah - 1]} ayahs'
                                              : range.english,
                                          style: TextStyle(
                                            color: palette.muted,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (compact)
                                    IconButton(
                                      tooltip: 'Summary of ${range.name}',
                                      onPressed: () => _showSummary(range),
                                      color: palette.accent,
                                      icon: const Icon(
                                        Icons.info_outline_rounded,
                                      ),
                                    )
                                  else
                                    TextButton.icon(
                                      onPressed: () => _showSummary(range),
                                      icon: const Icon(
                                        Icons.info_outline_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Summary'),
                                      style: TextButton.styleFrom(
                                        backgroundColor: palette.accentSoft,
                                        foregroundColor: palette.accent,
                                        minimumSize: const Size(48, 36),
                                        textStyle: Theme.of(context)
                                            .textTheme
                                            .labelMedium
                                            ?.copyWith(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  IconButton(
                                    tooltip:
                                        _collapsedSurahs.contains(range.surah)
                                        ? 'Expand ${range.name}'
                                        : 'Collapse ${range.name}',
                                    onPressed: () =>
                                        _toggle(_collapsedSurahs, range.surah),
                                    color: palette.muted,
                                    icon: Icon(
                                      _collapsedSurahs.contains(range.surah)
                                          ? Icons.keyboard_arrow_down_rounded
                                          : Icons.keyboard_arrow_up_rounded,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }

                          final ayah = item as TranslationAyah;
                          final isFocused =
                              ayah.surah == _focusSurah &&
                              ayah.ayah == _focusAyah;
                          return KeyedSubtree(
                            key: _rows.putIfAbsent(ayah, GlobalKey.new),
                            child: TranslationAyahRow(
                              key: ValueKey((ayah.surah, ayah.ayah)),
                              mushaf: _mushaf,
                              canBookmark: widget.onToggleAyahBookmark != null,
                              onCompare:
                                  _parallels?.matches((
                                        ayah.surah,
                                        ayah.ayah,
                                      )).isNotEmpty ==
                                      true
                                  ? () => _compare(ayah)
                                  : null,
                              onResumeHere: widget.textOnly
                                  ? () => _resumeHere(ayah)
                                  : null,
                              onOpenMushaf: widget.textOnly
                                  ? null
                                  : () => _read(
                                      StudyTarget(
                                        ayah.surah,
                                        ayah.ayah,
                                        page: _pageFor(ayah.surah, ayah.ayah),
                                        through: _endFor(ayah),
                                      ),
                                    ),
                              item: ayah,
                              preferences: _preferences,
                              first:
                                  index == 0 ||
                                  items[index - 1] is TranslationHeader,
                              last:
                                  index == items.length - 1 ||
                                  items[index + 1] is TranslationHeader,
                              isPortionEnd: _through == (ayah.surah, ayah.ayah),
                              isFocused: isFocused,
                              isBookmarked: _bookmarkedAyahs.contains(
                                '${ayah.surah}:${ayah.ayah}',
                              ),
                              translationsSeen: _translationsSeen,
                              collapsedTranslations: _collapsedTrans,
                              collapsedTafseers: _collapsedTafseers,
                              onBookmark: _savingBookmark
                                  ? null
                                  : () => _toggleAyahBookmark(
                                      ayah.surah,
                                      ayah.ayah,
                                    ),
                              onToggleTranslation: (key) =>
                                  _toggle(_collapsedTrans, key),
                              onToggleTafseer: (key) =>
                                  _toggle(_collapsedTafseers, key),
                            ),
                          );
                        }),
                      ),
                    ),
                  ),
                  if (!toolbar) _buildPageNav(palette),
                ],
              ),
      ),
    );
  }
}
