import 'chat_service.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/hash_helper.dart';
import '../utils/image_pick.dart';

class AuthService extends ChangeNotifier {
  String? _currentNpm;
  String? _currentNama;
  String? _currentProdi;
  String? _currentRole;
  String? _currentAksesPosting;
  String? _currentPhotoUrl;
  bool _isAlumni = false;
  bool _isLoggedIn = false;
  bool _isLoading = false;
  String? _errorMessage;

  String? get errorMessage => _errorMessage;
  String? get currentNpm => _currentNpm;
  String? get currentNama => _currentNama;
  String? get currentProdi => _currentProdi;
  String? get currentRole => _currentRole;
  String? get currentAksesPosting => _currentAksesPosting;

  /// Kolom `members.alumni`. Menentukan boleh-tidaknya MENULIS di Forum
  /// Alumni; membaca dan berkomentar di sana terbuka untuk semua.
  bool get currentIsAlumni => _isAlumni;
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
    final savedAlumni = prefs.getBool('user_alumni') ?? false;

    if (loggedIn && savedNpm != null) {
      _currentNpm = savedNpm;
      _currentNama = savedNama ?? savedNpm;
      _currentProdi = savedProdi ?? 'Umum';
      _currentRole = savedRole ?? 'Mahasiswa';
      _currentAksesPosting = savedAkses ?? '';
      _isAlumni = savedAlumni;
      _currentPhotoUrl = prefs.getString('user_photo_url') ?? prefs.getString('photo_url_$savedNpm');

      if (_currentPhotoUrl != null) {
        ChatService.userAvatars[savedNpm] = _currentPhotoUrl!;
      }

      _isLoggedIn = true;
      notifyListeners();

      // Sinkronkan seluruh avatar & segarkan data user dari server di background
      ChatService.syncAllAvatars();
      _fetchLatestUserData(savedNpm);
      _refreshAlumniFlag(savedNpm);
      return true;
    }
    return false;
  }

  // Refresh data user terbaru dari Supabase
  Future<void> _fetchLatestUserData(String npm) async {
    try {
      final res = await Supabase.instance.client
          .from('members')
          .select('foto, avatar_url, foto_url')
          .eq('npm', npm)
          .maybeSingle();

      // Sumber tunggal foto profil adalah tabel `members`
      // (`chat_profiles` tidak menyimpan kolom avatar).
      final serverPhoto = (res?['foto'] ?? res?['avatar_url'] ?? res?['foto_url'])?.toString().trim();

      if (serverPhoto != null && serverPhoto.isNotEmpty && serverPhoto != _currentPhotoUrl) {
        _currentPhotoUrl = serverPhoto;
        ChatService.userAvatars[npm] = serverPhoto;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('user_photo_url', serverPhoto);
        await prefs.setString('photo_url_$npm', serverPhoto);
        notifyListeners();
      }
    } catch (_) {}
  }

  /// Menyegarkan penanda alumni dari server.
  ///
  /// Sengaja KUERI TERPISAH dari [_fetchLatestUserData]: kolom `alumni` baru
  /// ada setelah supabase/forum_alumni_and_group_chat.sql dijalankan. Bila
  /// digabung, proyek yang belum menjalankan berkas itu akan gagal mengambil
  /// foto profil sekaligus — padahal foto tidak ada hubungannya. Dipisah,
  /// kegagalannya hanya membuat Forum Alumni tetap terkunci bagi yang
  /// bersangkutan.
  Future<void> _refreshAlumniFlag(String npm) async {
    try {
      final res = await Supabase.instance.client
          .from('members')
          .select('alumni')
          .eq('npm', npm)
          .maybeSingle();

      final serverAlumni = res?['alumni'] == true;
      if (serverAlumni != _isAlumni) {
        _isAlumni = serverAlumni;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('user_alumni', serverAlumni);
        notifyListeners();
      }
    } catch (_) {}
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

      // 1. Ambil profil dengan kolom eksplisit. Kolom `password` sengaja tidak
      //    diminta: hak bacanya sudah dicabut di database (lihat
      //    supabase/harden_member_credentials.sql).
      //
      //    `alumni` ikut diminta supaya penanda alumni sudah diketahui sejak
      //    login — tanpa ini, pemilik akun alumni sempat melihat tombol
      //    "hanya alumni" di Forum Alumni selama beberapa saat.
      //
      //    Kolom itu baru ada setelah forum_alumni_and_group_chat.sql
      //    dijalankan di Supabase. Karena pemasangannya manual, permintaan
      //    yang gagal diulang TANPA kolom `alumni` supaya proyek yang belum
      //    menjalankan berkas itu tidak kehilangan kemampuan login sama sekali.
      const baseColumns =
          'npm, nama, role, status, prodi, akses_posting, foto, avatar_url, foto_url';
      Map<String, dynamic>? response;
      var alumniColumnExists = true;
      try {
        response = await Supabase.instance.client
            .from('members')
            .select('$baseColumns, alumni')
            .eq('npm', cleanNpm)
            .maybeSingle();
      } catch (e) {
        debugPrint('Kolom `alumni` belum ada, memakai daftar kolom lama: $e');
        alumniColumnExists = false;
        response = await Supabase.instance.client
            .from('members')
            .select(baseColumns)
            .eq('npm', cleanNpm)
            .maybeSingle();
      }

      if (response == null) {
        _errorMessage = 'User ID tidak terdaftar.';
        return false;
      }

      final status = (response['status'] ?? 'Aktif').toString().trim().toLowerCase();
      if (status == 'tidak aktif' || status == 'nonaktif') {
        _errorMessage = 'Akun Anda dinonaktifkan. Hubungi petugas perpustakaan.';
        return false;
      }

      // 2. Cocokkan kata sandi di sisi server.
      final verified = await Supabase.instance.client.rpc(
        'verify_member_password',
        params: {'p_npm': cleanNpm, 'p_password': cleanPass},
      );
      if (verified != true) {
        _errorMessage = 'Kata sandi salah. Silakan coba lagi.';
        return false;
      }

      _isLoggedIn = true;

      // Ambil foto dari kolom `members` (sumber tunggal foto profil)
      String? foundPhoto = (response['foto'] ?? response['avatar_url'] ?? response['foto_url'] ?? response['photo_url'])?.toString().trim();

      // Fallback lokal SharedPreferences jika server belum merekam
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
      _currentNama = (parsedNama.isEmpty || parsedNama == cleanNpm) ? 'Mahasiswa' : parsedNama;

      final rawProdi = response['prodi'] ?? response['keterangan'] ?? 'Umum';
      _currentProdi = rawProdi.toString().trim().isNotEmpty ? rawProdi.toString().trim() : 'Umum';
      _currentRole = (response['role'] ?? 'Mahasiswa').toString().trim();
      _currentAksesPosting = (response['akses_posting'] ?? '').toString().trim();
      // Bila permintaan harus diulang tanpa kolom `alumni`, jangan timpa nilai
      // yang mungkin sudah tersimpan di perangkat dengan false.
      if (alumniColumnExists) {
        _isAlumni = response['alumni'] == true;
      }

      await prefs.setString('user_npm', _currentNpm!);
      await prefs.setString('user_nama', _currentNama!);
      await prefs.setString('user_prodi', _currentProdi!);
      await prefs.setString('user_role', _currentRole!);
      await prefs.setString('user_akses_posting', _currentAksesPosting!);
      if (alumniColumnExists) {
        await prefs.setBool('user_alumni', _isAlumni);
      }
      if (_currentPhotoUrl != null && _currentPhotoUrl!.isNotEmpty) {
        await prefs.setString('user_photo_url', _currentPhotoUrl!);
        await prefs.setString('photo_url_$cleanNpm', _currentPhotoUrl!);
      }
      await prefs.setBool('is_logged_in', true);

      ChatService.syncAllAvatars();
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
    await prefs.remove('is_logged_in');
    await prefs.remove('user_npm');
    await prefs.remove('user_nama');
    await prefs.remove('user_prodi');
    await prefs.remove('user_role');
    await prefs.remove('user_akses_posting');
    await prefs.remove('user_photo_url');
    await prefs.remove('user_alumni');

    _isLoggedIn = false;
    _currentNpm = null;
    _currentNama = null;
    _currentProdi = null;
    _currentRole = null;
    _currentAksesPosting = null;
    _currentPhotoUrl = null;
    _isAlumni = false;
    notifyListeners();
  }

  // ========== UPLOAD PROFILE PHOTO (PERMANEN KE DATABASE & STORAGE) ==========
  /// Mengunggah foto profil dari ISI BERKAS, bukan `File`.
  ///
  /// Sengaja menerima byte: `File` berasal dari `dart:io` yang TIDAK berfungsi
  /// di web. Dulu jalur ini memakai `File`, sehingga build web tetap berhasil
  /// tetapi ganti foto profil di PWA meledak saat dipakai. Byte bekerja sama
  /// di Android maupun web, jadi cukup satu jalur untuk keduanya.
  ///
  /// [fileName] hanya dipakai untuk mengambil ekstensinya.
  Future<bool> uploadProfilePhoto(Uint8List bytes, {String fileName = 'foto.jpg'}) async {
    if (_currentNpm == null) return false;
    _isLoading = true;
    notifyListeners();

    try {
      final cleanNpm = _currentNpm!.trim();
      final fileExt = imageExtension(fileName);
      final storagePath = 'avatars/${cleanNpm}_${DateTime.now().millisecondsSinceEpoch}.$fileExt';
      final client = Supabase.instance.client;

      // 1. Upload ke storage campus-media
      await client.storage.from('campus-media').uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );

      // 2. Dapatkan URL publik permanen
      final publicUrl = client.storage.from('campus-media').getPublicUrl(storagePath);

      // 3. Simpan URL foto ke tabel `members` — sumber tunggal foto profil.
      //    Ketiga kolom diisi sekaligus agar semua pembaca menemukannya.
      //    Sengaja TIDAK ditelan try/catch: bila gagal, user harus tahu
      //    fotonya tidak tersimpan (bukan "sukses" palsu).
      await client.from('members').update({
        'foto': publicUrl,
        'avatar_url': publicUrl,
        'foto_url': publicUrl,
      }).eq('npm', cleanNpm);

      // 4. Update cache lokal & memori
      _currentPhotoUrl = publicUrl;
      ChatService.userAvatars[cleanNpm] = publicUrl;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_photo_url', publicUrl);
      await prefs.setString('photo_url_$cleanNpm', publicUrl);

      notifyListeners();
      // Segarkan peta avatar agar foto terbaru ikut terbaca user lain
      ChatService.syncAllAvatars();
      return true;
    } catch (e) {
      debugPrint('Upload profile photo failed: $e');
      _errorMessage = 'Gagal mengunggah foto profil: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
