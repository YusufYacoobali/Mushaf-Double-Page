import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../components/nav_tile.dart';
import '../components/navigation_list_view.dart';
import '../models/quran_audio.dart' show quranAyahCounts;
import '../utils/app_palette.dart';
import '../utils/surah_mapper.dart';
import 'selection_summary.dart';

/// Edit a draft. Switching tabs keeps both selections, while closing without
/// saving leaves the learner's existing passages alone.
class MemorisationPicker extends StatefulWidget {
  const MemorisationPicker({
    super.key,
    required this.mushaf,
    required this.surahs,
    required this.juz,
  });

  final String mushaf;
  final Set<int> surahs, juz;

  @override
  State<MemorisationPicker> createState() => _MemorisationPickerState();
}

class _MemorisationPickerState extends State<MemorisationPicker> {
  late final _surahs = {...widget.surahs};
  late final _juz = {...widget.juz};
  final _search = TextEditingController();
  final _searchKey = GlobalKey();
  bool _showJuz = false;

  // Reopening puts previously chosen surahs first. Keep that order fixed
  // during the edit so rows never jump under the user's fingers.
  late final _all =
      getSurahRanges(widget.mushaf).where((s) => s.surah > 0).toList()
        ..sort((a, b) {
          final first = widget.surahs.contains(a.surah);
          final second = widget.surahs.contains(b.surah);
          return first == second
              ? a.surah.compareTo(b.surah)
              : first
              ? -1
              : 1;
        });

  bool get _empty => _surahs.isEmpty && _juz.isEmpty;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggle(Set<int> group, int number) {
    setState(() {
      if (!group.add(number)) group.remove(number);
    });
  }

  void _clear() {
    _search.clear();
    setState(() {
      _surahs.clear();
      _juz.clear();
    });
  }

  void _switch(int index) {
    FocusScope.of(context).unfocus();
    setState(() => _showJuz = index == 1);
  }

  Widget _tabs() => GlassSegments(
    labels: const ['Surahs', 'Juz'],
    index: _showJuz ? 1 : 0,
    onChanged: _switch,
  );

