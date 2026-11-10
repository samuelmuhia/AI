import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class IdeTheme {
  // Ultra-sleek Vibe/Cursor dark palette
  static const Color bgDark = Color(0xFF131316);
  static const Color bgSidebar = Color(0xFF18181C);
  static const Color bgCard = Color(0xFF1F1F25);
  static const Color bgEditor = Color(0xFF16161A);
  static const Color bgActivityBar = Color(0xFF141417);
  
  static const Color accentGold = Color(0xFFE58B35);
  static const Color accentBlue = Color(0xFF3B82F6);
  static const Color accentEmerald = Color(0xFF10B981);
  static const Color accentPurple = Color(0xFFA855F7);
  static const Color accentCyan = Color(0xFF06B6D4);
  static const Color accentCrimson = Color(0xFFEF4444);
  
  static const Color borderDark = Color(0xFF27272E);
  static const Color borderLight = Color(0xFF32323B);
  
  static const Color textMain = Color(0xFFF3F4F6);
  static const Color textMuted = Color(0xFF8C8E9A);
  static const Color textSubtle = Color(0xFF5A5C66);

  static ThemeData get darkTheme {
    return ThemeData.dark().copyWith(
      scaffoldBackgroundColor: bgDark,
      primaryColor: accentGold,
      cardColor: bgCard,
      dividerColor: borderDark,
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).copyWith(
        bodyMedium: const TextStyle(color: textMain, fontSize: 13),
        bodySmall: const TextStyle(color: textMuted, fontSize: 12),
      ),
      colorScheme: const ColorScheme.dark(
        primary: accentGold,
        secondary: accentBlue,
        surface: bgSidebar,
      ),
    );
  }

  static TextStyle get monoStyle => GoogleFonts.firaCode(
        fontSize: 13,
        color: const Color(0xFFE2E8F0),
        height: 1.5,
      );
}
