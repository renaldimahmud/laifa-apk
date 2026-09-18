import '../constants/api_constants.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:provider/provider.dart';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../services/auth_service.dart';

class ScanAttendanceScreen extends StatefulWidget {
  const ScanAttendanceScreen({super.key});

  @override
  State<ScanAttendanceScreen> createState() => _ScanAttendanceScreenState();
}

class _ScanAttendanceScreenState extends State<ScanAttendanceScreen> {
  static const String targetWebAppDataUrl = 
      ApiConstants.gasAttendanceUrl;

  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
  );

  bool _isProcessing = false;

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _processScan(String rawQrData) async {
    if (_isProcessing) return;

    setState(() => _isProcessing = true);

    final authService = Provider.of<AuthService>(context, listen: false);
    final nim = (authService.currentNpm ?? '').trim();

    if (nim.isEmpty) {
      _showFeedback(success: false, message: 'User ID tidak ditemukan. Harap login terlebih dahulu.');
      if (mounted) setState(() => _isProcessing = false);
      return;
    }

    // 1. Munculkan notifikasi sukses dan tutup kamera secara INSTAN (Optimistic UI)
    _showFeedback(success: true, message: '✅ Presensi Terkirim Sembari Masuk!');
    if (mounted) {
      Navigator.pop(context);
    }

    // 2. Kirim data ke Web App monitor di latar belakang dengan mekanisme retry
      Future.microtask(() async {
        final uri = Uri.parse(targetWebAppDataUrl);
        final payload = jsonEncode({
          'action': 'submit_qr_pc',
          'sessionId': rawQrData.trim(),
          'nim': nim,
        });

        int attempts = 0;
        const maxAttempts = 3;
        bool delivered = false;

        while (attempts < maxAttempts && !delivered) {
          attempts++;
          final client = http.Client();
          try {
            var response = await client.post(
              uri,
              headers: {'Content-Type': 'application/json'},
              body: payload,
            ).timeout(const Duration(seconds: 10));

            if (response.statusCode == 302 || response.statusCode == 301) {
              final location = response.headers['location'];
              if (location != null) {
                response = await client.get(Uri.parse(location)).timeout(const Duration(seconds: 10));
              }
            }

            if (response.statusCode == 200) {
              debugPrint('✅ Presensi berhasil disinkronkan ke monitor PC (Percobaan $attempts)');
              delivered = true;
            } else {
              debugPrint('⚠️ Percobaan $attempts presensi gagal status: ${response.statusCode}');
            }
          } catch (e) {
            debugPrint('⚠️ Percobaan $attempts presensi error: $e');
          } finally {
            client.close();
          }

          if (!delivered && attempts < maxAttempts) {
            await Future.delayed(Duration(seconds: attempts)); // jeda bertahap: 1s, 2s
          }
        }
      });
  }

  void _showFeedback({required bool success, required String message}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        backgroundColor: success ? const Color(0xFF2E7D32) : Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan QR Presensi Monitor', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.flash_on_rounded),
            tooltip: 'Senter',
            onPressed: () => _scannerController.toggleTorch(),
          ),
          IconButton(
            icon: const Icon(Icons.cameraswitch_rounded),
            tooltip: 'Ganti Kamera',
            onPressed: () => _scannerController.switchCamera(),
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _scannerController,
            onDetect: (capture) {
              if (_isProcessing) return;
              for (final barcode in capture.barcodes) {
                final String? rawValue = barcode.rawValue;
                if (rawValue != null && rawValue.isNotEmpty) {
                  _processScan(rawValue);
                  break;
                }
              }
            },
          ),
          Center(
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                border: Border.all(
                  color: Colors.greenAccent,
                  width: 3,
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 10, spreadRadius: 2),
                ],
              ),
              child: const Stack(
                children: [
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Icon(Icons.qr_code_scanner_rounded, color: Colors.white70, size: 28),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            bottom: 40,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Arahkan kamera ke QR Code di Layar Monitor',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 4),
                  Text(
                    'Pindai cepat untuk langsung terkirim ke PC.',
                    style: TextStyle(color: Colors.white70, fontSize: 11),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
