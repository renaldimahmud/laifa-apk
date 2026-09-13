import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:ota_update/ota_update.dart';

class UpdateService {
  static const String _githubApiUrl =
      'https://api.github.com/repos/renaldimahmud/perpus-stielm-apk/releases/latest';

  static Future<void> checkForUpdate(BuildContext context) async {
    try {
      final response = await http.get(
        Uri.parse(_githubApiUrl),
        headers: {'Accept': 'application/vnd.github.v3+json'},
      );

      if (response.statusCode != 200) return;

      final data = json.decode(response.body);
      final String latestTag = data['tag_name'] ?? '';
      final String changelog = data['body'] ?? 'Pembaruan sistem dan perbaikan fitur.';

      final List assets = data['assets'] ?? [];
      String downloadUrl = '';
      for (var asset in assets) {
        if (asset['name'].toString().endsWith('.apk')) {
          downloadUrl = asset['browser_download_url'];
          break;
        }
      }

      if (downloadUrl.isEmpty) return;

      final packageInfo = await PackageInfo.fromPlatform();
      final String currentVersion = 'v${packageInfo.version}';

      if (_isVersionNewer(latestTag, currentVersion) && context.mounted) {
        _showUpdateDialog(context, latestTag, changelog, downloadUrl);
      }
    } catch (_) {}
  }

  static bool _isVersionNewer(String latest, String current) {
    try {
      String cleanLatest = latest.replaceAll('v', '').trim();
      String cleanCurrent = current.replaceAll('v', '').trim();

      List<int> lParts = cleanLatest.split('.').map(int.parse).toList();
      List<int> cParts = cleanCurrent.split('.').map(int.parse).toList();

      for (int i = 0; i < lParts.length; i++) {
        int lVal = lParts[i];
        int cVal = i < cParts.length ? cParts[i] : 0;
        if (lVal > cVal) return true;
        if (lVal < cVal) return false;
      }
      return false;
    } catch (_) {
      return latest != current;
    }
  }

  static void _showUpdateDialog(
    BuildContext context,
    String newVersion,
    String changelog,
    String downloadUrl,
  ) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            'Pembaruan $newVersion Tersedia',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          content: Text(changelog),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Nanti'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _runInstaller(context, downloadUrl);
              },
              child: const Text('Perbarui Sekarang'),
            ),
          ],
        );
      },
    );
  }

  static void _runInstaller(BuildContext context, String url) {
    ValueNotifier<String> progressText = ValueNotifier('Menyiapkan koneksi...');

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: ValueListenableBuilder<String>(
            valueListenable: progressText,
            builder: (_, val, __) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
                const CircularProgressIndicator(color: Color(0xFF0D47A1)),
                const SizedBox(height: 16),
                Text(val, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );

    try {
      OtaUpdate().execute(url, destinationFilename: 'perpus_stielm.apk').listen(
        (OtaEvent event) {
          if (!context.mounted) return;
          if (event.status == OtaStatus.DOWNLOADING) {
            progressText.value = 'Mengunduh APK: ${event.value}%';
          } else if (event.status == OtaStatus.INSTALLING) {
            progressText.value = 'Membuka pemasangan paket...';
            if (Navigator.canPop(context)) Navigator.pop(context);
          } else {
            if (Navigator.canPop(context)) Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Gagal mengunduh pembaruan.')),
            );
          }
        },
        onError: (_) {
          if (context.mounted && Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        },
      );
    } catch (_) {
      if (context.mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
    }
  }
}
