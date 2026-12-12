import 'package:flutter/material.dart';

class KwilPalette {
  final String id;
  final String name;
  final Color bg;
  final Color bgSecondary;
  final Color card;
  final Color border;
  final Color accent;
  final Color textPrimary;
  final Color textSecondary;

  const KwilPalette({
    required this.id,
    required this.name,
    required this.bg,
    required this.bgSecondary,
    required this.card,
    required this.border,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
  });

  bool get isLight => id == 'light';
}

class AppTheme {
  AppTheme._();

  static const dark = KwilPalette(
    id: 'kwil_dark',
    name: 'Dark',
    bg: Color(0xFF09090B),
    bgSecondary: Color(0xFF121215),
    card: Color(0xFF18181C),
    border: Color(0xFF303038),
    accent: Color(0xFF3B82F6),
    textPrimary: Color(0xFFF4F4F5),
    textSecondary: Color(0xFFA1A1AA),
  );
  static const nord = KwilPalette(
    id: 'nord',
    name: 'Nord',
    bg: Color(0xFF2E3440),
    bgSecondary: Color(0xFF242933),
    card: Color(0xFF3B4252),
    border: Color(0xFF434C5E),
    accent: Color(0xFF88C0D0),
    textPrimary: Color(0xFFECEFF4),
    textSecondary: Color(0xFFD8DEE9),
  );
  static const light = KwilPalette(
    id: 'light',
    name: 'Light',
    bg: Color(0xFFF8FAFC),
    bgSecondary: Color(0xFFF1F5F9),
    card: Color(0xFFFFFFFF),
    border: Color(0xFFE2E8F0),
    accent: Color(0xFF2563EB),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
  );

  static const allThemes = [dark, nord, light];

  static KwilPalette getPalette(String id) =>
      allThemes.firstWhere((palette) => palette.id == id, orElse: () => dark);

  static ThemeData buildMaterialTheme(KwilPalette palette) {
    final base = palette.isLight ? ThemeData.light() : ThemeData.dark();
    final scheme = palette.isLight ? Brightness.light : Brightness.dark;
    return base.copyWith(
      scaffoldBackgroundColor: palette.bg,
      colorScheme: ColorScheme.fromSeed(
        seedColor: palette.accent,
        brightness: scheme,
        surface: palette.card,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.bgSecondary,
        foregroundColor: palette.textPrimary,
        elevation: 0,
        toolbarHeight: 64,
      ),
      iconTheme: const IconThemeData(size: 27),
      cardColor: palette.card,
      dividerColor: palette.border,
      textTheme: base.textTheme.apply(
        bodyColor: palette.textPrimary,
        displayColor: palette.textPrimary,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.bgSecondary,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: palette.border),
        ),
      ),
    );
  }
}
