import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../plan/khatm_cover.dart';
import '../utils/translation_manager.dart';
import '../utils/translation_preferences.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/surah_mapper.dart';
import 'reflection_store.dart';

part 'reflection_editor.dart';

final _firstLetter = RegExp(r'\p{Letter}', unicode: true);
final _rtl = RegExp(r'[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFC]');

TextDirection? _direction(String text) {
  final first = _firstLetter.firstMatch(text);
  if (first == null) return null;
  return _rtl.hasMatch(first[0]!) ? TextDirection.rtl : TextDirection.ltr;
}

String _label(String mushaf, int surah, int ayah) =>
    '${surahNameFromNumber(surah, mushaf)} · $surah:$ayah';

/// Returns a (surah, ayah) record when the reader chooses to open the Mushaf.
class ReflectionsPage extends StatefulWidget {
  const ReflectionsPage({
    super.key,
    required this.mushaf,
    required this.surah,
    required this.ayah,
  });

  final String mushaf;
  final int surah, ayah;

  @override
  State<ReflectionsPage> createState() => _ReflectionsPageState();
}

class _ReflectionsPageState extends State<ReflectionsPage> {
  final _query = TextEditingController();
  final _searchKey = GlobalKey();
  bool _byVerse = false;
  late Future<List<Reflection>> _entries = ReflectionStore.all();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _entries = ReflectionStore.all();
  });

  Future<void> _edit(int surah, int ayah, {bool lastMatch = false}) async {
    FocusScope.of(context).unfocus();
    final changed = await _openEditor(context, widget.mushaf, surah, ayah);
    if (mounted && changed != null) {
      // A stale search could hide the first note added after an empty journal.
      if (changed == _EditResult.deleted && lastMatch) _query.clear();
      _reload();
    }
  }

  Future<void> _privacy() => showDialog<void>(
    context: context,
    animationStyle: AppMotion.style(context),
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Your private notes'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (icon, text) in const [
            (
              Icons.menu_book_rounded,
              'One reflection per ayah, shared across all your editions.',
            ),
            (
              Icons.content_copy_rounded,
              'Copied ayahs never include your notes.',
            ),
            (
              Icons.lock_outline_rounded,
              'Notes stay on this device. Device backups may include them.',
            ),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 20, color: AppPalette.of(context).accent),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      text,
                      style: const TextStyle(fontSize: 15, height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      actions: [
        FilledButton.tonal(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 960,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Reflections',
        actions: [
          IconButton(
            tooltip: 'How notes are stored',
            icon: const Icon(Icons.lock_outline_rounded, size: 19),
            onPressed: _privacy,
          ),
        ],
      ),
      body: FutureBuilder<List<Reflection>>(
        future: _entries,
        builder: (context, snapshot) {
          if (snapshot.hasError) return _ReadError(retry: _reload);
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          return _journal(context, snapshot.requireData);
        },
      ),
    ),
  );

  Widget _journal(BuildContext context, List<Reflection> entries) {
    final p = AppPalette.of(context);
    final current = entries.any(
      (r) => r.surah == widget.surah && r.ayah == widget.ayah,
    );
    final searching = _query.text.trim().isNotEmpty && entries.isNotEmpty;
    final matches = Reflection.search(entries, _query.text);
    final ordered = _byVerse
        ? (List<Reflection>.of(matches)..sort(
            (a, b) =>
                (a.surah * 1000 + a.ayah).compareTo(b.surah * 1000 + b.ayah),
          ))
        : matches;
    final count = matches.length;
    final wide =
        MediaQuery.sizeOf(context).width >= 640 &&
        MediaQuery.textScalerOf(context).scale(14) <= 22;
    final preview = searching && count == 1
        ? _AyahPreview(
            ordered.first.surah,
            ordered.first.ayah,
            _label(widget.mushaf, ordered.first.surah, ordered.first.ayah),
            key: ValueKey(ordered.first.reference),
          )
        : null;
    final header = SliverPadding(
      padding: EdgeInsets.fromLTRB(16, 8, wide ? 0 : 16, 12),
      sliver: SliverList.list(
        children: [
          if (!searching)
            Material(
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: KhatmCover(
                compact: true,
                child: InkWell(
                  onTap: () => _edit(widget.surah, widget.ayah),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppPalette.champagne.withValues(alpha: .12),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppPalette.champagne.withValues(alpha: .5),
                            ),
                          ),
                          child: const Icon(
                            Icons.draw_outlined,
                            color: AppPalette.champagne,
                            size: 23,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current ? 'Edit reflection' : 'New reflection',
                                style: AppPalette.heading(
                                  22,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _label(
                                  widget.mushaf,
                                  widget.surah,
                                  widget.ayah,
                                ),
                                style: const TextStyle(
                                  color: AppPalette.champagne,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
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
            )
          else
            const SizedBox.shrink(),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 18, 8, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tap New reflection or use the pen in Study. Each note stays with its ayah across editions.',
                    style: TextStyle(color: p.text, fontSize: 15, height: 1.55),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.lock_outline_rounded,
                        color: p.muted,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Saved on this device. Device backups may include your notes.',
                          style: TextStyle(
                            color: p.muted,
                            fontSize: 13.5,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else ...[
            SizedBox(height: searching ? 0 : 16),
            TextField(
              key: _searchKey,
              controller: _query,
              autocorrect: false,
              enableIMEPersonalizedLearning: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.search,
              textDirection: _direction(_query.text),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Search reflections',
                hintText: 'Words, surah or 2:255',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(_query.clear),
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.only(left: 6, top: 8),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    count == 0
                        ? 'No matching reflections'
                        : '$count ${count == 1 ? 'reflection' : 'reflections'}',
                    style: AppPalette.heading(18, color: p.text),
                  ),
                  if (count > 1)
                    TextButton.icon(
                      icon: const Icon(Icons.sort_rounded, size: 18),
                      label: Text(_byVerse ? 'Quran order' : 'Recent'),
                      onPressed: () => setState(() => _byVerse = !_byVerse),
                    ),
                ],
              ),
            ),
            if (searching && count == 0)
              const Padding(
                padding: EdgeInsets.only(left: 6, top: 10),
                child: Text(
                  'Try a different word, surah name or reference such as 2:255.',
                ),
              ),
            if (wide && preview != null)
              Padding(padding: const EdgeInsets.only(top: 14), child: preview),
          ],
        ],
      ),
    );
    final body = entries.isEmpty
        ? SliverPadding(
            padding: EdgeInsets.fromLTRB(16, wide ? 8 : 0, 16, 24),
            sliver: SliverToBoxAdapter(
              child: _AyahPreview(
                widget.surah,
                widget.ayah,
                _label(widget.mushaf, widget.surah, widget.ayah),
              ),
            ),
          )
        : SliverPadding(
            padding: EdgeInsets.fromLTRB(16, wide ? 8 : 0, 16, 24),
            sliver: SliverList.separated(
              itemCount: count,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final entry = ordered[index];
                return _ReflectionCard(
                  entry: entry,
                  query: _query.text,
                  label: _label(widget.mushaf, entry.surah, entry.ayah),
                  onEdit: () =>
                      _edit(entry.surah, entry.ayah, lastMatch: count == 1),
                  onOpen: () =>
                      Navigator.pop(context, (entry.surah, entry.ayah)),
                );
              },
            ),
          );
    Widget pane(List<Widget> slivers) => CustomScrollView(
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: slivers,
    );
    return wide
        ? Row(
            children: [
              Expanded(flex: 41, child: pane([header])),
              Expanded(flex: 59, child: pane([body])),
            ],
          )
        : pane([
            header,
            body,
            if (preview != null)
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverToBoxAdapter(child: preview),
              ),
          ]);
  }
}

