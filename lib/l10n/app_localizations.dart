import 'package:flutter/material.dart';

class AppLocalizations {
  final Locale locale;

  AppLocalizations(this.locale);

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const Map<String, Map<String, String>> _localizedValues = {
    'en': {
      'settings': 'Settings',
      'darkMode': 'Dark Mode',
      'language': 'Language',
      'notifSound': 'Notification Sound',
      'privacy': 'Privacy Policy',
      'help': 'Help',
      'appVersion': 'App Version',
      'logout': 'Logout',
      'on': 'On',
      'off': 'Off',
      'appInfo': 'Application Info',
      'logoutConfirm': 'Are you sure you want to logout?',
      'cancel': 'Cancel',
      'version': 'Version',
      'indonesian': 'Indonesian',
      'english': 'English',
      'notificationSoundUpdated': 'Notification sound updated',
      'app': 'Application',
      'about': 'About',
      'helpContent': 'How to use: \n1. Browse books\n2. Scan barcode to borrow\n3. Return on time\n\nContact: https://github.com/renaldimahmud/laifa-apk\nWA: +628123456789',
      'aboutApp': 'LAIFA\nVersion 1.0.1\n© 2026 LAIFA',
      'privacyPolicy': 'Privacy Policy\n\nWe value your privacy. Your data is used only for library management and will not be shared with third parties without your consent.',
    },
    'id': {
      'settings': 'Pengaturan',
      'darkMode': 'Mode Gelap',
      'language': 'Bahasa',
      'notifSound': 'Suara Notifikasi',
      'privacy': 'Kebijakan Privasi',
      'help': 'Bantuan',
      'appVersion': 'Versi Aplikasi',
      'logout': 'Keluar',
      'on': 'Aktif',
      'off': 'Nonaktif',
      'appInfo': 'Informasi Aplikasi',
      'logoutConfirm': 'Apakah Anda yakin ingin keluar?',
      'cancel': 'Batal',
      'version': 'Versi',
      'indonesian': 'Bahasa Indonesia',
      'english': 'Bahasa Inggris',
      'notificationSoundUpdated': 'Suara notifikasi diperbarui',
      'app': 'Aplikasi',
      'about': 'Tentang',
      'helpContent': 'Cara menggunakan: \n1. Jelajahi buku\n2. Scan barcode untuk pinjam\n3. Kembalikan tepat waktu\n\nKontak: https://github.com/renaldimahmud/laifa-apk\nWA: +628123456789',
      'aboutApp': 'LAIFA\nVersi 1.0.1\n© 2026 LAIFA',
      'privacyPolicy': 'Kebijakan Privasi\n\nKami menghargai privasi Anda. Data Anda hanya digunakan untuk manajemen perpustakaan dan tidak akan dibagikan ke pihak ketiga tanpa persetujuan Anda.',
    },
  };

  String translate(String key) {
    return _localizedValues[locale.languageCode]?[key] ?? key;
  }
}

class AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'id'].contains(locale.languageCode);

  @override
  Future<AppLocalizations> load(Locale locale) async {
    return AppLocalizations(locale);
  }

  @override
  bool shouldReload(AppLocalizationsDelegate old) => false;
}




