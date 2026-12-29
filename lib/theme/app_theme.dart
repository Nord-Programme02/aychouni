import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class ThemeProvider extends ChangeNotifier {
  bool _isDarkMode = true;

  bool get isDarkMode => _isDarkMode;

  void toggleTheme() {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
  }

  void setDarkMode(bool value) {
    _isDarkMode = value;
    notifyListeners();
  }

  ThemeData get currentTheme => _isDarkMode ? AppTheme.darkTheme : AppTheme.lightTheme;
}

class AppTheme {
  // ====== DARK MODE COLORS ======
  static const Color primaryDark = Color(0xFF0D1B2A);
  static const Color primaryMid = Color(0xFF1B2838);
  static const Color surfaceDark = Color(0xFF162032);
  static const Color cardDark = Color(0xFF1E2D42);
  static const Color cardDarkHover = Color(0xFF243550);

  // ====== LIGHT MODE COLORS ======
  static const Color primaryLight = Color(0xFFF5F7FA);
  static const Color primaryMidLight = Color(0xFFFFFFFF);
  static const Color surfaceLight = Color(0xFFF0F2F5);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color cardLightHover = Color(0xFFF0F4F8);

  // Accent Colors (shared)
  static const Color accentGreen = Color(0xFF00E676);
  static const Color accentGreenLight = Color(0xFF69F0AE);
  static const Color accentGreenGlow = Color(0xFF00E676);
  static const Color accentBlue = Color(0xFF448AFF);
  static const Color accentOrange = Color(0xFFFF9100);
  static const Color accentRed = Color(0xFFFF5252);
  static const Color accentGold = Color(0xFFFFD740);
  static const Color accentCyan = Color(0xFF18FFFF);
  static const Color accentPurple = Color(0xFFB388FF);

  // Text Colors - Dark Mode
  static const Color textPrimary = Color(0xFFE0E0E0);
  static const Color textSecondary = Color(0xFF90A4AE);
  static const Color textMuted = Color(0xFF607D8B);

  // Text Colors - Light Mode
  static const Color textPrimaryLight = Color(0xFF1A1A2E);
  static const Color textSecondaryLight = Color(0xFF546E7A);
  static const Color textMutedLight = Color(0xFF90A4AE);

  // Dynamic getters based on context
  static Color getTextPrimary(bool isDark) => isDark ? textPrimary : textPrimaryLight;
  static Color getTextSecondary(bool isDark) => isDark ? textSecondary : textSecondaryLight;
  static Color getTextMuted(bool isDark) => isDark ? textMuted : textMutedLight;
  static Color getPrimaryDark(bool isDark) => isDark ? primaryDark : primaryLight;
  static Color getPrimaryMid(bool isDark) => isDark ? primaryMid : primaryMidLight;
  static Color getCardDark(bool isDark) => isDark ? cardDark : cardLight;
  static Color getCardDarkHover(bool isDark) => isDark ? cardDarkHover : cardLightHover;
  static Color getSurfaceDark(bool isDark) => isDark ? surfaceDark : surfaceLight;

  // Glow effect for price display
  static List<Shadow> priceGlow = [
    Shadow(color: accentGreen.withAlpha(200), blurRadius: 20),
    Shadow(color: accentGreen.withAlpha(100), blurRadius: 40),
    Shadow(color: accentGreen.withAlpha(50), blurRadius: 60),
  ];

  static List<Shadow> adhkarGlow = [
    Shadow(color: accentGold.withAlpha(180), blurRadius: 15),
    Shadow(color: accentGold.withAlpha(80), blurRadius: 30),
  ];

