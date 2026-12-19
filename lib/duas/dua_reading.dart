import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../progress/journey_tracking.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/arabic_text_manager.dart';
import '../utils/quran_arabic_style.dart';
import '../utils/translation_manager.dart';
import '../utils/translation_preferences.dart';
import 'quran_duas.dart';

class DuaReading extends StatefulWidget {
  const DuaReading({
    super.key,
    required this.dua,
    required this.citation,
    required this.favourite,
    required this.source,
    required this.onSourceChanged,
  });

  final QuranDua dua;
  final String citation;
  final Widget favourite;
  final String? source;
  final ValueChanged<String> onSourceChanged;

  @override
  State<DuaReading> createState() => _DuaReadingState();
}

typedef _Passage = ({
  TranslationPreferencesData prefs,
  String source,
  Map<int, String> arabic,
  Map<int, String> translation,
});

class _DuaReadingState extends State<DuaReading> {
  late String? _source = widget.source;
  late Future<_Passage> _passage = _load();
  final _seen = <String>{};

  Future<_Passage> _load() async {
    final prefs = await TranslationPreferences.load();
    final source =
        _source ??
        prefs.translations.firstWhere(
          TranslationManager.sources.containsKey,
          orElse: () => 'Saheeh International',
        );
    final dua = widget.dua;
    await TranslationManager.loadSource(source);
    final arabic = await ArabicTextManager.getSurah(
      dua.surah,
      source: prefs.arabicScript,
    );
    final translation = TranslationManager.getSurah(dua.surah, source: source);
    for (var ayah = dua.first; ayah <= dua.last; ayah++) {
      if ((arabic[ayah] ?? '').trim().isEmpty ||
          (translation[ayah] ?? '').trim().isEmpty) {
        throw StateError('Missing text for ${dua.surah}:$ayah');
      }
    }
    return (
      prefs: prefs,
      source: source,
      arabic: arabic,
      translation: translation,
    );
  }

  Future<void> _chooseSource(String current) async {
    final source = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      sheetAnimationStyle: AppMotion.style(context),
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
          children: [
            for (final label in TranslationManager.sources.keys)
              ListTile(
                title: Text(label),
                selected: label == current,
                trailing: label == current
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(context, label),
              ),
          ],
        ),
      ),
    );
    if (!mounted || source == null || current == source) return;
    // A comparison here never changes the sources selected in Study.
    widget.onSourceChanged(source);
    setState(() {
      _source = source;
      _passage = _load();
    });
  }

  @override
  Widget build(BuildContext context) => AdaptiveSurface(
    maxWidth: 680,
    child: Builder(
      builder: (context) {
        final palette = AppPalette.of(context);
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            'Quranic duas',
            actions: [widget.favourite],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.dua.title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                    color: palette.text,
                    letterSpacing: -.6,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.citation,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: palette.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 18),
                FutureBuilder(
                  future: _passage,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }
                    final passage = snapshot.data;
                    if (passage == null) {
                      return Column(
                        children: [
                          const Text(
                            'This passage could not be loaded.',
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            onPressed: () => setState(() => _passage = _load()),
                            child: const Text('Try again'),
                          ),
                        ],
                      );
                    }
                    return GlassPanel(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 6, 18, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextButton(
                              onPressed: () => _chooseSource(passage.source),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Flexible(
                                    child: Text(
                                      passage.source,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                  const Icon(Icons.expand_more_rounded),
                                ],
                              ),
                            ),
                            if (passage.prefs.arabicScript == 'indopak' &&
                                widget.dua.surah == 1)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 14),
                                child: Text(
                                  'References count Bismillah as 1:1. The printed '
                                  'Indo-Pak markers in Al-Fatiha use a different numbering.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    height: 1.5,
                                    color: palette.surfaceText,
                                  ),
                                ),
                              ),
                            for (
                              var n = widget.dua.first;
                              n <= widget.dua.last;
                              n++
                            ) ...[
                              const Divider(),
                              _verse(palette, passage, n),
                              if (n != widget.dua.last)
                                const SizedBox(height: 18),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text(
                    'Read in context',
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );

  Widget _verse(AppPalette palette, _Passage passage, int ayah) {
    final dua = widget.dua;
    final reference = '${dua.surah}:$ayah';
    final urdu = passage.source.contains('Urdu');
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dua.first != dua.last)
            Text(
              reference,
              style: TextStyle(
                color: palette.accent,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          Text(
            passage.arabic[ayah]!,
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.right,
            style: QuranArabicStyle.ayah(
              script: passage.prefs.arabicScript,
              fontSize: passage.prefs.fontSize,
              color: palette.surfaceText,
              sizeBoost: 4,
            ),
          ),
          const SizedBox(height: 12),
          TranslationExposure(
            verse: reference,
            seen: _seen,
            child: SelectableText(
              passage.translation[ayah]!,
              textDirection: urdu ? TextDirection.rtl : TextDirection.ltr,
              style: TextStyle(
                height: urdu ? 1.9 : 1.55,
                fontFamily: urdu ? 'NotoNaskh' : null,
                fontSize: switch (passage.prefs.fontSize) {
                  'Small' => 14,
                  'Large' => 19,
                  _ => 16,
                },
                color: palette.surfaceText,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
