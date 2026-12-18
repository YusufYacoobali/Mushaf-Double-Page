import '../models/mushaf_edition.dart';
import 'mushaf_picker.dart';
import 'package:mushaf_two_page/components/adaptive_surface.dart';
import 'tasbeeh.dart';
import 'package:mushaf_two_page/utils/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:mushaf_two_page/logic/storage_manager.dart';
import 'package:mushaf_two_page/progress/progress_page.dart';
import 'package:mushaf_two_page/utils/app_palette.dart';
import 'package:mushaf_two_page/utils/app_review.dart';

class Settings extends StatefulWidget {
  const Settings({super.key, this.readerMushaf, this.readerPage});

  final String? readerMushaf;
  final int? readerPage;

  @override
  State<Settings> createState() => _SettingsState();
}

class _SettingsState extends State<Settings> {
  bool isDarkMode = false;
  bool isAppDarkMode = false;
  bool ayahHighlightingEnabled = true;
  bool readerWhiteBackground = false;
  bool controlsArrowOnly = false;
  String selectedMushaf = 'indopak_tajweed';
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _loadStates();
  }

  Future<void> _loadStates() async {
    final dark = await StorageManager.getDarkMode();
    final appDark = await StorageManager.getAppDarkMode();
    final mushaf = await StorageManager.getMushaf();
    final readerWhite = await StorageManager.getReaderWhiteBackground();
    final ayahHighlighting = await StorageManager.getAyahHighlightingEnabled();
    final arrowOnly = await StorageManager.getControlsArrowOnly();
    if (!mounted) return;

    setState(() {
      isDarkMode = dark;
      isAppDarkMode = appDark;
      selectedMushaf = mushaf;
      ayahHighlightingEnabled = ayahHighlighting;
      readerWhiteBackground = readerWhite;
      controlsArrowOnly = arrowOnly;
      _loaded = true;
    });
  }

  Future<void> _updateDarkMode(bool value) async {
    await StorageManager.saveDarkMode(value);
    setState(() => isDarkMode = value);
  }

  Future<void> _updateAppDarkMode(bool value) async {
    await StorageManager.saveAppDarkMode(value);
    setState(() => isAppDarkMode = value);
  }

  Future<void> _updateAyahHighlighting(bool value) async {
    await StorageManager.saveAyahHighlightingEnabled(value);
    setState(() => ayahHighlightingEnabled = value);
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

  Widget _sectionTitle(String text, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          letterSpacing: .3,
          color: color.withValues(alpha: .8),
        ),
      ),
    );
  }

  Widget _settingsCard(Widget child, AppPalette palette) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border.withValues(alpha: .7)),
        boxShadow: [
          BoxShadow(
            color: palette.shadow,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildSwitch(
    String title,
    bool value,
    AppPalette palette,
    ValueChanged<bool> onChanged, {
    IconData icon = Icons.dark_mode_rounded,
    String? subtitle,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onChanged(!value),
      child: Row(
        children: [
          Icon(icon, color: palette.accent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: palette.surfaceText,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 13, color: palette.surfaceMuted),
                  ),
                ],
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: palette.accent,
          ),
        ],
      ),
    );
  }

  Widget _navTile({
    required AppPalette palette,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: palette.accent.withValues(alpha: .12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: palette.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: palette.surfaceText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 14, color: palette.surfaceMuted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.surfaceMuted),
        ],
      ),
    );
  }

  Widget _infoTile({
    required IconData icon,
    required String title,
    required String text,
    required Color color,
    required AppPalette palette,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color),
        ),

        const SizedBox(width: 14),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: palette.surfaceText,
                ),
              ),

              const SizedBox(height: 4),

              Text(
                text,
                style: TextStyle(fontSize: 14, color: palette.surfaceMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) =>
      AdaptiveSurface(child: Builder(builder: _buildScaffold));

  Widget _buildScaffold(BuildContext context) {
    if (!_loaded) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final palette = AppPalette.forTheme(
      mushafDark: isDarkMode,
      appDark: isAppDarkMode,
    );
    final bg = palette.scaffold;
    final textPrimary = palette.text;

    return Scaffold(
      backgroundColor: bg,

      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        centerTitle: false,
        title: Text(
          'Settings',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: textPrimary,
          ),
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: textPrimary),
          onPressed: () => Navigator.pop(context, true),
        ),
      ),

      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 30),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  'السلام عليكم ورحمة الله وبركاته',
                  style: TextStyle(
                    fontSize: 26,
                    fontFamily: 'Amiri',
                    fontWeight: FontWeight.bold,
                    color: textPrimary,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              _settingsCard(
                _navTile(
                  palette: palette,
                  icon: Icons.menu_book_rounded,
                  title: 'Pick Mushaf',
                  subtitle: MushafEdition.of(selectedMushaf).title,
                  onTap: () => _pickMushaf(palette),
                ),
                palette,
              ),

              _sectionTitle('YOUR JOURNEY', textPrimary),

              _settingsCard(
                _navTile(
                  palette: palette,
                  icon: Icons.auto_graph_rounded,
                  title: 'Your Quran Journey',
                  subtitle:
                      'Your reading, listening and reflection, all in one place.',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ProgressPage()),
                  ),
                ),
                palette,
              ),

              _sectionTitle('TOOLS', textPrimary),
              _settingsCard(
                _navTile(
                  palette: palette,
                  icon: Icons.touch_app_outlined,
                  title: 'Tasbeeh',
                  subtitle: 'A quiet space for dhikr and counting.',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => Theme(
                        data: palette.toThemeData(),
                        child: const TasbeehPage(),
                      ),
                    ),
                  ),
                ),
                palette,
              ),
              _sectionTitle('HELP', textPrimary),

              _settingsCard(
                Column(
                  children: [
                    _infoTile(
                      icon: Icons.bookmark_rounded,
                      title: 'Bookmarks',
                      text:
                          'Save pages while reading and jump back to them later.',
                      color: palette.accent,
                      palette: palette,
                    ),

                    const SizedBox(height: 18),

                    Semantics(
                      button: true,
                      child: PressMotion(
                        child: _navTile(
                          icon: Icons.star_rounded,
                          title: 'Rate the app',
                          subtitle:
                              'Tap to leave a review. Your support helps.',
                          palette: palette,
                          onTap: () => AppReview.requestFromUser(),
                        ),
                      ),
                    ),
                  ],
                ),
                palette,
              ),

              _sectionTitle('APPEARANCE', textPrimary),

              _settingsCard(
                _buildSwitch(
                  'Dark Mode',
                  isAppDarkMode,
                  palette,
                  _updateAppDarkMode,
                  icon: Icons.nights_stay_rounded,
                ),
                palette,
              ),

              _settingsCard(
                _buildSwitch(
                  'Mushaf Dark Mode',
                  isDarkMode,
                  palette,
                  _updateDarkMode,
                ),
                palette,
              ),

              _settingsCard(
                _buildSwitch(
                  'White reader background',
                  readerWhiteBackground,
                  palette,
                  (value) async {
                    await StorageManager.saveReaderWhiteBackground(value);
                    if (mounted) setState(() => readerWhiteBackground = value);
                  },
                  icon: Icons.contrast_rounded,
                ),
                palette,
              ),
              _sectionTitle('QURAN READER', textPrimary),

              if (MushafEdition.of(selectedMushaf).hasAyahRegions)
                _settingsCard(
                  _buildSwitch(
                    'Ayah highlighting',
                    ayahHighlightingEnabled,
                    palette,
                    _updateAyahHighlighting,
                    icon: Icons.highlight_alt_rounded,
                  ),
                  palette,
                ),

              _settingsCard(
                _buildSwitch(
                  'Open controls with arrow only',
                  controlsArrowOnly,
                  palette,
                  (value) async {
                    await StorageManager.saveControlsArrowOnly(value);
                    if (mounted) setState(() => controlsArrowOnly = value);
                  },
                  icon: Icons.touch_app_outlined,
                  subtitle: MushafEdition.of(selectedMushaf).hasAyahRegions
                      ? 'Highlight ayahs without opening the navigation and audio bars.'
                      : 'Tap the arrow to open the navigation and audio bars.',
                ),
                palette,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
