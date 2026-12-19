import 'package:flutter/material.dart';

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
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Pages ${turn.printed}–${turn.printed + 1}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Close text',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            FutureBuilder(
              future: verses,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Text('Arabic text unavailable.');
                }
                final data = snapshot.data;
                if (data == null) return const LinearProgressIndicator();
                final p = AppPalette.of(context);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final ayah in data.ayahs) ...[
                      const SizedBox(height: 16),
                      Text(
                        ayah.label,
                        style: TextStyle(
                          color: p.accent,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        ayah.text,
                        textDirection: TextDirection.rtl,
                        style: QuranArabicStyle.ayah(
                          script: data.script,
                          fontSize: data.fontSize,
                          color: p.surfaceText,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
        ),
      ),
    ),
  );
}

typedef _Ayah = ({String label, String text});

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
    if (text == null || text.isEmpty) throw StateError('Missing ayah');
    final side = turn.continues
        ? 'Across both pages'
        : verse == turn.ending
        ? 'End of page ${turn.printed}'
        : 'Start of page ${turn.printed + 1}';
    ayahs.add((label: '$side · ${verse.surah}:${verse.ayah}', text: text));
  }
  return (script: prefs.script, fontSize: prefs.fontSize, ayahs: ayahs);
}
