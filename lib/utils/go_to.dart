import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../models/quran_audio.dart';
import 'app_motion.dart';
import 'app_palette.dart';
import 'page_ayah_index.dart';
import 'surah_mapper.dart';

typedef JumpTarget = ({int page, int? surah, int? ayah});

/// A source page can start or end partway through an ayah. Map whole ayahs,
/// without assuming that line breaks or word boundaries match across editions.
class PagePassage {
  const PagePassage._(
    this.firstSurah,
    this.reference,
    this.destinations,
    this.continued,
  );

  final int firstSurah;

  final String reference;
  final List<JumpTarget> destinations;
  final bool continued;

  static PagePassage? fromPage({
    required MushafEdition source,
    required int printed,
    required MushafEdition reader,
  }) {
    final file = printed - source.firstPrintedNumber + source.firstAyahPage;
    final segments = PageAyahIndex.segmentsForPage(file, mushaf: source.id);
    if (segments.isEmpty) return null;
    final first = segments.first;
    final last = segments.last;
    final continued = PageAyahIndex.containsAyah(
      file - 1,
      first[0],
      first[1],
      mushaf: source.id,
    );
    if (source == reader) {
      return PagePassage._(
        first[0],
        _range(first[0], first[1], last[0], last[2]),
        [(page: file, surah: null, ayah: null)],
        continued,
      );
    }
    return _map(reader, first[0], first[1], last[0], last[2], continued);
  }

  static PagePassage? fromAyah(MushafEdition reader, int surah, int ayah) =>
      _map(reader, surah, ayah, surah, ayah, false);

  static String _range(int s, int a, int endSurah, int endAyah) {
    if (s != endSurah) return '$s:$a – $endSurah:$endAyah';
    if (a != endAyah) return '$s:$a–$endAyah';
    return '$s:$a';
  }

  static PagePassage? _map(
    MushafEdition reader,
    int s,
    int a,
    int endSurah,
    int endAyah,
    bool continued,
  ) {
    final first = PageAyahIndex.pageOfAyah(s, a, mushaf: reader.id);
    final last = PageAyahIndex.pageOfAyah(endSurah, endAyah, mushaf: reader.id);
    if (first == null || last == null) return null;
    final destinations = <JumpTarget>[];
    for (
      int page = first;
      page <= last ||
          PageAyahIndex.containsAyah(
            page,
            endSurah,
            endAyah,
            mushaf: reader.id,
          );
      page++
    ) {
      for (final segment in PageAyahIndex.segmentsForPage(
        page,
        mushaf: reader.id,
      )) {
        final surah = segment[0];
        if (surah < s || (surah == s && segment[2] < a)) continue;
        final ayah = surah == s && segment[1] < a ? a : segment[1];
        destinations.add((page: page, surah: surah, ayah: ayah));
        break;
      }
    }
    if (destinations.isEmpty) return null;
    return PagePassage._(
      s,
      _range(s, a, endSurah, endAyah),
      destinations,
      continued,
    );
  }
}

/// Kept in memory by the lesson screen so the next page number is interpreted
/// in the same teacher’s edition. Cancelling a jump never changes this choice.
typedef LessonPage = ({MushafEdition source, int printed});

/// Reader-facing page numbers exclude the covers and front matter.
class GoToDialog extends StatefulWidget {
  const GoToDialog({
    super.key,
    required this.mushaf,
    required this.page,
    required this.surah,
    this.currentAyah,
    this.lessonPage,
    this.onLessonPage,
  });

  final String mushaf;
  final int page;
  final int? surah;
  final int? currentAyah;
  final LessonPage? lessonPage;
  final ValueChanged<LessonPage?>? onLessonPage;

  Future<JumpTarget?> open(BuildContext context) => showDialog<JumpTarget>(
    context: context,
    anchorPoint: const Offset(double.maxFinite, 0),
    animationStyle: AppMotion.style(context),
    builder: (_) => this,
  );

  @override
  State<GoToDialog> createState() => _GoToDialogState();
}

class _GoToDialogState extends State<GoToDialog> {
  late final edition = MushafEdition.of(widget.mushaf);
  late MushafEdition _source = edition;
  late final TextEditingController _surah, _ayah, _page;
  bool _byPage = false;
  bool _loading = false;
  bool _failed = false;
  int? _verseLeaf;
  int? _pageLeaf;
  int? get _leaf => _byPage ? _pageLeaf : _verseLeaf;
  set _leaf(int? page) {
    if (_byPage) {
      _pageLeaf = page;
    } else {
      _verseLeaf = page;
    }
  }

