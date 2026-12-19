import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../logic/storage_manager.dart';
import '../../models/mushaf_edition.dart';
import '../../models/quran_audio.dart' show quranAyahCounts;
import '../../pages/page_view.dart';
import '../../practice/recall_cover.dart';
import '../../progress/journey_tracking.dart';
import '../../utils/app_motion.dart';
import '../../utils/app_palette.dart';
import '../../utils/arabic_text_manager.dart';
import '../../utils/ayah_rect_index.dart';
import '../../utils/juz_quarters.dart';
import '../../utils/page_ayah_index.dart';
import '../../utils/quran_arabic_style.dart';
import '../../utils/surah_mapper.dart';
import '../../utils/translation_manager.dart';
import '../../utils/translation_preferences.dart';
import '../adaptive_surface.dart';
import '../glass.dart';
import 'companion_sources.dart';
import 'lesson_bar.dart';

/// The printed leaf matters: long ayahs can straddle two or more pages.
/// A step goes to a distinct ayah. The page links stay on the same ayah.
class CompanionPosition {
  const CompanionPosition(this.mushaf, this.verse, this.page);

  final String mushaf;
  final VerseReference verse;
  final int page;

  static CompanionPosition? at(
    String mushaf,
    VerseReference verse, {
    int? leaf,
  }) {
    final (s, a) = verse;
    final page =
        leaf != null && PageAyahIndex.containsAyah(leaf, s, a, mushaf: mushaf)
        ? leaf
        : PageAyahIndex.pageOfAyah(s, a, mushaf: mushaf);
    return page == null ? null : CompanionPosition(mushaf, verse, page);
  }

  CompanionPosition? continuation(int offset) {
    if (!PageAyahIndex.containsAyah(
      page + offset,
      verse.$1,
      verse.$2,
      mushaf: mushaf,
    )) {
      return null;
    }
    return CompanionPosition(mushaf, verse, page + offset);
  }

  String continuationLabel(CompanionPosition link) {
    final printed = MushafEdition.of(mushaf).printedNumber(link.page);
    if (link.page > page) return 'Continues on page $printed';
    if (link.continuation(-1) != null) return 'Previous part on page $printed';
    return 'Begins on page $printed';
  }

  CompanionPosition? step(int offset) {
    assert(offset == 1 || offset == -1);
    var (s, a) = verse;
    a += offset;
    if (a < 1) {
      if (s == 1) return null;
      s--;
      a = quranAyahCounts[s - 1];
    } else if (a > quranAyahCounts[s - 1]) {
      if (s == quranAyahCounts.length) return null;
      s++;
      a = 1;
    }
    return at(mushaf, (s, a));
  }
}

/// Browse without moving the reader. The open-book action explicitly returns
/// the exact verse and file page, including the second leaf of a split ayah.
class MushafCompanion extends StatefulWidget {
  const MushafCompanion({
    super.key,
    required this.mushaf,
    required this.verse,
    required this.page,
    this.textOnly = false,
    this.lesson = false,
  });

  final String mushaf;
  final VerseReference verse;
  final int page;
  final bool textOnly, lesson;

  static Future<(int, int, int)?> show(
    BuildContext context, {
    required String mushaf,
    required VerseReference verse,
    required int page,
    bool textOnly = false,
    bool lesson = false,
  }) => Navigator.push<(int, int, int)>(
    context,
    MaterialPageRoute(
      builder: (_) => MushafCompanion(
        mushaf: mushaf,
        verse: verse,
        page: page,
        textOnly: textOnly,
        lesson: lesson,
      ),
    ),
  );

  @override
  State<MushafCompanion> createState() => _MushafCompanionState();
}

class _MushafCompanionState extends State<MushafCompanion> {
  late Future<void> _ready = _load();
  late CompanionPosition _at;
  late Directory _dir;
  late bool _inverted;
  late TranslationPreferencesData _preferences;
  late List<String> _sources;
  final _translations = <String, Future<void>>{};
  final _seen = <String>{};
  final _surahs = <int, Future<Map<int, String>>>{};
  late bool _text = widget.textOnly;
  bool _recall = false;
  bool _revealed = false;
  // The two panes move between a Row and a Column on rotation. Reparent
  // their scrollables together with their selection and loaded text.
  final _originalPane = GlobalKey();
  final _meaningPane = GlobalKey();

