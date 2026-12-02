import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'local_notification_service.dart';
import 'notification_router.dart';

/// Satu rilis LAIFA yang lebih baru dari versi terpasang.
class AppUpdateInfo {
  final String version;
  final String tag;
  final String title;
  final String ringkasan;
  final String releaseUrl;
  final String? apkUrl;

  const AppUpdateInfo({
    required this.version,
    required this.tag,
    required this.title,
    required this.ringkasan,
    required this.releaseUrl,
    this.apkUrl,
  });

  /// Unduhan langsung kalau rilisnya menyertakan APK; kalau tidak, halaman
  /// rilis GitHub.
  String get unduhUrl => apkUrl ?? releaseUrl;
}

/// Memeriksa rilis baru di GitHub Releases dan memberi tahu pengguna.
///
/// Kenapa GitHub Releases: APK aplikasi ini memang didistribusikan lewat repo
/// `renaldimahmud/laifa-apk`, jadi tidak perlu server tambahan. Hanya rilis
/// bertanda `laifa-v…` yang dihitung — rilis lama "perpus stielm" (v1.0.0 …
/// v1.0.14) sengaja diabaikan supaya tidak dikira versi yang lebih baru.
class UpdateService {
  static const String owner = 'renaldimahmud';
  static const String repo = 'laifa-apk';
  static const String tagPrefix = 'laifa-v';

  static const String releasesApi =
      'https://api.github.com/repos/$owner/$repo/releases?per_page=30';
  static const String releasesPage =
      'https://github.com/$owner/$repo/releases';

  static const String prefLastCheck = 'laifa_update_last_check';
  static const String prefLastNotified = 'laifa_update_last_notified';

  /// Jangan menembak API GitHub setiap kali aplikasi dibuka; batas tanpa token
  /// hanya 60 permintaan per jam per IP.
  static const Duration checkInterval = Duration(hours: 6);

  /// Pemeriksaan otomatis saat aplikasi dibuka.
  static Future<void> autoCheck() async {
    try {
      await checkForUpdate(
        dialogContext: NotificationRouter.navigatorKey.currentContext,
      );
    } catch (e) {
      debugPrint('Pemeriksaan pembaruan otomatis gagal: $e');
    }
  }

