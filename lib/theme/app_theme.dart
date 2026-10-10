import 'package:flutter/material.dart';

class AppTheme {
  /// Nama keluarga font yang dipakai di seluruh aplikasi. Ditulis sekali di
  /// sini supaya tema terang, tema gelap, dan tema layar linimasa
  /// (theme/feed_palette.dart) tidak bisa melenceng sendiri-sendiri.
  ///
  /// Inter adalah satu-satunya font teks aplikasi ini, di APK maupun PWA —
  /// tidak ada pengecualian, termasuk teks yang dulu memakai 'monospace'
  /// (koordinat GPS dan jam layar login). Layar loading PWA di `web/index.html`
  /// memakai keluarga yang sama, dan itu satu-satunya tempat lain yang menulis
  /// nama font; jangan tambahkan yang ketiga.
  ///
  /// Berkasnya dibundel di assets/fonts dan di-subset ke Latin + tanda baca,
  /// bukan diambil dari fonts.gstatic.com saat aplikasi jalan. Dulu lewat
  /// GoogleFonts.poppinsTextTheme, yang membuat teks sempat tampil dengan font
  /// cadangan lalu berganti begitu unduhan selesai.
  static const String fontFamily = 'Inter';

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0D47A1),
        primary: const Color(0xFF0D47A1),
        secondary: const Color(0xFF1976D2),
        surface: const Color(0xFFF8FAFC),
      ),
      scaffoldBackgroundColor: const Color(0xFFF8FAFC),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0D47A1),
        brightness: Brightness.dark,
        primary: const Color(0xFF90CAF9),
        secondary: const Color(0xFF64B5F6),
        surface: const Color(0xFF0F172A),
      ),
      scaffoldBackgroundColor: const Color(0xFF0F172A),
      appBarTheme: const AppBarTheme(
        elevation: 0,
        backgroundColor: Color(0xFF1E293B),
        foregroundColor: Colors.white,
        centerTitle: false,
      ),
    );
  }
}
