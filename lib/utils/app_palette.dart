import 'app_motion.dart';
import 'package:flutter/material.dart';

class AppPalette extends ThemeExtension<AppPalette> {
  static const evergreen = Color(0xFF12483F);
  static const champagne = Color(0xFFE9CC93);

  /// Display face for titles. Verse text always uses its own script font.
  static TextStyle heading(double size, {Color? color}) => TextStyle(
    fontFamily: 'Lora',
    fontFamilyFallback: const ['Inter', 'NotoNaskh'],
    fontSize: size,
    fontWeight: FontWeight.w600,
    fontVariations: const [FontVariation('wght', 590)],
    height: 1.2,
    letterSpacing: 0,
    color: color,
  );

  Color get gold => isDark ? champagne : const Color(0xFF85632D);
  Color get readerActionInk => isDark ? text : const Color(0xFFFFFBF1);
  Color get readerActionDetail => readerActionInk.withValues(alpha: .93);

  final String id;
  final String name;
  final Color scaffold;
  final Color surface;
  final Color surfaceRaised;
  final Color accent;
  final Color accentSoft;
  final Color text;
  final Color muted;
  final Color surfaceText;
  final Color surfaceMuted;
  final Color border;
  final Color shadow;
  final Color readerBar;
  final Color readerIcon;

  const AppPalette({
    required this.id,
    required this.name,
    required this.scaffold,
    required this.surface,
    required this.surfaceRaised,
    required this.accent,
    required this.accentSoft,
    required this.text,
    required this.muted,
    required this.surfaceText,
    required this.surfaceMuted,
    required this.border,
    required this.shadow,
    required this.readerBar,
    required this.readerIcon,
  });

  bool get isDark =>
      ThemeData.estimateBrightnessForColor(scaffold) == Brightness.dark;

  Color get onAccent =>
      accent.computeLuminance() > .179 ? const Color(0xFF211D17) : Colors.white;

  static const emerald = AppPalette(
    id: 'emerald',
    name: 'Ivory',
    scaffold: Color(0xFFF6F4EC),
    surface: Color(0xFFFAF8F1),
    surfaceRaised: Color(0xFFFFFEFA),
    accent: evergreen,
    accentSoft: Color(0xFFE0EEE7),
    text: Color(0xFF152F2B),
    muted: Color(0xFF52615C),
    surfaceText: Color(0xFF1B302C),
    surfaceMuted: Color(0xFF53635D),
    border: Color(0xFFD6DCD2),
    shadow: Color(0x2414342A),
    readerBar: Color(0xFFFAF8F1),
    readerIcon: evergreen,
  );

  static const darkEmerald = AppPalette(
    id: 'dark_emerald',
    name: 'Charcoal',
    scaffold: Color(0xFF24211E),
    surface: Color(0xFFF4F0E8),
    surfaceRaised: Color(0xFFFCFAF5),
    accent: Color(0xFF80643B),
    accentSoft: Color(0xFFEBE2D2),
    text: Color(0xFFFAF6EF),
    muted: Color(0xCDDCD3C6),
    surfaceText: Color(0xFF302B26),
    surfaceMuted: Color(0xFF7A7267),
    border: Color(0xFFDED5C4),
    shadow: Color(0x66000000),
    readerBar: Color(0xFF24211E),
    readerIcon: Color(0xFFFAF6EF),
  );

  static const blackDark = AppPalette(
    id: 'black_dark',
    name: 'Dark',
    scaffold: Color(0xFF0C1918),
    surface: Color(0xFF132523),
    surfaceRaised: Color(0xFF1B302D),
    accent: champagne,
    accentSoft: Color(0xFF35382D),
    text: Color(0xFFFAF7ED),
    muted: Color(0xFFB7C9C2),
    surfaceText: Color(0xFFF3F3ED),
    surfaceMuted: Color(0xFFB7C9C2),
    border: Color(0xFF344B47),
    shadow: Color(0x88000000),
    readerBar: Color(0xFF132523),
    readerIcon: Color(0xFFEDF3EF),
  );

  static AppPalette forDarkMode(bool darkMode) {
    return darkMode ? darkEmerald : emerald;
  }

  static AppPalette forTheme({bool mushafDark = false, bool appDark = false}) =>
      appDark ? blackDark : emerald;

  static AppPalette of(BuildContext context) {
    final palette = Theme.of(context).extension<AppPalette>() ?? emerald;
    // Increase Contrast affects foreground legibility. The glass layers and
    // background stay the same when iOS changes accessibility settings.
    if (!MediaQuery.highContrastOf(context)) return palette;
    final ink = palette.isDark ? Colors.white : Colors.black;
    final secondary = palette.isDark
        ? const Color(0xFFE8E5E1)
        : const Color(0xFF443F39);
    return palette.copyWith(
      text: ink,
      muted: secondary,
      surfaceText: ink,
      surfaceMuted: secondary,
      readerIcon: secondary,
    );
  }

