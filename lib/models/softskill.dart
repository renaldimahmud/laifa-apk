// Model dan aturan poin softskill — murni, tanpa Flutter, supaya bisa dikunci
// unit test (lihat test/softskill_progress_test.dart).
//
// Backend fitur ini direncanakan di Google Apps Script + Google Sheets, bukan
// Supabase. Karena itu model dibuat toleran terhadap nama kolom: GSheet
// mengirim judul kolom apa adanya, dan huruf besar-kecilnya bisa berbeda
// antara sheet master dan sheet transaksi.

import 'dart:math' as math;

import '../utils/prodi_rules.dart';

/// Batas bobot MAK resmi Parameter Soft Skills LAIFA.
///
/// Nilai tertinggi pada dokumen parameter adalah 10 (Prestasi Internasional),
/// nilai terendah 1 (Peserta Kompetisi). Batas ini dipakai aplikasi DAN server
/// supaya tidak ada kegiatan yang tersimpan dengan poin di luar parameter.
const int kPoinMinSoftskill = 1;
const int kPoinMaksSoftskill = 10;

/// Tiga kategori yang dihitung. Nilainya disimpan sebagai teks pendek di
/// backend (`tridarma`, `organisasi`, `tasawuf`) supaya tidak bergantung pada
/// enum Dart.
enum SoftskillKategori {
  tridarma('tridarma', 'Tridarma PT'),
  organisasi('organisasi', 'Organisasi Kemahasiswaan'),
  tasawuf('tasawuf', 'Pendidikan Tasawuf');

  final String kode;
  final String label;

  const SoftskillKategori(this.kode, this.label);

  static SoftskillKategori? dariKode(String? nilai) {
    final teks = (nilai ?? '').trim().toLowerCase();
    if (teks.isEmpty) return null;
    if (teks.contains('tridarma') || teks.contains('tridharma')) {
      return SoftskillKategori.tridarma;
    }
    if (teks.contains('organisasi') || teks.contains('ormawa')) {
      return SoftskillKategori.organisasi;
    }
    if (teks.contains('tasawuf') || teks.contains('sufi')) {
      return SoftskillKategori.tasawuf;
    }
    return null;
  }
}

enum SoftskillStatus {
  menunggu('menunggu', 'Menunggu'),
  revisi('revisi', 'Revisi'),
  disetujui('disetujui', 'Disetujui'),
  ditolak('ditolak', 'Ditolak');

  final String kode;
  final String label;

  const SoftskillStatus(this.kode, this.label);

  static SoftskillStatus dariKode(String? nilai) {
    final teks = (nilai ?? '').trim().toLowerCase();
    if (teks.contains('tolak')) return SoftskillStatus.ditolak;
    if (teks.contains('revisi') || teks.contains('perbaiki')) {
      return SoftskillStatus.revisi;
    }
    if (teks.contains('setuju') ||
        teks.contains('disetujui') ||
        teks.contains('acc') ||
        teks.contains('approve') ||
        teks.contains('selesai')) {
      return SoftskillStatus.disetujui;
    }
    return SoftskillStatus.menunggu;
  }

  bool get dihitung => this == SoftskillStatus.disetujui;

  /// Aksi verifikasi yang dikenal backend.
  String get aksi => switch (this) {
        SoftskillStatus.disetujui => 'setujui',
        SoftskillStatus.revisi => 'revisi',
        SoftskillStatus.ditolak => 'tolak',
        SoftskillStatus.menunggu => 'menunggu',
      };
}

/// Syarat kelulusan untuk satu program studi.
///
/// Nilai bawaan adalah syarat Program Studi Keuangan Perbankan (KP/D3):
/// Tridarma 10, Organisasi 15, Tasawuf 20, total 45. Mahasiswa S1 wajib
/// mengumpulkan minimal 60 poin — lihat [SyaratSoftskill.untukProdi]. Syarat
/// prodi lain bisa dikirim backend lewat [SyaratSoftskill.dariJson].
class SyaratSoftskill {
  final int tridarma;
  final int organisasi;
  final int tasawuf;
  final int total;