  // Messaging apps can wrap a copied Arabic reference in bidi controls.
  static final _bidi = RegExp(
    r'[\u061c\u200e\u200f\u202a-\u202e\u2066-\u2069]',
  );
  static final _digits = RegExp(r'^[0-9٠-٩۰-۹]*$');
  static final _reference = RegExp(
    r'^\s*[\[(]?\s*([0-9٠-٩۰-۹]{1,3})\s*[:：/.,،٫]\s*([0-9٠-٩۰-۹]{1,3})\s*[\])]?\s*$',
  );

  @override
  void initState() {
    super.initState();
    final current = widget.page.clamp(
      edition.firstAyahPage,
      edition.lastAyahPage,
    );
    final segments = PageAyahIndex.segmentsForPage(
      current,
      mushaf: widget.mushaf,
    );
    final segment =
        segments.where((s) => s.first == widget.surah).firstOrNull ??
        segments.firstOrNull;
    final selected = widget.currentAyah;
    final valid =
        selected != null &&
        segment != null &&
        segment.first == widget.surah &&
        selected >= segment[1] &&
        selected <= segment[2];
    _surah = TextEditingController(text: '${segment?[0] ?? 1}');
    _ayah = TextEditingController(
      text: '${valid ? selected : segment?[1] ?? 1}',
    );
    final lesson = widget.lessonPage;
    _verseLeaf = current;
    if (lesson != null && PageAyahIndex.supportsMushaf(lesson.source.id)) {
      _source = lesson.source;
      _byPage = true;
      _pageLeaf = current;
      _page = TextEditingController(text: '${lesson.printed}');
    } else {
      _page = TextEditingController(text: '${edition.printedNumber(current)}');
    }
  }

  @override
  void dispose() {
    _surah.dispose();
    _ayah.dispose();
    _page.dispose();
    super.dispose();
  }

  int _number(TextEditingController field) {
    // A malformed paste must invalidate the destination. Returning the
    // previous field value would leave Go active for a different verse.
    if (!_digits.hasMatch(field.text) ||
        field.text.length > (field == _page ? 4 : 3)) {
      return 0;
    }
    final digits = field.text.replaceAllMapped(
      RegExp('[٠-٩۰-۹]'),
      (match) => (match[0]!.codeUnitAt(0) & 15).toString(),
    );
    return int.tryParse(digits) ?? 0;
  }

