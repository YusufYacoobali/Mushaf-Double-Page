import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import '../../utils/app_palette.dart';
import '../../utils/tafseer_manager.dart';
import '../../utils/translation_manager.dart';
import '../../utils/translation_preferences.dart';
import '../glass.dart';

class TranslationSettingsSheet extends StatefulWidget {
  const TranslationSettingsSheet({
    super.key,
    required this.initial,
    required this.onApply,
  });
  final TranslationPreferencesData initial;
  final ValueChanged<TranslationPreferencesData> onApply;

  @override
  State<TranslationSettingsSheet> createState() =>
      _TranslationSettingsSheetState();
}

class _TranslationSettingsSheetState extends State<TranslationSettingsSheet> {
  late final _translations = List.of(widget.initial.translations);
  late final _tafseers = List.of(widget.initial.tafseers);
  late bool _showArabic = widget.initial.showArabic;
  late String _fontSize = widget.initial.fontSize;
  late String _arabicScript = widget.initial.arabicScript;

  void _toggleSource(List<String> sources, String label) {
    setState(() {
      if (!sources.remove(label)) sources.add(label);
    });
    // Keep source choices even when the reader swipes the sheet away.
    TranslationPreferences.saveSourceSelections(
      translations: List.of(_translations),
      tafseers: List.of(_tafseers),
    ).ignore();
  }

  void _apply() {
    final initial = widget.initial;
    if (initial.showArabic == _showArabic &&
        initial.fontSize == _fontSize &&
        initial.arabicScript == _arabicScript &&
        listEquals(initial.translations, _translations) &&
        listEquals(initial.tafseers, _tafseers)) {
      return;
    }
    widget.onApply(
      TranslationPreferencesData(
        translations: List.of(_translations),
        tafseers: List.of(_tafseers),
        showArabic: _showArabic,
        fontSize: _fontSize,
        arabicScript: _arabicScript,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final short = MediaQuery.sizeOf(context).height < 480;
    final header = Padding(
      padding: EdgeInsets.fromLTRB(20, short ? 6 : 12, 18, short ? 4 : 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 5,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          SizedBox(height: short ? 2 : 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Semantics(
                header: true,
                child: Text(
                  'Sources',
                  style: TextStyle(
                    color: p.text,
                    fontSize: 21,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        ],
      ),
    );
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _apply();
      },
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * (short ? .94 : .88),
        ),
        child: GlassSheet(
          child: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, bounds) {
                // Keep Done in reach while reading a long source list. In a
                // short window or at very large sizes, let the header scroll.
                final wide =
                    bounds.maxWidth >= 600 &&
                    MediaQuery.textScalerOf(context).scale(16) <= 20;
                final pinned =
                    (bounds.maxHeight >= 340 ||
                        (wide && bounds.maxHeight >= 250)) &&
                    MediaQuery.textScalerOf(context).scale(20) <= 34;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (pinned) ...[header, const Divider()],
                    Flexible(
                      child: Scrollbar(
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!pinned) header,
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  24,
                                ),
                                child: _options(p, wide),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _options(AppPalette p, bool wide) {
    Widget heading(String label) => Padding(
      padding: EdgeInsets.fromLTRB(4, wide ? 9 : 18, 4, wide ? 4 : 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(
            color: p.text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );

    Widget check(String label, bool checked, VoidCallback? action) =>
        CheckboxListTile(
          contentPadding: const EdgeInsetsDirectional.only(end: 8),
          controlAffinity: ListTileControlAffinity.leading,
          checkboxShape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          activeColor: p.accent,
          fillColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected) ? p.accent : null,
          ),
          checkColor: p.onAccent,
          value: checked,
          onChanged: action == null ? null : (_) => action(),
          title: Text(
            label,
            style: TextStyle(
              color: p.text,
              fontSize: 15,
              fontWeight: checked ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        );

    final display = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Display'),
        check(
          'Show Arabic text',
          _showArabic,
          () => setState(() => _showArabic = !_showArabic),
        ),
        if (_showArabic) ...[
          heading('Arabic script'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (id, label) in const [
                ('uthmani', 'Uthmani'),
                ('indopak', 'Indo-Pak'),
              ])
                _Choice(
                  label: label,
                  selected: _arabicScript == id,
                  onTap: () => setState(() => _arabicScript = id),
                ),
            ],
          ),
        ],
        heading('Font size'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final size in const ['Small', 'Medium', 'Large'])
              _Choice(
                label: size,
                selected: size == _fontSize,
                onTap: () => setState(() => _fontSize = size),
              ),
          ],
        ),
      ],
    );
    final sources = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading('Translation'),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
          child: Text(
            'Choose one or more sources to read together.',
            style: TextStyle(color: p.surfaceMuted, fontSize: 14),
          ),
        ),
        for (final src in TranslationManager.sources.keys)
          check(
            src,
            _translations.contains(src),
            _translations.length == 1 && _translations.single == src
                ? null
                : () => _toggleSource(_translations, src),
          ),
        const Divider(),
        heading('Tafseer'),
        for (final src in TafseerManager.sources.keys)
          check(
            src,
            _tafseers.contains(src),
            () => _toggleSource(_tafseers, src),
          ),
      ],
    );
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 9, child: display),
          const SizedBox(width: 16),
          Expanded(flex: 11, child: sources),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [display, const SizedBox(height: 20), const Divider(), sources],
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          backgroundColor: selected ? p.accent : p.surfaceRaised,
          foregroundColor: selected ? p.onAccent : p.surfaceText,
          side: BorderSide(color: selected ? p.accent : p.border),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