  /// Dipanggil dari tombol "Periksa Pembaruan".
  static Future<void> checkManually(BuildContext context) async {
    final info = await checkForUpdate(force: true, dialogContext: context);
    if (!context.mounted) return;
    if (info != null) return;

    final pkg = await PackageInfo.fromPlatform();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('LAIFA v${pkg.version} sudah versi terbaru.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Mengembalikan rilis yang lebih baru, atau null kalau sudah terbaru /
  /// sedang offline. Kegagalan jaringan tidak pernah ditampilkan sebagai error
  /// kepada pengguna — aplikasi tetap bisa dipakai seperti biasa.
  static Future<AppUpdateInfo?> checkForUpdate({
    bool force = false,
    BuildContext? dialogContext,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;

    if (!force) {
      final terakhir = prefs.getInt(prefLastCheck) ?? 0;
      if (now - terakhir < checkInterval.inMilliseconds) return null;
    }
    await prefs.setInt(prefLastCheck, now);

    final info = await _ambilRilisTerbaru();
    if (info == null) return null;

    final sudahDiberiTahu = prefs.getString(prefLastNotified);
    if (sudahDiberiTahu != info.version) {
      await LocalNotificationService.showUpdateNotification(
        versiBaru: info.version,
        ringkasan: info.ringkasan,
        tautan: info.unduhUrl,
      );
      await prefs.setString(prefLastNotified, info.version);
    }

    if (dialogContext != null && dialogContext.mounted) {
      await tampilkanDialog(dialogContext, info);
    }
    return info;
  }

  static Future<AppUpdateInfo?> _ambilRilisTerbaru() async {
    try {
      final response = await http.get(
        Uri.parse(releasesApi),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'LAIFA-App',
        },
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        debugPrint('GitHub Releases menjawab ${response.statusCode}');
        return null;
      }

      final data = jsonDecode(response.body);
      if (data is! List) return null;

      final pkg = await PackageInfo.fromPlatform();
      final versiTerpasang = _uraiVersi(pkg.version);
      if (versiTerpasang == null) return null;

      AppUpdateInfo? terbaik;
      List<int>? versiTerbaik;

      for (final item in data) {
        if (item is! Map) continue;
        if (item['draft'] == true) continue;

        final tag = (item['tag_name'] ?? '').toString();
        // Hanya rilis LAIFA. Rilis perpus stielm lama tidak boleh memicu
        // pemberitahuan "versi 1.0.14 lebih baru" pada aplikasi 1.0.1.
        if (!tag.startsWith(tagPrefix)) continue;

        final versi = _uraiVersi(tag);
        if (versi == null) continue;
        if (_bandingkan(versi, versiTerpasang) <= 0) continue;

        if (versiTerbaik == null || _bandingkan(versi, versiTerbaik) > 0) {
          versiTerbaik = versi;
          terbaik = AppUpdateInfo(
            version: '${versi[0]}.${versi[1]}.${versi[2]}',
            tag: tag,
            title: (item['name'] ?? tag).toString(),
            ringkasan: (item['body'] ?? '').toString(),
            releaseUrl: (item['html_url'] ?? releasesPage).toString(),
            apkUrl: _cariApk(item['assets']),
          );
        }
      }

      return terbaik;
    } catch (e) {
      debugPrint('Gagal memeriksa rilis GitHub: $e');
      return null;
    }
  }

  static String? _cariApk(dynamic assets) {
    if (assets is! List) return null;
    for (final asset in assets) {
      if (asset is! Map) continue;
      final nama = (asset['name'] ?? '').toString().toLowerCase();
      if (!nama.endsWith('.apk')) continue;
      final url = (asset['browser_download_url'] ?? '').toString();
      if (url.isNotEmpty) return url;
    }
    return null;
  }

  /// [1, 0, 2] dari "laifa-v1.0.2" maupun "1.0.2+3".
  static List<int>? _uraiVersi(String teks) {
    final match = RegExp(r'(\d+)\.(\d+)\.(\d+)').firstMatch(teks);
    if (match == null) return null;
    return [
      int.parse(match.group(1)!),
      int.parse(match.group(2)!),
      int.parse(match.group(3)!),
    ];
  }

  static int _bandingkan(List<int> a, List<int> b) {
    for (var i = 0; i < 3; i++) {
      final hasil = a[i].compareTo(b[i]);
      if (hasil != 0) return hasil;
    }
    return 0;
  }

  static Future<void> tampilkanDialog(
    BuildContext context,
    AppUpdateInfo info,
  ) async {
    final pkg = await PackageInfo.fromPlatform();
    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final catatan = _ringkas(info.ringkasan);
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Icon(Icons.system_update_rounded,
                    color: Color(0xFF0284C7), size: 20),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Text('Pembaruan Tersedia',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Versi ${info.version} sudah tersedia. Anda memakai versi '
                  '${pkg.version}.',
                  style: const TextStyle(fontSize: 13.5, height: 1.4),
                ),
                if (catatan.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      catatan,
                      style: const TextStyle(fontSize: 12, height: 1.45),
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Nanti'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(ctx);
                _buka(info.releaseUrl);
              },
              child: const Text('Lihat Rilis'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _buka(info.unduhUrl);
              },
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Unduh'),
            ),
          ],
        );
      },
    );
  }

  static String _ringkas(String body) {
    var teks = body
        .replaceAll('\r', '')
        .replaceAll(RegExp(r'[*_`#>]+'), '')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (teks.length > 700) teks = '${teks.substring(0, 700)}…';
    return teks;
  }

  static Future<void> _buka(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      debugPrint('Tautan pembaruan gagal dibuka: $e');
    }
  }
}
