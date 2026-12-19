import 'package:flutter/material.dart';

import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'adaptive_surface.dart';
import 'glass.dart';

/// Compares visible features of a printed copy with bundled sample pages.
/// A result opens a preview. It never downloads pages or changes the reader.
class EditionMatcher extends StatefulWidget {
  const EditionMatcher({super.key, this.preview, this.initialMadani});

  final bool? initialMadani;
  final Future<MushafEdition?> Function(BuildContext, MushafEdition)? preview;

  @override
  State<EditionMatcher> createState() => _EditionMatcherState();
}

class _EditionMatcherState extends State<EditionMatcher> {
  static final _editions = MushafEdition.all.where((e) => !e.legacy).toList();
  static final _lines = [
    0,
    ...(_editions.map((e) => e.lines).toSet().toList()..sort()),
  ];
  late int _script = switch (widget.initialMadani) {
    null => 0,
    false => 1,
    true => 2,
  };
  int _line = 0;
  int _tajweed = 0;

  // Decorative borders and coloured verse numbers alone don't indicate the
  // colour-coded pronunciation marks used in these Tajweed editions.
  bool _coloured(MushafEdition e) => e.id.contains('tajweed');

  List<String> _differences(MushafEdition e) => [
    if (_script != 0 && e.isMadani != (_script == 2)) 'script',
    if (_line != 0 && e.lines != _lines[_line]) 'line count',
    if (_tajweed != 0 && _coloured(e) != (_tajweed == 1)) 'tajweed colours',
  ];

  Future<void> _show(MushafEdition edition) async {
    final preview = widget.preview;
    final selected = preview == null
        ? edition
        : await preview(context, edition);
    if (mounted &&
        selected != null &&
        ModalRoute.isCurrentOf(context) == true) {
      Navigator.pop(context, selected);
    }
  }

  void _reset() => setState(() => _script = _line = _tajweed = 0);

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final ink = palette.accent;
    final differences = {for (final e in _editions) e: _differences(e)};
    final closest = differences.values
        .map((v) => v.length)
        .reduce((a, b) => a < b ? a : b);
    final results = _editions
        .where((e) => differences[e]!.length == closest)
        .toList();
    // Within a near match, prefer the requested script and closest line count.
    if (closest > 0) {
      int distance(MushafEdition e) =>
          (differences[e]!.contains('script') ? 100 : 0) +
          (_line == 0 ? 0 : (e.lines - _lines[_line]).abs());
      results.sort((a, b) => distance(a).compareTo(distance(b)));
    }
    final largeType = MediaQuery.textScalerOf(context).scale(14) > 19;
    final fullSample =
        results.length == 1 &&
        !largeType &&
        MediaQuery.sizeOf(context).width >= 360;
    final summary = closest > 0
        ? results.length == 1
              ? 'No exact match · 1 close alternative'
              : 'No exact match · ${results.length} closest editions'
        : _script + _line + _tajweed == 0
        ? 'All ${results.length} editions'
        : results.length == 1
        ? '1 possible match'
        : '${results.length} possible matches';
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Count lines on a full page. Choose Any if unsure.',
          style: TextStyle(
            fontSize: 14,
            height: 1.42,
            letterSpacing: 0,
            color: palette.muted,
          ),
        ),
        const SizedBox(height: 14),
        _question(
          'Script',
          ['Any', 'Indo-Pak', 'Madani'],
          _script,
          (i) => setState(() => _script = i),
        ),
        _question(
          'Lines of text',
          ['Any', for (final n in _lines.skip(1)) '$n'],
          _line,
          (i) => setState(() => _line = i),
        ),
        _question(
          'Colour-coded tajweed',
          ['Any', 'Yes', 'No'],
          _tajweed,
          (i) => setState(() => _tajweed = i),
        ),
      ],
    );
    final matches = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(summary, style: AppPalette.heading(20, color: ink)),
        ),
        const SizedBox(height: 4),
        Text(
          closest > 0
              ? 'Each sample shows what would change.'
              : 'Tap a sample to check the script and layout.',
          style: TextStyle(
            color: palette.muted,
            fontSize: 14,
            height: 1.4,
            letterSpacing: 0,
          ),
        ),
        const SizedBox(height: 12),
        for (final edition in results)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: GlassPanel(
              radius: 22,
              child: InkWell(
                key: ValueKey('match-${edition.id}'),
                onTap: () => _show(edition),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(
                          fullSample ? 3 : 10,
                        ),
                        child: Image.asset(
                          edition.preview,
                          width: fullSample ? 130 : (largeType ? 58 : 92),
                          height: fullSample ? 204 : 96,
                          cacheWidth: 420,
                          fit: fullSample ? BoxFit.contain : BoxFit.cover,
                          alignment: Alignment.topCenter,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              edition.name,
                              style: TextStyle(
                                fontSize: 16,
                                height: 1.3,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w600,
                                color: palette.surfaceText,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${edition.lines} lines · ${_coloured(edition) ? "Colour tajweed" : "No colour coding"}',
                              style: TextStyle(
                                fontSize: 13,
                                color: Color.lerp(
                                  palette.surfaceMuted,
                                  palette.surfaceText,
                                  .5,
                                ),
                              ),
                            ),
                            if (closest > 0) ...[
                              const SizedBox(height: 5),
                              Text(
                                "Different ${differences[edition]!.join(', ')}",
                                style: TextStyle(
                                  color: palette.gold,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: ink),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
    return AdaptiveSurface(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: glassAppBar(
          context,
          'Match my Mushaf',
          actions: [
            IconButton(
              tooltip: 'Reset choices',
              onPressed: _reset,
              icon: const Icon(Icons.restart_alt_rounded),
            ),
          ],
        ),
        body: LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth >= 660) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final pane in [controls, matches])
                    Expanded(
                      child: SingleChildScrollView(
                        key: pane == matches
                            ? ValueKey((_script, _line, _tajweed))
                            : null,
                        primary: false,
                        padding: const EdgeInsets.all(14),
                        child: pane,
                      ),
                    ),
                ],
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
              child: Column(
                children: [controls, const SizedBox(height: 6), matches],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _question(
    String title,
    List<String> options,
    int selected,
    ValueChanged<int> choose,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 6),
        if (MediaQuery.textScalerOf(context).scale(14) > 19)
          Wrap(
            spacing: 8,
            children: [
              for (var i = 0; i < options.length; i++)
                ChoiceChip(
                  label: Text(options[i]),
                  selected: selected == i,
                  onSelected: (_) => choose(i),
                ),
            ],
          )
        else
          GlassSegments(labels: options, index: selected, onChanged: choose),
      ],
    ),
  );
}