  const SyaratSoftskill({
    this.tridarma = 10,
    this.organisasi = 15,
    this.tasawuf = 20,
    this.total = 45,
  });

  static const SyaratSoftskill bawaan = SyaratSoftskill();

  /// Total poin yang WAJIB dipenuhi per program studi.
  ///
  /// S1 = 60, KP/D3 = 45. Batas kategori tetap 10/15/20 supaya kelebihan poin
  /// bebas berasal dari kategori mana pun — yang diwajibkan per prodi adalah
  /// totalnya, bukan menaikkan ambang tiap kategori.
  static int totalMinimalProdi(String prodi) {
    final kanoni = prodiKanoni(prodi);
    if (kanoni == kJudulS1) return 60;

    // Cadangan untuk nilai prodi yang belum seragam (mis. "S1 Manajemen"):
    // jangan sampai mahasiswa S1 terbaca sebagai syarat 45 hanya karena
    // ejaan prodi berbeda.
    final teks = prodi.trim().toLowerCase();
    if (kanoni == null && RegExp(r'(^|[^a-z0-9])s1([^0-9]|$)').hasMatch(teks)) {
      return 60;
    }
    return 45;
  }

  /// Syarat bawaan untuk prodi tertentu. Nilai dari backend tetap menang,
  /// tetapi tidak boleh lebih rendah dari total minimal prodi (lihat
  /// [denganTotalMinimal]).
  static SyaratSoftskill untukProdi(String prodi) {
    final minimal = totalMinimalProdi(prodi);
    return minimal == bawaan.total ? bawaan : const SyaratSoftskill(total: 60);
  }

  /// Menaikkan total ke minimal prodi tanpa menurunkan nilai yang lebih tinggi
  /// dari backend. Batas tiap kategori dipertahankan.
  SyaratSoftskill denganTotalMinimal(String prodi) {
    final minimal = totalMinimalProdi(prodi);
    if (total >= minimal) return this;
    return SyaratSoftskill(
      tridarma: tridarma,
      organisasi: organisasi,
      tasawuf: tasawuf,
      total: minimal,
    );
  }

  int minimumUntuk(SoftskillKategori kategori) => switch (kategori) {
        SoftskillKategori.tridarma => tridarma,
        SoftskillKategori.organisasi => organisasi,
        SoftskillKategori.tasawuf => tasawuf,
      };

  Map<String, int> get sebagaiPeta => {
        'tridarma': tridarma,
        'organisasi': organisasi,
        'tasawuf': tasawuf,
        'total': total,
      };

