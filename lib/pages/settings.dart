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
import '../utils/ios_release.dart';
import '../utils/reader_glass.dart';
import 'mushaf_picker.dart';
import 'page_view.dart';
import 'tasbeeh.dart';

class Settings extends StatefulWidget {
  const Settings({
    super.key,
    this.readerMushaf,
    this.readerPage,
    this.onStudyTools,
  });

  final String? readerMushaf;
  final int? readerPage;

  /// Opens the independent tools library and handles explicit reading requests.
  final Future<void> Function()? onStudyTools;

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
  // Native metadata is optional. Never hold the controls behind its lookup.
  late final _release = IosRelease.load();

  final _appearanceKey = GlobalKey();
  final _glassKey = GlobalKey();
  final _readerKey = GlobalKey();
  final _supportKey = GlobalKey();
  GlobalKey? _section;
  bool? _wide;

  // The columns reorder at phone width. Remember the nearest section
  // instead of treating the same number of pixels as the same setting.
  bool _rememberSection(ScrollEndNotification notification) {
    if (notification.depth != 0) return false;
    final pixels = notification.metrics.pixels;
    var nearest = pixels;
    _section = null;
    for (final key in [_supportKey, _appearanceKey, _glassKey, _readerKey]) {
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

  bool _openingTools = false;

  Future<void> _openStudyTools() async {
    final open = widget.onStudyTools;
    if (open == null || _openingTools) return;
    _openingTools = true;
    try {
      await open();
    } finally {
      _openingTools = false;
    }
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
    final size = MediaQuery.sizeOf(context);
    final wide = size.width >= 700;
    final compact = wide && size.height < 480;
    _restoreSection(wide);
    // Keep the switch and its explanation together on narrow screens.
    final columnWidth = wide ? (size.width - 50) / 2 : size.width - 32;
    final textSize = MediaQuery.textScalerOf(context).scale(14);
    final largeText = textSize >= 24 || (columnWidth < 340 && textSize >= 21);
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
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  letterSpacing: -.2,
                  fontWeight: FontWeight.w700,
                  color: p.accent,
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
              vertical: compact
                  ? 6
                  : change == null
                  ? 13
                  : 7,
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
                  Switch(value: value!, onChanged: change)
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
              fontSize: compact ? 21 : 25,
              fontFamily: 'NotoNaskh',
              fontWeight: FontWeight.bold,
              color: p.accent,
            ),
          ),
        ),
        _editionCard(p, compact: compact, showPreview: !largeText),
        group('Support', [
          row(
            Icons.star_rounded,
            'Rate the app',
            hint:
                'Your rating helps others discover the app. Suggestions are always welcome.',
            onTap: AppReview.requestFromUser,
          ),
        ], key: _supportKey),
        SizedBox(height: compact ? 8 : 14),
        group(null, [
          if (widget.onStudyTools != null)
            row(
              Icons.grid_view_rounded,
              'Study tools',
              hint: 'Mushaf & meaning, memorisation, duas and Tasbeeh',
              onTap: _openStudyTools,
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
    final appearance = group(
      'Appearance',
      [
        row(
          Icons.nights_stay_rounded,
          'Dark Mode',
          value: isAppDarkMode,
          hint: 'Menus and controls',
          change: (value) => _saveSetting(
            StorageManager.saveAppDarkMode(value),
            () => isAppDarkMode = value,
          ),
        ),
        row(
          Icons.auto_stories_outlined,
          'Mushaf Dark Mode',
          value: isDarkMode,
          hint: 'Light text on dark pages',
          change: (value) => _saveSetting(
            StorageManager.saveDarkMode(value),
            () => isDarkMode = value,
          ),
        ),
        row(
          Icons.contrast_rounded,
          'White reader background',
          hint: 'Outside the printed page',
          value: readerWhiteBackground,
          change: (value) => _saveSetting(
            StorageManager.saveReaderWhiteBackground(value),
            () => readerWhiteBackground = value,
          ),
        ),
        KeyedSubtree(
          key: _glassKey,
          child: _glassSetting(context, p, showIcon: !largeText),
        ),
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
        change: (value) => _saveSetting(
          StorageManager.saveFitPortraitText(value),
          () => fitPortraitText = value,
        ),
      ),
      row(
        Icons.highlight_alt_rounded,
        'Ayah highlighting',
        value: ayahHighlightingEnabled,
        change: (value) => _saveSetting(
          StorageManager.saveAyahHighlightingEnabled(value),
          () => ayahHighlightingEnabled = value,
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
        change: (value) => _saveSetting(
          StorageManager.saveControlsArrowOnly(value),
          () => controlsArrowOnly = value,
        ),
      ),
    ], key: _readerKey);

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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: Column(children: [shortcuts, reader])),
                    const SizedBox(width: 18),
                    Expanded(child: appearance),
                  ],
                )
              else ...[
                shortcuts,
                appearance,
                reader,
              ],
              SizedBox(height: compact ? 18 : 24),
              FutureBuilder<IosRelease>(
                future: _release,
                builder: (context, snapshot) {
                  final release = snapshot.data;
                  if (release == null) return const SizedBox(height: 18);
                  return Text(
                    'Version ${release.version} (${release.build})',
                    key: const ValueKey('settings-version'),
                    semanticsLabel:
                        'Version ${release.version}, build ${release.build}',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, height: 1.4, color: p.muted),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _showingSaveError = false;

  Future<void> _saveSetting(Future<void> write, [VoidCallback? apply]) async {
    try {
      await write;
      if (mounted && apply != null) setState(apply);
    } catch (_) {
      if (!mounted || _showingSaveError) return;
      _showingSaveError = true;
      await ScaffoldMessenger.of(context)
          .showSnackBar(
            const SnackBar(content: Text('Could not save that setting.')),
          )
          .closed;
      _showingSaveError = false;
    }
  }

  Widget _glassSetting(
    BuildContext context,
    AppPalette palette, {
    required bool showIcon,
  }) {
    final contrast = MediaQuery.highContrastOf(context);
    void setOpacity(double value) =>
        _saveSetting(ReaderGlass.setOpacity(value, highContrast: contrast));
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
                  if (showIcon) ...[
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

  Widget _editionCard(
    AppPalette p, {
    required bool compact,
    required bool showPreview,
  }) {
    final edition = MushafEdition.of(selectedMushaf);
    final page = widget.readerPage;
    final showPage =
        selectedMushaf == widget.readerMushaf &&
        page != null &&
        page >= edition.firstAyahPage &&
        page <= edition.lastAyahPage;
    Widget preview = Image.asset(
      edition.preview,
      width: compact ? 40 : 58,
      height: compact ? 56 : 82,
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
            padding: compact
                ? const EdgeInsets.fromLTRB(16, 6, 13, 6)
                : const EdgeInsets.fromLTRB(16, 12, 13, 12),
            child: Row(
              children: [
                if (showPreview) ...[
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
                          color: p.text,
                          fontWeight: FontWeight.w700,
                          fontSize: compact ? 18 : 20,
                          letterSpacing: -.6,
                        ),
                      ),
                      SizedBox(height: compact ? 2 : 5),
                      Text(
                        edition.title,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.35,
                          color: p.text.withValues(alpha: .77),
                        ),
                      ),
                      if (showPage && !edition.legacy)
                        Padding(
                          padding: EdgeInsets.only(top: compact ? 2 : 4),
                          child: Text(
                            'Reading page ${edition.printedNumber(page)}',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      if (edition.legacy) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Switch to Madani 1441H',
                          style: TextStyle(
                            fontSize: 14,
                            color: p.accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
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
