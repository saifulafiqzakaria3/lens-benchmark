import 'package:material_ui/material_ui.dart';

/// Colour tokens from spec/design.md.
class LensColors {
  const LensColors({
    required this.background,
    required this.surface,
    required this.textPrimary,
    required this.textSecondary,
    required this.separator,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color textPrimary;
  final Color textSecondary;
  final Color separator;
  final Color accent;

  static const Color detailBackground = Color(0xFF000000);

  static const light = LensColors(
    background: Color(0xFFFFFFFF),
    surface: Color(0xFFF2F2F7),
    textPrimary: Color(0xFF000000),
    textSecondary: Color(0xFF6C6C70),
    separator: Color(0xFFC6C6C8),
    accent: Color(0xFFFF2D55),
  );

  static const dark = LensColors(
    background: Color(0xFF000000),
    surface: Color(0xFF1C1C1E),
    textPrimary: Color(0xFFFFFFFF),
    textSecondary: Color(0xFFAEAEB2),
    separator: Color(0xFF38383A),
    accent: Color(0xFFFF375F),
  );

  static LensColors of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Type scale from spec/design.md. Sizes are base sizes; Flutter applies the
/// system text scale (Dynamic Type) through MediaQuery.textScaler.
class LensText {
  static const title = TextStyle(fontSize: 28, fontWeight: FontWeight.bold);
  static const headline = TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
  static const body = TextStyle(fontSize: 17, fontWeight: FontWeight.normal);
  static const subhead = TextStyle(fontSize: 15, fontWeight: FontWeight.normal);
  static const caption = TextStyle(fontSize: 12, fontWeight: FontWeight.normal);
}

ThemeData buildTheme(Brightness brightness) {
  final c = brightness == Brightness.dark ? LensColors.dark : LensColors.light;
  return ThemeData(
    brightness: brightness,
    colorScheme: ColorScheme.fromSeed(
      seedColor: c.accent,
      brightness: brightness,
      primary: c.accent,
      surface: c.background,
    ),
    scaffoldBackgroundColor: c.background,
    dividerColor: c.separator,
    appBarTheme: AppBarTheme(
      backgroundColor: c.background,
      foregroundColor: c.textPrimary,
      surfaceTintColor: Colors.transparent,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.accent,
        foregroundColor: Colors.white,
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
  );
}
