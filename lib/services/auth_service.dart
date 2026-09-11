import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';

class AuthService extends ChangeNotifier {
  String? _currentNpm;
  String? _currentNama;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _errorMessage;

  String? get errorMessage => _errorMessage;
  String? get currentNpm => _currentNpm;
  String? get currentNama => _currentNama;
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;

  String get apiUrl => ApiConstants.gasMainUrl;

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

  // ========== LOGIN (HTTP POST DENGAN JSON BODY) ==========
  Future<bool> login(String npm, String password) async {
    _isLoading = true;
    _isLoggedIn = false;
    _errorMessage = null;
    notifyListeners();

    try {
      final cleanNpm = npm.trim();
      final cleanPass = password.trim();

      debugPrint('Mengirim login POST ke: $apiUrl');
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'login',
          'npm': cleanNpm,
          'password': cleanPass,
        }),
      ).timeout(const Duration(seconds: 20));

      debugPrint('Status login: ${response.statusCode}');
      debugPrint('Body login: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true || data['status'] == 'success') {
          final userData = data['data'] ?? {};
          _currentNama = userData['nama']?.toString() ?? 'Pengguna';
          _currentNpm = userData['npm']?.toString() ?? cleanNpm;
          _isLoggedIn = true;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('is_logged_in', true);
          await prefs.setString('npm', _currentNpm!);
          await prefs.setString('nama', _currentNama!);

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
      final response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'register',
          'nama': nama.trim(),
          'npm': npm.trim(),
          'password': password.trim(),
        }),
      ).timeout(const Duration(seconds: 25));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true || data['status'] == 'success') {
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal mendaftar';
          return false;
        }
      } else {
        _errorMessage = 'Gagal terhubung ke server (HTTP ${response.statusCode})';
        return false;
      }
    } catch (e) {
      _errorMessage = 'Koneksi bermasalah: $e';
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
    _isLoggedIn = false;
    _currentNpm = null;
    _currentNama = null;
    notifyListeners();
  }
}