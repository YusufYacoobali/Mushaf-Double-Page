import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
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
  late Future<List<Reflection>> _entries = ReflectionStore.all();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _reload() => setState(() {
    _entries = ReflectionStore.all();
  });

  Future<void> _edit(int surah, int ayah) async {
    FocusScope.of(context).unfocus();
    final changed = await _openEditor(context, widget.mushaf, surah, ayah);
    if (mounted && changed != null) {
      _query.clear();
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 680,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(context, 'Reflections'),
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
    final matches = Reflection.search(entries, _query.text);
    final count = matches.length;
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          sliver: SliverList.list(
            children: [
              Material(
                color: p.accent,
                borderRadius: BorderRadius.circular(24),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _edit(widget.surah, widget.ayah),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.edit_note_rounded,
                          color: p.onAccent,
                          size: 30,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                current ? 'Edit reflection' : 'New reflection',
                                style: TextStyle(
                                  color: p.onAccent,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _label(
                                  widget.mushaf,
                                  widget.surah,
                                  widget.ayah,
                                ),
                                style: TextStyle(color: p.onAccent),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: p.onAccent),
                      ],
                    ),
                  ),
                ),
              ),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 28, 12, 8),
                  child: Text(
                    'Write here or tap the pen beside any ayah in Study. Reflections are saved in the app across editions. Device backups may include them.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.text, fontSize: 15, height: 1.6),
                  ),
                )
              else ...[
                const SizedBox(height: 16),
                TextField(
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
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    count == 0
                        ? 'No matching reflections'
                        : '$count ${count == 1 ? 'reflection' : 'reflections'} · On this device',
                    style: TextStyle(
                      color: p.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          sliver: SliverList.separated(
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final entry = matches[index];
              return _ReflectionCard(
                entry: entry,
                label: _label(widget.mushaf, entry.surah, entry.ayah),
                onEdit: () => _edit(entry.surah, entry.ayah),
                onOpen: () => Navigator.pop(context, (entry.surah, entry.ayah)),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ReflectionCard extends StatelessWidget {
  const _ReflectionCard({
    required this.entry,
    required this.label,
    required this.onEdit,
    required this.onOpen,
  });

  final Reflection entry;
  final String label;
  final VoidCallback onEdit, onOpen;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Material(
      color: p.surfaceRaised,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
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
                        fontSize: 15,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Edit reflection on ${entry.reference}',
                    onPressed: onEdit,
                    icon: Icon(
                      Icons.edit_outlined,
                      size: 20,
                      color: p.surfaceMuted,
                    ),
                  ),
                ],
              ),
              Text(
                entry.body,
                textDirection: _direction(entry.body),
                style: TextStyle(
                  color: p.surfaceText,
                  fontSize: 16,
                  height: 1.55,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 4,
              ),
              const SizedBox(height: 10),
              const Divider(),
              const SizedBox(height: 6),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatShortDate(entry.updated),
                    style: TextStyle(fontSize: 12.5, color: p.surfaceMuted),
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