class _ReflectionCard extends StatelessWidget {
  const _ReflectionCard({
    required this.entry,
    required this.query,
    required this.label,
    required this.onEdit,
    required this.onOpen,
  });

  final Reflection entry;
  final String query;
  final String label;
  final VoidCallback onEdit, onOpen;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final snippet = entry.excerpt(query);
    return Material(
      color: p.surfaceRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 14, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        color: p.accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 15.5,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit reflection on ${entry.reference}',
                    onPressed: onEdit,
                    icon: Icon(Icons.edit_outlined, size: 19, color: p.gold),
                  ),
                ],
              ),
              Text.rich(
                TextSpan(
                  text: snippet.before,
                  children: [
                    if (snippet.match.isNotEmpty) ...[
                      TextSpan(
                        text: snippet.match,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          backgroundColor: AppPalette.champagne.withValues(
                            alpha: p.isDark ? .25 : .55,
                          ),
                        ),
                      ),
                      TextSpan(text: snippet.after),
                    ],
                  ],
                ),
                textDirection: _direction(entry.body),
                style: TextStyle(
                  color: p.surfaceText,
                  fontSize: 16,
                  height: 1.55,
                  letterSpacing: 0,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: query.trim().isEmpty ? 4 : 7,
              ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 2),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatShortDate(entry.updated),
                    style: TextStyle(fontSize: 13, color: p.surfaceMuted),
                  ),
                  TextButton.icon(
                    onPressed: onOpen,
                    icon: const Icon(Icons.menu_book_rounded, size: 19),
                    label: Text('Open ${entry.reference}'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReadError extends StatelessWidget {
  const _ReadError({required this.retry});
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const Text(
            'Couldn’t load your reflections.',
            textAlign: TextAlign.center,
          ),
          TextButton(onPressed: retry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}
