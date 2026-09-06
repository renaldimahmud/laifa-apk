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
      debugPrint('Logging in to: $apiUrl');

      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'action': 'login',
          'npm': npm,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 15));

      debugPrint('Login initial status code: ${response.statusCode}');

      // 🔥 FOLLOW REDIRECT MANUAL UNTUK 302/301
      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        debugPrint('Redirect location: $location');
        if (location != null) {
          response = await http.get(Uri.parse(location))
              .timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('Login final status code: ${response.statusCode}');
      debugPrint('Login response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _currentNpm = npm;
          _currentNama = data['data']?['nama'] ?? 'User';
          _isLoggedIn = true;

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('npm', npm);
          await prefs.setString('nama', _currentNama!);
          await prefs.setBool('isLoggedIn', true);

          _isLoading = false;
          notifyListeners();
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Login gagal';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      _errorMessage = 'Koneksi bermasalah: $e';
      debugPrint('Login error: $e');
    }

    _isLoading = false;
    notifyListeners();
    return false;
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
      debugPrint('Registering to: $apiUrl');

      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'action': 'register',
          'nama': nama,
          'npm': npm,
          'password': password,
        }),
      ).timeout(const Duration(seconds: 15));

      debugPrint('Register initial status code: ${response.statusCode}');

      // 🔥 FOLLOW REDIRECT MANUAL UNTUK 302/301
      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        debugPrint('Redirect location: $location');
        if (location != null) {
          response = await http.get(Uri.parse(location))
              .timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('Register final status code: ${response.statusCode}');
      debugPrint('Register response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _isLoading = false;
          notifyListeners();
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Registrasi gagal';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      _errorMessage = 'Koneksi bermasalah: $e';
      debugPrint('Register error: $e');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  // ========== CEK SESSION ==========
  Future<void> checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final npm = prefs.getString('npm');
    final nama = prefs.getString('nama');
    final loggedIn = prefs.getBool('isLoggedIn') ?? false;

    if (loggedIn && npm != null) {
      _currentNpm = npm;
      _currentNama = nama ?? 'User';
      _isLoggedIn = true;
      notifyListeners();
    }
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

  // ========== ABSENSI (SCAN QR) ==========
  Future<bool> submitAttendance(String qrCodeData) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'action': 'attendance',
          'npm': _currentNpm,
          'qr_data': qrCodeData,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location))
              .timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _isLoading = false;
          notifyListeners();
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal melakukan absen';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      _errorMessage = 'Koneksi bermasalah saat mencoba absen.';
      debugPrint('Attendance error: $e');
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }
}