  // ====== DARK THEME ======
  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: primaryDark,
      primaryColor: accentBlue,
      colorScheme: const ColorScheme.dark(
        primary: accentBlue,
        secondary: accentGreen,
        surface: surfaceDark,
        error: accentRed,
        onPrimary: Colors.white,
        onSecondary: Colors.black,
        onSurface: textPrimary,
      ),
      textTheme: GoogleFonts.cairoTextTheme(
        const TextTheme(
          displayLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.bold),
          displayMedium: TextStyle(color: textPrimary, fontWeight: FontWeight.bold),
          displaySmall: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
          headlineLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.bold),
          headlineMedium: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
          headlineSmall: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
          titleLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
          titleMedium: TextStyle(color: textPrimary),
          titleSmall: TextStyle(color: textSecondary),
          bodyLarge: TextStyle(color: textPrimary),
          bodyMedium: TextStyle(color: textSecondary),
          bodySmall: TextStyle(color: textMuted),
          labelLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.w600),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: primaryMid,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(
          color: textPrimary,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: const IconThemeData(color: textPrimary),
      ),
      cardTheme: CardThemeData(
        color: cardDark,
        elevation: 4,
        shadowColor: Colors.black54,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardDark,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: textMuted.withAlpha(50)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: textMuted.withAlpha(80)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: accentBlue, width: 2),
        ),
        labelStyle: const TextStyle(color: textSecondary),
        hintStyle: const TextStyle(color: textMuted),
        prefixIconColor: textSecondary,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accentBlue,
          side: const BorderSide(color: accentBlue),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accentGreen,
        foregroundColor: Colors.black,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: primaryMid,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardDark,
        contentTextStyle: GoogleFonts.cairo(color: textPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: textMuted.withAlpha(40),
        thickness: 1,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: primaryMid,
        selectedIconTheme: const IconThemeData(color: accentGreen, size: 28),
        unselectedIconTheme: const IconThemeData(color: textMuted, size: 24),
        selectedLabelTextStyle: GoogleFonts.cairo(color: accentGreen, fontWeight: FontWeight.w600),
        unselectedLabelTextStyle: GoogleFonts.cairo(color: textMuted),
        indicatorColor: accentGreen.withAlpha(30),
      ),
    );
  }

  // ====== LIGHT THEME ======
  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      scaffoldBackgroundColor: primaryLight,
      primaryColor: accentBlue,
      colorScheme: const ColorScheme.light(
        primary: accentBlue,
        secondary: Color(0xFF00C853),
        surface: surfaceLight,
        error: accentRed,
        onPrimary: Colors.white,
        onSecondary: Colors.white,
        onSurface: textPrimaryLight,
      ),
      textTheme: GoogleFonts.cairoTextTheme(
        const TextTheme(
          displayLarge: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.bold),
          displayMedium: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.bold),
          displaySmall: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.w600),
          headlineLarge: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.bold),
          headlineMedium: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.w600),
          headlineSmall: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.w600),
          titleLarge: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.w600),
          titleMedium: TextStyle(color: textPrimaryLight),
          titleSmall: TextStyle(color: textSecondaryLight),
          bodyLarge: TextStyle(color: textPrimaryLight),
          bodyMedium: TextStyle(color: textSecondaryLight),
          bodySmall: TextStyle(color: textMutedLight),
          labelLarge: TextStyle(color: textPrimaryLight, fontWeight: FontWeight.w600),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: primaryMidLight,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: GoogleFonts.cairo(
          color: textPrimaryLight,
          fontSize: 20,
          fontWeight: FontWeight.bold,
        ),
        iconTheme: const IconThemeData(color: textPrimaryLight),
      ),
      cardTheme: CardThemeData(
        color: cardLight,
        elevation: 2,
        shadowColor: Colors.black12,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardLight,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: textMutedLight.withAlpha(80)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: textMutedLight.withAlpha(100)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: accentBlue, width: 2),
        ),
        labelStyle: const TextStyle(color: textSecondaryLight),
        hintStyle: const TextStyle(color: textMutedLight),
        prefixIconColor: textSecondaryLight,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accentBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.cairo(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accentBlue,
          side: const BorderSide(color: accentBlue),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: Color(0xFF00C853),
        foregroundColor: Colors.white,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cardLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: cardLight,
        contentTextStyle: GoogleFonts.cairo(color: textPrimaryLight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        behavior: SnackBarBehavior.floating,
      ),
      dividerTheme: DividerThemeData(
        color: textMutedLight.withAlpha(50),
        thickness: 1,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: primaryMidLight,
        selectedIconTheme: const IconThemeData(color: Color(0xFF00C853), size: 28),
        unselectedIconTheme: const IconThemeData(color: textMutedLight, size: 24),
        selectedLabelTextStyle: GoogleFonts.cairo(color: const Color(0xFF00C853), fontWeight: FontWeight.w600),
        unselectedLabelTextStyle: GoogleFonts.cairo(color: textMutedLight),
        indicatorColor: const Color(0xFF00C853).withAlpha(30),
      ),
    );
  }

  // Glassmorphism decoration
  static BoxDecoration glassMorphism({Color? color, double opacity = 0.1}) {
    return BoxDecoration(
      color: (color ?? Colors.white).withAlpha((opacity * 255).toInt()),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(
        color: Colors.white.withAlpha(20),
      ),
    );
  }

  // Gradient card decoration
  static BoxDecoration gradientCard({
    required Color startColor,
    required Color endColor,
  }) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [startColor, endColor],
      ),
      borderRadius: BorderRadius.circular(16),
      boxShadow: [
        BoxShadow(
          color: startColor.withAlpha(60),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}
