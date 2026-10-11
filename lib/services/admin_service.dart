import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/admin_stats.dart';
import '../models/member.dart';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';
import '../utils/hash_helper.dart';

class AdminService extends ChangeNotifier {
  bool _isAdminLoggedIn = false;
  String? _adminName;
  bool _isLoading = false;
  String? _errorMessage;

  AdminStats? _stats;
  List<Member> _members = [];
  List<Borrowing> _allBorrowings = [];
  final List<ReadingStat> _topReaders = [];

  bool get isAdminLoggedIn => _isAdminLoggedIn;
  String? get adminName => _adminName;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  AdminStats? get stats => _stats;
  List<Member> get members => _members;
  List<Borrowing> get allBorrowings => _allBorrowings;
  List<ReadingStat> get topReaders => _topReaders;

  /// Teks bersih dari server, atau null bila kosong — supaya pemanggil cukup
  /// memeriksa null, bukan string kosong.
  static String? _textOrNull(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  // ========== JUMLAH BUKU FISIK ==========
  //
  /// Jumlah judul pada tabel `physical_books` (Supabase).
  ///
  /// Dipakai kartu "Buku Fisik" di dashboard admin. Sengaja Supabase, bukan
  /// katalog GAS: dashboard tidak boleh menunggu Google Apps Script hanya untuk
  /// menampilkan satu angka. Memakai hitungan `exact` sehingga PostgREST hanya
  /// mengirim jumlahnya — 2.580 baris tidak perlu ikut terunduh.
  Future<int> countPhysicalBooks() async {
    try {
      return await Supabase.instance.client
          .from('physical_books')
          .count(CountOption.exact);
    } catch (e) {
      debugPrint('⚠️ Gagal menghitung physical_books: $e');
      return 0;
    }
  }

  // ========== FETCH DASHBOARD DATA ==========
  Future<void> fetchDashboardData() async {
    _isLoading = true;
    notifyListeners();

    try {
      final client = Supabase.instance.client;

      final membersCountRes = await client
          .from('members')
          .select('npm')
          .count(CountOption.exact);
      final totalMembers = membersCountRes.count;

      final activeRes = await client
          .from('borrowings')
          .select('id')
          .neq('status', 'returned')
          .count(CountOption.exact);
      final activeBorrowings = activeRes.count;

      final todayStr = DateTime.now().toIso8601String().split('T')[0];
      final overdueRes = await client
          .from('borrowings')
          .select('id')
          .neq('status', 'returned')
          .lt('due_date', todayStr)
          .count(CountOption.exact);
      final overdueBorrowings = overdueRes.count;

      // Kunjungan TIDAK diambil dari Supabase.
      //
      // Kueri lama menanyakan tabel `attendance_logs` yang tidak ada — tabel
      // yang benar bernama `attendances`, dan itupun tidak bisa dibaca kunci
      // aplikasi (dibalas "Unauthorized"). Akibatnya setiap kali dashboard
      // dibuka muncul 404 di konsol, dan angkanya selalu 0.
      //
      // Pemindaian absen sendiri menuju Google Apps Script
      // (ApiConstants.gasAttendanceUrl), jadi datanya memang hidup di sana.
      // Kalau suatu saat ingin ditampilkan di sini, ambil dari sumber itu —
      // bukan dari tabel yang tidak ada.
      const int todayVisits = 0;

      _stats = AdminStats(
        totalMembers: totalMembers,
        activeBorrowings: activeBorrowings,
        overdueBorrowings: overdueBorrowings,
        todayVisits: todayVisits,
        visitsLast7Days: {},
        categoryBorrowings: {},
      );

      debugPrint('✅ Admin stats Supabase berhasil dimuat');
    } catch (e) {
      debugPrint('❌ Error fetchDashboardData Supabase: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== LOAD DASHBOARD FULL ==========
  Future<Map<String, dynamic>?> loadDashboardFull() async {
    await fetchDashboardData();
    if (_stats != null) {
      return {
        'success': true,
        'stats': {
          'total_members': _stats!.totalMembers,
          'active_borrowings': _stats!.activeBorrowings,
          'overdue_borrowings': _stats!.overdueBorrowings,
          'today_visits': _stats!.todayVisits,
          'visits_7_days': _stats!.visitsLast7Days,
          'category_borrowings': _stats!.categoryBorrowings,
        },
        'top_readers': [],
      };
    }
    return null;
  }

  // ========== FETCH MEMBERS ==========
  Future<void> fetchMembers() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await Supabase.instance.client
          .from('members')
          .select('npm, nama, alumni, angkatan, tahun_lulus')
          .order('nama', ascending: true);

      _members = (res as List).map((item) {
        return Member(
          npm: item['npm']?.toString().trim() ?? '',
          name: item['nama']?.toString().trim() ?? 'Tanpa Nama',
          totalBorrowings: 0,
          alumni: item['alumni'] == true,
          angkatan: _textOrNull(item['angkatan']),
          tahunLulus: _textOrNull(item['tahun_lulus']),
        );
      }).where((m) => m.npm.isNotEmpty && m.npm != '-').toList();

      debugPrint('✅ Berhasil memuat ${_members.length} anggota dari Supabase');
    } catch (e) {
      debugPrint('❌ Error fetchMembers Supabase: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RESET MEMBER PASSWORD ==========
  Future<bool> resetPassword(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final cleanNpm = npm.trim();
      // Reset kata sandi menjadi User ID, disimpan dalam bentuk HASH acak
      final resetHashed = HashHelper.hashPassword(cleanNpm);

      await Supabase.instance.client
          .from('members')
          .update({'password': resetHashed})
          .eq('npm', cleanNpm);

      await fetchMembers();
      return true;
    } catch (e) {
      debugPrint('❌ Error resetPassword Supabase: $e');
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== TANDAI / LEPAS PENANDA ALUMNI ==========
  //
  /// Menyimpan penanda alumni seorang anggota beserta angkatan & tahun lulus.
  ///
  /// Penanda ini yang membuka hak MENULIS di grup Forum Alumni. Membaca dan
  /// berkomentar di sana tidak perlu penanda apa pun. Aturan yang sama juga
  /// dijaga trigger `enforce_forum_alumni_posters` di database, jadi hasil
  /// yang tampak di sini tidak bisa dipalsukan dari sisi aplikasi.
  ///
  /// Kolom `alumni`/`angkatan`/`tahun_lulus` baru ada setelah
  /// supabase/forum_alumni_and_group_chat.sql dijalankan.
  Future<bool> updateMemberAlumni({
    required String npm,
    required bool alumni,
    String? angkatan,
    String? tahunLulus,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await Supabase.instance.client.from('members').update({
        'alumni': alumni,
        'angkatan': _textOrNull(angkatan),
        // Dikosongkan bila alumni dimatikan, supaya tidak meninggalkan tahun
        // lulus yang menggantung tanpa penandanya.
        'tahun_lulus': alumni ? _textOrNull(tahunLulus) : null,
      }).eq('npm', npm.trim());

      await fetchMembers();
      return true;
    } catch (e) {
      debugPrint('❌ Error updateMemberAlumni Supabase: $e');
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== FETCH ALL BORROWINGS ==========
  Future<void> fetchAllBorrowings() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final res = await Supabase.instance.client
          .from('borrowings')
          .select()
          .order('id', ascending: false);

      _allBorrowings = (res as List).map((i) => Borrowing.fromJson(i)).toList();
      debugPrint('✅ Berhasil memuat ${_allBorrowings.length} peminjaman dari Supabase');
    } catch (e) {
      debugPrint('❌ Error fetchAllBorrowings Supabase: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== FETCH MEMBER BORROWINGS ==========
  Future<List<Borrowing>> fetchMemberBorrowings(String npm) async {
    try {
      final res = await Supabase.instance.client
          .from('borrowings')
          .select()
          .eq('student_npm', npm.trim())
          .order('id', ascending: false);

      return (res as List).map((item) => Borrowing.fromJson(item)).toList();
    } catch (e) {
      debugPrint('❌ Error fetchMemberBorrowings Supabase: $e');
      return _allBorrowings.where((b) => b.studentNpm == npm).toList();
    }
  }

  // ========== ADD BORROWING ==========
  Future<bool> addBorrowing(String npm, String bookTitle, String borrowDate, String dueDate) async {
    final member = _members.firstWhere(
      (m) => m.npm.trim().toLowerCase() == npm.trim().toLowerCase(),
      orElse: () => Member(npm: npm, name: 'Mahasiswa ($npm)'),
    );

    final client = Supabase.instance.client;
    try {
      final insertPayload = {
        'student_npm': npm.trim(),
        'student_name': member.name.trim(),
        'book_title': bookTitle.trim(),
        'borrow_date': borrowDate,
        'due_date': dueDate,
        'status': 'borrowed',
      };

      final inserted = await client
          .from('borrowings')
          .insert(insertPayload)
          .select()
          .maybeSingle();

      if (inserted != null) {
        _allBorrowings.insert(0, Borrowing.fromJson(inserted));
      } else {
        await fetchAllBorrowings();
      }

      try {
        final bookRes = await client
            .from('physical_books')
            .select('id, stok')
            .eq('title', bookTitle.trim())
            .limit(1)
            .maybeSingle();

        if (bookRes != null) {
          final currentStok = int.tryParse(bookRes['stok']?.toString() ?? '1') ?? 1;
          if (currentStok > 0) {
            await client
                .from('physical_books')
                .update({'stok': currentStok - 1})
                .eq('id', bookRes['id']);
          }
        }
      } catch (e) {
        debugPrint('⚠️ Warning update stok physical_books: $e');
      }

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('❌ Error addBorrowing Supabase: $e');
      _errorMessage = e.toString();
      return false;
    }
  }

  // ========== RETURN BOOK ==========
  Future<bool> returnBook(String borrowingId) async {
    final client = Supabase.instance.client;
    try {
      final existing = _allBorrowings.firstWhere(
        (b) => b.id.trim() == borrowingId.trim(),
        orElse: () => Borrowing(
          id: borrowingId,
          studentNpm: '',
          bookTitle: '',
          borrowDate: DateTime.now(),
          dueDate: DateTime.now(),
          status: 'borrowed',
        ),
      );

      final cleanId = int.tryParse(borrowingId) ?? borrowingId;

      await client.from('borrowings').update({
        'status': 'returned',
        'return_date': DateTime.now().toIso8601String().split('T')[0],
      }).eq('id', cleanId);

      if (existing.bookTitle.isNotEmpty) {
        try {
          final bookRes = await client
              .from('physical_books')
              .select('id, stok')
              .eq('title', existing.bookTitle.trim())
              .limit(1)
              .maybeSingle();

          if (bookRes != null) {
            final currentStok = int.tryParse(bookRes['stok']?.toString() ?? '0') ?? 0;
            await client
                .from('physical_books')
                .update({'stok': currentStok + 1})
                .eq('id', bookRes['id']);
          }
        } catch (e) {
          debugPrint('⚠️ Warning increment stok physical_books: $e');
        }
      }

      await fetchAllBorrowings();
      return true;
    } catch (e) {
      debugPrint('❌ Error returnBook Supabase: $e');
      return false;
    }
  }

  // ========== DELETE BORROWING ==========
  Future<bool> deleteBorrowing(String borrowingId) async {
    try {
      final cleanId = int.tryParse(borrowingId) ?? borrowingId;
      await Supabase.instance.client
          .from('borrowings')
          .delete()
          .eq('id', cleanId);

      _allBorrowings.removeWhere((b) => b.id.trim() == borrowingId.trim());
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('❌ Error deleteBorrowing Supabase: $e');
      return false;
    }
  }

  // ========== ADMIN LOGIN ==========
  Future<bool> adminLogin(String username, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final cleanUser = username.trim();
      final cleanPass = password.trim();

      // Kolom `password` tidak diminta — hak bacanya sudah dicabut di database.
      final res = await Supabase.instance.client
          .from('members')
          .select('npm, nama, role')
          .eq('npm', cleanUser)
          .maybeSingle();

      if (res == null) {
        _errorMessage = 'Akun admin tidak ditemukan.';
        return false;
      }

      final role = (res['role'] ?? '').toString().trim().toLowerCase();
      if (role != 'admin' && role != 'super_admin') {
        _errorMessage = 'Akun ini bukan akun administrator.';
        return false;
      }

      // Cocokkan kata sandi di sisi server.
      final verified = await Supabase.instance.client.rpc(
        'verify_member_password',
        params: {'p_npm': cleanUser, 'p_password': cleanPass},
      );
      if (verified != true) {
        _errorMessage = 'Password admin salah.';
        return false;
      }

      _isAdminLoggedIn = true;
      _adminName = (res['nama'] ?? res['name'] ?? 'Admin Perpustakaan').toString();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isAdminLoggedIn', true);
      await prefs.setString('adminName', _adminName!);

      return true;
    } catch (e) {
      debugPrint('❌ Error adminLogin Supabase: $e');
      _errorMessage = 'Terjadi kesalahan sistem: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== ADMIN LOGOUT ==========
  Future<void> adminLogout() async {
    _isAdminLoggedIn = false;
    _adminName = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('isAdminLoggedIn');
    await prefs.remove('adminName');
    notifyListeners();
  }

  // ========== CHECK SESSION ==========
  Future<void> checkAdminSession() async {
    final prefs = await SharedPreferences.getInstance();
    _isAdminLoggedIn = prefs.getBool('isAdminLoggedIn') ?? false;
    _adminName = prefs.getString('adminName');
    if (_isAdminLoggedIn) notifyListeners();
  }
}
