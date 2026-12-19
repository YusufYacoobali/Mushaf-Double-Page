import 'package:flutter/material.dart';

import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'adaptive_surface.dart';
import 'glass.dart';

/// Compares visible features of a printed copy with bundled sample pages.
/// A result opens a preview. It never downloads pages or changes the reader.
class EditionMatcher extends StatefulWidget {
  const EditionMatcher({super.key});

  @override
  State<EditionMatcher> createState() => _EditionMatcherState();
}

class _EditionMatcherState extends State<EditionMatcher> {
  static final _editions = MushafEdition.all.where((e) => !e.legacy).toList();
  static final _lines = [
    0,
    ...(_editions.map((e) => e.lines).toSet().toList()..sort()),
  ];
  int _script = 0;
  int _line = 0;
  int _tajweed = 0;

  // Decorative borders and coloured verse numbers alone don't indicate the
  // colour-coded pronunciation marks used in these Tajweed editions.
  bool _coloured(MushafEdition e) => e.id.contains('tajweed');

  int _differences(MushafEdition e) =>
      (_script != 0 && e.isMadani != (_script == 2) ? 1 : 0) +
      (_line != 0 && e.lines != _lines[_line] ? 1 : 0) +
      (_tajweed != 0 && _coloured(e) != (_tajweed == 1) ? 1 : 0);

  void _reset() => setState(() => _script = _line = _tajweed = 0);

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final ink = palette.isDark
        ? const Color(0xFF93D5C0)
        : const Color(0xFF155748);
    final closest = _editions.map(_differences).reduce((a, b) => a < b ? a : b);
    final results = _editions.where((e) => _differences(e) == closest).toList();
    final summary = closest > 0
        ? 'No exact match. These editions differ in one feature.'
        : _script + _line + _tajweed == 0
        ? 'All ${results.length} editions'
        : results.length == 1
        ? '1 possible match'
        : '${results.length} possible matches';
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Check a full page. Choose Any if you’re unsure.',
          style: TextStyle(fontSize: 14, height: 1.42, color: palette.text),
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
          child: Text(
            summary,
            style: TextStyle(
              color: ink,
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Preview a page to check the script and layout.',
          style: TextStyle(
            color: palette.text.withValues(alpha: .8),
            fontSize: 13,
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
                onTap: () => Navigator.pop(context, edition),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          edition.preview,
                          width: MediaQuery.textScalerOf(context).scale(14) > 19
                              ? 58
                              : 92,
                          height: 96,
                          cacheWidth: 420,
                          fit: BoxFit.cover,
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
                                fontWeight: FontWeight.w700,
                                color: palette.surfaceText,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              '${edition.lines} lines',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: ink,
                              ),
                            ),
                            Text(
                              _coloured(edition)
                                  ? 'Colour tajweed'
                                  : 'No colour coding',
                              style: TextStyle(
                                fontSize: 13,
                                color: palette.surfaceText.withValues(
                                  alpha: .82,
                                ),
                              ),
                            ),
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
