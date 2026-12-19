import 'package:flutter/material.dart';

import '../practice/recall_cover.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/quran_arabic_style.dart';
import 'page_turn.dart';

/// An accessible alternative to the two scans, available only after recall.
/// Never infer a word break from a page boundary, even for a split ayah.
Future<void> showTurnText(BuildContext context, PageTurn turn) async {
  late final verses = _load(turn);
  await showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: AppMotion.style(context),
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 820),
    builder: (context) {
      final palette = AppPalette.of(context);
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pages ${turn.printed}–${turn.printed + 1}',
                      style: AppPalette.heading(22, color: palette.surfaceText),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close text',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Flexible(
                child: SingleChildScrollView(
                  child: FutureBuilder(
                    future: verses,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Text('Arabic text unavailable.');
                      }
                      final data = snapshot.data;
                      if (data == null) return const LinearProgressIndicator();
                      final style = QuranArabicStyle.ayah(
                        script: data.script,
                        fontSize: data.fontSize,
                        color: palette.surfaceText,
                        sizeBoost: 8,
                      );
                      final sections = [
                        for (final verse in data.ayahs)
                          _section(verse, palette, style),
                      ];
                      if (sections.length == 1) return sections.single;
                      return LayoutBuilder(
                        builder: (context, box) {
                          if (box.maxWidth >=
                              MediaQuery.textScalerOf(context).scale(610)) {
                            return Row(
                              textDirection: TextDirection.rtl,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(child: sections.first),
                                const SizedBox(width: 12),
                                Expanded(child: sections.last),
                              ],
                            );
                          }
                          return Column(
                            children: [
                              sections.first,
                              const SizedBox(height: 12),
                              sections.last,
                            ],
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

typedef _Ayah = ({String label, String text});

Widget _section(_Ayah verse, AppPalette palette, TextStyle style) =>
    RecallPaper(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              verse.label,
              style: TextStyle(
                color: palette.accent,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            Divider(height: 16, color: palette.border),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 108),
              child: Center(
                child: SelectableText(
                  verse.text,
                  textDirection: TextDirection.rtl,
                  textAlign: TextAlign.center,
                  style: style,
                ),
              ),
            ),
          ],
        ),
      ),
    );

Future<({String script, String fontSize, List<_Ayah> ayahs})> _load(
  PageTurn turn,
) async {
  final prefs = await QuranArabicStyle.loadPrefs();
  final ayahs = <_Ayah>[];
  for (final verse in {turn.ending, turn.opening}) {
    final surah = await ArabicTextManager.getSurah(
      verse.surah,
      source: prefs.script,
    );
    final text = surah[verse.ayah];
    if (text == null || text.trim().isEmpty) throw StateError('Missing ayah');
    final side = turn.continues
        ? 'Across both pages'
        : verse == turn.ending
        ? 'End of page ${turn.printed}'
        : 'Start of page ${turn.printed + 1}';
    ayahs.add((label: '$side · ${verse.surah}:${verse.ayah}', text: text));
  }
  return (script: prefs.script, fontSize: prefs.fontSize, ayahs: ayahs);
}