  ThemeData toThemeData() {
    final type =
        ThemeData(
          brightness: isDark ? Brightness.dark : Brightness.light,
        ).textTheme.apply(
          bodyColor: surfaceText,
          displayColor: surfaceText,
          fontFamily: 'Inter',
        );
    TextStyle label(TextStyle base) => base.copyWith(
      fontWeight: FontWeight.w600,
      fontVariations: const [FontVariation('wght', 580)],
      letterSpacing: 0,
    );
    final scheme =
        ColorScheme.fromSeed(
          seedColor: accent,
          brightness: isDark ? Brightness.dark : Brightness.light,
        ).copyWith(
          primary: accent,
          onPrimary: onAccent,
          surface: surface,
          onSurface: surfaceText,
          onSurfaceVariant: surfaceMuted,
          primaryContainer: accentSoft,
          onPrimaryContainer: accent,
          secondary: accent,
          secondaryContainer: accentSoft,
          onSecondaryContainer: surfaceText,
          outlineVariant: border,
          surfaceTint: Colors.transparent,
        );

    return ThemeData(
      colorScheme: scheme,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: PremiumPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: PremiumPageTransitionsBuilder(),
          TargetPlatform.windows: PremiumPageTransitionsBuilder(),
          TargetPlatform.linux: PremiumPageTransitionsBuilder(),
        },
      ),
      fontFamily: 'Inter',
      scaffoldBackgroundColor: scaffold,
      dividerTheme: DividerThemeData(
        color: border.withValues(alpha: .7),
        thickness: .7,
        space: 1,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 50),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
            fontVariations: [FontVariation('wght', 600)],
            letterSpacing: 0,
          ),
          shape: const StadiumBorder(),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? onAccent : Colors.white,
        ),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return accent;
          }
          return isDark ? const Color(0xFF676460) : const Color(0xFFBEBBB6);
        }),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        backgroundColor: text,
        contentTextStyle: TextStyle(color: surface, fontFamily: 'Inter'),
        actionTextColor: isDark ? emerald.accent : blackDark.accent,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceRaised,
        elevation: 4,
        shadowColor: shadow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: border),
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      dialogTheme: DialogThemeData(
        titleTextStyle: heading(22, color: surfaceText),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(32)),
        backgroundColor: surface,
        constraints: const BoxConstraints(maxWidth: 560),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        modalBackgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
        ),
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(maxWidth: 640),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        centerTitle: true,
        scrolledUnderElevation: 0,
        titleTextStyle: heading(22, color: text),
        foregroundColor: text,
        elevation: 0,
      ),
      textTheme: type.copyWith(
        titleMedium: label(type.titleMedium!),
        titleSmall: label(type.titleSmall!),
        labelLarge: label(type.labelLarge!),
        labelMedium: label(type.labelMedium!),
        bodyLarge: type.bodyLarge!.copyWith(letterSpacing: 0),
        bodyMedium: type.bodyMedium!.copyWith(letterSpacing: 0),
        bodySmall: type.bodySmall!.copyWith(letterSpacing: .05),
      ),
      extensions: [this],
      useMaterial3: true,
    );
  }

  @override
  AppPalette copyWith({
    String? id,
    String? name,
    Color? scaffold,
    Color? surface,
    Color? surfaceRaised,
    Color? accent,
    Color? accentSoft,
    Color? text,
    Color? muted,
    Color? surfaceText,
    Color? surfaceMuted,
    Color? border,
    Color? shadow,
    Color? readerBar,
    Color? readerIcon,
  }) {
    return AppPalette(
      id: id ?? this.id,
      name: name ?? this.name,
      scaffold: scaffold ?? this.scaffold,
      surface: surface ?? this.surface,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      accent: accent ?? this.accent,
      accentSoft: accentSoft ?? this.accentSoft,
      text: text ?? this.text,
      muted: muted ?? this.muted,
      surfaceText: surfaceText ?? this.surfaceText,
      surfaceMuted: surfaceMuted ?? this.surfaceMuted,
      border: border ?? this.border,
      shadow: shadow ?? this.shadow,
      readerBar: readerBar ?? this.readerBar,
      readerIcon: readerIcon ?? this.readerIcon,
    );
  }

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;

    return copyWith(
      scaffold: Color.lerp(scaffold, other.scaffold, t),
      surface: Color.lerp(surface, other.surface, t),
      surfaceRaised: Color.lerp(surfaceRaised, other.surfaceRaised, t),
      accent: Color.lerp(accent, other.accent, t),
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t),
      text: Color.lerp(text, other.text, t),
      muted: Color.lerp(muted, other.muted, t),
      surfaceText: Color.lerp(surfaceText, other.surfaceText, t),
      surfaceMuted: Color.lerp(surfaceMuted, other.surfaceMuted, t),
      border: Color.lerp(border, other.border, t),
      shadow: Color.lerp(shadow, other.shadow, t),
      readerBar: Color.lerp(readerBar, other.readerBar, t),
      readerIcon: Color.lerp(readerIcon, other.readerIcon, t),
    );
  }
}
