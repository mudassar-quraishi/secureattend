import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  AppTheme._();

  // ---- 5-Color Palette (#FFFFFF, #191919, #F15025, #E6E8E6, #CED0CE) ----
  static const Color canvasWhite = Color(0xFFFFFFFF); // Pure White Canvas Background
  static const Color primaryColor = Color(0xFFF15025); // Vibrant Flame Orange
  static const Color primaryDark = Color(0xFFD4411B); // Deep Flame Orange
  static const Color textObsidian = Color(0xFF191919); // High-Contrast Obsidian Text
  static const Color canvasDark = Color(0xFF191919); // Backward compatibility alias
  static const Color textPureWhite = Color(0xFFFFFFFF); // Pure White Text on dark buttons
  static const Color textPlatinum = Color(0xFFE6E8E6); // Platinum Tone
  static const Color surfacePlatinum = Color(0xFFE6E8E6); // Platinum surface fill for badges/chips
  static const Color textMuted = Color(0xFF5F5E5E); // Muted Slate-Obsidian
  static const Color borderSilver = Color(0xFFCED0CE); // Silver 1px Hairline Borders
  static const Color surfaceFrosted = Color(0xFFF8FAF8); // Frosted Card Well
  static const Color cardGlass = Color(0xF2FFFFFF); // 95% White Frosted Glass
  static const Color cardLight = Color(0xFFFFFFFF); // Crisp Pure White Card

  // Semantic status colors
  static const Color successColor = Color(0xFF10B981); // Emerald Pass
  static const Color warningColor = Color(0xFFF15025); // Flame Orange Warning / Flag
  static const Color errorColor = Color(0xFFEF4444); // Crimson Rejection
  static const Color secondaryColor = Color(0xFFCED0CE);
  static const Color accentColor = Color(0xFFF15025);

  // ---- Glassmorphism Container Decorator (Pure White Canvas Frosted Acrylic) ----
  static BoxDecoration glassDecoration({
    double radius = 16,
    Color? borderColor,
    Color? backgroundColor,
    bool topHighlight = true,
    bool glow = false,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? borderSilver.withValues(alpha: 0.8),
        width: 1,
      ),
      boxShadow: [
        if (topHighlight)
          const BoxShadow(
            color: Colors.white,
            offset: Offset(0, 1),
            blurRadius: 0,
            spreadRadius: 0,
          ),
        if (glow)
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.28),
            offset: const Offset(0, 4),
            blurRadius: 20,
            spreadRadius: 0,
          ),
        BoxShadow(
          color: const Color(0xFF191919).withValues(alpha: 0.05),
          offset: const Offset(0, 4),
          blurRadius: 20,
          spreadRadius: 0,
        ),
        BoxShadow(
          color: const Color(0xFF191919).withValues(alpha: 0.02),
          offset: const Offset(0, 1),
          blurRadius: 4,
          spreadRadius: 0,
        ),
      ],
    );
  }

  // ---- Flame Glow Button / Pill Decorator ----
  static BoxDecoration flameGlowDecoration({
    double radius = 10,
    bool isGlowing = true,
  }) {
    return BoxDecoration(
      gradient: const LinearGradient(
        colors: [primaryColor, primaryDark],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        if (isGlowing)
          BoxShadow(
            color: primaryColor.withValues(alpha: 0.40),
            blurRadius: 16,
            offset: const Offset(0, 6),
            spreadRadius: 0,
          ),
      ],
    );
  }

  // ---- Light Theme (#FFFFFF Pure White Background + shadcn UI) ----
  static ThemeData get lightTheme {
    final baseTextTheme = GoogleFonts.interTextTheme();
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: primaryColor,
        brightness: Brightness.light,
        primary: primaryColor,
        onPrimary: Colors.white,
        secondary: borderSilver,
        error: errorColor,
        surface: Colors.white,
        onSurface: textObsidian,
      ),
      scaffoldBackgroundColor: canvasWhite,
      canvasColor: canvasWhite,
      cardColor: Colors.white,
      dialogBackgroundColor: Colors.white,
      textTheme: baseTextTheme.apply(
        bodyColor: textObsidian,
        displayColor: textObsidian,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: textObsidian,
        titleTextStyle: GoogleFonts.inter(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textObsidian,
          letterSpacing: -0.02,
        ),
        iconTheme: const IconThemeData(color: textObsidian),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: Colors.white,
          elevation: 0,
          shadowColor: primaryColor.withValues(alpha: 0.4),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.01,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textObsidian,
          backgroundColor: Colors.white,
          side: const BorderSide(color: borderSilver, width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: GoogleFonts.inter(
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        hintStyle: TextStyle(
          color: textObsidian.withValues(alpha: 0.4),
          fontSize: 13,
        ),
        labelStyle: const TextStyle(
          color: textObsidian,
          fontSize: 14,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderSilver, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: borderSilver, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: primaryColor, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: borderSilver, width: 1),
        ),
        color: Colors.white,
      ),
      dividerColor: borderSilver.withValues(alpha: 0.6),
    );
  }

  // Dark Theme fallback
  static ThemeData get darkTheme => lightTheme;
}
