import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/update_service.dart';
import '../theme/theme_provider.dart';
import '../l10n/app_localizations.dart';
import 'privacy_policy_screen.dart';

/// Warna layar pengaturan, dipisah per mode.
///
/// Kartu dan teksnya literal, jadi tidak bisa menumpang `Theme.of` begitu saja.
/// Nilainya dikumpulkan di sini supaya mode terang dan gelap tidak bisa
/// melenceng sendiri-sendiri saat salah satu diubah.
///
/// Sakelar mode gelap di layar ini langsung mengubah [tone], jadi perubahan
/// terlihat di tempat — bukan setelah keluar-masuk layar.
class _Tone {
  const _Tone({
    required this.surface,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.chip,
    required this.divider,
    required this.shadow,
    required this.isDark,
  });

  final Color surface;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color chip;
  final Color divider;
  final Color shadow;
  final bool isDark;

  static const _Tone light = _Tone(
    surface: Colors.white,
    border: Color(0xFFE2E8F0),
    textPrimary: Color(0xFF0F172A),
    textSecondary: Color(0xFF64748B),
    chip: Color(0xFFF1F5F9),
    divider: Color(0xFFF1F5F9),
    shadow: Color(0x08000000),
    isDark: false,
  );

  static const _Tone dark = _Tone(
    surface: Color(0xFF1E293B),
    border: Color(0xFF334155),
    textPrimary: Color(0xFFF1F5F9),
    textSecondary: Color(0xFF94A3B8),
    chip: Color(0xFF334155),
    divider: Color(0xFF334155),
    shadow: Color(0x2E000000),
    isDark: true,
  );

  static _Tone of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;