  /// Menerima dua bentuk:
  ///   * `{tridarma: 10, organisasi: 15, tasawuf: 20, total: 45}`
  ///   * daftar baris `[{kode: 'tridarma', min_poin: 10}, ...]`
  static SyaratSoftskill dariJson(dynamic raw) {
    if (raw is Map) {
      final peta = Map<String, dynamic>.from(raw);
      int angka(List<String> kunci) {
        for (final k in kunci) {
          final v = peta[k];
          final n = int.tryParse('${v ?? ''}'.trim());
          if (n != null) return n;
        }
        return 0;
      }

      final hasil = SyaratSoftskill(
        tridarma: angka(const ['tridarma', 'Tridarma']),
        organisasi: angka(const ['organisasi', 'Organisasi', 'ormawa']),
        tasawuf: angka(const ['tasawuf', 'Tasawuf']),
        total: angka(const ['total', 'Total']),
      );
      // Baris yang tidak lengkap jangan menghasilkan syarat 0 poin — itu akan
      // membuat semua mahasiswa "lulus" karena backend mengirim data separuh.
      if (hasil.tridarma <= 0 ||
          hasil.organisasi <= 0 ||
          hasil.tasawuf <= 0 ||
          hasil.total <= 0) {
        return SyaratSoftskill.bawaan;
      }
      return hasil;
    }

    if (raw is List) {
      final peta = <String, int>{};
      for (final baris in raw) {
        if (baris is! Map) continue;
        final m = Map<String, dynamic>.from(baris);
        final kode = (m['kode'] ?? m['Kode'] ?? m['kategori'] ?? '')
            .toString()
            .trim()
            .toLowerCase();
        final nilai = int.tryParse(
          '${m['min_poin'] ?? m['min'] ?? m['poin'] ?? m['Min Poin'] ?? ''}'
              .trim(),
        );
        if (kode.isEmpty || nilai == null) continue;
        peta[kode] = nilai;
      }
      if (peta.isEmpty) return SyaratSoftskill.bawaan;
      return SyaratSoftskill(
        tridarma: peta['tridarma'] ?? SyaratSoftskill.bawaan.tridarma,
        organisasi: peta['organisasi'] ?? SyaratSoftskill.bawaan.organisasi,
        tasawuf: peta['tasawuf'] ?? SyaratSoftskill.bawaan.tasawuf,
        total: peta['total'] ?? SyaratSoftskill.bawaan.total,
      );
    }

    return SyaratSoftskill.bawaan;
  }
}

class MasterKegiatan {
  final String id;
  final SoftskillKategori kategori;
  final String nama;
  final String? penyelenggara;
  final int poin;
  final bool wajibBukti;
  final bool bolehDiulang;
  final String? prodi;
  final bool aktif;

  const MasterKegiatan({
    required this.id,
    required this.kategori,
    required this.nama,
    this.penyelenggara,
    required this.poin,
    this.wajibBukti = true,
    this.bolehDiulang = false,
    this.prodi,
    this.aktif = true,
  });

  /// Dipakai super admin saat mengubah bobot MAK dan saat menimpa poin dengan
  /// simpanan demo di HP.
  MasterKegiatan copyWith({
    String? id,
    SoftskillKategori? kategori,
    String? nama,
    String? penyelenggara,
    int? poin,
    bool? wajibBukti,
    bool? bolehDiulang,
    String? prodi,
    bool? aktif,
  }) {
    return MasterKegiatan(
      id: id ?? this.id,
      kategori: kategori ?? this.kategori,
      nama: nama ?? this.nama,
      penyelenggara: penyelenggara ?? this.penyelenggara,
      poin: poin ?? this.poin,
      wajibBukti: wajibBukti ?? this.wajibBukti,
      bolehDiulang: bolehDiulang ?? this.bolehDiulang,
      prodi: prodi ?? this.prodi,
      aktif: aktif ?? this.aktif,
    );
  }

  /// `null` bila baris tidak bisa dibaca sebagai kegiatan (tanpa id/nama atau
  /// poin tidak wajar). Pemanggil menyaringnya — baris rusak lebih baik hilang
  /// dari dropdown daripada muncul dengan poin 0.
  static MasterKegiatan? dariJson(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);

    final id = _teks(m, const ['id', 'ID', 'Id', 'kegiatan_id']).trim();
    final nama =
        _teks(m, const ['nama', 'Nama', 'nama_kegiatan', 'Nama Kegiatan'])
            .trim();
    final kategori = SoftskillKategori.dariKode(
      _teks(m, const ['kategori', 'Kategori', 'kode_kategori']),
    );
    final poin = _angka(m, const ['poin', 'Poin', 'bobot', 'Bobot']);
    if (id.isEmpty || nama.isEmpty || kategori == null || poin <= 0) {
      return null;
    }

