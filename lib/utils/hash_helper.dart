import 'dart:convert';
import 'package:crypto/crypto.dart';

class HashHelper {
  /// Mengubah teks kata sandi menjadi string SHA-256 acak (64 karakter)
  static String hashPassword(String password) {
    final clean = password.trim();
    if (clean.isEmpty) return '';
    final bytes = utf8.encode(clean);
    final digest = sha256.convert(bytes);
    return digest.toString();
  }
}
