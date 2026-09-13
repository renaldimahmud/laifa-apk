import 'dart:async';
import 'package:flutter/foundation.dart';

class NetworkRetry {
  /// Menjalankan [action] dengan percobaan ulang otomatis jika terjadi error atau timeout.
  /// Cocok untuk transaksi krusial ke Google Apps Script (GAS).
  static Future<T> execute<T>({
    required Future<T> Function() action,
    int maxAttempts = 3,
    Duration delay = const Duration(milliseconds: 1200),
    String contextName = 'Transaksi',
  }) async {
    int attempts = 0;
    while (true) {
      attempts++;
      try {
        return await action();
      } catch (e) {
        debugPrint('[$contextName] Percobaan ke-$attempts gagal: $e');
        if (attempts >= maxAttempts) {
          rethrow;
        }
        // Jeda backoff sebelum percobaan berikutnya
        await Future.delayed(delay * attempts);
      }
    }
  }
}
