import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/admin_action_result.dart';
import '../models/admin_stats.dart';
import '../models/member.dart';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';
import '../utils/hash_helper.dart';
import 'admin_moderation_service.dart';

class AdminService extends ChangeNotifier {
  bool _isAdminLoggedIn = false;
  String? _adminName;
  bool _isLoading = false;
  String? _errorMessage;

  /// Akun admin yang sedang masuk, dan sandinya SELAMA SESI INI SAJA.
  ///
  /// Sandi disimpan di memori, tidak pernah ke disk: ia dipakai untuk
  /// membuktikan ke SERVER bahwa yang menekan tombol Tambah/Ubah/Hapus memang
  /// administrator (fungsi `security definer` di
  /// supabase/admin_member_management.sql memeriksanya sendiri). Sesi yang
  /// dipulihkan dari `prefs` tidak punya sandi — layar yang membutuhkannya
  /// meminta sekali, lalu menyimpannya di sini sampai aplikasi ditutup.
  String? _adminNpm;
  String? _adminSandi;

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

  /// User ID admin yang sedang masuk (bukan rahasia — dipakai sebagai penanda
  /// pemanggil di sisi server).
  String? get adminNpm => _adminNpm;

  /// true bila sandi admin sudah ada di memori sesi ini.
  bool get punyaSandiAdmin => (_adminSandi ?? '').isNotEmpty;

