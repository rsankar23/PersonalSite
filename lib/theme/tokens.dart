import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens from the Figma "Spotify" variant (dark surfaces, green accent).
class AppColors {
  static const background = Color(0xFF121212);
  static const surface = Color(0xFF1F1F1F);
  static const ink = Color(0xFFFFFFFF);
  static const muted = Color(0xFFB3B3B3);
  static const border = Color(0xFF383838);
  static const accent = Color(0xFF1ED760);
  static const onAccent = Color(0xFF07140B); // text/icons on green
  static const accentTint = Color(0xFF173B29);
  static const accentLine = Color(0x331ED760); // rgba(30,215,96,0.2)
  static const dark = Color(0xFF080808);
  static const darkBorder = Color(0xFF383838);
  static const darkMuted = Color(0xFFB3B3B3);
  static const heroTop = Color(0xFF183C2B);

  // Workspace additions
  static const surfaceMuted = Color(0xFF2A2A2A);
  static const amberBg = Color(0xFF3A3017);
  static const amberText = Color(0xFFF0C04A);
  static const greenBg = Color(0xFF173B29);
  static const greenText = Color(0xFF1ED760);
  static const errorText = Color(0xFFFF8A7A);
  static const errorBorder = Color(0xFFE5604F);
  static const errorBg = Color(0xFF3A1F1C);
  static const scrim = Color(0xB3000000);
}

class AppGradients {
  /// Green fading into the page background, used behind hero areas.
  static const hero = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.heroTop, AppColors.background],
  );
}

/// Spotify variant is all Inter: display text is ExtraBold with tight tracking.
class AppText {
  static TextStyle serif(double size,
          {Color color = AppColors.ink, double height = 1.1, double? spacing}) =>
      GoogleFonts.inter(
          fontSize: size,
          color: color,
          height: height,
          fontWeight: FontWeight.w800,
          letterSpacing: spacing ?? -0.03 * size);

  static TextStyle mono(double size,
          {Color color = AppColors.muted, double height = 1.6, double? spacing}) =>
      GoogleFonts.inter(
          fontSize: size,
          color: color,
          height: height,
          fontWeight: FontWeight.w500,
          letterSpacing: spacing);

  static TextStyle sans(double size,
          {Color color = AppColors.ink,
          double height = 1.4,
          FontWeight weight = FontWeight.w400}) =>
      GoogleFonts.inter(
          fontSize: size, color: color, height: height, fontWeight: weight);
}

/// Layout breakpoints. The Figma file has 1440px desktop and 402px mobile frames.
class Breakpoints {
  static const double wide = 960;
  static const double maxContent = 1440;
}
