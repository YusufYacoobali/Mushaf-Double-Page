import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../logic/storage_manager.dart';
import '../../models/mushaf_edition.dart';
import '../../models/quran_audio.dart' show quranAyahCounts;
import '../../pages/page_view.dart';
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
  });

  final String mushaf;
  final VerseReference verse;
  final int page;

  static Future<(int, int, int)?> show(
    BuildContext context, {
    required String mushaf,
    required VerseReference verse,
    required int page,
  }) => Navigator.push<(int, int, int)>(
    context,
    MaterialPageRoute(
      builder: (_) => MushafCompanion(mushaf: mushaf, verse: verse, page: page),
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
  late String _source;
  Future<void>? _translation;
  final _seen = <String>{};
  final _surahs = <int, Future<Map<int, String>>>{};
  bool _text = false;
  bool _recall = false;
  bool _revealed = false;

  Future<void> _load() async {
    final id = widget.mushaf;
    await Future.wait([
      PageAyahIndex.ensureLoaded(id),
      AyahRectIndex.ensureLoaded(id),
    ]);
    _at = CompanionPosition.at(id, widget.verse, leaf: widget.page)!;
    _dir = await getApplicationDocumentsDirectory();
    _inverted = await StorageManager.getDarkMode();
    _preferences = await TranslationPreferences.load();
    _source =
        _preferences.translations
            .where(TranslationManager.sources.containsKey)
            .firstOrNull ??
        TranslationManager.sources.keys.first;
  }

  String get _ref => '${_at.verse.$1}:${_at.verse.$2}';

  void _select(CompanionPosition next) {
    setState(() {
      if (_at.verse != next.verse) _revealed = false;
      _at = next;
    });
  }

  void _changeSource(String value) => setState(() {
    _source = value;
    _translation = null;
    _revealed = false;
  });

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 1160,
    child: Builder(
      builder: (ctx) => Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          ctx,
          'Mushaf & meaning',
          actions: [
            IconButton(
              tooltip: _text ? 'Show printed page' : 'Show full Arabic text',
              icon: Icon(
                _text ? Icons.menu_book_outlined : Icons.text_fields_rounded,
              ),
              onPressed: () => setState(() => _text = !_text),
            ),
          ],
        ),
        body: FutureBuilder(
          future: _ready,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: TextButton.icon(
                  onPressed: () => setState(() => _ready = _load()),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Could not open this page. Try again'),
                ),
              );
            }
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            return _body(context);
          },
        ),
      ),
    ),
  );

  Widget _body(BuildContext context) {
    final p = AppPalette.of(context);
    final page = _at.page;
    final wide = MediaQuery.sizeOf(context).width >= 630;
    final original = _text
        ? _fullText(p)
        : _CompanionScan(
            at: _at,
            path: '${_dir.path}/${widget.mushaf}/$page.webp',
            inverted: _inverted,
            onSelect: _select,
            onUnavailable: () => setState(() => _text = true),
          );
    final translation = GlassPanel(
      child: SingleChildScrollView(
        key: ValueKey((_ref, _source, _recall, _revealed)),
        padding: const EdgeInsets.fromLTRB(18, 5, 12, 18),
        child: _meaning(p),
      ),
    );
    final nav = _navigation(p);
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
                      const SizedBox(height: 10),
                      nav,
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
                Expanded(flex: 3, child: original),
                const SizedBox(height: 10),
                Expanded(flex: 2, child: translation),
                const SizedBox(height: 10),
                nav,
              ],
            ),
    );
  }

  Widget _fullText(AppPalette p) {
    final (surah, ayah) = _at.verse;
    final script = _preferences.arabicScript;
    return Material(
      borderRadius: BorderRadius.circular(24),
      color: p.surfaceRaised,
      child: SingleChildScrollView(
        key: ValueKey(_ref),
        padding: const EdgeInsets.all(18),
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
            return SelectableText(
              text,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.right,
              style: QuranArabicStyle.ayah(
                script: script,
                fontSize: _preferences.fontSize,
                color: p.surfaceText,
                sizeBoost: 5,
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _meaning(AppPalette p) {
    final (s, a) = _at.verse;
    final previous = _at.continuation(-1);
    final next = _at.continuation(1);
    final size = switch (_preferences.fontSize) {
      'Small' => 15.0,
      'Large' => 21.0,
      _ => 17.0,
    };
    final rtl = _source.contains('Urdu');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: PopupMenuButton<String>(
                tooltip: 'Choose translation',
                initialValue: _source,
                onSelected: _changeSource,
                itemBuilder: (_) => [
                  for (final name in TranslationManager.sources.keys)
                    PopupMenuItem(value: name, child: Text(name)),
                ],
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          _source,
                          style: TextStyle(
                            color: p.accent,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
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
            IconButton(
              tooltip: _recall
                  ? 'Always show translation'
                  : 'Recall before revealing translation',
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
          const Text('Recall the meaning of this ayah.'),
          const SizedBox(height: 12),
          FilledButton.tonal(
            onPressed: () => setState(() => _revealed = true),
            child: const Text(
              'Reveal translation',
              textAlign: TextAlign.center,
            ),
          ),
        ] else
          FutureBuilder(
            // A source selected during recall needs no load until reveal.
            // Attach the error listener in the same frame as the request.
            future: _translation ??= TranslationManager.loadSource(_source),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              final content = TranslationManager.getSurah(
                s,
                source: _source,
              )[a];
              if (snapshot.hasError ||
                  content == null ||
                  content.trim().isEmpty) {
                return TextButton(
                  onPressed: () => setState(() => _translation = null),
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
                    color: p.text,
                    fontFamily: rtl ? 'NotoNaskh' : 'Inter',
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _navigation(AppPalette p) {
    final next = _at.step(1), previous = _at.step(-1);
    final page = MushafEdition.of(widget.mushaf).printedNumber(_at.page);
    final name = surahNameFromNumber(_at.verse.$1, widget.mushaf);
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Row(
          children: [
            IconButton.filled(
              tooltip: 'Next ayah',
              onPressed: next == null ? null : () => _select(next),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Tooltip(
                message: 'Open $_ref in Mushaf',
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => Navigator.pop(context, (
                    _at.verse.$1,
                    _at.verse.$2,
                    _at.page,
                  )),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.menu_book_rounded, color: p.accent, size: 20),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$_ref · $name',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: p.text,
                                fontWeight: FontWeight.w700,
                                fontSize: 15,
                              ),
                            ),
                            Text(
                              'Page $page',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.muted, fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Previous ayah',
              onPressed: previous == null ? null : () => _select(previous),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
      ),
    );
  }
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
