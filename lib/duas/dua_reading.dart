import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../plan/khatm_cover.dart';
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
    required this.collection,
    required this.sequence,
    this.showTranslation = true,
    this.onVisibilityChanged,
    this.previous,
    this.next,
  });

  final String collection, sequence;
  final bool showTranslation;
  final ValueChanged<bool>? onVisibilityChanged;
  final VoidCallback? previous, next;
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
  late bool _showTranslation = widget.showTranslation;

  void _toggleTranslation() {
    setState(() => _showTranslation = !_showTranslation);
    widget.onVisibilityChanged?.call(_showTranslation);
  }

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
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: LayoutBuilder(
            builder: (context, box) {
              final p = AppPalette.of(context);
              final pair =
                  box.maxWidth >= 530 &&
                  MediaQuery.textScalerOf(context).scale(14) < 18;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Choose a translation',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: p.text,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'For this visit to Quranic duas',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: p.surfaceMuted, fontSize: 13),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final label in TranslationManager.sources.keys)
                        SizedBox(
                          width: pair ? (box.maxWidth - 8) / 2 : box.maxWidth,
                          child: Material(
                            color: label == current
                                ? p.accentSoft
                                : p.surfaceRaised,
                            borderRadius: BorderRadius.circular(17),
                            clipBehavior: Clip.antiAlias,
                            child: ListTile(
                              title: Text(label),
                              selected: label == current,
                              trailing: label == current
                                  ? const Icon(Icons.check_circle_rounded)
                                  : null,
                              onTap: () => Navigator.pop(context, label),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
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
    maxWidth: 960,
    child: Builder(
      builder: (context) {
        final p = AppPalette.of(context);
        return Scaffold(
          backgroundColor: Colors.transparent,
          appBar: glassAppBar(
            context,
            'Quranic duas',
            actions: [widget.favourite],
          ),
          body: FutureBuilder(
            future: _passage,
            builder: (context, snapshot) {
              final passage = snapshot.data;
              final wide =
                  MediaQuery.sizeOf(context).width >= 640 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 22;
              final summary = [
                KhatmHeading(
                  label: widget.next == null && widget.previous == null
                      ? widget.collection
                      : '${widget.collection} · ${widget.sequence}',
                  title: widget.dua.title,
                  detail: widget.citation,
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.next != null || widget.previous != null)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Previous dua',
                            onPressed: widget.previous,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          IconButton(
                            tooltip: 'Next dua',
                            onPressed: widget.next,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                    if (passage != null)
                      if (!_showTranslation)
                        Tooltip(
                          message: 'Show translation',
                          child: TextButton.icon(
                            icon: const Icon(Icons.visibility_outlined),
                            onPressed: _toggleTranslation,
                            label: const Text('Show translation'),
                          ),
                        )
                      else
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: TextButton(
                                onPressed: () => _chooseSource(passage.source),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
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
                            ),
                            IconButton(
                              tooltip: 'Hide translation',
                              icon: const Icon(Icons.visibility_off_outlined),
                              onPressed: _toggleTranslation,
                            ),
                          ],
                        ),
                  ],
                ),
              ];
              final content = snapshot.connectionState != ConnectionState.done
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : passage == null
                  ? Column(
                      children: [
                        const Text(
                          'This passage could not be loaded.',
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          onPressed: () => setState(() {
                            _passage = _load();
                          }),
                          child: const Text('Try again'),
                        ),
                      ],
                    )
                  : _reading(p, passage);
              final read = FilledButton.icon(
                onPressed: () => Navigator.pop(context, true),
                icon: const Icon(Icons.menu_book_rounded, size: 20),
                label: const Text(
                  'Read in context',
                  textAlign: TextAlign.center,
                ),
              );
              Widget scroll(List<Widget> children) => SingleChildScrollView(
                primary: false,
                padding: const EdgeInsets.fromLTRB(0, 6, 0, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: children,
                ),
              );
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: wide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(flex: 42, child: scroll([...summary, read])),
                          const SizedBox(width: 16),
                          Expanded(flex: 58, child: scroll([content])),
                        ],
                      )
                    : MediaQuery.sizeOf(context).height >= 520 &&
                          MediaQuery.textScalerOf(context).scale(14) <= 21
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: scroll([...summary, content])),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: read,
                          ),
                        ],
                      )
                    : scroll([
                        ...summary,
                        content,
                        const SizedBox(height: 16),
                        read,
                      ]),
              );
            },
          ),
        );
      },
    ),
  );

  Widget _reading(AppPalette palette, _Passage passage) => Material(
    borderRadius: BorderRadius.circular(24),
    color: palette.surfaceRaised,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (passage.prefs.arabicScript == 'indopak' && widget.dua.surah == 1)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'References count Bismillah as 1:1. The printed Indo-Pak markers in Al-Fatiha use a different numbering.',
                style: TextStyle(
                  fontSize: 14,
                  height: 1.5,
                  color: palette.surfaceText,
                ),
              ),
            ),
          for (var n = widget.dua.first; n <= widget.dua.last; n++) ...[
            if (n != widget.dua.first) const Divider(height: 20),
            _verse(palette, passage, n),
          ],
        ],
      ),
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
          if (_showTranslation) ...[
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
                    'Small' => urdu ? 18 : 14,
                    'Large' => urdu ? 23 : 19,
                    _ => urdu ? 20 : 16,
                  },
                  color: palette.surfaceText,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
