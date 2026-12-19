import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../practice/recall_cover.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/ayah_rect_index.dart';
import '../utils/page_ayah_index.dart';
import '../utils/surah_mapper.dart';
import 'bridge_scan.dart';
import 'page_turn.dart';
import 'turn_text.dart';

/// A visual recall drill using the two sides of an actual page turn.
/// Returns (surah, ayah, file page) when opening a continuation in context.
class PageBridges extends StatefulWidget {
  const PageBridges({super.key, required this.mushaf, required this.page});

  final String mushaf;
  final int page;

  @override
  State<PageBridges> createState() => _PageBridgesState();
}

class _PageBridgesState extends State<PageBridges> {
  final _scroll = ScrollController();
  final _answer = GlobalKey();
  late PageTurn _turn;
  late Directory _directory;
  late TurnReview _review;
  late bool _inverted;
  List<int> _saved = [];
  bool _reviewing = false;
  bool _revealed = false;
  bool _saving = false;
  bool _ready = false;
  bool _failed = false;
  Orientation? _orientation;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final orientation = MediaQuery.orientationOf(context);
    if (_orientation != orientation && _revealed) _showAnswer();
    _orientation = orientation;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final edition = MushafEdition.of(widget.mushaf);
      await Future.wait([
        PageAyahIndex.ensureLoaded(edition.id),
        AyahRectIndex.ensureLoaded(edition.id),
      ]);
      if (!mounted) return;
      _turn = PageTurn(edition, widget.page);
      _directory = await getApplicationDocumentsDirectory();
      _inverted = await StorageManager.getDarkMode();
      _review = TurnReview(edition, await SharedPreferences.getInstance());
      _saved = _review.read();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _toggleSaved() async {
    if (_saving) return;
    final page = _turn.page;
    final updated = [..._saved];
    if (!updated.remove(page)) updated.add(page);
    updated.sort();
    setState(() => _saving = true);
    try {
      if (!await _review.save(updated)) throw StateError('Write failed');
      if (!mounted) return;
      final reviewIndex = _saved.indexOf(page);
      final advance =
          _reviewing &&
          _turn.page == page &&
          reviewIndex >= 0 &&
          !updated.contains(page) &&
          updated.isNotEmpty;
      setState(() {
        _saved = updated;
        if (_saved.isEmpty) _reviewing = false;
      });
      if (advance) {
        _goTo(updated[reviewIndex.clamp(0, updated.length - 1)]);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update saved turns. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _goTo(int page) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {
      _turn = PageTurn(_turn.edition, page);
      _revealed = false;
    });
  }

  Future<void> _choosePage() async {
    if (_saving) return;
    final selected = await _pickPage(context, _turn.edition);
    if (selected == null || !mounted) return;
    _reviewing = false;
    _goTo(selected);
  }

  Future<void> _openSaved() async {
    if (_saving) return;
    final selected = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => _SavedTurns(edition: _turn.edition, pages: _saved),
      ),
    );
    if (selected == null || !mounted) return;
    _reviewing = _saved.contains(selected);
    _goTo(selected);
  }

  void _toggleReveal() {
    setState(() => _revealed = !_revealed);
    if (!_revealed) {
      _scroll.jumpTo(0);
      return;
    }
    _showAnswer();
  }

  void _showAnswer() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final answer = _answer.currentContext;
      if (answer == null || !_revealed || !_scroll.hasClients) return;
      if (answer.size!.height > _scroll.position.viewportDimension) {
        // A tall answer can hide its opening when aligned to the bottom.
        // Keep the first printed line in view even below a decorative header.
        final first = AyahRectIndex.forPage(
          _turn.next,
          mushaf: _turn.edition.id,
        ).firstOrNull?.rects.firstOrNull;
        final window = _turn.viewport(reveal: true);
        final fraction = window.bottom - window.top;
        Scrollable.ensureVisible(
          answer,
          alignment: (((first?.top ?? 0) - window.top) / fraction).clamp(
            0.0,
            1.0,
          ),
        );
      } else {
        Scrollable.ensureVisible(answer, alignment: 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return PopScope(
      canPop: !_saving,
      child: AdaptiveSurface(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            'Page turns',
            subtitle: _ready ? _turn.edition.title : null,
            actions: [
              if (_revealed)
                IconButton(
                  tooltip: 'Read full ayahs',
                  onPressed: () => showTurnText(context, _turn),
                  icon: const Icon(Icons.text_fields_rounded),
                ),
              IconButton(
                tooltip: 'Saved turns',
                onPressed: _ready && !_saving ? _openSaved : null,
                icon: Badge.count(
                  count: _saved.length,
                  isLabelVisible: _saved.isNotEmpty,
                  backgroundColor: p.accent,
                  textColor: p.onAccent,
                  child: const Icon(Icons.bookmarks_outlined, size: 21),
                ),
              ),
            ],
          ),
          body: _failed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'Could not open this edition. Check the download in Settings → Pick Mushaf.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: p.text),
                    ),
                  ),
                )
              : !_ready
              ? const Center(child: CircularProgressIndicator())
              : _body(p),
          bottomNavigationBar: _ready ? _controls() : null,
        ),
      ),
    );
  }

  Widget _body(AppPalette p) {
    // Leave room for both framed opening scans when revealing the answer.
    final size = MediaQuery.sizeOf(context);
    final pairedHeight =
        !_reviewing && _revealed && size.width < 590 && size.height >= 680
        ? ((size.height - 442) / 2).clamp(150.0, 240.0)
        : null;
    final cue = BridgeScan(
      openingHeight: pairedHeight,
      turn: _turn,
      reveal: false,
      directory: _directory,
      inverted: _inverted,
    );
    final answer = KeyedSubtree(
      key: _answer,
      child: _revealed
          ? BridgeScan(
              openingHeight: pairedHeight,
              turn: _turn,
              reveal: true,
              directory: _directory,
              inverted: _inverted,
            )
          : RecallCover(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: size.width >= 590
                      ? (size.height - 158).clamp(
                          120.0,
                          _turn.page <= _turn.edition.firstAyahPage + 1
                              ? 230.0
                              : 190.0,
                        )
                      : (size.height * .21).clamp(132.0, 208.0),
                ),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 26,
                    horizontal: size.width >= 360 && size.width < 440 ? 44 : 16,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Icon(
                            _turn.continues
                                ? Icons.link_rounded
                                : Icons.auto_stories_outlined,
                            size: 26,
                            color: RecallCover.gold,
                          ),
                          Text(
                            'Page ${_turn.printed + 1}',
                            style: const TextStyle(
                              color: RecallCover.gold,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Text(
                        _turn.continues
                            ? 'Continue ayah ${_turn.ending.surah}:${_turn.ending.ayah} from memory.'
                            : 'Recite the opening from memory.',
                        textAlign: TextAlign.center,
                        style: AppPalette.heading(22, color: RecallCover.ivory),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide =
            bounds.maxWidth >= 590 &&
            MediaQuery.textScalerOf(context).scale(16) <= 24;
        return SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: _pinActions
                  ? (bounds.maxHeight - 22).clamp(0.0, double.infinity)
                  : 0,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_reviewing)
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 10,
                    children: [
                      Icon(Icons.bookmark_rounded, color: p.gold, size: 20),
                      Text(
                        'Saved turn ${_saved.indexOf(_turn.page) + 1} of ${_saved.length}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      TextButton(
                        onPressed: _saving
                            ? null
                            : () => setState(() => _reviewing = false),
                        child: const Text('All turns'),
                      ),
                    ],
                  ),
                if (_reviewing && !wide) const SizedBox(height: 8),
                if (wide)
                  Row(
                    textDirection: TextDirection.rtl,
                    crossAxisAlignment: _revealed
                        ? CrossAxisAlignment.start
                        : CrossAxisAlignment.center,
                    children: [
                      Expanded(child: cue),
                      const SizedBox(width: 14),
                      Expanded(child: answer),
                    ],
                  )
                else ...[
                  cue,
                  const SizedBox(height: 14),
                  answer,
                ],
                if (!_pinActions) const SizedBox(height: 16),
                if (!_pinActions)
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: _turnActions(),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool get _pinActions {
    final size = MediaQuery.sizeOf(context);
    final scale = MediaQuery.textScalerOf(context).scale(16);
    return size.width >= 740 && scale <= 18 ||
        size.height >= 650 && size.width >= 360 && scale <= 18;
  }

  List<Widget> _turnActions() {
    final saved = _saved.contains(_turn.page);
    return [
      TextButton.icon(
        onPressed: _saving ? null : _toggleSaved,
        icon: Icon(
          saved ? Icons.bookmark_rounded : Icons.bookmark_outline_rounded,
        ),
        label: Text(
          saved ? 'Saved for review' : 'Save for review',
          textAlign: TextAlign.center,
        ),
      ),
      if (!_revealed)
        TextButton.icon(
          onPressed: _saving ? null : _choosePage,
          icon: const Icon(Icons.numbers_rounded),
          label: const Text('Choose page', textAlign: TextAlign.center),
        )
      else
        TextButton.icon(
          onPressed: _saving
              ? null
              : () => Navigator.pop(context, (
                  _turn.opening.surah,
                  _turn.opening.ayah,
                  _turn.next,
                )),
          icon: const Icon(Icons.menu_book_rounded),
          label: const Text('Read in context', textAlign: TextAlign.center),
        ),
    ];
  }

  Widget _controls() {
    final edition = _turn.edition;
    final index = _reviewing ? _saved.indexOf(_turn.page) : _turn.page;
    final first = _reviewing ? 0 : edition.firstAyahPage;
    final last = _reviewing ? _saved.length - 1 : edition.lastAyahPage - 1;
    // Resolve the destination from the rendered list, even if a save
    // completes between this frame and the tap.
    final pages = _reviewing ? _saved : null;
    void move(int delta) {
      if (_saving || (pages != null && !identical(pages, _saved))) return;
      _goTo(pages == null ? index + delta : pages[index + delta]);
    }

    final controls = Row(
      children: [
        IconButton.filledTonal(
          tooltip: 'Next turn',
          onPressed: !_saving && index < last ? () => move(1) : null,
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton(
            onPressed: _toggleReveal,
            child: Text(
              _revealed ? 'Hide next page' : 'Reveal next page',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Previous turn',
          onPressed: !_saving && index > first ? () => move(-1) : null,
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ],
    );
    final actions = Row(
      children: [for (final action in _turnActions()) Expanded(child: action)],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
      child: !_pinActions
          ? controls
          : LayoutBuilder(
              builder: (context, box) => box.maxWidth >= 680
                  ? Row(
                      children: [
                        Expanded(child: actions),
                        const SizedBox(width: 14),
                        Expanded(child: controls),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [actions, const SizedBox(height: 4), controls],
                    ),
            ),
    );
  }
}

Future<int?> _pickPage(BuildContext context, MushafEdition edition) async {
  final printed = await showDialog<int>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (_) => _PageChoice(
      first: edition.firstPrintedNumber,
      last: edition.printedNumber(edition.lastAyahPage - 1),
    ),
  );
  return printed == null
      ? null
      : edition.firstAyahPage + printed - edition.firstPrintedNumber;
}

class _SavedTurns extends StatelessWidget {
  const _SavedTurns({required this.edition, required this.pages});
  final MushafEdition edition;
  final List<int> pages;

  @override
  Widget build(BuildContext context) {
    return AdaptiveSurface(
      maxWidth: 820,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Saved turns'),
        body: LayoutBuilder(
          builder: (context, box) {
            if (pages.isEmpty) {
              return Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: _intro(context),
                  ),
                ),
              );
            }
            final columns =
                pages.length > 1 &&
                    box.maxWidth >= 690 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 18
                ? 2
                : 1;
            return ListView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              itemCount: (pages.length / columns).ceil() + 1,
              itemBuilder: (context, index) {
                if (index == 0) return _intro(context);
                final first = (index - 1) * columns;
                if (columns == 1) return _row(context, first);
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: _row(context, first)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: first + 1 < pages.length
                          ? _row(context, first + 1)
                          : const SizedBox.shrink(),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _intro(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: RecallCover(
        onTap: pages.isEmpty ? null : () => Navigator.pop(context, pages.first),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                edition.title,
                style: const TextStyle(
                  color: RecallCover.gold,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              if (pages.isEmpty) ...[
                Text(
                  'No saved turns yet',
                  style: AppPalette.heading(25, color: RecallCover.ivory),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Use “Save for review” on a difficult page turn to practise it here.',
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: RecallCover.gold,
                    foregroundColor: AppPalette.evergreen,
                  ),
                  onPressed: () async {
                    final page = await _pickPage(context, edition);
                    if (context.mounted && page != null) {
                      Navigator.pop(context, page);
                    }
                  },
                  icon: const Icon(Icons.numbers_rounded),
                  label: const Text('Choose page'),
                ),
              ] else
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        pages.length == 1
                            ? 'Review 1 turn'
                            : 'Review ${pages.length} turns',
                        style: AppPalette.heading(24, color: RecallCover.ivory),
                      ),
                    ),
                    const Icon(
                      Icons.play_circle_outline_rounded,
                      color: RecallCover.gold,
                      size: 30,
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, int index) {
    final turn = PageTurn(edition, pages[index]);
    final name = surahNameFromNumber(turn.ending.surah, edition.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassPanel(
        child: ListTile(
          leading: GlassIcon(
            turn.continues ? Icons.link_rounded : Icons.auto_stories_outlined,
          ),
          minVerticalPadding: 14,
          title: Text(
            'Pages ${turn.printed}–${turn.printed + 1}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          subtitle: Text(
            '$name · ${turn.ending.surah}:${turn.ending.ayah}${turn.continues ? ' · Split ayah' : ''}',
          ),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.pop(context, turn.page),
        ),
      ),
    );
  }
}

class _PageChoice extends StatefulWidget {
  const _PageChoice({required this.first, required this.last});
  final int first, last;

  @override
  State<_PageChoice> createState() => _PageChoiceState();
}

class _PageChoiceState extends State<_PageChoice> {
  String _input = '';
  bool _invalid = false;

  void _submit() {
    final normalized = _input
        .replaceAll(RegExp(r'[\u061c\u200e\u200f]'), '')
        .trim()
        .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
          final code = match[0]!.codeUnitAt(0);
          return (code - (code >= 0x6f0 ? 0x6f0 : 0x660)).toString();
        });
    final number = RegExp(r'^\d+$').hasMatch(normalized)
        ? int.tryParse(normalized, radix: 10)
        : null;
    if (number == null || number < widget.first || number > widget.last) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.pop(context, number);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Choose page'),
    titleTextStyle: AppPalette.heading(23, color: AppPalette.of(context).text),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Start with the end of this printed page and recall what follows.',
        ),
        const SizedBox(height: 16),
        TextField(
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onChanged: (text) {
            _input = text;
            if (_invalid) setState(() => _invalid = false);
          },
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: 'Page ${widget.first}–${widget.last}',
            errorText: _invalid ? 'Enter a page in this range.' : null,
            errorMaxLines: 3,
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Practise')),
    ],
  );
}
