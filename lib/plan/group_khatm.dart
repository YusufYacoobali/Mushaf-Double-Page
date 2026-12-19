import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../components/glass.dart';
import '../models/mushaf_edition.dart';
import '../utils/app_palette.dart';
import 'khatm_cover.dart';
import 'khatm_labels.dart';
import 'khatm_plan.dart';

/// Numbered assignments only. Group planning never writes to personal progress.
class GroupKhatm extends StatelessWidget {
  const GroupKhatm({
    super.key,
    required this.mushaf,
    required this.readers,
    required this.onChanged,
  });

  final String mushaf;
  final int readers;
  final ValueChanged<int> onChanged;

  String get _size {
    const fractions = ['', '¼', '½', '¾'];
    String juz(int quarters) => '${quarters ~/ 4}${fractions[quarters % 4]}';
    final min = KhatmDivision.quarters ~/ readers;
    return KhatmDivision.quarters % readers == 0
        ? '${juz(min)} juz each'
        : '${juz(min)} or ${juz(min + 1)} juz each';
  }

  Future<void> _copy(BuildContext context, String text, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
    } catch (_) {
      message = 'Couldn’t copy the reading. Please try again.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(duration: const Duration(seconds: 2), content: Text(message)),
      );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final division = KhatmDivision(
      portions: readers,
      madani: MushafEdition.of(mushaf).isMadani,
    );
    final convention = division.madani ? 'Madani' : 'Indo-Pak';
    final heading = [
      'Group khatm · $readers readers · $convention divisions',
      if (30 % readers != 0)
        'Some juz are split. Read from the first ayah through the last ayah shown.',
    ].join('\n');
    final assignments = [
      for (var i = 1; i <= readers; i++)
        (
          label:
              'Reader $i · ${juzLabel(division.boundary(i - 1), division.boundary(i))}',
          range: division.portion(i),
        ),
    ];
    String detail(ReadingRange range) =>
        '${namedVerse(range.first, mushaf)} to ${namedVerse(range.last, mushaf)}';
    String share(int index) {
      final item = assignments[index];
      return '${item.label}\n${detail(item.range)}';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KhatmHeading(
          label: 'Group khatm',
          title: '$readers readers',
          detail: _size,
        ),
        const SizedBox(height: 12),
        GlassPanel(
          child: Row(
            children: [
              IconButton(
                tooltip: 'One fewer reader',
                icon: const Icon(Icons.remove_rounded),
                onPressed: readers > 2 ? () => onChanged(readers - 1) : null,
              ),
              Expanded(
                child: Semantics(
                  label: 'Group size',
                  child: Slider(
                    min: 2,
                    max: 30,
                    divisions: 28,
                    value: readers.toDouble(),
                    label: '$readers',
                    semanticFormatterCallback: (value) =>
                        '${value.round()} readers',
                    onChanged: (value) => onChanged(value.round()),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'One more reader',
                icon: const Icon(Icons.add_rounded),
                onPressed: readers < 30 ? () => onChanged(readers + 1) : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => _copy(
            context,
            [heading, ...List.generate(readers, share)].join('\n\n'),
            'Copied all $readers assignments',
          ),
          icon: const Icon(Icons.copy_all_rounded),
          label: const Text('Copy all assignments'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
          child: Text(
            30 % readers == 0
                ? 'Tap a reading to open it. Follow the ayah numbers if your Mushaf differs from the $convention divisions.'
                : 'Some juz are split. Follow the exact ayah ranges below. Tap a reading to open it.',
            style: TextStyle(color: p.text, height: 1.5, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ),
        GlassPanel(
          child: Column(
            children: [
              for (var i = 0; i < readers; i++) ...[
                if (i != 0) const Divider(indent: 18, endIndent: 18),
                InkWell(
                  onTap: () => Navigator.pop<ReadingRange>(
                    context,
                    assignments[i].range,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 15, 8, 15),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                assignments[i].label,
                                style: TextStyle(
                                  color: p.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                detail(assignments[i].range),
                                style: const TextStyle(
                                  height: 1.45,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Copy reader ${i + 1} assignment',
                          icon: Icon(
                            Icons.copy_rounded,
                            size: 20,
                            color: p.accent,
                          ),
                          onPressed: () => _copy(
                            context,
                            '$heading\n\n${share(i)}',
                            'Copied assignment for reader ${i + 1}',
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
