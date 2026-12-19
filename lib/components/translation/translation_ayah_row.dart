import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../practice/practice_page.dart';
import '../../progress/journey_tracking.dart';
import '../../reflections/reflections_page.dart';
import '../../utils/app_motion.dart';
import '../../utils/app_palette.dart';
import '../../utils/quran_arabic_style.dart';
import '../../utils/translation_preferences.dart';
import 'translation_content.dart';

enum _Action { resume, copy, share, copyWithTafsir }

class TranslationAyahRow extends StatelessWidget {
  const TranslationAyahRow({
    super.key,
    required this.item,
    required this.mushaf,
    required this.preferences,
    required this.first,
    required this.last,
    required this.isFocused,
    required this.isBookmarked,
    required this.translationsSeen,
    required this.collapsedTranslations,
    required this.collapsedTafseers,
    required this.onBookmark,
    required this.onToggleTranslation,
    required this.onToggleTafseer,
    this.canBookmark = true,
    this.isPortionEnd = false,
    this.onOpenMushaf,
    this.onResumeHere,
    this.onCompare,
  });

  final TranslationAyah item;
  final String mushaf;
  final TranslationPreferencesData preferences;
  final bool first, last, isFocused, isBookmarked, canBookmark;
  final bool isPortionEnd;
  final Set<String> translationsSeen, collapsedTranslations, collapsedTafseers;
  final VoidCallback? onBookmark;
  final VoidCallback? onOpenMushaf, onCompare, onResumeHere;
  final ValueChanged<String> onToggleTranslation, onToggleTafseer;

  double get _size => switch (preferences.fontSize) {
    'Small' => 13,
    'Large' => 19,
    _ => 16,
  };

  bool get _hasTafsir =>
      item.tafseers.values.any((text) => text.trim().isNotEmpty);

