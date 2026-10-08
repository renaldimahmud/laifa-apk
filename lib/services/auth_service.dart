import 'chat_service.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/hash_helper.dart';

class AuthService extends ChangeNotifier {
  String? _currentNpm;
  String? _currentNama;
  String? _currentProdi;
  String? _currentRole;
  String? _currentAksesPosting;
  String? _currentPhotoUrl;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _errorMessage;

  String? get errorMessage => _errorMessage;
  String? get currentNpm => _currentNpm;
  String? get currentNama => _currentNama;
  String? get currentProdi => _currentProdi;
  String? get currentRole => _currentRole;
  String? get currentAksesPosting => _currentAksesPosting;
  String? get currentPhotoUrl => (_currentPhotoUrl != null && _currentPhotoUrl!.isNotEmpty)
      ? _currentPhotoUrl
      : ((_currentNpm != null && _currentNpm!.isNotEmpty) ? ChatService.getAvatar(_currentNpm!) : null);
  bool get isLoggedIn => _isLoggedIn;
  bool get isLoading => _isLoading;

  // ========== CHECK SESSION ==========
  Future<bool> checkSession() async {
    final prefs = await SharedPreferences.getInstance();
    final savedNpm = prefs.getString('user_npm');
    final savedNama = prefs.getString('user_nama');
    final loggedIn = prefs.getBool('is_logged_in') ?? false;
    final savedProdi = prefs.getString('user_prodi');
    final savedRole = prefs.getString('user_role');
    final savedAkses = prefs.getString('user_akses_posting');

    if (loggedIn && savedNpm != null) {
      _currentNpm = savedNpm;
      _currentNama = savedNama ?? savedNpm;
      _currentProdi = savedProdi ?? 'Umum';
      _currentRole = savedRole ?? 'Mahasiswa';
      _currentAksesPosting = savedAkses ?? '';
      _currentPhotoUrl = prefs.getString('user_photo_url') ?? prefs.getString('photo_url_$savedNpm');

      _isLoggedIn = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  // ========== LOGIN WITH ROLE ==========
  Future<Map<String, dynamic>> loginWithRole(String npm, String password) async {
    final cleanNpm = npm.trim();
    final cleanPass = password.trim();

    if (cleanNpm.toLowerCase() == 'admin') {
      if (cleanPass == '0882000256222') {
        return {'success': true, 'isAdmin': true};
      } else {
        return {
          'success': false,
          'isAdmin': false,
          'message': 'Password admin salah!'
        };
      }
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
      final hashedPass = HashHelper.hashPassword(cleanPass);

      final response = await Supabase.instance.client
          .from('members')
          .select()
          .eq('npm', cleanNpm)
          .maybeSingle();

      if (response == null) {
        _errorMessage = 'User ID tidak terdaftar.';
        return false;
      }

      final dbPassword = response['password']?.toString().trim() ?? '';

      final isMatch = (dbPassword == hashedPass) || (dbPassword == cleanPass);
      if (!isMatch) {
        _errorMessage = 'Kata sandi salah. Silakan coba lagi.';
        return false;
      }

      if (dbPassword == cleanPass) {
        await Supabase.instance.client
            .from('members')
            .update({'password': hashedPass})
            .eq('npm', cleanNpm);
      }

      final status = (response['status'] ?? 'Aktif').toString().trim().toLowerCase();
      if (status == 'tidak aktif' || status == 'nonaktif') {
        _errorMessage = 'Akun Anda dinonaktifkan. Hubungi petugas perpustakaan.';
        return false;
      }

      _isLoggedIn = true;

      // 1. Coba ambil dari kolom members
      String? foundPhoto = (response['foto'] ?? response['foto_url'] ?? response['avatar_url'] ?? response['photo_url'])?.toString().trim();

      // 2. Coba ambil dari tabel chat_profiles
      if (foundPhoto == null || foundPhoto.isEmpty) {
        try {
          final cp = await Supabase.instance.client
              .from('chat_profiles')
              .select('avatar_url')
              .eq('npm', cleanNpm)
              .maybeSingle();
          if (cp != null && cp['avatar_url'] != null) {
            final url = cp['avatar_url'].toString().trim();
            if (url.isNotEmpty) foundPhoto = url;
          }
        } catch (e) {
          debugPrint('Fetch chat_profiles error: $e');
        }
      }

      // 3. Fallback lokal: Ambil dari cache permanen per-NPM jika database belum ada
      final prefs = await SharedPreferences.getInstance();
      if (foundPhoto == null || foundPhoto.isEmpty) {
        final localPhoto = prefs.getString('photo_url_$cleanNpm');
        if (localPhoto != null && localPhoto.isNotEmpty) {
          foundPhoto = localPhoto;
        }
      }

      _currentPhotoUrl = (foundPhoto != null && foundPhoto.isNotEmpty) ? foundPhoto : null;
      if (_currentPhotoUrl != null) {
        ChatService.userAvatars[cleanNpm] = _currentPhotoUrl!;
      }
      _currentNpm = cleanNpm;

      final rawNama = response['nama'] ?? response['name'] ?? '';
      final parsedNama = rawNama.toString().trim();
      if (parsedNama.isEmpty || parsedNama == cleanNpm) {
        _currentNama = 'Mahasiswa';
      } else {
        _currentNama = parsedNama;
      }

      final rawProdi = response['prodi'] ?? response['keterangan'] ?? 'Umum';
      _currentProdi = rawProdi.toString().trim().isNotEmpty ? rawProdi.toString().trim() : 'Umum';
      _currentRole = (response['role'] ?? 'Mahasiswa').toString().trim();
      _currentAksesPosting = (response['akses_posting'] ?? '').toString().trim();

      await prefs.setString('user_npm', _currentNpm!);
      await prefs.setString('user_nama', _currentNama!);
      await prefs.setString('user_prodi', _currentProdi!);
      await prefs.setString('user_role', _currentRole!);
      await prefs.setString('user_akses_posting', _currentAksesPosting!);
      if (_currentPhotoUrl != null && _currentPhotoUrl!.isNotEmpty) {
        await prefs.setString('user_photo_url', _currentPhotoUrl!);
        await prefs.setString('photo_url_$cleanNpm', _currentPhotoUrl!);
      }
      await prefs.setBool('is_logged_in', true);

      return true;
    } catch (e) {
      debugPrint('Login Supabase error: $e');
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
      final hashedPass = HashHelper.hashPassword(password);

      final existing = await Supabase.instance.client
          .from('members')
          .select('npm')
          .eq('npm', cleanNpm)
          .maybeSingle();

      if (existing != null) {
        _errorMessage = 'User ID $cleanNpm sudah terdaftar. Silakan login.';
        return false;
      }

      await Supabase.instance.client.from('members').insert({
        'npm': cleanNpm,
        'nama': cleanNama,
        'password': hashedPass,
        'role': 'Mahasiswa',
        'status': 'Aktif',
        'prodi': 'Umum',
      });

      return true;
    } catch (e) {
      debugPrint('Register Supabase error: $e');
      _errorMessage = 'Gagal mendaftar: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== LOGOUT ==========
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    // Menghapus data sesi auth saja tanpa menghapus cache foto permanen per NPM
    await prefs.remove('is_logged_in');
    await prefs.remove('user_npm');
    await prefs.remove('user_nama');
    await prefs.remove('user_prodi');
    await prefs.remove('user_role');
    await prefs.remove('user_akses_posting');
    await prefs.remove('user_photo_url');

    _isLoggedIn = false;
    _currentNpm = null;
    _currentNama = null;
    _currentProdi = null;
    _currentRole = null;
    _currentAksesPosting = null;
    _currentPhotoUrl = null;
    notifyListeners();
  }

  // ========== UPLOAD PROFILE PHOTO ==========
  Future<bool> uploadProfilePhoto(File imageFile) async {
    if (_currentNpm == null) return false;
    _isLoading = true;
    notifyListeners();
    try {
      final cleanNpm = _currentNpm!.trim();
      final storagePath = 'avatars/${cleanNpm}_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final client = Supabase.instance.client;

      // 1. Unggah berkas ke bucket campus-media
      await client.storage.from('campus-media').upload(storagePath, imageFile);
      final publicUrl = client.storage.from('campus-media').getPublicUrl(storagePath);

      // 2. Simpan permanen ke tabel chat_profiles dengan onConflict npm
      try {
        await client.from('chat_profiles').upsert(
          {
            'npm': cleanNpm,
            'name': _currentNama ?? cleanNpm,
            'avatar_url': publicUrl,
            'updated_at': DateTime.now().toIso8601String(),
          },
          onConflict: 'npm',
        );
      } catch (e) {
        debugPrint('Upsert chat_profiles error: $e');
      }

      // 3. Sinkronkan ke tabel members
      try {
        await client.from('members').update({'foto': publicUrl}).eq('npm', cleanNpm);
      } catch (e) {
        try {
          await client.from('members').update({'avatar_url': publicUrl}).eq('npm', cleanNpm);
        } catch (e2) {
          try {
            await client.from('members').update({'foto_url': publicUrl}).eq('npm', cleanNpm);
          } catch (e3) {
            try {
              await client.from('members').update({'photo_url': publicUrl}).eq('npm', cleanNpm);
            } catch (_) {}
          }
        }
      }

      // 4. Simpan ke cache lokal dengan kunci unik per NPM
      _currentPhotoUrl = publicUrl;
      ChatService.userAvatars[cleanNpm] = publicUrl;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_photo_url', publicUrl);
      await prefs.setString('photo_url_$cleanNpm', publicUrl);
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Upload profile photo error: $e');
      _errorMessage = 'Gagal mengunggah foto profil: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
