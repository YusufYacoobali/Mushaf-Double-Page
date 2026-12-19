import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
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
    final page = _turn.page;
    final updated = [..._saved];
    if (!updated.remove(page)) updated.add(page);
    updated.sort();
    setState(() => _saving = true);
    try {
      if (!await _review.save(updated)) throw StateError('Write failed');
      if (!mounted) return;
      setState(() {
        _saved = updated;
        if (!_saved.contains(_turn.page)) _reviewing = false;
      });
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
    _scroll.jumpTo(0);
    setState(() {
      _turn = PageTurn(_turn.edition, page);
      _revealed = false;
    });
  }

  Future<void> _openSaved() async {
    final selected = await Navigator.push<int>(
      context,
      MaterialPageRoute(
        builder: (_) => _SavedTurns(edition: _turn.edition, pages: _saved),
      ),
    );
    if (selected == null || !mounted) return;
    _reviewing = true;
    _goTo(selected);
  }

  void _toggleReveal() {
    setState(() => _revealed = !_revealed);
    if (!_revealed) {
      _scroll.jumpTo(0);
      return;
    }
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
        final fraction = _turn.fraction(reveal: true);
        Scrollable.ensureVisible(
          answer,
          alignment: ((first?.top ?? 0) / fraction).clamp(0.0, 1.0),
        );
      } else {
        Scrollable.ensureVisible(
          answer,
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return AdaptiveSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          'Page turns',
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
    );
  }

  Widget _body(AppPalette p) {
    final saved = _saved.contains(_turn.page);
    final cue = BridgeScan(
      turn: _turn,
      reveal: false,
      directory: _directory,
      inverted: _inverted,
    );
    final answer = KeyedSubtree(
      key: _answer,
      child: _revealed
          ? BridgeScan(
              turn: _turn,
              reveal: true,
              directory: _directory,
              inverted: _inverted,
            )
          : GlassPanel(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 26,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.auto_stories_outlined,
                      size: 32,
                      color: p.accent,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Recite the start of page ${_turn.printed + 1} from memory.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 18,
                        color: p.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        final wide = bounds.maxWidth >= 680;
        return SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            children: [
              if (!wide)
                Text(
                  _turn.edition.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontWeight: FontWeight.w500),
                ),
              if (_reviewing)
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Saved turn ${_saved.indexOf(_turn.page) + 1} of ${_saved.length}',
                    ),
                    TextButton(
                      onPressed: () => setState(() => _reviewing = false),
                      child: const Text('All turns'),
                    ),
                  ],
                ),
              if (!wide) const SizedBox(height: 16),
              if (wide)
                Row(
                  textDirection: TextDirection.rtl,
                  crossAxisAlignment: CrossAxisAlignment.start,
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
              if (wide)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    _turn.edition.title,
                    style: TextStyle(color: p.muted),
                  ),
                )
              else
                const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  TextButton.icon(
                    onPressed: _saving ? null : _toggleSaved,
                    icon: Icon(
                      saved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_outline_rounded,
                    ),
                    label: Text(saved ? 'Saved for review' : 'Save for review'),
                  ),
                  if (_revealed)
                    TextButton.icon(
                      onPressed: () => Navigator.pop(context, (
                        _turn.opening.surah,
                        _turn.opening.ayah,
                        _turn.next,
                      )),
                      icon: const Icon(Icons.menu_book_rounded),
                      label: const Text('Read in context'),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _controls() {
    final edition = _turn.edition;
    final index = _reviewing ? _saved.indexOf(_turn.page) : _turn.page;
    final first = _reviewing ? 0 : edition.firstAyahPage;
    final last = _reviewing ? _saved.length - 1 : edition.lastAyahPage - 1;
    void move(int delta) =>
        _goTo(_reviewing ? _saved[index + delta] : index + delta);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
      child: Row(
        children: [
          IconButton.filledTonal(
            tooltip: 'Next turn',
            onPressed: index < last ? () => move(1) : null,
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
            onPressed: index > first ? () => move(-1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }
}

class _SavedTurns extends StatelessWidget {
  const _SavedTurns({required this.edition, required this.pages});
  final MushafEdition edition;
  final List<int> pages;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return AdaptiveSurface(
      maxWidth: 550,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(context, 'Saved turns'),
        body: ListView.builder(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          itemCount: pages.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  pages.isEmpty
                      ? 'Use “Save for review” on a difficult page turn in ${edition.title}.'
                      : edition.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.text),
                ),
              );
            }
            final turn = PageTurn(edition, pages[index - 1]);
            final name = surahNameFromNumber(turn.ending.surah, edition.id);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GlassPanel(
                child: ListTile(
                  title: Text('Pages ${turn.printed}–${turn.printed + 1}'),
                  subtitle: Text(
                    '$name · ${turn.ending.surah}:${turn.ending.ayah}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(context, turn.page),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
