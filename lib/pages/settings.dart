import '../components/glass.dart';
import '../utils/reader_glass.dart';
import '../models/mushaf_edition.dart';
import 'mushaf_picker.dart';
import 'study_tools.dart';
import '../utils/page_ayah_index.dart';
import 'page_view.dart';
import 'package:mushaf_two_page/components/adaptive_surface.dart';
import 'tasbeeh.dart';
import 'package:mushaf_two_page/utils/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/progress/progress_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/app_review.dart';

class Settings extends StatefulWidget {
  const Settings({
    super.key,
    this.readerMushaf,
    this.readerPage,
    this.selection,
  });

  final String? readerMushaf;
  final int? readerPage;
  final (int, int)? selection;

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
        maxWidth: 660,
        child: Builder(builder: _buildScaffold),
      ),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    final p = AppPalette.of(context);
    void open(Widget page) => Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => Theme(data: p.toThemeData(), child: page),
      ),
    );

    Widget group(String? title, List<Widget> rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 22, 12, 9),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                letterSpacing: -.1,
                fontWeight: FontWeight.w600,
                color: p.muted,
              ),
            ),
          ),
        GlassPanel(
          floating: true,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i != 0) const Divider(indent: 65),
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
                GlassIcon(icon),
                const SizedBox(width: 13),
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
                              color: p.muted,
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
                  Icon(Icons.chevron_right_rounded, color: p.muted, size: 21),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: glassAppBar(
        context,
        'Settings',
        onBack: () => Navigator.pop(context, true),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Column(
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
            _editionCard(p),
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
            group('Appearance', [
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
            ]),
            group('Quran reader', [
              row(
                Icons.swipe_rounded,
                'Fit text in portrait',
                hint: fitPortraitText
                    ? 'Swipe in from the edge to see a side symbol. Swipe from the middle to turn pages.'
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
                hint:
                    'Tap an ayah to highlight it without opening the controls.',
                value: controlsArrowOnly,
                change: (value) async {
                  await StorageManager.saveControlsArrowOnly(value);
                  if (mounted) setState(() => controlsArrowOnly = value);
                },
              ),
            ]),
            group('Help', [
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
            ]),
          ],
        ),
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
                  const GlassIcon(Icons.opacity_rounded),
                  const SizedBox(width: 13),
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
                    Expanded(child: Text('More transparent')),
                    Text('Opaque'),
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
                Transform.rotate(
                  angle: -.07,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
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
                        child: Image.asset(
                          edition.preview,
                          width: 58,
                          height: 82,
                          fit: BoxFit.contain,
                          cacheWidth: 270,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 18),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pick Mushaf',
                        style: TextStyle(
                          color: p.text,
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
                          color: p.muted,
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
