import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_settings.dart';

class SettingsService extends ChangeNotifier {
  static const String _settingsKey = 'app_custom_ui_settings';
  static const String _darkModeKey = 'dark_mode';
  static const String _languageKey = 'language';
  static const String _notificationSoundKey = 'notification_sound';

  AppSettings _appSettings = AppSettings();
  bool _isDarkMode = false;
  String _language = 'id';
  bool _isNotificationSoundEnabled = true;

  AppSettings get appSettings => _appSettings;
  bool get isDarkMode => _isDarkMode;
  String get language => _language;
  bool get isNotificationSoundEnabled => _isNotificationSoundEnabled;

  SettingsService() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _isDarkMode = prefs.getBool(_darkModeKey) ?? false;
    _language = prefs.getString(_languageKey) ?? 'id';
    _isNotificationSoundEnabled = prefs.getBool(_notificationSoundKey) ?? true;

    final customUiStr = prefs.getString(_settingsKey);
    if (customUiStr != null && customUiStr.isNotEmpty) {
      try {
        _appSettings = AppSettings.decode(customUiStr);
      } catch (e) {
        debugPrint('Error decoding AppSettings: $e');
      }
    }
    notifyListeners();
  }

  Future<void> updateAppSettings(AppSettings newSettings) async {
    _appSettings = newSettings;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_settingsKey, newSettings.encode());
    notifyListeners();
  }

  Future<void> toggleDarkMode(bool value) async {
    _isDarkMode = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_darkModeKey, value);
    notifyListeners();
  }

  Future<void> setLanguage(String value) async {
    _language = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, value);
    notifyListeners();
  }

  Future<void> toggleNotificationSound(bool value) async {
    _isNotificationSoundEnabled = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_notificationSoundKey, value);
    notifyListeners();
  }
}