  /// Menyimpan sandi admin untuk sisa sesi ini.
  ///
  /// Hanya di memori. `prefs` sengaja dilewati: sandi yang tersimpan di
  /// perangkat akan tetap ada setelah aplikasi ditutup, dan itu membuat
  /// pemisahan "sedang masuk sebagai admin" jadi tidak berarti apa-apa.
  void simpanSandiAdmin(String sandi) {
    _adminSandi = sandi.trim();
  }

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
  //
  /// [senyap] dipakai setelah tindakan tulis (tambah/ubah/hapus/impor):
  /// daftarnya diperbarui TANPA diganti pemutar di tengah layar. Yang berubah
  /// hanya satu baris, dan menghilangkan seluruh daftar dari pandangan admin
  /// justru membuatnya kehilangan tempat ia sedang bekerja.
  Future<void> fetchMembers({bool senyap = false}) async {
    if (!senyap) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    try {
      final res = await Supabase.instance.client
          .from('members')
          .select('npm, nama, alumni, angkatan, tahun_lulus, prodi, status, role')
          .order('nama', ascending: true);

      _members = (res as List).map((item) {
        return Member(
          npm: item['npm']?.toString().trim() ?? '',
          name: item['nama']?.toString().trim() ?? 'Tanpa Nama',
          totalBorrowings: 0,
          alumni: item['alumni'] == true,
          angkatan: _textOrNull(item['angkatan']),
          tahunLulus: _textOrNull(item['tahun_lulus']),
          prodi: _textOrNull(item['prodi']),
          status: _textOrNull(item['status']),
          role: _textOrNull(item['role']),
        );
      }).where((m) => m.npm.isNotEmpty && m.npm != '-').toList();

      debugPrint('✅ Berhasil memuat ${_members.length} anggota dari Supabase');
      if (senyap) notifyListeners();
    } catch (e) {
      debugPrint('❌ Error fetchMembers Supabase: $e');
      // Saat menyegarkan senyap, daftar yang sudah ada DIPERTAHANKAN: satu
      // kegagalan jaringan sesaat tidak boleh mengubah layar penuh menjadi
      // layar galat, sebab datanya masih benar — hanya belum terbaru.
      if (!senyap) _errorMessage = e.toString();
    } finally {
      if (!senyap) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  // ========== KELOLA ANGGOTA (tambah / ubah / hapus / impor) ==========
  //
  /// Seluruh tindakan di bawah ini berjalan lewat fungsi `security definer` di
  /// supabase/admin_member_management.sql, bukan lewat tulis langsung ke tabel.
  /// Alasannya ada di kepala berkas SQL itu: `nama`, `prodi`, `npm`, dan `role`
  /// sengaja TIDAK bisa ditulis klien, dan berkas ini tidak mengubahnya.
  ///
  /// Setiap panggilan membawa sandi admin, dan pemeriksaannya terjadi DI DALAM
  /// database — jadi izin "hanya admin" akhirnya tidak lagi hanya ada di
  /// tampilan.

  /// Menambah satu anggota baru.
  ///
  /// `role` selalu 'Mahasiswa': nilainya dipatok di dalam fungsi SQL, jadi
  /// jalur ini tidak bisa dipakai menaikkan peran siapa pun. Sandi awalnya
  /// adalah hash User ID — keadaan "belum diaktifkan" yang sama dengan hasil
  /// Reset Password, sehingga anggotanya tetap harus aktivasi lewat layar
  /// Daftar sebelum bisa masuk.
  Future<HasilAksi> createMember({
    required String npm,
    required String nama,
    required String prodi,
    required String status,
    String? angkatan,
    String? tahunLulus,
    bool alumni = false,
  }) async {
    final hasil = await _panggilFungsiAdmin('admin_create_member', {
      'p_npm': npm.trim(),
      'p_nama': nama.trim(),
      'p_prodi': prodi.trim(),
      'p_angkatan': _textOrNull(angkatan),
      'p_tahun_lulus': _textOrNull(tahunLulus),
      'p_alumni': alumni,
      'p_status': status,
    });

    if (hasil.berhasil) {
      AdminModerationService.logFireAndForget(
        action: 'create_member',
        targetType: 'member',
        targetId: npm.trim(),
        targetLabel: '${nama.trim()} (${npm.trim()})',
      );
      await fetchMembers(senyap: true);
    }
    return hasil;
  }

  /// Memperbaiki nama, program studi, dan status seorang anggota.
  ///
  /// Sengaja hanya tiga kolom itu: `role` dan `password` tidak boleh berubah
  /// dari sini, dan penanda alumni/angkatan/tahun lulus punya penulisnya
  /// sendiri di bagian "Status Alumni" halaman anggota.
  Future<HasilAksi> updateMember({
    required String npm,
    required String nama,
    required String prodi,
    required String status,
  }) async {
    final hasil = await _panggilFungsiAdmin('admin_update_member', {
      'p_npm': npm.trim(),
      'p_nama': nama.trim(),
      'p_prodi': prodi.trim(),
      'p_status': status,
    });

    if (hasil.berhasil) {
      AdminModerationService.logFireAndForget(
        action: 'update_member',
        targetType: 'member',
        targetId: npm.trim(),
        targetLabel: '${nama.trim()} (${npm.trim()})',
        detail: {'prodi': prodi.trim(), 'status': status},
      );
      await fetchMembers(senyap: true);
    }
    return hasil;
  }

  /// Menghapus seorang anggota beserta keanggotaan grup obrolannya.
  ///
  /// Database menolak akun administrator dan menolak anggota yang masih
  /// memegang buku. Riwayat peminjaman, kiriman linimasa, dan pesan lama TIDAK
  /// ikut terhapus — namanya berubah menjadi "Tanpa Nama", dan itulah yang
  /// diperingatkan di dialog konfirmasi.
  Future<HasilAksi> deleteMember(String npm) async {
    final nama = _members
        .firstWhere((m) => m.npm.trim() == npm.trim(),
            orElse: () => Member(npm: npm, name: npm))
        .nama;

    final hasil = await _panggilFungsiAdmin('admin_delete_member', {
      'p_npm': npm.trim(),
    });

    if (hasil.berhasil) {
      AdminModerationService.logFireAndForget(
        action: 'delete_member',
        targetType: 'member',
        targetId: npm.trim(),
        targetLabel: '$nama (${npm.trim()})',
        detail: hasil.data,
      );
      await fetchMembers(senyap: true);
    }
    return hasil;
  }

  /// Mengimpor banyak anggota sekaligus dari baris yang sudah diurai
  /// (lihat `lib/utils/member_csv.dart`).
  ///
  /// Seluruh berkas dikirim dalam SATU panggilan: 300 anggota berarti 300
  /// perjalanan bolak-balik jaringan bila dikirim satu per satu, dan setiap
  /// perjalanan adalah kesempatan gagal separuh jalan.
  ///
  /// [perbarui] false (bawaan) = User ID yang sudah ada dilewati.
  Future<HasilAksi> importMembers(
    List<Map<String, dynamic>> baris, {
    bool perbarui = false,
  }) async {
    if (baris.isEmpty) {
      return const HasilAksi.gagal('Tidak ada baris yang bisa diimpor.');
    }

    final hasil = await _panggilFungsiAdmin('admin_import_members', {
      'p_rows': baris,
      'p_perbarui': perbarui,
    });

    if (hasil.berhasil) {
      // SATU catatan untuk seluruh impor, bukan satu per anggota: daftar
      // catatan moderasi dibatasi 100 baris, dan impor 300 anggota akan
      // menghapus seluruh riwayat tindakan lain dari layar itu.
      AdminModerationService.logFireAndForget(
        action: 'import_members',
        targetType: 'member',
        targetId: null,
        targetLabel: '${baris.length} baris (${perbarui ? 'perbarui' : 'lewati'} yang sudah ada)',
        detail: hasil.data,
      );
      await fetchMembers(senyap: true);
    }
    return hasil;
  }

  /// Menghitung riwayat yang menunjuk seorang anggota sebelum ia dihapus.
  ///
  /// Hanya JUMLAHNYA yang diambil (`count: exact`), bukan isinya: yang perlu
  /// diketahui admin adalah berapa banyak yang akan kehilangan nama pemiliknya,
  /// dan itu tidak perlu mengunduh satu kiriman pun.
  ///
  /// Tabel yang gagal dihitung (belum ada di pemasangan tertentu) dilewati,
  /// bukan menjadikan seluruh jawaban gagal — angka yang tidak diketahui lebih
  /// baik daripada dialog yang tidak bisa dibuka.
  Future<Map<String, int>> hitungRiwayatAnggota(String npm) async {
    final clean = npm.trim();
    final client = Supabase.instance.client;
    final hasil = <String, int>{};
    if (clean.isEmpty) return hasil;

    Future<void> hitung(String label, String tabel, String kolom) async {
      try {
        // `limit(1)`: yang diambil hanya JUMLAHNYA, dan tanpa batas ini
        // PostgREST ikut mengirim seluruh baris yang cocok — untuk anggota
        // yang aktif mengobrol, itu ratusan pesan yang tidak dipakai.
        final res = await client
            .from(tabel)
            .select(kolom)
            .eq(kolom, clean)
            .limit(1)
            .count(CountOption.exact);
        hasil[label] = res.count;
      } catch (e) {
        debugPrint('⚠️ Gagal menghitung $tabel untuk $clean: $e');
      }
    }

    await hitung('peminjaman', 'borrowings', 'student_npm');
    await hitung('kiriman', 'feed_posts', 'author_id');
    await hitung('pesan', 'chat_messages', 'sender_npm');
    await hitung('grup', 'chat_group_members', 'npm');
    return hasil;
  }

  // ========== LAPORAN PPKPT HOTLINE ==========
  //
  /// Daftar laporan pengaduan, terbaru lebih dulu.
  ///
  /// Dibaca LEWAT FUNGSI yang memeriksa sandi admin di database, bukan dengan
  /// `select` langsung: hak baca tabel `ppkpt_reports` sengaja dicabut dari
  /// klien supaya isi pengaduan tidak bisa dibaca siapa pun yang memegang anon
  /// key. Lihat supabase/ppkpt_admin.sql.
  ///
  /// [HasilAksi.data] berisi `{'total': n, 'laporan': [...]}`.
  Future<HasilAksi> fetchPpktReports({int limit = 200}) {
    return _panggilFungsiAdmin(
      'admin_ppkpt_reports',
      {'p_limit': limit},
      berkasSql: 'supabase/ppkpt_admin.sql',
    );
  }

  /// Memanggil satu fungsi kelola anggota, lengkap dengan identitas admin.
  ///
  /// Penerjemahan galat PostgREST dilakukan SEKALI di sini supaya setiap layar
  /// tidak perlu menebak-nebak arti kodenya sendiri.
  Future<HasilAksi> _panggilFungsiAdmin(
    String fungsi,
    Map<String, dynamic> params, {
    String berkasSql = 'supabase/admin_member_management.sql',
  }) async {
    final npm = (_adminNpm ?? '').trim();
    final sandi = _adminSandi ?? '';

    if (npm.isEmpty || sandi.isEmpty) {
      return const HasilAksi.gagal(
        'Sandi admin belum dimasukkan pada sesi ini. '
        'Masukkan sandi Anda sekali untuk melanjutkan.',
      );
    }

    try {
      final res = await Supabase.instance.client.rpc(fungsi, params: {
        'p_admin_npm': npm,
        'p_admin_password': sandi,
        ...params,
      });
      return HasilAksi.sukses(
        '',
        res is Map ? Map<String, dynamic>.from(res) : null,
      );
    } on PostgrestException catch (e) {
      debugPrint('❌ $fungsi ditolak server: ${e.code} ${e.message}');
      return HasilAksi.gagal(_pesanGalatAdmin(e, berkasSql));
    } catch (e) {
      debugPrint('❌ $fungsi gagal: $e');
      return HasilAksi.gagal('Tidak bisa menghubungi server: $e');
    }
  }

  /// Kalimat yang layak dibaca admin untuk galat PostgREST.
  static String _pesanGalatAdmin(
    PostgrestException e,
    String berkasSql,
  ) {
    // PGRST202 = fungsi tidak ada di skema cache. Artinya berkas SQL-nya belum
    // dijalankan — bukan aplikasinya yang salah. Tanpa penerjemahan ini, yang
    // muncul adalah kalimat panjang tentang schema cache yang tidak menunjuk
    // ke mana pun.
    if (e.code == 'PGRST202') {
      // Nama berkasnya disebut sesuai fitur yang memanggil, supaya pesan ini
      // tidak menuntun admin ke berkas SQL yang salah.
      return 'Fungsi yang dibutuhkan belum ada di database. Jalankan '
          '$berkasSql di SQL Editor Supabase, lalu coba lagi.';
    }

    // Pesan dari `raise exception` di database sudah berbahasa Indonesia dan
    // sudah menyebut sebabnya (sandi salah, User ID sudah terdaftar, masih ada
    // peminjaman). Membungkusnya dengan kalimat buatan sendiri hanya menambah
    // satu lapisan yang bisa keliru.
    final pesan = e.message.trim();
    if (pesan.isNotEmpty) return pesan;
    return 'Gagal (kode ${e.code ?? 'tanpa kode'}).';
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

      // Identitas untuk tindakan tulis. Nama pengguna disimpan (bukan rahasia,
      // dan dipakai sebagai penanda pemanggil di sisi server); sandinya HANYA
      // di memori — lihat penjelasan di atas kelas ini.
      _adminNpm = cleanUser;
      _adminSandi = cleanPass;

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('isAdminLoggedIn', true);
      await prefs.setString('adminName', _adminName!);
      await prefs.setString('adminNpm', cleanUser);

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
    // Sandinya ikut dibuang dari memori: keluar sebagai admin harus benar-benar
    // keluar, bukan sekadar menyembunyikan layarnya.
    _adminNpm = null;
    _adminSandi = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('isAdminLoggedIn');
    await prefs.remove('adminName');
    await prefs.remove('adminNpm');
    notifyListeners();
  }

  // ========== CHECK SESSION ==========
  Future<void> checkAdminSession() async {
    final prefs = await SharedPreferences.getInstance();
    _isAdminLoggedIn = prefs.getBool('isAdminLoggedIn') ?? false;
    _adminName = prefs.getString('adminName');
    _adminNpm = prefs.getString('adminNpm');
    // Sandi sengaja TIDAK ikut dipulihkan: ia tidak pernah ditulis ke disk.
    // Selama sesi ini belum memasukkannya, tindakan tulis akan memintanya.
    _adminSandi = null;
    if (_isAdminLoggedIn) notifyListeners();
  }
}