    return MasterKegiatan(
      id: id,
      kategori: kategori,
      nama: nama,
      penyelenggara: _teksAtauNull(
        m,
        const ['penyelenggara', 'Penyelenggara', 'oleh'],
      ),
      poin: poin,
      wajibBukti: _boolean(
        m,
        const ['wajib_bukti', 'Wajib Bukti', 'wajibBukti'],
        bawaan: true,
      ),
      bolehDiulang: _boolean(
        m,
        const ['boleh_diulang', 'Boleh Diulang', 'bolehDiulang'],
        bawaan: false,
      ),
      prodi: _teksAtauNull(m, const ['prodi', 'Prodi']),
      aktif: _boolean(m, const ['aktif', 'Aktif', 'is_active'], bawaan: true),
    );
  }
}

class TransaksiSoftskill {
  final String id;
  final String mahasiswaNpm;
  final String mahasiswaNama;
  final String? prodi;
  final String kegiatanId;
  final SoftskillKategori kategori;
  final String namaKegiatan;
  final int poinDiajukan;
  final int? poinFinal;
  final SoftskillStatus status;
  final int semester;
  final String tahunAkademik;
  final DateTime? tanggalKegiatan;
  final String? buktiUrl;
  final String? buktiNama;
  final String? catatanMahasiswa;
  final String? catatanVerifikator;
  final String? verifikatorNama;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const TransaksiSoftskill({
    required this.id,
    required this.mahasiswaNpm,
    required this.mahasiswaNama,
    this.prodi,
    required this.kegiatanId,
    required this.kategori,
    required this.namaKegiatan,
    required this.poinDiajukan,
    this.poinFinal,
    required this.status,
    required this.semester,
    required this.tahunAkademik,
    this.tanggalKegiatan,
    this.buktiUrl,
    this.buktiNama,
    this.catatanMahasiswa,
    this.catatanVerifikator,
    this.verifikatorNama,
    this.createdAt,
    this.updatedAt,
  });

  /// Poin yang benar-benar dihitung. Hanya pengajuan yang disetujui yang
  /// bernilai; sisanya 0.
  int get poinDihitung => status.dihitung ? (poinFinal ?? poinDiajukan) : 0;

  int get poinTampil =>
      status.dihitung ? (poinFinal ?? poinDiajukan) : poinDiajukan;

  String get ringkasanSemester => 'Semester $semester · $tahunAkademik';

