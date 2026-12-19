import 'package:flutter/material.dart';

import '../components/adaptive_surface.dart';
import '../components/glass.dart';
import '../logic/storage_manager.dart';
import '../models/mushaf_edition.dart';
import '../progress/progress_page.dart';
import '../utils/app_motion.dart';
import '../utils/app_palette.dart';
import '../utils/app_review.dart';
import '../utils/page_ayah_index.dart';
import '../utils/reader_glass.dart';
import 'mushaf_picker.dart';
import 'page_view.dart';
import 'study_tools.dart';
import 'tasbeeh.dart';

class Settings extends StatefulWidget {
  const Settings({
    super.key,
    this.readerMushaf,
    this.readerPage,
    this.selection,
    this.through,
  });

  final String? readerMushaf;
  final int? readerPage;
  final (int, int)? selection;
  final (int, int)? through;

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  bool isDarkMode = false;
  bool isAppDarkMode = false;
  bool ayahHighlightingEnabled = true;
  bool readerWhiteBackground = false;
  bool controlsArrowOnly = false;
  bool fitPortraitText = true;
  String selectedMushaf = 'indopak_tajweed';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadStates();
  }

  Future<void> _loadStates() async {
    await ReaderGlass.load();
    final dark = await StorageManager.getDarkMode();
    final appDark = await StorageManager.getAppDarkMode();
    final mushaf = await StorageManager.getMushaf();
    final readerWhite = await StorageManager.getReaderWhiteBackground();
    final ayahHighlighting = await StorageManager.getAyahHighlightingEnabled();
    final arrowOnly = await StorageManager.getControlsArrowOnly();
    final fitText = await StorageManager.getFitPortraitText();
    if (!mounted) return;

    setState(() {
      isDarkMode = dark;
      isAppDarkMode = appDark;
      selectedMushaf = mushaf;
      ayahHighlightingEnabled = ayahHighlighting;
      readerWhiteBackground = readerWhite;
      controlsArrowOnly = arrowOnly;
      fitPortraitText = fitText;
      _loaded = true;
    });
  }

  Future<void> _updateDarkMode(bool value) async {
    await StorageManager.saveDarkMode(value);
    if (!mounted) return;
    setState(() => isDarkMode = value);
  }

  Future<void> _updateAppDarkMode(bool value) async {
    await StorageManager.saveAppDarkMode(value);
    if (!mounted) return;
    setState(() => isAppDarkMode = value);
  }

  Future<void> _updateAyahHighlighting(bool value) async {
    await StorageManager.saveAyahHighlightingEnabled(value);
    if (!mounted) return;
    setState(() => ayahHighlightingEnabled = value);
  }

  Future<void> _study(AppPalette palette) async {
    final edition = selectedMushaf;
    await PageAyahIndex.ensureLoaded(edition);
    final same = edition == widget.readerMushaf;
    final page = same && widget.readerPage != null
        ? widget.readerPage!
        : await StorageManager.getCurrentPage();
    if (!mounted ||
        edition != selectedMushaf ||
        ModalRoute.isCurrentOf(context) != true) {
      return;
    }
    final first = PageAyahIndex.ayahsForPage(page, mushaf: edition).firstOrNull;
    final selected = same ? widget.selection : null;
    final target = await Navigator.push<StudyTarget>(
      context,
      MaterialPageRoute(
        builder: (_) => Theme(
          data: palette.toThemeData(),
          child: StudyTools(
            mushaf: edition,
            scanPage: page,
            through: same ? widget.through : null,
            surah: selected?.$1 ?? first?.surah ?? 1,
            ayah: selected?.$2 ?? first?.ayah ?? 1,
          ),
        ),
      ),
    );
    if (mounted && target != null) Navigator.pop(context, target);
  }

  Future<void> _pickMushaf(AppPalette palette) async {
    final choice = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: '/mushafs'),
        builder: (_) => Theme(
          data: palette.toThemeData(),
          child: MushafPicker(
            selected: selectedMushaf,
            readerMushaf: widget.readerMushaf,
            readerPage: widget.readerPage,
          ),
        ),
      ),
    );
    if (mounted && choice != null) setState(() => selectedMushaf = choice);
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final palette = AppPalette.forTheme(
      appDark: isAppDarkMode,
      mushafDark: isDarkMode,
    );
    return Theme(
      data: palette.toThemeData(),
      child: AdaptiveSurface(
        maxWidth: 980,
        child: Builder(builder: _buildScaffold),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final p = AppPalette.of(context);
    final wide = MediaQuery.sizeOf(context).width >= 700;
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 24;
    final ink = p.isDark ? const Color(0xFF93D5C0) : const Color(0xFF155748);
    void open(Widget page) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Theme(data: p.toThemeData(), child: page),
      ),
    );

    Widget group(String? title, List<Widget> rows, {bool first = false}) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: EdgeInsets.fromLTRB(16, first ? 4 : 22, 12, 9),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 16,
                      letterSpacing: -.2,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    ),
                  ),
                ),
              ),
            GlassPanel(
              floating: true,
              child: Column(
                children: [
                  for (var i = 0; i < rows.length; i++) ...[
                    if (i != 0) Divider(indent: largeText ? 16 : 65),
                    rows[i],
                  ],
                ],
              ),
            ),
          ],
        );

    Widget row(
      IconData icon,
      String label, {
      String? hint,
      VoidCallback? onTap,
      bool? value,
      ValueChanged<bool>? change,
    }) {
      final action = change == null ? onTap : () => change(!value!);
      return MergeSemantics(
        child: InkWell(
          onTap: action,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: 15,
              vertical: change == null ? 13 : 7,
            ),
            child: Row(
              children: [
                if (!largeText) ...[GlassIcon(icon), const SizedBox(width: 13)],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: p.text,
                          fontSize: 15.5,
                          letterSpacing: -.25,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      if (hint != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            hint,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: p.text.withValues(alpha: .77),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (change != null)
                  Switch(
                    value: value!,
                    onChanged: change,
                    activeTrackColor: ink,
                    activeThumbColor: p.isDark ? p.surface : Colors.white,
                  )
                else if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    color: p.text.withValues(alpha: .77),
                    size: 21,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final shortcuts = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(
            'السلام عليكم ورحمة الله وبركاته',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 25,
              fontFamily: 'NotoNaskh',
              fontWeight: FontWeight.bold,
              color: p.accent,
            ),
          ),
        ),
        _editionCard(p, ink),
        if (selectedMushaf == MushafEdition.classicId)
          TextButton(
            onPressed: () => _pickMushaf(p),
            child: const Text(
              'Switch to Madani 1441H with matching Quran pages',
            ),
          ),
        const SizedBox(height: 14),
        group(null, [
          if (widget.readerMushaf != null)
            row(
              Icons.grid_view_rounded,
              'Study tools',
              hint: 'Khatm, memorisation, reflections and duas',
              onTap: () => _study(p),
            ),
          row(
            Icons.insights_rounded,
            'Your Quran Journey',
            onTap: () => open(const ProgressPage()),
          ),
          row(
            Icons.touch_app_outlined,
            'Tasbeeh',
            onTap: () => open(const TasbeehPage()),
          ),
        ]),
      ],
    );
    final appearance = group('Appearance', [
      _looks(p, ink),
      row(
        Icons.nights_stay_rounded,
        'Dark Mode',
        value: isAppDarkMode,
        change: _updateAppDarkMode,
      ),
      row(
        Icons.auto_stories_outlined,
        'Mushaf Dark Mode',
        value: isDarkMode,
        change: _updateDarkMode,
      ),
      row(
        Icons.contrast_rounded,
        'White reader background',
        value: readerWhiteBackground,
        change: (value) async {
          await StorageManager.saveReaderWhiteBackground(value);
          if (mounted) setState(() => readerWhiteBackground = value);
        },
      ),
      _glassSetting(context, p),
    ], first: wide);
    final reader = group('Quran reader', [
      row(
        Icons.swipe_rounded,
        'Fit text in portrait',
        hint: fitPortraitText
            ? 'Swipe from an edge to see margin symbols or from the middle to turn pages.'
            : 'Show the full page with its margins.',
        value: fitPortraitText,
        change: (value) async {
          await StorageManager.saveFitPortraitText(value);
          if (mounted) setState(() => fitPortraitText = value);
        },
      ),
      row(
        Icons.highlight_alt_rounded,
        'Ayah highlighting',
        value: ayahHighlightingEnabled,
        change: _updateAyahHighlighting,
      ),
      row(
        Icons.expand_less_rounded,
        'Open controls with arrow only',
        hint: ayahHighlightingEnabled
            ? 'Tap an ayah to highlight it without opening the controls.'
            : 'Use the arrow to show the reader controls.',
        value: controlsArrowOnly,
        change: (value) async {
          await StorageManager.saveControlsArrowOnly(value);
          if (mounted) setState(() => controlsArrowOnly = value);
        },
      ),
    ]);
    final help = group('Help', [
      row(
        Icons.bookmark_rounded,
        'Bookmarks',
        hint:
            'Open Saved to keep reading positions across Mushafs. Long-press a position to move or rename it.',
      ),
      row(
        Icons.star_rounded,
        'Rate the app',
        onTap: () => AppReview.requestFromUser(),
      ),
    ]);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Settings',
        onBack: () => Navigator.pop(context, true),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Column(children: [shortcuts, reader])),
                  const SizedBox(width: 18),
                  Expanded(child: Column(children: [appearance, help])),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [shortcuts, appearance, reader, help],
              ),
      ),
    );
  }

  Future<void> _applyLook(bool night) async {
    // Presets change only these three existing controls. Users can still
    // adjust each one independently and keep their chosen glass opacity.
    try {
      await Future.wait([
        StorageManager.saveAppDarkMode(night),
        StorageManager.saveDarkMode(night),
        StorageManager.saveReaderWhiteBackground(!night),
      ]);
      if (!mounted) return;
      setState(() {
        isAppDarkMode = night;
        isDarkMode = night;
        readerWhiteBackground = !night;
      });
    } catch (_) {
      if (!mounted) return;
      await _loadStates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save all appearance settings.'),
          ),
        );
      }
    }
  }

  Widget _looks(AppPalette p, Color ink) {
    Widget button(bool night) {
      final selected =
          isDarkMode == night &&
          isAppDarkMode == night &&
          readerWhiteBackground != night;
      final title = night ? 'Night' : 'Day';
      return Semantics(
        selected: selected,
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
            backgroundColor: selected ? ink : null,
            foregroundColor: selected
                ? (p.isDark ? p.surface : Colors.white)
                : p.text,
            side: BorderSide(
              color: selected ? ink : p.text.withValues(alpha: .22),
            ),
          ),
          onPressed: () => _applyLook(night),
          icon: Icon(
            night ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            size: 19,
          ),
          label: Text(title, textAlign: TextAlign.center),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(15),
      child: Column(
        children: [
          Text(
            'Set the app, pages and margins together.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.text.withValues(alpha: .82),
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: button(false)),
              const SizedBox(width: 10),
              Expanded(child: button(true)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _glassSetting(BuildContext context, AppPalette palette) {
    final contrast = MediaQuery.highContrastOf(context);
    void setOpacity(double value) =>
        ReaderGlass.setOpacity(value, highContrast: contrast);
    Widget image = Image.asset(
      MushafEdition.of(selectedMushaf).preview,
      fit: BoxFit.cover,
      cacheWidth: 740,
    );
    if (isDarkMode) {
      image = ColorFiltered(
        colorFilter: QuranPageView.invertFilter,
        child: image,
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 6, 15, 15),
      child: ValueListenableBuilder<double>(
        valueListenable: ReaderGlass.opacityFor(contrast),
        builder: (context, value, _) {
          final label = '${(value * 100).round()}%';
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  if (MediaQuery.textScalerOf(context).scale(14) < 24) ...[
                    const GlassIcon(Icons.opacity_rounded),
                    const SizedBox(width: 13),
                  ],
                  Expanded(
                    child: Text(
                      'Reader glass opacity',
                      style: TextStyle(
                        color: palette.text,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -.25,
                      ),
                    ),
                  ),
                  Text(label, style: TextStyle(color: palette.muted)),
                  IconButton(
                    tooltip: 'Reset reader glass opacity',
                    icon: const Icon(Icons.restart_alt_rounded),
                    onPressed: () => setOpacity(ReaderGlass.defaultOpacity),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(17),
                  child: SizedBox(
                    height: 76,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        image,
                        Center(
                          child: GlassPanel(
                            key: const ValueKey('reader-glass-preview'),
                            readerOverlay: true,
                            floating: true,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 12,
                              ),
                              child: IconTheme(
                                data: IconThemeData(
                                  color: palette.readerIcon,
                                  size: 22,
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.bookmark_outline_rounded),
                                    SizedBox(width: 22),
                                    Icon(Icons.play_arrow_rounded),
                                    SizedBox(width: 22),
                                    Icon(Icons.settings_outlined),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (contrast)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'This setting applies while Increase Contrast is on.',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                ),
              Semantics(
                label: 'Reader glass opacity',
                child: Slider(
                  key: const ValueKey('reader-glass-opacity'),
                  value: value,
                  min: ReaderGlass.minimum,
                  divisions: 11,
                  label: label,
                  semanticFormatterCallback: (v) =>
                      '${(v * 100).round()}% opacity',
                  onChanged: setOpacity,
                ),
              ),
              DefaultTextStyle.merge(
                style: TextStyle(fontSize: 13, color: palette.muted),
                child: const Row(
                  children: [
                    Expanded(flex: 2, child: Text('More transparent')),
                    Expanded(child: Text('Opaque', textAlign: TextAlign.end)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _editionCard(AppPalette p, Color ink) {
    final edition = MushafEdition.of(selectedMushaf);
    Widget preview = Image.asset(
      edition.preview,
      width: 58,
      height: 82,
      fit: BoxFit.contain,
      cacheWidth: 270,
      excludeFromSemantics: true,
    );
    if (isDarkMode) {
      preview = ColorFiltered(
        colorFilter: QuranPageView.invertFilter,
        child: preview,
      );
    }
    return PressMotion(
      child: GlassPanel(
        radius: 30,
        floating: true,
        child: InkWell(
          onTap: () => _pickMushaf(p),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 13, 18),
            child: Row(
              children: [
                if (MediaQuery.textScalerOf(context).scale(14) < 24) ...[
                  Transform.rotate(
                    angle: -.07,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: isDarkMode ? Colors.black : Colors.white,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: [
                          BoxShadow(
                            color: p.shadow,
                            blurRadius: 8,
                            offset: const Offset(2, 4),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(5),
                          child: preview,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 18),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pick Mushaf',
                        style: TextStyle(
                          color: ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 20,
                          letterSpacing: -.6,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        edition.title,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: p.text.withValues(alpha: .77),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const GlassIcon(Icons.chevron_right_rounded, size: 30),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
