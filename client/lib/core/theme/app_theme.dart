import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// KIET Deemed to be University Modern Institutional ERP Design System
/// Brand Navy (#1B4568) + Saffron Accent (#F36621) + Clean SaaS Surfaces
class AppTheme {
  AppTheme._();

  // ---- KIET University Brand & Modern ERP Palette ----
  static const Color kietNavy = Color(0xFF1B4568);
  static const Color kietNavyDark = Color(0xFF0F2B42);
  static const Color kietNavyDeep = Color(0xFF0B2033);
  static const Color kietNavySoft = Color(0xFFEEF4FA);
  static const Color kietOrange = Color(0xFFF36621);
  static const Color kietOrangeSoft = Color(0xFFFFF3ED);
  static const Color kietOrangeDark = Color(0xFFD65214);

  // Core semantic aliases
  static const Color primaryColor = kietNavy;
  static const Color primaryDark = kietNavyDark;
  static const Color accentColor = kietOrange;
  static const Color secondaryColor = kietOrange;

  static const Color canvasWhite = Color(0xFFF6F8FC); // Crisp cool SaaS backdrop
  static const Color cardLight = Color(0xFFFFFFFF); // Elevated pure white surface
  static const Color surfaceFrosted = Color(0xFFF8FAFD); // Input / table header tint
  static const Color surfacePlatinum = Color(0xFFF1F5F9); // Pill / hover surface
  static const Color cardGlass = Color(0xFFFFFFFF);

  static const Color textObsidian = Color(0xFF0F172A); // Deep slate ink
  static const Color canvasDark = kietNavyDark;
  static const Color textPureWhite = Color(0xFFFFFFFF);
  static const Color textPlatinum = Color(0xFFE2E8F0);
  static const Color textMuted = Color(0xFF64748B); // Refined modern slate grey
  static const Color borderSilver = Color(0xFFE6ECF5); // Ultra-light hairline divider

  // Semantic Status Colors
  static const Color successColor = Color(0xFF10B981); // Fresh emerald
  static const Color warningColor = Color(0xFFF59E0B); // Warm amber
  static const Color errorColor = Color(0xFFEF4444); // Clean rose crimson

  // ---- Modern Soft-Elevated Surface Decorator ----
  static BoxDecoration glassDecoration({
    double radius = 14,
    Color? borderColor,
    Color? backgroundColor,
    bool topHighlight = false,
    bool glow = false,
  }) {
    return BoxDecoration(
      color: backgroundColor ?? cardLight,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: borderColor ?? borderSilver,
        width: 1,
      ),
      boxShadow: [
        if (glow)
          BoxShadow(
            color: kietNavy.withValues(alpha: 0.14),
            offset: const Offset(0, 8),
            blurRadius: 24,
            spreadRadius: -2,
          )
        else
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.035),
            offset: const Offset(0, 4),
            blurRadius: 16,
            spreadRadius: -2,
          ),
        BoxShadow(
          color: const Color(0xFF0F172A).withValues(alpha: 0.02),
          offset: const Offset(0, 1),
          blurRadius: 3,
        ),
      ],
    );
  }

  // ---- Hero / Accent Gradient Decorator ----
  static BoxDecoration flameGlowDecoration({
    double radius = 12,
    bool isGlowing = true,
  }) {
    return BoxDecoration(
      gradient: const LinearGradient(
        colors: [kietNavy, kietNavyDeep],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: [
        if (isGlowing)
          BoxShadow(
            color: kietNavy.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
      ],
    );
  }

  static ThemeData get lightTheme {
    final baseTextTheme = GoogleFonts.plusJakartaSansTextTheme();
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: ColorScheme.fromSeed(
        seedColor: kietNavy,
        brightness: Brightness.light,
        primary: kietNavy,
        onPrimary: Colors.white,
        secondary: kietOrange,
        onSecondary: Colors.white,
        error: errorColor,
        surface: cardLight,
        onSurface: textObsidian,
      ),
      scaffoldBackgroundColor: canvasWhite,
      canvasColor: canvasWhite,
      cardColor: cardLight,
      dialogTheme: DialogThemeData(
        backgroundColor: cardLight,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      textTheme: baseTextTheme.apply(
        bodyColor: textObsidian,
        displayColor: textObsidian,
      ),
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: cardLight,
        foregroundColor: textObsidian,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: textObsidian,
          letterSpacing: -0.3,
        ),
        iconTheme: const IconThemeData(color: textObsidian),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: kietNavy,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textObsidian,
          backgroundColor: Colors.white,
          side: const BorderSide(color: borderSilver, width: 1),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.1,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceFrosted,
        hintStyle: TextStyle(
          color: textMuted.withValues(alpha: 0.75),
          fontSize: 13,
        ),
        labelStyle: const TextStyle(
          color: textMuted,
          fontSize: 13,
          fontWeight: FontWeight.w500,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: borderSilver, width: 1),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: borderSilver, width: 1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: kietNavy, width: 1.6),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: borderSilver, width: 1),
        ),
        color: cardLight,
      ),
      dividerTheme: const DividerThemeData(
        color: borderSilver,
        thickness: 1,
      ),
      dividerColor: borderSilver,
    );
  }

  static ThemeData get darkTheme => lightTheme;
}