  TransaksiSoftskill copyWith({
    String? id,
    String? mahasiswaNpm,
    String? mahasiswaNama,
    String? prodi,
    String? kegiatanId,
    SoftskillKategori? kategori,
    String? namaKegiatan,
    int? poinDiajukan,
    int? poinFinal,
    bool hapusPoinFinal = false,
    SoftskillStatus? status,
    int? semester,
    String? tahunAkademik,
    DateTime? tanggalKegiatan,
    String? buktiUrl,
    String? buktiNama,
    String? catatanMahasiswa,
    String? catatanVerifikator,
    String? verifikatorNama,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return TransaksiSoftskill(
      id: id ?? this.id,
      mahasiswaNpm: mahasiswaNpm ?? this.mahasiswaNpm,
      mahasiswaNama: mahasiswaNama ?? this.mahasiswaNama,
      prodi: prodi ?? this.prodi,
      kegiatanId: kegiatanId ?? this.kegiatanId,
      kategori: kategori ?? this.kategori,
      namaKegiatan: namaKegiatan ?? this.namaKegiatan,
      poinDiajukan: poinDiajukan ?? this.poinDiajukan,
      poinFinal: hapusPoinFinal ? null : (poinFinal ?? this.poinFinal),
      status: status ?? this.status,
      semester: semester ?? this.semester,
      tahunAkademik: tahunAkademik ?? this.tahunAkademik,
      tanggalKegiatan: tanggalKegiatan ?? this.tanggalKegiatan,
      buktiUrl: buktiUrl ?? this.buktiUrl,
      buktiNama: buktiNama ?? this.buktiNama,
      catatanMahasiswa: catatanMahasiswa ?? this.catatanMahasiswa,
      catatanVerifikator: catatanVerifikator ?? this.catatanVerifikator,
      verifikatorNama: verifikatorNama ?? this.verifikatorNama,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  static TransaksiSoftskill? dariJson(dynamic raw) {
    if (raw is! Map) return null;
    final m = Map<String, dynamic>.from(raw);

    final id = _teks(m, const ['id', 'ID', 'Id', 'transaksi_id']).trim();
    final npm = _teks(
      m,
      const ['mahasiswa_npm', 'npm', 'NPM', 'Npm', 'user_id'],
    ).trim();
    final namaKegiatan =
        _teks(m, const ['nama_kegiatan', 'Nama Kegiatan', 'kegiatan']).trim();
    final kategori = SoftskillKategori.dariKode(
      _teks(m, const ['kategori', 'Kategori', 'kode_kategori']),
    );
    final poin =
        _angka(m, const ['poin_diajukan', 'Poin Diajukan', 'poin', 'Poin']);
    if (id.isEmpty || npm.isEmpty || kategori == null || poin <= 0) {
      return null;
    }

    final status = SoftskillStatus.dariKode(
      _teks(m, const ['status', 'Status']),
    );

    return TransaksiSoftskill(
      id: id,
      mahasiswaNpm: npm,
      mahasiswaNama: _teks(
        m,
        const ['mahasiswa_nama', 'nama', 'Nama', 'nama_mahasiswa'],
        kosong: 'Tanpa Nama',
      ),
      prodi: _teksAtauNull(m, const ['prodi', 'Prodi']),
      kegiatanId:
          _teks(m, const ['kegiatan_id', 'Kegiatan ID', 'id_kegiatan']).trim(),
      kategori: kategori,
      namaKegiatan: namaKegiatan.isEmpty ? 'Kegiatan' : namaKegiatan,
      poinDiajukan: poin,
      poinFinal: _angkaAtauNull(
        m,
        const ['poin_final', 'Poin Final', 'poin_disetujui', 'Poin Disetujui'],
      ),
      status: status,
      semester:
          _angka(m, const ['semester', 'Semester'], bawaan: 1).clamp(1, 14),
      tahunAkademik: _teks(
        m,
        const ['tahun_akademik', 'Tahun Akademik', 'tahun'],
        kosong: '-',
      ),
      tanggalKegiatan: _tanggal(
        m['tanggal_kegiatan'] ?? m['Tanggal Kegiatan'] ?? m['tanggal'],
      ),
      buktiUrl:
          _teksAtauNull(m, const ['bukti_url', 'Bukti URL', 'link_bukti']),
      buktiNama: _teksAtauNull(
        m,
        const ['bukti_nama', 'Bukti Nama', 'nama_bukti'],
      ),
      catatanMahasiswa: _teksAtauNull(
        m,
        const ['catatan_mahasiswa', 'Catatan Mahasiswa', 'catatan'],
      ),
      catatanVerifikator: _teksAtauNull(
        m,
        const ['catatan_verifikator', 'Catatan Verifikator', 'catatan_dosen'],
      ),
      verifikatorNama: _teksAtauNull(
        m,
        const ['verifikator_nama', 'Verifikator', 'dosen'],
      ),
      createdAt: _tanggal(m['created_at'] ?? m['Created At']),
      updatedAt: _tanggal(m['updated_at'] ?? m['Updated At']),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'mahasiswa_npm': mahasiswaNpm,
        'mahasiswa_nama': mahasiswaNama,
        'prodi': prodi,
        'kegiatan_id': kegiatanId,
        'kategori': kategori.kode,
        'nama_kegiatan': namaKegiatan,
        'poin_diajukan': poinDiajukan,
        'poin_final': poinFinal,
        'status': status.kode,
        'semester': semester,
        'tahun_akademik': tahunAkademik,
        'tanggal_kegiatan': tanggalKegiatan?.toIso8601String(),
        'bukti_url': buktiUrl,
        'bukti_nama': buktiNama,
        'catatan_mahasiswa': catatanMahasiswa,
        'catatan_verifikator': catatanVerifikator,
        'verifikator_nama': verifikatorNama,
        'created_at': createdAt?.toIso8601String(),
        'updated_at': updatedAt?.toIso8601String(),
      };
}

class ProgresKategori {
  final SoftskillKategori kategori;
  final int poin;
  final int minimum;

  const ProgresKategori({
    required this.kategori,
    required this.poin,
    required this.minimum,
  });

  int get kurang => math.max(0, minimum - poin);

  bool get cukup => poin >= minimum;

  /// Persentase untuk bar. Jika minimum 0 (konfigurasi rusak), anggap penuh.
  double get persen {
    if (minimum <= 0) return 100;
    return math.min(100, poin / minimum * 100);
  }
}

class ProgresSoftskill {
  final SyaratSoftskill syarat;
  final int total;
  final int poinMenunggu;
  final bool totalCukup;
  final bool lulus;
  final List<ProgresKategori> rincian;

  const ProgresSoftskill({
    required this.syarat,
    required this.total,
    required this.poinMenunggu,
    required this.totalCukup,
    required this.lulus,
    required this.rincian,
  });

  int get poinKurangTotal => math.max(0, syarat.total - total);

  List<ProgresKategori> get penghambat =>
      rincian.where((r) => !r.cukup).toList(growable: false);

  ProgresKategori untuk(SoftskillKategori kategori) => rincian.firstWhere(
        (r) => r.kategori == kategori,
        orElse: () => ProgresKategori(
          kategori: kategori,
          poin: 0,
          minimum: syarat.minimumUntuk(kategori),
        ),
      );

  int poinUntuk(SoftskillKategori kategori) => untuk(kategori).poin;

  /// Persentase yang JUJUR untuk bar keseluruhan.
  ///
  /// Bukan sekadar total/45. Contoh: Tridarma 25, Organisasi 15, Tasawuf 5 —
  /// totalnya 45 (100%), tetapi Tasawuf masih kurang 15. Bar yang menunjuk
  /// 100% sambil berlabel "Belum lulus" akan terbaca sebagai kesalahan.
  /// Karena itu nilai diambil dari kategori yang paling menghambat.
  double get persen {
    final persenTotal =
        syarat.total <= 0 ? 100.0 : math.min(100.0, total / syarat.total * 100);
    if (rincian.isEmpty) return persenTotal;
    final persenHambat =
        rincian.map((r) => r.persen).reduce((a, b) => math.min(a, b));
    return math.min(persenTotal, persenHambat).toDouble();
  }

  /// Proyeksi setelah sebuah pengajuan disetujui — dipakai dashboard dosen
  /// supaya dampak keputusannya terlihat sebelum menekan Setujui.
  ProgresSoftskill tambahPoin(SoftskillKategori kategori, int poin) {
    final peta = <SoftskillKategori, int>{
      for (final r in rincian) r.kategori: r.poin,
    };
    peta[kategori] = (peta[kategori] ?? 0) + poin;
    return ProgresSoftskill.dariPoin(
      tridarma: peta[SoftskillKategori.tridarma] ?? 0,
      organisasi: peta[SoftskillKategori.organisasi] ?? 0,
      tasawuf: peta[SoftskillKategori.tasawuf] ?? 0,
      syarat: syarat,
      poinMenunggu: poinMenunggu,
    );
  }

  factory ProgresSoftskill.hitung(
    Iterable<TransaksiSoftskill> daftar, {
    SyaratSoftskill syarat = SyaratSoftskill.bawaan,
  }) {
    final poin = <SoftskillKategori, int>{
      SoftskillKategori.tridarma: 0,
      SoftskillKategori.organisasi: 0,
      SoftskillKategori.tasawuf: 0,
    };
    var menunggu = 0;

    for (final t in daftar) {
      if (t.status == SoftskillStatus.disetujui) {
        poin[t.kategori] = (poin[t.kategori] ?? 0) + t.poinDihitung;
      } else if (t.status == SoftskillStatus.menunggu) {
        menunggu += t.poinDiajukan;
      }
    }

    return ProgresSoftskill.dariPoin(
      tridarma: poin[SoftskillKategori.tridarma] ?? 0,
      organisasi: poin[SoftskillKategori.organisasi] ?? 0,
      tasawuf: poin[SoftskillKategori.tasawuf] ?? 0,
      syarat: syarat,
      poinMenunggu: menunggu,
    );
  }

  factory ProgresSoftskill.dariPoin({
    required int tridarma,
    required int organisasi,
    required int tasawuf,
    SyaratSoftskill syarat = SyaratSoftskill.bawaan,
    int poinMenunggu = 0,
  }) {
    final poin = <SoftskillKategori, int>{
      SoftskillKategori.tridarma: tridarma,
      SoftskillKategori.organisasi: organisasi,
      SoftskillKategori.tasawuf: tasawuf,
    };
    final rincian = <ProgresKategori>[
      for (final kategori in SoftskillKategori.values)
        ProgresKategori(
          kategori: kategori,
          poin: poin[kategori] ?? 0,
          minimum: syarat.minimumUntuk(kategori),
        ),
    ];
    final total = poin.values.fold<int>(0, (a, b) => a + b);
    final totalCukup = total >= syarat.total;
    final lulus = totalCukup && rincian.every((r) => r.cukup);

    return ProgresSoftskill(
      syarat: syarat,
      total: total,
      poinMenunggu: poinMenunggu,
      totalCukup: totalCukup,
      lulus: lulus,
      rincian: rincian,
    );
  }
}

/// Pesan yang dikirim ke notifikasi mahasiswa setelah dosen memutus pengajuan.
///
/// Catatan verifikator SELALU ikut bila ada — itulah pesan yang ditulis dosen
/// saat meminta revisi atau menolak, dan harus terbaca mahasiswa di notifikasi,
/// bukan hanya di layar detail.
String pesanReviewSoftskill({
  required String namaKegiatan,
  required SoftskillStatus status,
  int? poin,
  String? catatan,
}) {
  final dasar = switch (status) {
    SoftskillStatus.disetujui =>
      'Pengajuan "$namaKegiatan" disetujui (${poin ?? 0} poin). '
          'Total poin softskill Anda sudah diperbarui.',
    SoftskillStatus.revisi =>
      'Pengajuan "$namaKegiatan" dikembalikan untuk diperbaiki.',
    SoftskillStatus.ditolak => 'Pengajuan "$namaKegiatan" ditolak.',
    SoftskillStatus.menunggu => 'Pengajuan "$namaKegiatan" diperbarui.',
  };
  final bersih = (catatan ?? '').trim();
  return bersih.isEmpty ? dasar : '$dasar Catatan: $bersih';
}

/// Pesan pengingat softskill untuk satu mahasiswa.
///
/// Dipakai layar pemantauan agar admin tidak perlu menulis ulang nama, poin
/// saat ini, dan target prodi untuk setiap mahasiswa.
String pesanPengingatSoftskill({
  required String nama,
  required int total,
  required int target,
  int menunggu = 0,
  String? catatan,
}) {
  final sisa = target - total;
  final inti = total <= 0
      ? 'Halo $nama, poin softskill kamu belum ada.'
      : 'Halo $nama, poin softskill kamu baru $total dari $target poin.';
  final menungguTeks =
      menunggu > 0 ? ' $menunggu poin sedang menunggu verifikasi.' : '';
  final saran = sisa > 0
      ? ' Masih kurang $sisa poin.'
      : ' Poin tambahan tetap bisa diajukan.';
  final bersih = (catatan ?? '').trim();
  return '$inti$menungguTeks$saran Segera ajukan kegiatan softskill lewat '
      'menu Poin Softskill ya.'
      '${bersih.isEmpty ? '' : ' Catatan: $bersih'}';
}

/// Menyaring riwayat. `null` berarti "Semua".
List<TransaksiSoftskill> saringRiwayat(
  List<TransaksiSoftskill> daftar,
  SoftskillStatus? status,
) {
  if (status == null) return List<TransaksiSoftskill>.of(daftar);
  return daftar.where((t) => t.status == status).toList(growable: false);
}

Map<SoftskillStatus, int> ringkasanStatus(
  Iterable<TransaksiSoftskill> daftar,
) {
  final hasil = <SoftskillStatus, int>{
    for (final s in SoftskillStatus.values) s: 0,
  };
  for (final t in daftar) {
    hasil[t.status] = (hasil[t.status] ?? 0) + 1;
  }
  return hasil;
}

// ---------------------------------------------------------------------------
// Pembaca nilai toleran — GSheet mengirim teks, angka, dan boolean dengan
// bentuk yang tidak selalu sama.
// ---------------------------------------------------------------------------

String _teks(
  Map<String, dynamic> m,
  List<String> kunci, {
  String kosong = '',
}) {
  for (final k in kunci) {
    final nilai = m[k];
    if (nilai == null) continue;
    final teks = nilai.toString().trim();
    if (teks.isNotEmpty) return teks;
  }
  return kosong;
}

String? _teksAtauNull(Map<String, dynamic> m, List<String> kunci) {
  final teks = _teks(m, kunci);
  return teks.isEmpty ? null : teks;
}

int _angka(
  Map<String, dynamic> m,
  List<String> kunci, {
  int bawaan = 0,
}) {
  for (final k in kunci) {
    final nilai = m[k];
    if (nilai == null) continue;
    if (nilai is num) return nilai.toInt();
    final teks = nilai.toString().trim();
    if (teks.isEmpty) continue;
    final bulat = int.tryParse(teks);
    if (bulat != null) return bulat;
    final pecahan = double.tryParse(teks);
    if (pecahan != null) return pecahan.round();
  }
  return bawaan;
}

int? _angkaAtauNull(Map<String, dynamic> m, List<String> kunci) {
  for (final k in kunci) {
    if (!m.containsKey(k)) continue;
    final nilai = m[k];
    if (nilai == null) continue;
    if (nilai is num) return nilai.toInt();
    final teks = nilai.toString().trim();
    if (teks.isEmpty) continue;
    final bulat = int.tryParse(teks);
    if (bulat != null) return bulat;
    final pecahan = double.tryParse(teks);
    if (pecahan != null) return pecahan.round();
  }
  return null;
}

bool _boolean(
  Map<String, dynamic> m,
  List<String> kunci, {
  required bool bawaan,
}) {
  for (final k in kunci) {
    final nilai = m[k];
    if (nilai == null) continue;
    if (nilai is bool) return nilai;
    final teks = nilai.toString().trim().toLowerCase();
    if (teks.isEmpty) continue;
    if (teks == 'true' || teks == '1' || teks == 'ya' || teks == 'y') {
      return true;
    }
    if (teks == 'false' || teks == '0' || teks == 'tidak' || teks == 'n') {
      return false;
    }
  }
  return bawaan;
}

DateTime? _tanggal(dynamic nilai) {
  if (nilai == null) return null;
  if (nilai is DateTime) return nilai;
  final teks = nilai.toString().trim();
  if (teks.isEmpty) return null;

  final iso = DateTime.tryParse(teks);
  if (iso != null) return iso;

  final m = RegExp(r'^(\d{1,2})[/-](\d{1,2})[/-](\d{4})$').firstMatch(teks);
  if (m != null) {
    final hari = int.parse(m.group(1)!);
    final bulan = int.parse(m.group(2)!);
    final tahun = int.parse(m.group(3)!);
    if (bulan >= 1 && bulan <= 12 && hari >= 1 && hari <= 31) {
      return DateTime(tahun, bulan, hari);
    }
  }
  return null;
}