  Future<void> _chooseEdition(MushafEdition source) async {
    FocusScope.of(context).unfocus();
    setState(() {
      _source = source;
      _leaf = null;
      _loading = true;
      _failed = false;
    });
    try {
      await PageAyahIndex.ensureLoaded(source.id);
      if (!mounted || _source != source) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted || _source != source) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Widget _field(
    String id,
    String label,
    TextEditingController field,
    VoidCallback onSubmit,
  ) {
    final p = AppPalette.of(context);
    final isSurah = field == _surah;
    final isPage = field == _page;
    return TextField(
      key: ValueKey('go-to-$id'),
      controller: field,
      keyboardType: TextInputType.number,
      textInputAction: isSurah ? TextInputAction.next : TextInputAction.go,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: p.surfaceText,
        fontWeight: FontWeight.w600,
        fontSize: 20,
        fontVariations: const [FontVariation('wght', 620)],
        fontFamilyFallback: const ['NotoNaskh'],
      ),
      onTap: () => field.selection = TextSelection(
        baseOffset: 0,
        extentOffset: field.text.length,
      ),
      inputFormatters: [
        TextInputFormatter.withFunction((_, newValue) {
          final text = newValue.text.replaceAll(_bidi, '').trim();
          if (text != newValue.text) {
            newValue = TextEditingValue(
              text: text,
              selection: TextSelection.collapsed(offset: text.length),
            );
          }
          return newValue;
        }),
      ],
      onChanged: (text) => setState(() {
        _leaf = null;
        final verse = isPage ? null : _reference.firstMatch(text);
        if (verse != null) {
          _surah.text = verse[1]!;
          _ayah.text = verse[2]!;
        }
      }),
      onSubmitted: isSurah
          ? (_) {
              _ayah.selection = TextSelection(
                baseOffset: 0,
                extentOffset: _ayah.text.length,
              );
            }
          : (_) => onSubmit(),
      decoration: InputDecoration(
        labelText: label,
        fillColor: p.surfaceRaised,
        filled: true,
        floatingLabelBehavior: FloatingLabelBehavior.always,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        floatingLabelStyle: TextStyle(
          color: p.surfaceText,
          fontWeight: FontWeight.w600,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accent, width: 1.6),
        ),
      ),
    );
  }

  Widget _editionMenu(AppPalette p) => PopupMenuButton<MushafEdition>(
    tooltip: 'Page in another edition',
    color: p.surfaceRaised,
    elevation: 2,
    shadowColor: p.shadow,
    clipBehavior: Clip.antiAlias,
    constraints: const BoxConstraints(minWidth: 294, maxWidth: 354),
    initialValue: _source,
    onSelected: _chooseEdition,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: p.border),
      borderRadius: BorderRadius.circular(20),
    ),
    itemBuilder: (_) => [
      for (final source in [
        edition,
        ...MushafEdition.all.where((e) => e != edition),
      ])
        PopupMenuItem(
          key: ValueKey('edition-${source.id}'),
          value: source,
          height: 58,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      source.name,
                      style: TextStyle(
                        fontSize: 14,
                        letterSpacing: 0,
                        color: source == _source ? p.accent : p.surfaceText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${source.lines} lines · pp. ${source.firstPrintedNumber}–${source.printedNumber(source.lastAyahPage)}${source == edition ? " · Your copy" : ""}',
                      style: TextStyle(
                        fontSize: 12,
                        letterSpacing: 0,
                        color: p.surfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              if (source == _source) ...[
                const SizedBox(width: 8),
                Icon(Icons.check_circle_rounded, size: 20, color: p.accent),
              ],
            ],
          ),
        ),
    ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(Icons.swap_horiz_rounded, color: p.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Page numbering',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: p.surfaceText,
                  ),
                ),
                Text(
                  _source.title,
                  style: TextStyle(
                    fontSize: 12,
                    color: Color.lerp(p.surfaceMuted, p.surfaceText, .35),
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.expand_more_rounded, color: p.accent),
        ],
      ),
    ),
  );

  Widget _preview(AppPalette p, PagePassage passage, JumpTarget target) {
    final printed = edition.printedNumber(target.page);
    final foreign = _byPage && _source != edition;
    final many = passage.destinations.length > 1;
    final title = _byPage
        ? '${surahNameFromNumber(passage.firstSurah, _source.id)} · ${passage.reference}'
        : '${surahNameFromNumber(target.surah!, edition.id)} · ${passage.reference} · p. $printed';
    final color = p.accent;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: p.accentSoft,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.menu_book_rounded, color: color, size: 20),
                const SizedBox(width: 9),
                Flexible(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      letterSpacing: 0,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            if (passage.continued && _byPage)
              Text(
                'Begins mid-ayah',
                style: TextStyle(color: p.surfaceMuted, fontSize: 13),
              ),
            if (foreign) ...[
              const SizedBox(height: 4),
              Text(
                'Your copy · ${edition.title}',
                textAlign: TextAlign.center,
                style: TextStyle(color: p.surfaceText, fontSize: 13),
              ),
            ],
            if (many) ...[
              if (!foreign)
                Text(
                  'This ayah spans ${passage.destinations.length} pages',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.surfaceText, fontSize: 13),
                ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final option in passage.destinations)
                    ChoiceChip(
                      key: ValueKey('jump-leaf-${option.page}'),
                      showCheckmark: false,
                      selected: target.page == option.page,
                      shape: const StadiumBorder(),
                      backgroundColor: p.surfaceRaised,
                      materialTapTargetSize: MaterialTapTargetSize.padded,
                      selectedColor: p.accent,
                      side: BorderSide.none,
                      labelStyle: TextStyle(
                        color: target.page == option.page
                            ? p.onAccent
                            : p.surfaceText,
                        fontWeight: FontWeight.w600,
                      ),
                      label: Text('p. ${edition.printedNumber(option.page)}'),
                      onSelected: (_) {
                        FocusScope.of(context).unfocus();
                        setState(() => _leaf = option.page);
                      },
                    ),
                ],
              ),
            ],
            if (foreign) ...[
              const SizedBox(height: 4),
              Text(
                'Open ${target.surah}:${target.ayah} · p. $printed',
                textAlign: TextAlign.center,
                style: TextStyle(color: color, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                'Matched by ayah. Page breaks may differ.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: p.surfaceText),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final s = _number(_surah), a = _number(_ayah), printed = _number(_page);
    final first = _source.firstPrintedNumber;
    final last = _source.printedNumber(_source.lastAyahPage);
    final count = s > 0 && s <= quranAyahCounts.length
        ? quranAyahCounts[s - 1]
        : null;
    PagePassage? passage;
    String? error;
    if (_byPage) {
      if (!_loading && !_failed) {
        passage = PagePassage.fromPage(
          source: _source,
          printed: printed,
          reader: edition,
        );
        if (passage == null) {
          error = 'Enter a printed page from $first to $last.';
        }
      }
    } else if (count == null) {
      error = 'Enter a surah from 1 to 114.';
    } else if (a < 1 || a > count) {
      error =
          '${surahNameFromNumber(s, edition.id)} · Enter an ayah from 1 to $count.';
    } else {
      passage = PagePassage.fromAyah(edition, s, a);
      if (passage == null) error = 'This ayah is unavailable.';
    }
    final target =
        passage?.destinations
            .where((option) => option.page == _leaf)
            .firstOrNull ??
        passage?.destinations.first;
    void go() {
      if (target == null) return;
      widget.onLessonPage?.call(
        _byPage ? (source: _source, printed: printed) : null,
      );
      Navigator.pop(context, target);
    }

    final controls = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: true,
          selectedIcon: const Icon(Icons.check_rounded, size: 18),
          style: SegmentedButton.styleFrom(
            backgroundColor: p.surfaceRaised,
            foregroundColor: p.surfaceText,
            selectedBackgroundColor: p.accentSoft,
            selectedForegroundColor: p.accent,
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w600,
              fontSize: 15,
              letterSpacing: 0,
            ),
            side: BorderSide(color: p.border),
            minimumSize: const Size(48, 46),
          ),
          segments: const [
            ButtonSegment(value: false, label: Text('Ayah')),
            ButtonSegment(value: true, label: Text('Page')),
          ],
          selected: {_byPage},
          onSelectionChanged: (values) {
            FocusScope.of(context).unfocus();
            setState(() {
              _byPage = values.single;
            });
          },
        ),
        const SizedBox(height: 16),
        if (_byPage) ...[
          _field('page', 'Printed page', _page, go),
          _editionMenu(p),
        ] else ...[
          Row(
            children: [
              Expanded(child: _field('surah', 'Surah', _surah, go)),
              const SizedBox(width: 12),
              Expanded(child: _field('ayah', 'Ayah', _ayah, go)),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Or paste a reference like 2:255',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.surfaceMuted,
                fontSize: 13,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ],
    );
    final destination = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (target != null && passage != null)
          _preview(p, passage, target)
        else if (error != null)
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else if (_failed)
          TextButton(
            onPressed: () => _chooseEdition(_source),
            child: const Text('Could not read this edition. Retry'),
          )
        else
          const LinearProgressIndicator(),
        const SizedBox(height: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 48),
            backgroundColor: p.accent,
            foregroundColor: p.onAccent,
          ),
          iconAlignment: IconAlignment.end,
          label: const Text('Go'),
          icon: const Icon(Icons.arrow_forward_rounded),
          onPressed: target == null ? null : go,
        ),
      ],
    );
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > size.height && size.width >= 620;
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      constraints: BoxConstraints(maxWidth: wide ? 660 : 410),
      child: GlassPanel(
        floating: true,
        readerOverlay: true,
        radius: 28,
        child: ColoredBox(
          color: p.surface.withValues(alpha: .96),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Go to',
                        style: AppPalette.heading(25, color: p.surfaceText),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cancel',
                      icon: Icon(Icons.close_rounded, color: p.surfaceMuted),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (context, box) {
                    if (!wide || box.maxWidth < 515) {
                      return Column(children: [controls, destination]);
                    }
                    return Row(
                      children: [
                        Expanded(child: controls),
                        const SizedBox(width: 28),
                        Expanded(child: destination),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
