import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Design tokens taken from the Figma file (colors, type, breakpoints).
class AppColors {
  static const background = Color(0xFFF6F4EF);
  static const surface = Color(0xFFFDFCF9);
  static const ink = Color(0xFF232722);
  static const muted = Color(0xFF72756D);
  static const border = Color(0xFFDDDED5);
  static const accent = Color(0xFF304FD0);
  static const accentTint = Color(0xFFE9EDFC);
  static const accentLine = Color(0x33304FD0); // rgba(48,79,208,0.2)
  static const dark = Color(0xFF202820);
  static const darkBorder = Color(0xFF41493E);
  static const darkMuted = Color(0xFFB8C0B1);

  // Workspace additions
  static const surfaceMuted = Color(0xFFECECE5);
  static const amberBg = Color(0xFFF5EDD9);
  static const amberText = Color(0xFF8C6733);
  static const greenBg = Color(0xFFEDF1E8);
  static const greenText = Color(0xFF53674F);
  static const errorText = Color(0xFFB23A2E);
  static const errorBorder = Color(0xFFC95A4C);
  static const errorBg = Color(0xFFF8E9E6);
  static const scrim = Color(0x99202820);
}

class AppText {
  static TextStyle serif(double size,
          {Color color = AppColors.ink, double height = 1.1, double? spacing}) =>
      GoogleFonts.instrumentSerif(
          fontSize: size, color: color, height: height, letterSpacing: spacing);

  static TextStyle mono(double size,
          {Color color = AppColors.muted, double height = 1.6, double? spacing}) =>
      GoogleFonts.ibmPlexMono(
          fontSize: size, color: color, height: height, letterSpacing: spacing);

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
