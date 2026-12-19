import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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

  final _appearanceKey = GlobalKey();
  final _glassKey = GlobalKey();
  final _readerKey = GlobalKey();
  final _helpKey = GlobalKey();
  GlobalKey? _section;
  bool? _wide;

  // The columns reorder at phone width. Remember the nearest section
  // instead of treating the same number of pixels as the same setting.
  bool _rememberSection(ScrollEndNotification notification) {
    if (notification.depth != 0) return false;
    final pixels = notification.metrics.pixels;
    var nearest = pixels;
    _section = null;
    for (final key in [_appearanceKey, _glassKey, _readerKey, _helpKey]) {
      final box = key.currentContext?.findRenderObject();
      if (box == null || !box.attached) continue;
      final viewport = RenderAbstractViewport.of(box);
      final top = viewport.getOffsetToReveal(box, 0).offset;
      final distance = (top - pixels).abs();
      if (distance < nearest) {
        nearest = distance;
        _section = key;
      }
    }
    return false;
  }

  void _restoreSection(bool wide) {
    if (_wide == wide) return;
    _wide = wide;
    final section = _section;
    if (section == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = section.currentContext;
      if (mounted && target != null && wide == _wide) {
        Scrollable.ensureVisible(target);
      }
    });
  }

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

  Future<void> _journey(AppPalette palette) async {
    final point = await Navigator.push<(int, int)>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            Theme(data: palette.toThemeData(), child: const ProgressPage()),
      ),
    );
    if (mounted && point != null) {
      Navigator.pop(context, StudyTarget(point.$1, point.$2));
    }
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
    _restoreSection(wide);
    final largeText = MediaQuery.textScalerOf(context).scale(14) >= 24;
    final ink = p.accent;
    void open(Widget page) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Theme(data: p.toThemeData(), child: page),
      ),
    );

    Widget group(
      String? title,
      List<Widget> rows, {
      bool first = false,
      Key? key,
    }) => Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: EdgeInsets.fromLTRB(16, first ? 4 : 22, 12, 9),
            child: Semantics(
              header: true,
              child: Text(title, style: AppPalette.heading(20, color: ink)),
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
              vertical: change == null ? 12 : 9,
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
                          letterSpacing: 0,
                          height: 1.32,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (hint != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            hint,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.4,
                              letterSpacing: 0,
                              color: p.muted,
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
          padding: EdgeInsets.only(bottom: wide ? 4 : 16),
          child: Text(
            'السلام عليكم ورحمة الله وبركاته',
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: wide ? 24 : 26,
              fontFamily: 'NotoNaskh',
              fontWeight: FontWeight.w600,
              color: p.gold,
            ),
          ),
        ),
        _editionCard(p),
        const SizedBox(height: 14),
        group(null, [
          if (widget.readerMushaf != null)
            row(
              Icons.grid_view_rounded,
              'Study tools',
              hint: 'Khatm, Hifdh, duas and more',
              onTap: () => _study(p),
            ),
          row(
            Icons.insights_rounded,
            'Your Quran Journey',
            onTap: () => _journey(p),
          ),
          row(
            Icons.touch_app_outlined,
            'Tasbeeh',
            onTap: () => open(const TasbeehPage()),
          ),
        ]),
      ],
    );
    final appearance = group(
      'Appearance',
      [
        _looks(p, ink),
        row(
          Icons.nights_stay_rounded,
          'Dark Mode',
          value: isAppDarkMode,
          hint: 'Menus and controls',
          change: (value) => _saveSettings([
            StorageManager.saveAppDarkMode(value),
          ], () => isAppDarkMode = value),
        ),
        row(
          Icons.auto_stories_outlined,
          'Mushaf Dark Mode',
          value: isDarkMode,
          hint: 'Light text on dark pages',
          change: (value) => _saveSettings([
            StorageManager.saveDarkMode(value),
          ], () => isDarkMode = value),
        ),
        row(
          Icons.contrast_rounded,
          'White margins',
          hint: 'Outside the printed page',
          value: readerWhiteBackground,
          change: (value) => _saveSettings([
            StorageManager.saveReaderWhiteBackground(value),
          ], () => readerWhiteBackground = value),
        ),
        KeyedSubtree(key: _glassKey, child: _glassSetting(context, p)),
      ],
      first: wide,
      key: _appearanceKey,
    );
    final reader = group('Quran reader', [
      row(
        Icons.swipe_rounded,
        'Fit text in portrait',
        hint: fitPortraitText
            ? 'Swipe from the edge for margins or the middle to turn pages.'
            : 'Show the full page with its margins.',
        value: fitPortraitText,
        change: (value) => _saveSettings(
          [StorageManager.saveFitPortraitText(value)],
          () => fitPortraitText = value,
          reader: true,
        ),
      ),
      row(
        Icons.highlight_alt_rounded,
        'Ayah highlighting',
        value: ayahHighlightingEnabled,
        change: (value) => _saveSettings(
          [StorageManager.saveAyahHighlightingEnabled(value)],
          () => ayahHighlightingEnabled = value,
          reader: true,
        ),
      ),
      row(
        Icons.expand_less_rounded,
        'Open controls with arrow only',
        hint: controlsArrowOnly
            ? ayahHighlightingEnabled
                  ? 'Tap an ayah to highlight it. Use the arrow for controls.'
                  : 'Only the arrow opens the controls.'
            : 'Tap the page or use the arrow to show controls.',
        value: controlsArrowOnly,
        change: (value) => _saveSettings(
          [StorageManager.saveControlsArrowOnly(value)],
          () => controlsArrowOnly = value,
          reader: true,
        ),
      ),
    ], key: _readerKey);
    final help = group('Help', [
      Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        child: Text(
          'Reading positions follow you across editions. In Saved, tap Move here to update a position or the pencil to rename it.',
          style: TextStyle(fontSize: 14, height: 1.45, color: p.surfaceText),
        ),
      ),
      row(
        Icons.star_rounded,
        'Rate the app',
        onTap: () => AppReview.requestFromUser(),
      ),
    ], key: _helpKey);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Settings',
        onBack: () => Navigator.pop(context, true),
      ),
      body: NotificationListener<ScrollEndNotification>(
        onNotification: _rememberSection,
        child: SingleChildScrollView(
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
      ),
    );
  }

  Future<void> _saveSettings(
    List<Future<void>> writes,
    VoidCallback apply, {
    bool reader = false,
  }) async {
    try {
      await Future.wait(writes);
      if (mounted) setState(apply);
    } catch (_) {
      if (!mounted) return;
      // Presets use three existing keys. Show exactly what the device kept
      // if it accepted only part of the change.
      await _loadStates();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reader
                  ? 'Could not save that reader setting.'
                  : 'Could not save all appearance settings.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _applyLook(bool night) => _saveSettings(
    [
      StorageManager.saveAppDarkMode(night),
      StorageManager.saveDarkMode(night),
      StorageManager.saveReaderWhiteBackground(!night),
    ],
    () {
      isAppDarkMode = night;
      isDarkMode = night;
      readerWhiteBackground = !night;
    },
  );

  Widget _looks(AppPalette p, Color ink) {
    final custom =
        isAppDarkMode != isDarkMode || readerWhiteBackground == isDarkMode;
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
          label: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.all(15),
      child: Column(
        children: [
          Text(
            custom ? 'Custom colours · Try a preset' : 'App, pages and margins',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, letterSpacing: 0, fontSize: 13.5),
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
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                  Text(
                    label,
                    style: TextStyle(
                      color: palette.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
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
                        ColoredBox(
                          color: readerWhiteBackground
                              ? Colors.white
                              : Colors.black,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: image,
                          ),
                        ),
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

  Widget _editionCard(AppPalette p) {
    final edition = MushafEdition.of(selectedMushaf);
    final page = widget.readerPage;
    final showPage =
        selectedMushaf == widget.readerMushaf &&
        page != null &&
        page >= edition.firstAyahPage &&
        page <= edition.lastAyahPage;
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
        child: Ink(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: p.isDark
                  ? [AppPalette.evergreen, p.surfaceRaised]
                  : const [Color(0xff206458), AppPalette.evergreen],
            ),
          ),
          child: InkWell(
            onTap: () => _pickMushaf(p),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 13, 12),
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
                          style: AppPalette.heading(22, color: Colors.white),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          edition.title,
                          style: const TextStyle(
                            fontSize: 14,
                            letterSpacing: 0,
                            height: 1.4,
                            color: Color(0xffeff8f4),
                          ),
                        ),
                        if (showPage && !edition.legacy)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Reading page ${edition.printedNumber(page)}',
                              style: const TextStyle(
                                color: AppPalette.champagne,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        if (edition.legacy) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Switch to Madani 1441H',
                            style: const TextStyle(
                              fontSize: 14,
                              color: AppPalette.champagne,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  const GlassIcon(
                    Icons.chevron_right_rounded,
                    size: 30,
                    color: AppPalette.champagne,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
