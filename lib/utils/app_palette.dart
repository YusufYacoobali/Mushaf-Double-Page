import 'app_motion.dart';
import 'package:flutter/material.dart';

class AppPalette extends ThemeExtension<AppPalette> {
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
      accent.computeLuminance() > .179 ? const Color(0xFF072D2A) : Colors.white;

  static const emerald = AppPalette(
    id: 'emerald',
    name: 'Sea glass',
    scaffold: Color(0xFFEDF4F8),
    surface: Color(0xFFF7FBFC),
    surfaceRaised: Color(0xFFFFFFFF),
    accent: Color(0xFF006E64),
    accentSoft: Color(0xFFD4F3EB),
    text: Color(0xFF112B35),
    muted: Color(0xFF4B626F),
    surfaceText: Color(0xFF112B35),
    surfaceMuted: Color(0xFF4B626F),
    border: Color(0xFFCDDDE3),
    shadow: Color(0x19204662),
    readerBar: Color(0xFFEDF4F8),
    readerIcon: Color(0xFF006E64),
  );

  static const darkEmerald = AppPalette(
    id: 'dark_emerald',
    name: 'Charcoal',
    scaffold: Color(0xFF122730),
    surface: Color(0xFFF7FBFC),
    surfaceRaised: Color(0xFFFFFFFF),
    accent: Color(0xFF006E64),
    accentSoft: Color(0xFFD4F3EB),
    text: Color(0xFFEDF9FA),
    muted: Color(0xFFB2C7CE),
    surfaceText: Color(0xFF112B35),
    surfaceMuted: Color(0xFF4B626F),
    border: Color(0xFFCDDDE3),
    shadow: Color(0x66000000),
    readerBar: Color(0xFF122730),
    readerIcon: Color(0xFFEDF9FA),
  );

  static const blackDark = AppPalette(
    id: 'black_dark',
    name: 'Dark',
    scaffold: Color(0xFF09171F),
    surface: Color(0xFF142731),
    surfaceRaised: Color(0xFF203943),
    accent: Color(0xFF70E0C7),
    accentSoft: Color(0xFF1C4545),
    text: Color(0xFFF1FCFF),
    muted: Color(0xFFB4CCD4),
    surfaceText: Color(0xFFEDF9FA),
    surfaceMuted: Color(0xFFB7CDD4),
    border: Color(0xFF354F59),
    shadow: Color(0x4A00080D),
    readerBar: Color(0xFF142731),
    readerIcon: Color(0xFF70E0C7),
  );

  static AppPalette forDarkMode(bool darkMode) {
    return darkMode ? darkEmerald : emerald;
  }

  static AppPalette forTheme({bool mushafDark = false, bool appDark = false}) {
    if (appDark) return blackDark;
    return emerald;
  }

  static AppPalette of(BuildContext context) {
    return Theme.of(context).extension<AppPalette>() ?? emerald;
  }

  ThemeData toThemeData() {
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
          ),
          shape: const StadiumBorder(),
        ),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        thumbColor: const WidgetStatePropertyAll(Colors.white),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return isDark ? const Color(0xFF15B899) : accent;
          }
          return isDark ? const Color(0xFF51646D) : const Color(0xFFB7C7CF);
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
      dialogTheme: DialogThemeData(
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
        titleTextStyle: TextStyle(
          color: text,
          fontFamily: 'Inter',
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -.5,
        ),
        foregroundColor: text,
        elevation: 0,
      ),
      textTheme:
          ThemeData(
            brightness: isDark ? Brightness.dark : Brightness.light,
          ).textTheme.apply(
            bodyColor: surfaceText,
            displayColor: surfaceText,
            fontFamily: 'Inter',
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
