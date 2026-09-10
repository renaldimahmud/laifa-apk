import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class AuthService extends ChangeNotifier {
  String? _currentNpm;
  String? _currentNama;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _errorMessage;

  bool get isLoggedIn => _isLoggedIn;
  String? get currentNpm => _currentNpm;
  String? get currentNama => _currentNama;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  // ========== LOGIN WITH ROLE ==========
  Future<Map<String, dynamic>> loginWithRole(String npm, String password) async {
    final cleanNpm = npm.trim();
    if (cleanNpm.toLowerCase() == 'admin') {
      return {'success': true, 'isAdmin': true};
    }

    final success = await login(cleanNpm, password);
    if (success) {
      return {'success': true, 'isAdmin': false};
    } else {
      return {'success': false, 'isAdmin': false, 'message': _errorMessage};
    }
  }

  // ========== LOGIN ==========
  Future<bool> login(String npm, String password) async {
    _isLoading = true;
    _isLoggedIn = false;
    _errorMessage = null;
    notifyListeners();

    try {
      final cleanNpm = npm.trim();
      final cleanPass = password.trim();

      final loginUri = Uri.parse(apiUrl).replace(queryParameters: {
        'action': 'login',
        'npm': cleanNpm,
        'password': cleanPass,
      });

      debugPrint('Mengirim login cepat: $loginUri');
      final response = await http.get(loginUri).timeout(const Duration(seconds: 20));

      debugPrint('Status login: ${response.statusCode}');
      debugPrint('Body login: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final userData = data['data'] ?? {};
          _currentNama = userData['nama']?.toString() ?? 'Pengguna';
          _currentNpm = userData['npm']?.toString() ?? cleanNpm;
          _isLoggedIn = true;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('npm', _currentNpm!);
          await prefs.setString('nama', _currentNama!);
          await prefs.setBool('is_logged_in', true);

          return true;
        } else {
          _errorMessage = data['message'] ?? 'NPM atau Password salah';
          return false;
        }
      } else {
        _errorMessage = 'Gagal terhubung ke server (HTTP ${response.statusCode})';
        return false;
      }
    } catch (e) {
      debugPrint('Login error: $e');
      _errorMessage = 'Koneksi bermasalah: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== REGISTER ==========
  Future<bool> register({
    required String nama,
    required String npm,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final client = http.Client();
      String responseBody = '';

      try {
        final request = http.Request('POST', Uri.parse(apiUrl))
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'action': 'register',
            'nama': nama.trim(),
            'npm': npm.trim(),
            'password': password.trim(),
          });

        final streamedRes = await client.send(request).timeout(const Duration(seconds: 25));
        if (streamedRes.statusCode == 302 || streamedRes.statusCode == 301) {
          final location = streamedRes.headers['location'];
          if (location != null) {
            final getRes = await client.get(Uri.parse(location)).timeout(const Duration(seconds: 25));
            responseBody = getRes.body;
          }
        } else {
          responseBody = await streamedRes.stream.bytesToString();
        }
      } finally {
        client.close();
      }

      if (responseBody.isNotEmpty) {
        final data = jsonDecode(responseBody);
        if (data['success'] == true) {
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal mendaftar';
          return false;
        }
      } else {
        _errorMessage = 'Respon server kosong';
        return false;
      }
    } catch (e) {
      _errorMessage = 'Terjadi kesalahan: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== CHECK LOGIN STATUS / SESSION ==========
  Future<void> checkSession() async {
    await checkLoginStatus();
  }

  Future<void> checkLoginStatus() async {
    final prefs = await SharedPreferences.getInstance();
    _isLoggedIn = prefs.getBool('is_logged_in') ?? false;
    if (_isLoggedIn) {
      _currentNpm = prefs.getString('npm');
      _currentNama = prefs.getString('nama');
    }
    notifyListeners();
  }

  // ========== LOGOUT ==========
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _currentNpm = null;
    _currentNama = null;
    _isLoggedIn = false;
    _errorMessage = null;
    notifyListeners();
  }
}