  Widget _searchBox(BuildContext context) => TextField(
    key: _searchKey,
    controller: _search,
    textInputAction: TextInputAction.search,
    autocorrect: false,
    enableSuggestions: false,
    scrollPadding: EdgeInsets.zero,
    onChanged: (_) => setState(() {}),
    onTapUpOutside: (_) => FocusScope.of(context).unfocus(),
    decoration: InputDecoration(
      hintText: 'Search by name or number',
      hintStyle: const TextStyle(fontSize: 14),
      prefixIcon: const Icon(Icons.search_rounded),
      isDense: true,
      suffixIcon: _search.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              onPressed: () => setState(_search.clear),
              icon: const Icon(Icons.close_rounded),
            ),
    ),
  );

  // Accept the spellings people type as well as the printed transliterations.
  // This is applied only to the name lookup, never to the text of an ayah.
  static String _fold(String value) => value
      .toLowerCase()
      .replaceAllMapped(
        RegExp('[٠-٩۰-۹]'),
        (m) => '${m[0]!.codeUnitAt(0) & 15}',
      )
      .replaceAll(RegExp(r"[\s.'’\-]"), '')
      .replaceAll('ee', 'i')
      .replaceAll('oo', 'u')
      .replaceAll('aa', 'a');

  Widget _surahList(BuildContext context) {
    final p = AppPalette.of(context);
    final large = MediaQuery.textScalerOf(context).scale(16) > 23;
    final query = _fold(_search.text);
    final number = int.tryParse(query);
    final rows = query.isEmpty
        ? _all
        : _all
              .where(
                (s) => number != null
                    ? number == s.surah
                    : _fold(s.name).contains(query) ||
                          _fold(s.english).contains(query),
              )
              .toList();
    if (rows.isEmpty) {
      return const Center(child: Text('No matching surahs'));
    }
    return NavigationListView(
      key: ValueKey(query),
      storageKey: 'memorisation-surahs-$query',
      itemCount: rows.length,
      itemBuilder: (_, i) {
        final s = rows[i];
        final selected = _surahs.contains(s.surah);
        return NavTile(
          key: ValueKey('surah-${s.surah}'),
          number: s.surah,
          title: s.name,
          englishTitle: large
              ? null
              : s.english == s.name
              ? '${quranAyahCounts[s.surah - 1]} ayahs'
              : s.english,
          selected: selected,
          trailing: Icon(
            selected ? Icons.check_circle_rounded : Icons.circle_outlined,
            color: selected
                ? AppPalette.blackDark.accent
                : p.surfaceMuted.withValues(alpha: .6),
          ),
          onTap: () => _toggle(_surahs, s.surah),
        );
      },
    );
  }

  Widget _juzGrid(BuildContext context) {
    final p = AppPalette.of(context);
    final size = MediaQuery.textScalerOf(context).scale(17);
    return LayoutBuilder(
      builder: (ctx, box) {
        final columns = box.maxWidth >= 620
            ? 10
            : box.maxWidth >= 490
            ? 6
            : 5;
        final gap = box.maxWidth < 360 ? 6.0 : 8.0;
        final rows = 30 ~/ columns;
        final height = ((box.maxHeight - gap * (rows - 1)) / rows).clamp(
          48.0,
          86.0,
        );
        return SingleChildScrollView(
          key: const PageStorageKey('memorisation-juz'),
          child: Column(
            children: [
              for (var row = 0; row < rows; row++) ...[
                if (row > 0) SizedBox(height: gap),
                Row(
                  children: [
                    for (var col = 0; col < columns; col++) ...[
                      if (col > 0) SizedBox(width: gap),
                      Expanded(
                        child: _juzCell(
                          p,
                          1 + row * columns + col,
                          height,
                          size,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _juzCell(AppPalette p, int number, double height, double size) {
    final selected = _juz.contains(number);
    final gold = AppPalette.blackDark.accent;
    final ink = selected ? gold : p.surfaceText;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? AppPalette.blackDark.surface
            : p.surfaceRaised.withValues(alpha: .84),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: selected ? gold : p.border),
          borderRadius: BorderRadius.circular(17),
        ),
        child: InkWell(
          key: ValueKey('juz-$number'),
          onTap: () => _toggle(_juz, number),
          child: SizedBox(
            height: height,
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$number',
                        semanticsLabel: 'Juz $number',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: ink,
                        ),
                      ),
                    ),
                  ),
                ),
                if (selected && size <= 24)
                  Positioned(
                    top: 5,
                    right: 7,
                    child: Icon(Icons.check_rounded, color: gold, size: 14),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context) {
    final p = AppPalette.of(context);
    final clearing =
        _empty && (widget.surahs.isNotEmpty || widget.juz.isNotEmpty);
    final text = clearing
        ? 'Clear saved passages?'
        : _empty
        ? 'Select surahs or Juz'
        : selectionSummary(widget.mushaf, _surahs, _juz);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: _empty ? p.muted : p.text,
              ),
            ),
          ),
          const SizedBox(width: 12),
          FilledButton(
            onPressed: _empty && !clearing
                ? null
                : () => Navigator.pop(context, (_surahs, _juz)),
            child: Text(clearing ? 'Clear' : 'Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 860,
    child: Builder(
      builder: (context) {
        final size = MediaQuery.sizeOf(context);
        final short = size.width >= 500 && size.height < 500;
        final keyboard = MediaQuery.viewInsetsOf(context).bottom;
        final compact =
            !_showJuz && keyboard > 0 && size.height - keyboard < 390;
        final search = _searchBox(context);
        final summary = _summary(context);
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: compact
              ? null
              : glassAppBar(
                  context,
                  'Choose passages',
                  titleContent: short ? _tabs() : null,
                  actions: [
                    IconButton(
                      tooltip: 'Clear all',
                      icon: const Icon(Icons.deselect_rounded),
                      onPressed: _empty ? null : _clear,
                    ),
                  ],
                ),
          body: LayoutBuilder(
            builder: (ctx, box) {
              if (compact && short) {
                return Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.only(left: 16),
                        child: Column(children: [search, summary]),
                      ),
                    ),
                    Expanded(child: _surahList(context)),
                  ],
                );
              }
              return Column(
                children: [
                  if (!short && !compact)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: _tabs(),
                    ),
                  if (!_showJuz)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: search,
                    ),
                  Expanded(
                    child: _showJuz
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _juzGrid(context),
                          )
                        : _surahList(context),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: summary,
                  ),
                ],
              );
            },
          ),
        );
      },
    ),
  );
}