  Future<void> _load() async {
    final id = widget.mushaf;
    await Future.wait([
      PageAyahIndex.ensureLoaded(id),
      if (!widget.textOnly) AyahRectIndex.ensureLoaded(id),
    ]);
    _at = CompanionPosition.at(id, widget.verse, leaf: widget.page)!;
    if (!widget.textOnly) _dir = await getApplicationDocumentsDirectory();
    _inverted = await StorageManager.getDarkMode();
    _preferences = await TranslationPreferences.load();
    _sources = _preferences.translations
        .where(TranslationManager.sources.containsKey)
        .toSet()
        .take(2)
        .toList();
    if (_sources.isEmpty) _sources = [TranslationManager.sources.keys.first];
  }

  String get _ref => '${_at.verse.$1}:${_at.verse.$2}';

  void _select(CompanionPosition next) {
    setState(() {
      if (_at.verse != next.verse) _revealed = false;
      _at = next;
    });
  }

  Future<void> _changeSources() async {
    final choice = await chooseCompanionSources(context, _sources);
    if (!mounted || choice == null || listEquals(choice, _sources)) return;
    setState(() {
      _sources = choice;
    });
  }

  final _lessonBar = GlobalKey();

  Widget _lessonControls() => LessonBar(
    key: _lessonBar,
    here: (mushaf: _at.mushaf, page: _at.page, verse: _at.verse),
    onOpen: (stop) {
      final next = CompanionPosition.at(
        widget.mushaf,
        stop.verse,
        leaf: stop.mushaf == widget.mushaf ? stop.page : null,
      );
      if (next != null) _select(next);
    },
  );

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 1160,
    child: FutureBuilder<void>(
      future: _ready,
      builder: (context, snap) {
        final window = MediaQuery.sizeOf(context);
        final ready =
            !snap.hasError && snap.connectionState == ConnectionState.done;
        // On short screens use the title row for paging, freeing the full
        // height of both columns. During lessons the teacher's controls own
        // this row and paging stays below the translation.
        final inline = ready && window.height < 520 && window.width >= 500;
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            widget.lesson ? 'Follow a lesson' : 'Mushaf & meaning',
            titleContent: inline
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: widget.lesson ? 520 : 424,
                      ),
                      child: widget.lesson
                          ? _lessonControls()
                          : _navigation(AppPalette.of(context)),
                    ),
                  )
                : null,
            actions: [
              if (!widget.textOnly)
                IconButton(
                  tooltip: _text
                      ? 'Show printed page'
                      : 'Show full Arabic text',
                  icon: Icon(
                    _text
                        ? Icons.menu_book_outlined
                        : Icons.text_fields_rounded,
                  ),
                  onPressed: () => setState(() => _text = !_text),
                ),
            ],
          ),
          body: snap.hasError
              ? Center(
                  child: TextButton.icon(
                    onPressed: () => setState(() {
                      _ready = _load();
                    }),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Could not open this page. Try again'),
                  ),
                )
              : !ready
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    if (widget.lesson && !inline)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                        child: _lessonControls(),
                      ),
                    Expanded(
                      child: _body(
                        context,
                        inlineNavigation: inline && !widget.lesson,
                      ),
                    ),
                  ],
                ),
        );
      },
    ),
  );

  Widget _body(BuildContext context, {required bool inlineNavigation}) {
    final p = AppPalette.of(context);
    final page = _at.page;
    final window = MediaQuery.sizeOf(context);
    final wide =
        inlineNavigation ||
        window.width >= 630 ||
        (window.width >= 500 && window.height < 420);
    final original = KeyedSubtree(
      key: _originalPane,
      child: _text
          ? _fullText(p)
          : _CompanionScan(
              at: _at,
              path: '${_dir.path}/${widget.mushaf}/$page.webp',
              inverted: _inverted,
              onSelect: _select,
              onUnavailable: () => setState(() => _text = true),
            ),
    );
    final translation = Material(
      key: _meaningPane,
      color: p.surfaceRaised,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
      child: _ReadingPane(
        key: ValueKey((_ref, _sources, _recall, _revealed)),
        padding: EdgeInsets.fromLTRB(16, 5, 12, wide ? 10 : 16),
        child: _meaning(p),
      ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(wide ? 16 : 12, 4, wide ? 16 : 12, 10),
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Column(
                    children: [
                      Expanded(child: translation),
                      if (!inlineNavigation) ...[
                        const SizedBox(height: 10),
                        _navigation(p),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: original),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: _text || _sources.length > 1 ? 1 : 3,
                  child: original,
                ),
                const SizedBox(height: 10),
                Expanded(
                  flex: _text || _sources.length > 1 ? 1 : 2,
                  child: translation,
                ),
                const SizedBox(height: 10),
                _navigation(p),
              ],
            ),
    );
  }

  Widget _fullText(AppPalette p) {
    final (surah, ayah) = _at.verse;
    final script = _preferences.arabicScript;
    return Material(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
      color: p.surfaceRaised,
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) => _ReadingPane(
          key: ValueKey(_ref),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: FutureBuilder(
                  key: ValueKey((surah, script)),
                  future: _surahs.putIfAbsent(
                    surah,
                    () => ArabicTextManager.getSurah(surah, source: script),
                  ),
                  builder: (_, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final text = snapshot.data?[ayah];
                    if (text == null || text.trim().isEmpty) {
                      return TextButton(
                        onPressed: () => setState(() {
                          _surahs.remove(surah);
                        }),
                        child: const Text('Arabic text unavailable. Try again'),
                      );
                    }
                    final short = text.runes.length < 135;
                    return Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: short && box.maxWidth >= 390 ? 16 : 0,
                      ),
                      child: SelectableText(
                        text,
                        textDirection: TextDirection.rtl,
                        textAlign: short ? TextAlign.center : TextAlign.right,
                        style: QuranArabicStyle.ayah(
                          script: script,
                          fontSize: _preferences.fontSize,
                          color: p.surfaceText,
                          sizeBoost: short ? 9 : 5,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _meaning(AppPalette p) {
    final previous = _at.continuation(-1);
    final next = _at.continuation(1);
    final size = switch (_preferences.fontSize) {
      'Small' => 15.0,
      'Large' => 21.0,
      _ => 17.0,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Tooltip(
                message: 'Choose translation',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _changeSources,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            _sources.first,
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 14,
                              fontVariations: const [
                                FontVariation('wght', 630),
                              ],
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (_sources.length > 1)
                          Text(
                            '  +1',
                            style: TextStyle(
                              color: p.accent,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: p.accent,
                          size: 18,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: _recall
                  ? 'Always show translation'
                  : 'Recall before revealing translation',
              style: IconButton.styleFrom(
                backgroundColor: _recall ? p.accentSoft : Colors.transparent,
              ),
              isSelected: _recall,
              icon: const Icon(Icons.visibility_outlined, size: 21),
              selectedIcon: const Icon(Icons.visibility_off_outlined, size: 21),
              onPressed: () => setState(() {
                _recall = !_recall;
                _revealed = false;
              }),
            ),
          ],
        ),
        if (!_text && (previous != null || next != null))
          Wrap(
            children: [
              for (final link in [?previous, ?next])
                TextButton.icon(
                  onPressed: () => _select(link),
                  icon: const Icon(Icons.auto_stories_outlined, size: 18),
                  label: Text(_at.continuationLabel(link)),
                ),
            ],
          ),
        if (_recall && !_revealed) ...[
          if (MediaQuery.sizeOf(context).height >= 360 &&
              MediaQuery.textScalerOf(context).scale(16) < 21)
            RecallSeal(color: p.gold, size: 58),
          const SizedBox(height: 8),
          Text(
            'Recall the meaning of $_ref.',
            textAlign: TextAlign.center,
            style: AppPalette.heading(18, color: p.surfaceText),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => setState(() => _revealed = true),
            child: const Text(
              'Reveal translation',
              textAlign: TextAlign.center,
            ),
          ),
        ] else
          for (final (i, source) in _sources.indexed) ...[
            if (i > 0) ...[
              const Divider(height: 24),
              Text(
                source,
                style: TextStyle(
                  color: p.accent,
                  fontSize: 14,
                  fontVariations: const [FontVariation('wght', 630)],
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
            ],
            _renderTranslation(source, p, size),
          ],
      ],
    );
  }

  Widget _renderTranslation(String source, AppPalette p, double size) {
    final (s, a) = _at.verse;
    final rtl = source.contains('Urdu');
    return FutureBuilder(
      // A source selected during recall needs no load until reveal.
      // Attach the error listener in the same frame as the request.
      key: ValueKey(source),
      future: _translations.putIfAbsent(
        source,
        () => TranslationManager.loadSource(source),
      ),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator();
        }
        final content = TranslationManager.getSurah(s, source: source)[a];
        if (snapshot.hasError || content == null || content.trim().isEmpty) {
          return TextButton(
            onPressed: () => setState(() => _translations.remove(source)),
            child: const Text('Translation unavailable. Try again'),
          );
        }
        return TranslationExposure(
          verse: _ref,
          seen: _seen,
          child: SelectableText(
            content,
            textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
            textAlign: rtl ? TextAlign.right : TextAlign.left,
            style: TextStyle(
              fontSize: size + (rtl ? 3 : 0),
              height: rtl ? 1.75 : 1.55,
              letterSpacing: 0,
              color: p.surfaceText,
              fontFamily: rtl ? 'NotoNaskh' : 'Inter',
            ),
          ),
        );
      },
    );
  }

  Widget _navigation(AppPalette p) {
    final next = _at.step(1), previous = _at.step(-1);
    final page = MushafEdition.of(widget.mushaf).printedNumber(_at.page);
    final name = surahNameFromNumber(_at.verse.$1, widget.mushaf);
    final small =
        MediaQuery.sizeOf(context).height < 340 ||
        MediaQuery.textScalerOf(context).scale(15) > 22;
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          children: [
            IconButton.filled(
              tooltip: 'Next ayah',
              onPressed: next == null ? null : () => _select(next),
              icon: Icon(
                Icons.chevron_left_rounded,
                color: next == null ? null : p.onAccent,
              ),
            ),
            Expanded(
              child: Tooltip(
                message: widget.textOnly
                    ? 'Open $_ref in text reader'
                    : 'Open $_ref in Mushaf',
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => Navigator.pop(context, (
                    _at.verse.$1,
                    _at.verse.$2,
                    _at.page,
                  )),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.menu_book_rounded,
                          color: p.accent,
                          size: 20,
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                small ? _ref : '$_ref · $name',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppPalette.heading(16, color: p.text),
                              ),
                              if (!small)
                                Text(
                                  'Page $page',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: p.muted,
                                    fontFamily: 'Inter',
                                    fontVariations: const [
                                      FontVariation('wght', 495),
                                    ],
                                    fontSize: 12,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Previous ayah',
              onPressed: previous == null ? null : () => _select(previous),
              icon: Icon(
                Icons.chevron_right_rounded,
                color: previous == null ? null : p.surfaceText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Each pane scrolls independently, even when both contain a long ayah.
/// A changed reference creates a fresh controller at the start of its text.
class _ReadingPane extends StatefulWidget {
  const _ReadingPane({super.key, this.padding, required this.child});
  final EdgeInsets? padding;
  final Widget child;

  @override
  State<_ReadingPane> createState() => _ReadingPaneState();
}

class _ReadingPaneState extends State<_ReadingPane> {
  final _scroll = ScrollController(keepScrollOffset: false);

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawScrollbar(
    controller: _scroll,
    thumbVisibility: true,
    thumbColor: AppPalette.of(context).accent.withValues(alpha: .72),
    mainAxisMargin: 16,
    crossAxisMargin: 4,
    thickness: 3,
    radius: const Radius.circular(6),
    child: SingleChildScrollView(
      controller: _scroll,
      padding: widget.padding,
      child: widget.child,
    ),
  );
}

class _CompanionScan extends StatefulWidget {
  const _CompanionScan({
    required this.at,
    required this.path,
    required this.inverted,
    required this.onSelect,
    required this.onUnavailable,
  });
  final CompanionPosition at;
  final String path;
  final bool inverted;
  final ValueChanged<CompanionPosition> onSelect;
  final VoidCallback onUnavailable;

  @override
  State<_CompanionScan> createState() => _CompanionScanState();
}

class _CompanionScanState extends State<_CompanionScan> {
  final _scroll = ScrollController(keepScrollOffset: false);
  (CompanionPosition, Size, double)? _layout;
  bool _manual = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _align(Size size, List<Rect> rects, double viewport) {
    final current = (widget.at, size, viewport);
    if (_layout == current) return;
    final move = !_manual || _layout?.$2 != size || _layout?.$3 != viewport;
    final animate = _layout?.$1.page == widget.at.page && _layout?.$2 == size;
    _layout = current;
    _manual = false;
    if (!move || rects.isEmpty) return;
    final bounds = rects.reduce((a, b) => a.expandToInclude(b));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || current != _layout) return;
      final scroll = _scroll.position;
      final height = scroll.viewportDimension;
      final y = math.max(bounds.top * size.height - 18, 0.0);
      final center = bounds.center.dy * size.height - height / 2;
      final target = math.min(center, y).clamp(0.0, scroll.maxScrollExtent);
      if (animate && !AppMotion.reduced(context)) {
        _scroll.animateTo(
          target,
          duration: AppMotion.exit,
          curve: AppMotion.curve,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final at = widget.at;
    final ratio =
        AyahRectIndex.pageAspectRatio(at.mushaf, at.page) ??
        MushafEdition.of(at.mushaf).aspectRatio;
    final rects = AyahRectIndex.rectsFor(
      at.page,
      at.verse.$1,
      at.verse.$2,
      mushaf: at.mushaf,
    );
    return LayoutBuilder(
      builder: (_, box) {
        final size = Size(box.maxWidth, box.maxWidth / ratio);
        _align(size, rects, box.maxHeight);
        return Material(
          borderRadius: BorderRadius.circular(20),
          color: widget.inverted ? Colors.black : Colors.white,
          clipBehavior: Clip.antiAlias,
          child: Scrollbar(
            controller: _scroll,
            thumbVisibility: true,
            thickness: 3,
            child: SingleChildScrollView(
              controller: _scroll,
              child: SizedBox.fromSize(
                size: size,
                child: Image.file(
                  File(widget.path),
                  key: ValueKey(widget.path),
                  fit: BoxFit.fill,
                  excludeFromSemantics: true,
                  errorBuilder: (_, _, _) => Align(
                    alignment: Alignment(
                      0,
                      2 * (rects.firstOrNull?.top ?? 0) - 1,
                    ),
                    child: TextButton(
                      onPressed: widget.onUnavailable,
                      child: const Text('Scan unavailable. Show Arabic text'),
                    ),
                  ),
                  frameBuilder: (context, child, frame, _) {
                    if (frame == null) {
                      return const Align(
                        alignment: Alignment.topCenter,
                        child: LinearProgressIndicator(),
                      );
                    }
                    return Semantics(
                      label:
                          'Printed page. Selected ayah ${at.verse.$1}:${at.verse.$2}. Use Show full Arabic text for the accessible version.',
                      image: true,
                      child: GestureDetector(
                        key: const ValueKey('companion-scan'),
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (tap) {
                          final hit = AyahRectIndex.hitTest(
                            at.page,
                            tap.localPosition.dx / size.width,
                            tap.localPosition.dy / size.height,
                            mushaf: at.mushaf,
                          );
                          if (hit == null ||
                              (hit.surah, hit.ayah) == at.verse) {
                            return;
                          }
                          _manual = true;
                          widget.onSelect(
                            CompanionPosition(at.mushaf, (
                              hit.surah,
                              hit.ayah,
                            ), at.page),
                          );
                        },
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (widget.inverted)
                              ColorFiltered(
                                colorFilter: QuranPageView.invertFilter,
                                child: child,
                              )
                            else
                              child,
                            for (final rect in rects)
                              Positioned.fromRect(
                                rect: Rect.fromLTWH(
                                  rect.left * size.width,
                                  rect.top * size.height,
                                  rect.width * size.width,
                                  rect.height * size.height,
                                ),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: widget.inverted
                                        ? const Color(0x55e9bf73)
                                        : const Color(0x40329a78),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
