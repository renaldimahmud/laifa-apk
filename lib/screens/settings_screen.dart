import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../theme/theme_provider.dart';
import '../l10n/app_localizations.dart';
import 'privacy_policy_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final settingsService = Provider.of<SettingsService>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final l10n = AppLocalizations.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan'),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        children: [
          const SizedBox(height: 20),
          _buildProfileSection(authService),
          const Divider(),
          _buildSectionTitle(l10n?.translate('app') ?? 'Aplikasi'),
          _buildSettingItem(
            Icons.dark_mode_outlined,
            l10n?.translate('darkMode') ?? 'Mode Gelap',
            trailing: Switch(
              value: themeProvider.themeMode == ThemeMode.dark,
              onChanged: (_) {
                themeProvider.toggleTheme();
              },
              activeColor: const Color(0xFF2E7D32),
            ),
          ),
          _buildLanguageItem(context, settingsService, l10n),
          _buildSettingItem(
            Icons.notifications_active_outlined,
            l10n?.translate('notifSound') ?? 'Suara Notifikasi',
            trailing: Switch(
              value: settingsService.isNotificationSoundEnabled,
              onChanged: (value) {
                settingsService.toggleNotificationSound(value);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(l10n?.translate('notificationSoundUpdated') ?? 'Suara notifikasi diperbarui'),
                    duration: const Duration(seconds: 2),
                  ),
                );
              },
              activeColor: const Color(0xFF2E7D32),
            ),
          ),
          const Divider(),
          _buildSectionTitle(l10n?.translate('about') ?? 'Tentang'),
          _buildSettingItem(
            Icons.privacy_tip_outlined,
            l10n?.translate('privacy') ?? 'Kebijakan Privasi',
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()),
              );
            },
          ),
          _buildSettingItem(
            Icons.help_outline,
            l10n?.translate('help') ?? 'Bantuan',
            onTap: () => _showHelpDialog(context, l10n),
          ),
          _buildSettingItem(
            Icons.verified_user_outlined,
            l10n?.translate('appVersion') ?? 'Versi Aplikasi',
            trailing: const Text('1.0.0'),
            onTap: () => _showAboutDialog(context, l10n),
          ),
          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildProfileSection(AuthService auth) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: const Color(0xFF2E7D32),
            child: const Icon(Icons.person, color: Colors.white, size: 35),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(auth.currentNama ?? 'Mahasiswa', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                Text(auth.currentNpm ?? 'NPM tidak tersedia', style: const TextStyle(color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Text(
        title,
        style: const TextStyle(color: Color(0xFF2E7D32), fontWeight: FontWeight.bold, fontSize: 12),
      ),
    );
  }

  Widget _buildSettingItem(IconData icon, String title, {Widget? trailing, VoidCallback? onTap}) {
    return ListTile(
      leading: Icon(icon, color: Colors.grey.shade700, size: 22),
      title: Text(title, style: const TextStyle(fontSize: 14)),
      trailing: trailing ?? const Icon(Icons.chevron_right, size: 20),
      onTap: onTap,
    );
  }

  Widget _buildLanguageItem(BuildContext context, SettingsService settings, AppLocalizations? l10n) {
    return ListTile(
      leading: Icon(Icons.language, color: Colors.grey.shade700, size: 22),
      title: Text(l10n?.translate('language') ?? 'Bahasa', style: const TextStyle(fontSize: 14)),
      trailing: DropdownButton<String>(
        value: settings.language,
        underline: const SizedBox(),
        onChanged: (String? newValue) {
          if (newValue != null) {
            settings.setLanguage(newValue);
          }
        },
        items: [
          DropdownMenuItem(
            value: 'id',
            child: Text(l10n?.translate('indonesian') ?? 'Indonesia', style: const TextStyle(fontSize: 14)),
          ),
          DropdownMenuItem(
            value: 'en',
            child: Text(l10n?.translate('english') ?? 'English', style: const TextStyle(fontSize: 14)),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog(BuildContext context, AppLocalizations? l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Bantuan'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('📚 Perpus STIELM v1.0.0', style: TextStyle(fontWeight: FontWeight.bold)),
            SizedBox(height: 8),
            Text('Aplikasi Perpustakaan Digital STIELM'),
            SizedBox(height: 12),
            Text('📞 Kontak Admin: 0821-1524-5732'),
            Text('📧 Email: perpus@stielm.ac.id'),
            SizedBox(height: 12),
            Text('Fitur Utama:', style: TextStyle(fontWeight: FontWeight.bold)),
            Text('• Cari & Baca Buku Digital'),
            Text('• Absensi QR Code'),
            Text('• Riwayat Peminjaman'),
            Text('• Pengaturan Tema Gelap/Terang'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context, AppLocalizations? l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n?.translate('appInfo') ?? 'Informasi Aplikasi'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.library_books, size: 50, color: Color(0xFF2E7D32)),
            const SizedBox(height: 10),
            Text(l10n?.translate('aboutApp') ?? 'Perpus STIELM v1.0.0'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}




