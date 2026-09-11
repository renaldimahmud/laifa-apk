import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';

class NetworkHelper {
  /// Menjalankan request async dengan auto-retry jika terjadi kendala jaringan/timeout
  static Future<T> retry<T>({
    required Future<T> Function() action,
    int maxAttempts = 2,
    Duration delay = const Duration(milliseconds: 1500),
  }) async {
    int attempts = 0;
    while (true) {
      attempts++;
      try {
        return await action();
      } on SocketException catch (e) {
        if (attempts >= maxAttempts) rethrow;
        debugPrint('⚠️ Koneksi terputus ($e). Percobaan ulang $attempts/$maxAttempts...');
        await Future.delayed(delay);
      } on TimeoutException catch (e) {
        if (attempts >= maxAttempts) rethrow;
        debugPrint('⚠️ Request timeout ($e). Percobaan ulang $attempts/$maxAttempts...');
        await Future.delayed(delay);
      } catch (e) {
        // Error logika server / HTTP status tidak di-retry
        rethrow;
      }
    }
  }
}