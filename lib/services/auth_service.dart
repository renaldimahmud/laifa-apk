import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../constants/api_constants.dart';

class AuthService extends ChangeNotifier {
  String? _currentNpm;
  String? _currentNama;
  String? _currentProdi;
  String? _currentRole;
  String? _currentAksesPosting;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _errorMessage;

  String? get errorMessage => _errorMessage;
  String? get currentNpm => _currentNpm;
  String? get currentNama => _currentNama;
  String? get currentProdi => _currentProdi;
  String? get currentRole => _currentRole;
  String? get currentAksesPosting => _currentAksesPosting;
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;

  String get apiUrl => ApiConstants.gasMainUrl;

  // ========== CHECK SESSION ==========
  Future<bool> checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedNpm = prefs.getString('user_npm');
    final savedNama = prefs.getString('user_nama');
    final loggedIn = prefs.getBool('is_logged_in') ?? false;
      final savedProdi = prefs.getString('user_prodi');

    if (loggedIn && savedNpm != null) {
      _currentNpm = savedNpm;
      _currentNama = savedNama ?? savedNpm;
      _currentProdi = savedProdi ?? 'Umum';
      
      _isLoggedIn = true;
      notifyListeners();
      return true;
    }
    return false;
  }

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

      final uri = Uri.parse(
        '$apiUrl?action=login&npm=${Uri.encodeComponent(cleanNpm)}&password=${Uri.encodeComponent(cleanPass)}',
      );

      var response = await http.post(
        uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'login',
          'npm': cleanNpm,
          'password': cleanPass,
        }),
      ).timeout(const Duration(seconds: 25));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 25));
        }
      }

      if (response.statusCode == 200) {
        final res = jsonDecode(response.body);
        if (res['success'] == true || res['status'] == 'success') {
          
      _isLoggedIn = true;
          _currentNpm = cleanNpm;

          // Ekstraksi nama: dukung nested res['data']['nama'] maupun root res['nama']
          final Map<String, dynamic>? dataObj = (res['data'] is Map<String, dynamic>) 
              ? res['data'] 
              : null;

          // Cari nama dari berbagai kemungkinan key backend GAS
          dynamic rawNama = dataObj?['nama'] ?? 
                            dataObj?['nama_lengkap'] ?? 
                            dataObj?['name'] ?? 
                            dataObj?['full_name'] ?? 
                            res['nama'] ?? 
                            res['nama_lengkap'] ?? 
                            res['user']?['nama'] ?? 
                            res['user']?['nama_lengkap'];

          String parsedNama = (rawNama != null && rawNama.toString().trim().isNotEmpty)
              ? rawNama.toString().trim()
              : '';

          // Jika nama kosong atau hanya berisi angka NPM, fallback ke 'Mahasiswa'
          if (parsedNama.isEmpty || parsedNama == cleanNpm) {
            _currentNama = 'Mahasiswa';
          } else {
            _currentNama = parsedNama;
          }

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('user_npm', _currentNpm!);
          await prefs.setString('user_nama', _currentNama!);

          // Ekstrak keterangan / prodi dari respons backend
          dynamic rawProdi = dataObj?['keterangan'] ??
                            dataObj?['prodi'] ??
                            res['keterangan'] ??
                            res['prodi'] ??
                            res['user']?['keterangan'] ??
                            res['user']?['prodi'];

          if (rawProdi != null && rawProdi.toString().trim().isNotEmpty) {
            _currentProdi = rawProdi.toString().trim();
          } else {
            _currentProdi = 'Umum';
          }
          await prefs.setString('user_prodi', _currentProdi!);
          await prefs.setBool('is_logged_in', true);

            debugPrint('================ [DEBUG LOGIN] ================');
            debugPrint('User ID       : ');
            debugPrint('Nama          : ');
            debugPrint('Role          : ');
            debugPrint('Prodi         : ');
            debugPrint('Akses Posting : ');
            debugPrint('===============================================');

          notifyListeners();
          return true;
        } else {
          _errorMessage = res['message'] ?? 'Login gagal. Periksa NPM dan password.';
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
      final cleanNama = nama.trim();
      final cleanNpm = npm.trim();
      final cleanPass = password.trim();

      final uri = Uri.parse(
        '$apiUrl?action=register&nama=${Uri.encodeComponent(cleanNama)}&npm=${Uri.encodeComponent(cleanNpm)}&password=${Uri.encodeComponent(cleanPass)}',
      );

      var response = await http.post(
        uri,
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'register',
          'nama': cleanNama,
          'npm': cleanNpm,
          'password': cleanPass,
        }),
      ).timeout(const Duration(seconds: 25));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 25));
        }
      }

      if (response.statusCode == 200) {
        final res = jsonDecode(response.body);
        if (res['success'] == true || res['status'] == 'success') {
          return true;
        } else {
          _errorMessage = res['message'] ?? 'Gagal mendaftar akun.';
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

  // ========== LOGOUT ==========
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.clear();
    _isLoggedIn = false;
    _currentNpm = null;
    _currentNama = null;
    _currentProdi = null;
    _currentRole = null;
    _currentAksesPosting = null;
    notifyListeners();
  }
}