  Future<void> _perform(BuildContext context, _Action action) async {
    if (action == _Action.resume) {
      onResumeHere?.call();
      return;
    }
    final share = action == _Action.share;
    final text = item.citation(
      includeArabic: preferences.showArabic,
      includeTafsir: action == _Action.copyWithTafsir,
    );
    String message;
    try {
      if (share) {
        // iPad popovers need the actual menu button's global bounds. An ayah
        // can be much taller than the viewport, particularly with tafsir open.
        final button = context.findRenderObject()! as RenderBox;
        await SharePlus.instance.share(
          ShareParams(
            text: text,
            sharePositionOrigin:
                button.localToGlobal(Offset.zero) & button.size,
          ),
        );
        return;
      }
      await Clipboard.setData(ClipboardData(text: text));
      message = 'Copied ${item.reference}';
    } catch (_) {
      message = share ? 'Couldn’t open sharing.' : 'Couldn’t copy the ayah.';
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 2)),
    );
  }

  Widget _menu(AppPalette p) {
    PopupMenuItem<_Action> action(_Action value, IconData icon, String title) =>
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Icon(icon, color: p.accent, size: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(title)),
            ],
          ),
        );

    return Builder(
      builder: (button) => PopupMenuButton<_Action>(
        tooltip: 'Actions for ${item.reference}',
        icon: const Icon(Icons.more_horiz_rounded),
        color: p.surfaceRaised,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        popUpAnimationStyle: AppMotion.style(button),
        onSelected: (value) => _perform(button, value),
        itemBuilder: (_) => [
          if (onResumeHere != null)
            action(_Action.resume, Icons.push_pin_outlined, 'Resume from here'),
          action(_Action.copy, Icons.copy_rounded, 'Copy ayah'),
          action(_Action.share, Icons.ios_share_rounded, 'Share ayah'),
          if (_hasTafsir)
            action(
              _Action.copyWithTafsir,
              Icons.library_books_outlined,
              'Copy with tafsir',
            ),
        ],
      ),
    );
  }

  Widget _reference(AppPalette p) {
    final badge = Material(
      color: isFocused ? p.accent : p.accentSoft,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpenMushaf ?? onResumeHere,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onOpenMushaf != null || onResumeHere != null) ...[
                Icon(
                  onOpenMushaf != null
                      ? Icons.menu_book_rounded
                      : isFocused
                      ? Icons.push_pin_rounded
                      : Icons.push_pin_outlined,
                  size: 17,
                  color: isFocused ? p.onAccent : p.accent,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  item.reference,
                  style: TextStyle(
                    fontSize: 14,
                    fontVariations: const [FontVariation('wght', 620)],
                    color: isFocused ? p.onAccent : p.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (onResumeHere != null) {
      return Tooltip(message: 'Resume from ${item.reference}', child: badge);
    }
    return onOpenMushaf == null
        ? badge
        : Tooltip(message: 'Open ${item.reference} in Mushaf', child: badge);
  }

  Widget _actions(BuildContext context, AppPalette p) {
    final ref = item.reference;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _reference(p),
        IconTheme(
          data: IconThemeData(color: p.surfaceText, size: 21),
          child: Wrap(
            children: [
              if (canBookmark)
                IconButton(
                  tooltip: isBookmarked
                      ? 'Remove bookmark for $ref'
                      : 'Bookmark $ref',
                  onPressed: onBookmark,
                  color: isBookmarked ? p.accent : p.surfaceText,
                  icon: Icon(
                    isBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                ),
              IconButton(
                tooltip: 'Reflect on $ref',
                onPressed: () => editReflection(
                  context,
                  mushaf: mushaf,
                  surah: item.surah,
                  ayah: item.ayah,
                ),
                icon: const Icon(Icons.draw_outlined),
              ),
              IconButton(
                tooltip: 'Practise from $ref',
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => PracticePage(
                      surah: item.surah,
                      ayah: item.ayah,
                      mushaf: mushaf,
                    ),
                  ),
                ),
                icon: const Icon(Icons.auto_stories_outlined),
              ),
              _menu(p),
            ],
          ),
        ),
      ],
    );
  }

  Widget _text(String value, AppPalette p, {required bool rtl}) =>
      SelectableText(
        value,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        textAlign: rtl ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontFamily: rtl ? 'NotoNaskh' : 'Inter',
          fontSize: rtl ? _size + 3 : _size,
          height: rtl ? 1.75 : 1.55,
          color: p.surfaceText,
        ),
      );

  // Arabic quotations are isolated by the source loader. Keep paragraphs in
  // one selectable run per direction, rather than a separate field per sentence.
  static final _arabic = RegExp(r'^[\u0600-\u06ff\ufb50-\ufdff\ufe70-\ufeff]');

  Iterable<Widget> _commentary(String text, AppPalette p, bool urdu) sync* {
    if (urdu) {
      yield _text(text, p, rtl: true);
      return;
    }
    final run = StringBuffer();
    var rtl = false;
    for (final paragraph in text.split('\n\n')) {
      if (paragraph.isEmpty) continue;
      final arabic = _arabic.hasMatch(paragraph);
      if (run.isNotEmpty && rtl != arabic) {
        yield _text(run.toString(), p, rtl: rtl);
        yield const SizedBox(height: 12);
        run.clear();
      }
      rtl = arabic;
      if (run.isNotEmpty) run.write('\n\n');
      run.write(paragraph);
    }
    if (run.isNotEmpty) yield _text(run.toString(), p, rtl: rtl);
  }

  Widget _source(AppPalette p, String name, {required bool tafsir}) {
    final key = '${item.reference}:$name';
    final text = (tafsir ? item.tafseers : item.translations)[name] ?? '';
    final collapsed = (tafsir ? collapsedTafseers : collapsedTranslations)
        .contains(key);
    final toggle = tafsir ? onToggleTafseer : onToggleTranslation;
    final urdu = name.contains('Urdu');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: !collapsed,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => toggle(key),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Row(
                children: [
                  if (tafsir) ...[
                    Icon(
                      Icons.library_books_outlined,
                      size: 18,
                      color: p.accent,
                    ),
                    const SizedBox(width: 7),
                  ],
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(
                        color: p.accent,
                        fontSize: 14,
                        fontVariations: const [FontVariation('wght', 630)],
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    collapsed
                        ? Icons.expand_more_rounded
                        : Icons.expand_less_rounded,
                    color: p.accent,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (!collapsed) ...[
          if (text.trim().isEmpty)
            const Text('Translation unavailable.')
          else if (tafsir)
            ..._commentary(text, p, urdu)
          else
            TranslationExposure(
              key: ValueKey(key),
              verse: item.reference,
              seen: translationsSeen,
              child: _text(text, p, rtl: urdu),
            ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  /// A wide view keeps both texts for the same ayah on the same row.
  /// At large type, let each language use the full width instead.
  Widget _parallelText(BuildContext context, AppPalette p) {
    final translations = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, name) in preferences.translations.indexed) ...[
          if (index > 0) const Divider(),
          _source(p, name, tafsir: false),
        ],
      ],
    );
    if (!preferences.showArabic || item.arabic.isEmpty) return translations;
    final arabic = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SelectableText(
        item.arabic,
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.right,
        style: QuranArabicStyle.ayah(
          script: preferences.arabicScript,
          fontSize: preferences.fontSize,
          color: p.surfaceText,
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide =
            box.maxWidth >= 620 &&
            MediaQuery.textScalerOf(context).scale(_size) <= 23;
        if (!wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [arabic, translations],
          );
        }
        return Row(
          textDirection: TextDirection.rtl,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: arabic),
            const SizedBox(width: 16),
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  border: Border(right: BorderSide(color: p.border)),
                ),
                padding: const EdgeInsets.only(right: 16, left: 4),
                child: translations,
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final edge = BorderSide(color: isFocused ? p.accent : p.border);
    const radius = Radius.circular(24);
    return Container(
      decoration: BoxDecoration(
        color: isFocused
            ? Color.lerp(p.surfaceRaised, p.accentSoft, .42)
            : p.surfaceRaised.withValues(alpha: .94),
        borderRadius: BorderRadius.vertical(
          top: first || isFocused ? radius : Radius.zero,
          bottom: last || isFocused ? radius : Radius.zero,
        ),
        border: Border(
          left: edge,
          right: edge,
          top: first || isFocused ? edge : BorderSide.none,
          bottom: edge,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _actions(context, p),
              _parallelText(context, p),
              if (_hasTafsir)
                Material(
                  borderRadius: BorderRadius.circular(15),
                  color: p.surface,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final name in preferences.tafseers)
                          if (item.tafseers[name]?.trim().isNotEmpty ?? false)
                            _source(p, name, tafsir: true),
                      ],
                    ),
                  ),
                ),
              if (onCompare != null)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: onCompare,
                    icon: const Icon(Icons.compare_arrows_rounded, size: 20),
                    label: const Text('Compare similar ayahs'),
                  ),
                ),
              if (isPortionEnd)
                Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.flag_outlined,
                        size: 19,
                        color: p.isDark
                            ? const Color(0xff77edbd)
                            : const Color(0xff09623f),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'End of reading',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: p.surfaceText,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