  /// Latar kotak ikon. Di mode terang dipakai pastel yang sudah ditentukan tiap
  /// tile; di mode gelap pastel itu terlalu menyala, jadi diganti tinta dari
  /// warna ikonnya sendiri.
  Color iconBackground(Color iconColor, Color lightPastel) =>
      isDark ? iconColor.withValues(alpha: 0.18) : lightPastel;
}

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final settingsService = Provider.of<SettingsService>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final l10n = AppLocalizations.of(context);
    final tone = _Tone.of(context);

    final isDark = themeProvider.themeMode == ThemeMode.dark;

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        title: const Text(
          'Pengaturan',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 0.2),
        ),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          // 1. Profil Pengguna Card
          _buildProfileCard(authService, tone),

          const SizedBox(height: 24),

          // 2. Seksi Aplikasi
          _buildSectionHeader(l10n?.translate('app') ?? 'Aplikasi', tone),
          _buildSettingsGroup(
            tone: tone,
            children: [
              _buildSettingTile(
                tone: tone,
                icon: Icons.dark_mode_outlined,
                iconColor: const Color(0xFF8B5CF6),
                iconBg: const Color(0xFFEDE9FE),
                title: l10n?.translate('darkMode') ?? 'Mode Gelap',
                subtitle: 'Gunakan tampilan bertema gelap',
                trailing: Switch.adaptive(
                  value: isDark,
                  onChanged: (_) => themeProvider.toggleTheme(),
                ),
              ),
              _divider(tone),
              _buildLanguageTile(context, settingsService, l10n, tone),
              _divider(tone),
              _buildSettingTile(
                tone: tone,
                icon: Icons.notifications_active_outlined,
                iconColor: const Color(0xFFF59E0B),
                iconBg: const Color(0xFFFEF3C7),
                title: l10n?.translate('notifSound') ?? 'Suara Notifikasi',
                subtitle: 'Bunyikan audio saat ada pemberitahuan',
                trailing: Switch.adaptive(
                  value: settingsService.isNotificationSoundEnabled,
                  onChanged: (value) {
                    settingsService.toggleNotificationSound(value);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n?.translate('notificationSoundUpdated') ?? 'Suara notifikasi diperbarui'),
                        duration: const Duration(seconds: 2),
                        behavior: SnackBarBehavior.floating,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // 3. Seksi Tentang
          _buildSectionHeader(l10n?.translate('about') ?? 'Tentang & Dukungan', tone),
          _buildSettingsGroup(
            tone: tone,
            children: [
              _buildSettingTile(
                tone: tone,
                icon: Icons.privacy_tip_outlined,
                iconColor: const Color(0xFF0284C7),
                iconBg: const Color(0xFFE0F2FE),
                title: l10n?.translate('privacy') ?? 'Kebijakan Privasi',
                trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: tone.textSecondary),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const PrivacyPolicyScreen()),
                  );
                },
              ),
              _divider(tone),
              _buildSettingTile(
                tone: tone,
                icon: Icons.help_outline_rounded,
                iconColor: const Color(0xFF10B981),
                iconBg: const Color(0xFFD1FAE5),
                title: l10n?.translate('help') ?? 'Bantuan & Panduan',
                trailing: Icon(Icons.arrow_forward_ios_rounded, size: 14, color: tone.textSecondary),
                onTap: () => _showHelpDialog(context, l10n),
              ),
              _divider(tone),
              _buildSettingTile(
                tone: tone,
                icon: Icons.system_update_rounded,
                iconColor: const Color(0xFF0284C7),
                iconBg: const Color(0xFFE0F2FE),
                title: 'Periksa Pembaruan',
                trailing: Icon(Icons.arrow_forward_ios_rounded,
                    size: 14, color: tone.textSecondary),
                onTap: () => UpdateService.checkManually(context),
              ),
              _divider(tone),
              _buildSettingTile(
                tone: tone,
                icon: Icons.verified_user_outlined,
                iconColor: const Color(0xFF64748B),
                iconBg: const Color(0xFFF1F5F9),
                title: l10n?.translate('appVersion') ?? 'Versi Aplikasi',
                trailing: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: tone.chip,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: FutureBuilder<PackageInfo>(
                    future: PackageInfo.fromPlatform(),
                    builder: (context, snapshot) {
                      final version = snapshot.data?.version;
                      return Text(
                        version == null ? 'v...' : 'v$version',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: tone.textSecondary),
                      );
                    },
                  ),
                ),
                onTap: () => _showAboutDialog(context, l10n),
              ),
            ],
          ),

          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _divider(_Tone tone) => Divider(
        height: 1,
        indent: 56,
        endIndent: 16,
        color: tone.divider,
      );

  // Profil User Card
  Widget _buildProfileCard(AuthService auth, _Tone tone) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: tone.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tone.border),
        boxShadow: [
          BoxShadow(
            color: tone.shadow,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF1E40AF), Color(0xFF0D47A1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: const Icon(Icons.person_rounded, color: Colors.white, size: 30),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  auth.currentNama ?? 'Mahasiswa',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: tone.textPrimary,
                    letterSpacing: 0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: tone.chip,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'User ID: ${auth.currentNpm ?? '-'}',
                    style: TextStyle(
                      color: tone.textSecondary,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, _Tone tone) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: tone.textSecondary,
          fontWeight: FontWeight.w700,
          fontSize: 11.5,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildSettingsGroup({required List<Widget> children, required _Tone tone}) {
    return Container(
      decoration: BoxDecoration(
        color: tone.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: tone.border),
        boxShadow: [
          BoxShadow(
            color: tone.shadow,
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        children: children,
      ),
    );
  }

  Widget _buildSettingTile({
    required _Tone tone,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: tone.iconBackground(iconColor, iconBg),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: iconColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: tone.textPrimary,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: TextStyle(fontSize: 11.5, color: tone.textSecondary),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) trailing,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageTile(
    BuildContext context,
    SettingsService settings,
    AppLocalizations? l10n,
    _Tone tone,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: tone.iconBackground(const Color(0xFF4F46E5), const Color(0xFFE0E7FF)),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.language_rounded, color: Color(0xFF4F46E5), size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n?.translate('language') ?? 'Bahasa',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tone.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Pilihan bahasa antarmuka',
                  style: TextStyle(fontSize: 11.5, color: tone.textSecondary),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(
              color: tone.chip,
              borderRadius: BorderRadius.circular(10),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: settings.language,
                icon: Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: tone.textSecondary),
                dropdownColor: tone.surface,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: tone.textPrimary),
                onChanged: (String? newValue) {
                  if (newValue != null) {
                    settings.setLanguage(newValue);
                  }
                },
                items: [
                  DropdownMenuItem(
                    value: 'id',
                    child: Text(l10n?.translate('indonesian') ?? 'Indonesia'),
                  ),
                  DropdownMenuItem(
                    value: 'en',
                    child: Text(l10n?.translate('english') ?? 'English'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showHelpDialog(BuildContext context, AppLocalizations? l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFD1FAE5),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.help_outline_rounded, color: Color(0xFF10B981), size: 20),
            ),
            const SizedBox(width: 10),
            Text(l10n?.translate('help') ?? 'Bantuan', style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          'Untuk pertanyaan dan panduan peminjaman koleksi fisik maupun digital, silakan hubungi bagian administrasi perpustakaan LAIFA melalui menu kontak koordinator.',
          style: TextStyle(fontSize: 13.5, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context, AppLocalizations? l10n) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.info_outline_rounded, color: Color(0xFF0284C7), size: 20),
            ),
            const SizedBox(width: 10),
            const Text('Tentang Aplikasi', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Perpustakaan Digital LAIFA', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            const SizedBox(height: 4),
            FutureBuilder<PackageInfo>(
              future: PackageInfo.fromPlatform(),
              builder: (context, snapshot) {
                final version = snapshot.data?.version;
                return Text(
                  version == null ? 'Versi ...' : 'Versi $version',
                  style: const TextStyle(color: Colors.grey, fontSize: 12),
                );
              },
            ),
            const SizedBox(height: 12),
            const Text(
              'Aplikasi resmi perpustakaan LAIFA untuk memudahkan akses katalog buku, peminjaman, dan layanan akademik mahasiswa.',
              style: TextStyle(fontSize: 13, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
