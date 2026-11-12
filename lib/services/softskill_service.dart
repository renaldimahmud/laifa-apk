// Layanan poin softskill.
//
// Backend fitur ini rencananya Google Apps Script (GAS) + Google Sheets +
// Google Drive, BUKAN Supabase. Selama `ApiConstants.gasSoftskillUrl` masih
// kosong, layanan berjalan dalam MODE DEMO: data contoh disimpan di
// SharedPreferences HP supaya seluruh layar bisa dicoba sebelum Web App GAS
// dipasang. Tidak ada data demo yang dikirim ke mana pun.
//
// Kontrak aksi GAS ada di komentar `ApiConstants.gasSoftskillUrl`.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_constants.dart';
import '../models/softskill.dart';
import '../utils/prodi_rules.dart';

class SoftskillException implements Exception {
  final String pesan;

  const SoftskillException(this.pesan);

  @override
  String toString() => pesan;
}

class SoftskillHasil {
  final bool berhasil;
  final String pesan;
  final TransaksiSoftskill? transaksi;

  const SoftskillHasil({
    required this.berhasil,
    required this.pesan,
    this.transaksi,
  });

  factory SoftskillHasil.gagal(String pesan) =>
      SoftskillHasil(berhasil: false, pesan: pesan);

  factory SoftskillHasil.sukses(String pesan,
          {TransaksiSoftskill? transaksi}) =>
      SoftskillHasil(berhasil: true, pesan: pesan, transaksi: transaksi);
}

class SoftskillService extends ChangeNotifier {
  static const String apiUrl = ApiConstants.gasSoftskillUrl;

  static const int batasBuktiBytes = 4 * 1024 * 1024;

  static const String _kunciDemo = 'softskill_demo_v1';
  static const String _kunciSeedFiksi = 'softskill_demo_seed_fiksi_v1';

  List<MasterKegiatan> _master = [];
  List<TransaksiSoftskill> _riwayat = [];
  List<TransaksiSoftskill> _antrian = [];
  SyaratSoftskill _syarat = SyaratSoftskill.bawaan;
  bool _memuat = false;
  String? _galat;
  String? _npmTerakhir;

  List<MasterKegiatan> get master => List.unmodifiable(_master);
  List<TransaksiSoftskill> get riwayat => List.unmodifiable(_riwayat);
  List<TransaksiSoftskill> get antrian => List.unmodifiable(_antrian);
  SyaratSoftskill get syarat => _syarat;
  bool get memuat => _memuat;
  String? get galat => _galat;
  bool get modeDemo => apiUrl.trim().isEmpty;
  bool get sudahAdaData => _master.isNotEmpty || _riwayat.isNotEmpty;
  String? get npmTerakhir => _npmTerakhir;

  List<MasterKegiatan> kegiatanUntuk({
    required SoftskillKategori kategori,
    String? prodi,
  }) {
    final p = (prodi ?? '').trim();
    final pKanoni = prodiKanoni(p);
    return _master.where((k) {
      if (!k.aktif || k.kategori != kategori) return false;
      final kepunyaan = (k.prodi ?? '').trim();
      if (kepunyaan.isEmpty) return true;
      // Aturan yang SAMA dengan server (`kunciProdi_` di gas/softskill/Code.gs):
      // tanda baca dan besar-kecil huruf tidak membedakan. Tanpa ini, kegiatan
      // berprodi "KP" sudah lolos dari saringan server tetapi dibuang lagi di
      // sini hanya karena ditulis "KP (D3)" — kegiatannya hilang tanpa galat.
      if (kepunyaan == p) return true;
      return pKanoni != null && prodiKanoni(kepunyaan) == pKanoni;
    }).toList(growable: false);
  }

  // ==========================================================================
  // PEMUATAN
  // ==========================================================================

  Future<void> muatUntukMahasiswa({
    required String npm,
    required String nama,
    required String prodi,
  }) async {
    _npmTerakhir = npm;
    _memuat = true;
    _galat = null;
    notifyListeners();

    try {
      if (modeDemo) {
        _master = List<MasterKegiatan>.of(_demoMaster);
        _syarat = SyaratSoftskill.bawaan;
        final semua = await _muatDemo(npm: npm, nama: nama, prodi: prodi);
        _riwayat = semua.where((t) => t.mahasiswaNpm == npm).toList()
          ..sort(_urutTerbaru);
        _antrian = List<TransaksiSoftskill>.of(semua)..sort(_urutTerbaru);
      } else {
        final masterData = await _kirim('softskill_master', {
          'prodi': prodi,
          'npm': npm,
        });
        _master = _bacaMaster(masterData);
        _syarat = _bacaSyarat(masterData);
        final riwayatData = await _kirim('softskill_riwayat', {
          'npm': npm,
          'prodi': prodi,
        });
        _riwayat = _bacaTransaksi(riwayatData);
      }
    } catch (e) {
      _galat = _pesanRingkas(e);
    } finally {
      _memuat = false;
      notifyListeners();
    }
  }

  Future<void> muatMaster({String? prodi, String? npm}) async {
    if (modeDemo) {
      if (_master.isEmpty) {
        _master = List<MasterKegiatan>.of(_demoMaster);
        notifyListeners();
      }
      return;
    }

    try {
      final data = await _kirim('softskill_master', {
        'prodi': prodi ?? '',
        'npm': npm ?? '',
      });
      _master = _bacaMaster(data);
      _syarat = _bacaSyarat(data);
      notifyListeners();
    } catch (e) {
      _galat = _pesanRingkas(e);
      notifyListeners();
    }
  }

  Future<void> muatAntrian({String verifikatorNpm = ''}) async {
    _memuat = true;
    _galat = null;
    notifyListeners();

    try {
      if (modeDemo) {
        final prefs = await SharedPreferences.getInstance();
        await _pastikanSeedFiksi(prefs);
        final semua = await _bacaDemo(prefs);
        _antrian = List<TransaksiSoftskill>.of(semua)..sort(_urutTerbaru);
      } else {
        final data = await _kirim('admin_softskill_antrian', {
          'verifikator_npm': verifikatorNpm,
        });
        _antrian = _bacaTransaksi(data);
      }
    } catch (e) {
      _galat = _pesanRingkas(e);
    } finally {
      _memuat = false;
      notifyListeners();
    }
  }

  /// Progres dari data yang sudah ada di memori. Cocok untuk layar mahasiswa.
  ProgresSoftskill progresUntuk(String npm) {
    final semua = <String, TransaksiSoftskill>{};
    for (final t in _riwayat) {
      if (t.mahasiswaNpm == npm) semua[t.id] = t;
    }
    for (final t in _antrian) {
      if (t.mahasiswaNpm == npm) semua[t.id] = t;
    }
    return ProgresSoftskill.hitung(semua.values, syarat: _syarat);
  }

  /// Progres lengkap seorang mahasiswa untuk dashboard dosen.
  ///
  /// Di mode nyata, ini memanggil `softskill_progres` karena daftar antrian
  /// biasanya hanya memuat pengajuan terbaru, bukan seluruh riwayat yang
  /// disetujui. Bila GAS belum menyediakan aksi itu, hitungan lokal dipakai
  /// sebagai cadangan.
  Future<ProgresSoftskill> progresMahasiswa(String npm) async {
    if (modeDemo) {
      final prefs = await SharedPreferences.getInstance();
      final semua = await _bacaDemo(prefs);
      return ProgresSoftskill.hitung(
        semua.where((t) => t.mahasiswaNpm == npm),
        syarat: _syarat,
      );
    }

    try {
      final data = await _kirim('softskill_progres', {'npm': npm});
      if (data is List) {
        return ProgresSoftskill.hitung(_bacaTransaksi(data), syarat: _syarat);
      }
      if (data is Map) {
        final peta = data['poin'] is Map
            ? Map<String, dynamic>.from(data['poin'] as Map)
            : Map<String, dynamic>.from(data);
        int ambil(String k) => int.tryParse('${peta[k] ?? 0}') ?? 0;
        return ProgresSoftskill.dariPoin(
          tridarma: ambil('tridarma'),
          organisasi: ambil('organisasi'),
          tasawuf: ambil('tasawuf'),
          syarat: _syarat,
        );
      }
    } catch (e) {
      debugPrint('⚠️ softskill_progres gagal, memakai data lokal: $e');
    }
    return progresUntuk(npm);
  }

  // ==========================================================================
  // AKSI MAHASISWA
  // ==========================================================================

  Future<SoftskillHasil> ajukan({
    required String npm,
    required String nama,
    required String prodi,
    required MasterKegiatan kegiatan,
    required int semester,
    required String tahunAkademik,
    required DateTime tanggalKegiatan,
    String? catatan,
    Uint8List? buktiBytes,
    String? buktiNama,
  }) async {
    final validasi = _validasiPengajuan(
      kegiatan: kegiatan,
      tanggalKegiatan: tanggalKegiatan,
      buktiBytes: buktiBytes,
      buktiNama: buktiNama,
    );
    if (validasi != null) return SoftskillHasil.gagal(validasi);

    if (modeDemo) {
      final prefs = await SharedPreferences.getInstance();
      final semua = await _bacaDemo(prefs);

      if (!kegiatan.bolehDiulang) {
        final sudahAda = semua.any((t) =>
            t.mahasiswaNpm == npm &&
            t.kegiatanId == kegiatan.id &&
            t.semester == semester &&
            t.tahunAkademik == tahunAkademik &&
            t.status != SoftskillStatus.ditolak);
        if (sudahAda) {
          return SoftskillHasil.gagal(
            'Kegiatan ini sudah diajukan untuk semester yang sama.',
          );
        }
      }

      final baru = TransaksiSoftskill(
        id: 'demo-${DateTime.now().microsecondsSinceEpoch}',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodi,
        kegiatanId: kegiatan.id,
        kategori: kegiatan.kategori,
        namaKegiatan: kegiatan.nama,
        poinDiajukan: kegiatan.poin,
        status: SoftskillStatus.menunggu,
        semester: semester,
        tahunAkademik: tahunAkademik,
        tanggalKegiatan: tanggalKegiatan,
        buktiNama: _namaBukti(buktiNama, buktiBytes),
        catatanMahasiswa: _rapikan(catatan),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      semua.add(baru);
      await _tulisDemo(prefs, semua);
      _sisipkanLokal(baru);
      notifyListeners();
      return SoftskillHasil.sukses(
        'Pengajuan terkirim. Menunggu verifikasi dosen.',
        transaksi: baru,
      );
    }

    try {
      final data = await _kirim('softskill_ajukan', {
        'npm': npm,
        'nama': nama,
        'prodi': prodi,
        'kegiatan_id': kegiatan.id,
        'kegiatan_nama': kegiatan.nama,
        'kategori': kegiatan.kategori.kode,
        'semester': semester,
        'tahun_akademik': tahunAkademik,
        'tanggal_kegiatan': tanggalKegiatan.toIso8601String(),
        'catatan_mahasiswa': _rapikan(catatan) ?? '',
        'bukti_nama': buktiNama ?? '',
        'bukti_base64': buktiBytes == null ? '' : base64Encode(buktiBytes),
      });
      final t = _bacaSatuTransaksi(data);
      if (t != null) _sisipkanLokal(t);
      notifyListeners();
      return SoftskillHasil.sukses(
        'Pengajuan terkirim. Menunggu verifikasi dosen.',
        transaksi: t,
      );
    } catch (e) {
      return SoftskillHasil.gagal(_pesanRingkas(e));
    }
  }

  Future<SoftskillHasil> revisi({
    required TransaksiSoftskill asal,
    required MasterKegiatan kegiatan,
    required int semester,
    required String tahunAkademik,
    required DateTime tanggalKegiatan,
    String? catatan,
    Uint8List? buktiBytes,
    String? buktiNama,
  }) async {
    final validasi = _validasiPengajuan(
      kegiatan: kegiatan,
      tanggalKegiatan: tanggalKegiatan,
      buktiBytes: buktiBytes,
      buktiNama: buktiNama,
      punyaBuktiLama:
          (asal.buktiUrl ?? '').isNotEmpty || (asal.buktiNama ?? '').isNotEmpty,
    );
    if (validasi != null) return SoftskillHasil.gagal(validasi);

    if (modeDemo) {
      final prefs = await SharedPreferences.getInstance();
      final semua = await _bacaDemo(prefs);
      final indeks = semua.indexWhere((t) => t.id == asal.id);
      if (indeks < 0) {
        return SoftskillHasil.gagal('Pengajuan tidak ditemukan.');
      }

      final baru = asal.copyWith(
        kegiatanId: kegiatan.id,
        kategori: kegiatan.kategori,
        namaKegiatan: kegiatan.nama,
        poinDiajukan: kegiatan.poin,
        hapusPoinFinal: true,
        status: SoftskillStatus.menunggu,
        semester: semester,
        tahunAkademik: tahunAkademik,
        tanggalKegiatan: tanggalKegiatan,
        buktiNama: _namaBukti(buktiNama, buktiBytes) ?? asal.buktiNama,
        catatanMahasiswa: _rapikan(catatan) ?? asal.catatanMahasiswa,
        catatanVerifikator: null,
        verifikatorNama: null,
        updatedAt: DateTime.now(),
      );

      semua[indeks] = baru;
      await _tulisDemo(prefs, semua);
      _gantiLokal(baru);
      notifyListeners();
      return SoftskillHasil.sukses(
        'Perbaikan terkirim. Menunggu verifikasi ulang.',
        transaksi: baru,
      );
    }

    try {
      final data = await _kirim('softskill_revisi', {
        'transaksi_id': asal.id,
        'npm': asal.mahasiswaNpm,
        'nama': asal.mahasiswaNama,
        'prodi': asal.prodi ?? '',
        'kegiatan_id': kegiatan.id,
        'kegiatan_nama': kegiatan.nama,
        'kategori': kegiatan.kategori.kode,
        'semester': semester,
        'tahun_akademik': tahunAkademik,
        'tanggal_kegiatan': tanggalKegiatan.toIso8601String(),
        'catatan_mahasiswa': _rapikan(catatan) ?? '',
        'bukti_nama': buktiNama ?? '',
        'bukti_base64': buktiBytes == null ? '' : base64Encode(buktiBytes),
      });
      final t = _bacaSatuTransaksi(data);
      if (t != null) _gantiLokal(t);
      notifyListeners();
      return SoftskillHasil.sukses(
        'Perbaikan terkirim. Menunggu verifikasi ulang.',
        transaksi: t,
      );
    } catch (e) {
      return SoftskillHasil.gagal(_pesanRingkas(e));
    }
  }

  // ==========================================================================
  // AKSI DOSEN / ADMIN
  // ==========================================================================

  Future<SoftskillHasil> verifikasi({
    required TransaksiSoftskill transaksi,
    required String verifikatorNpm,
    required String verifikatorNama,
    required SoftskillStatus aksi,
    int? poin,
    String? catatan,
  }) async {
    if (aksi == SoftskillStatus.menunggu) {
      return SoftskillHasil.gagal('Aksi verifikasi tidak sah.');
    }
    if (transaksi.status != SoftskillStatus.menunggu) {
      return SoftskillHasil.gagal(
        'Pengajuan ini sudah diputus (status: ${transaksi.status.label}).',
      );
    }
    if (aksi == SoftskillStatus.disetujui) {
      final n = poin ?? transaksi.poinDiajukan;
      if (n < 0 || n > transaksi.poinDiajukan) {
        return SoftskillHasil.gagal(
          'Poin disetujui harus antara 0 dan ${transaksi.poinDiajukan}.',
        );
      }
    } else if ((_rapikan(catatan) ?? '').length < 5) {
      return SoftskillHasil.gagal(
        'Catatan wajib diisi (minimal 5 karakter) untuk ${aksi.label.toLowerCase()}.',
      );
    }

    if (modeDemo) {
      final prefs = await SharedPreferences.getInstance();
      final semua = await _bacaDemo(prefs);
      final indeks = semua.indexWhere((t) => t.id == transaksi.id);
      if (indeks < 0) return SoftskillHasil.gagal('Pengajuan tidak ditemukan.');

      final baru = transaksi.copyWith(
        status: aksi,
        poinFinal: aksi == SoftskillStatus.disetujui
            ? (poin ?? transaksi.poinDiajukan)
            : null,
        hapusPoinFinal: aksi != SoftskillStatus.disetujui,
        catatanVerifikator: _rapikan(catatan),
        verifikatorNama: verifikatorNama,
        updatedAt: DateTime.now(),
      );

      semua[indeks] = baru;
      await _tulisDemo(prefs, semua);
      _gantiLokal(baru);
      notifyListeners();
      return SoftskillHasil.sukses(
        _pesanVerifikasi(aksi, baru),
        transaksi: baru,
      );
    }

    try {
      final data = await _kirim('admin_softskill_verifikasi', {
        'transaksi_id': transaksi.id,
        'verifikator_npm': verifikatorNpm,
        'verifikator_nama': verifikatorNama,
        'aksi': aksi.aksi,
        'poin': aksi == SoftskillStatus.disetujui
            ? (poin ?? transaksi.poinDiajukan)
            : null,
        'catatan': _rapikan(catatan) ?? '',
      });
      final t = _bacaSatuTransaksi(data);
      if (t != null) _gantiLokal(t);
      notifyListeners();
      return SoftskillHasil.sukses(
        _pesanVerifikasi(aksi, t ?? transaksi),
        transaksi: t,
      );
    } catch (e) {
      return SoftskillHasil.gagal(_pesanRingkas(e));
    }
  }

  /// Menghapus data demo dan mengisinya ulang. Hanya tersedia di mode demo;
  /// tidak ada efek apa pun ke backend.
  Future<void> muatUlangDemo({
    required String npm,
    required String nama,
    required String prodi,
  }) async {
    if (!modeDemo) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kunciDemo);
    for (final kunci in prefs.getKeys().toList()) {
      if (kunci.startsWith('softskill_demo_seed_')) {
        await prefs.remove(kunci);
      }
    }
    await muatUntukMahasiswa(npm: npm, nama: nama, prodi: prodi);
  }

  // ==========================================================================
  // HTTP
  // ==========================================================================

  Future<dynamic> _kirim(
    String action,
    Map<String, dynamic> data,
  ) async {
    // Bukti bisa mencapai 4 MB dan base64 menambah sepertiganya. Di jaringan
    // seluler lambat, 30 detik tidak cukup — pengajuan yang SUDAH tersimpan di
    // server akan tampil gagal, lalu percobaan ulangnya ditolak sebagai
    // duplikat. Aksi ringan tetap memakai batas biasa supaya galat koneksi
    // tidak terasa lama.
    final adaLampiran = (data['bukti_base64'] ?? '').toString().isNotEmpty;
    final batasWaktu = adaLampiran
        ? const Duration(seconds: 120)
        : const Duration(seconds: 30);

    final client = http.Client();
    try {
      var response = await client
          .post(
            Uri.parse(apiUrl),
            headers: {
              // Alasan sama dengan BookService: GAS menjawab preflight CORS
              // tanpa Access-Control-Allow-Origin, sehingga application/json
              // diblokir di PWA. text/plain tidak memicu preflight.
              'Content-Type':
                  kIsWeb ? 'text/plain;charset=utf-8' : 'application/json',
            },
            body: jsonEncode({'action': action, ...data}),
          )
          .timeout(batasWaktu);

      if (response.statusCode == 301 || response.statusCode == 302) {
        final location = response.headers['location'];
        if (location != null && location.isNotEmpty) {
          response = await client
              .get(Uri.parse(location))
              .timeout(batasWaktu);
        }
      }

      if (response.statusCode != 200) {
        throw SoftskillException(
          'Server menjawab ${response.statusCode}. Coba lagi sebentar.',
        );
      }

      dynamic body;
      try {
        body = jsonDecode(response.body);
      } catch (_) {
        throw const SoftskillException(
          'Jawaban server bukan JSON. Periksa URL Web App GAS.',
        );
      }

      if (body is Map) {
        final ok = body['ok'] ?? body['success'];
        if (ok == false) {
          final pesan =
              body['message'] ?? body['pesan'] ?? 'Permintaan ditolak.';
          throw SoftskillException(pesan.toString());
        }
        if (body.containsKey('data')) return body['data'];
        if (body.containsKey('result')) return body['result'];
      }
      return body;
    } on SoftskillException {
      rethrow;
    } catch (e) {
      throw SoftskillException('Tidak dapat menghubungi server: $e');
    } finally {
      client.close();
    }
  }

  // ==========================================================================
  // PEMBACA JAWABAN
  // ==========================================================================

  List<MasterKegiatan> _bacaMaster(dynamic data) {
    return _daftarDari(data)
        .map(MasterKegiatan.dariJson)
        .whereType<MasterKegiatan>()
        .toList(growable: false);
  }

  SyaratSoftskill _bacaSyarat(dynamic data) {
    if (data is Map && data.containsKey('syarat')) {
      return SyaratSoftskill.dariJson(data['syarat']);
    }
    if (data is Map && data.containsKey('min_poin')) {
      return SyaratSoftskill.dariJson(data);
    }
    return SyaratSoftskill.bawaan;
  }

  List<TransaksiSoftskill> _bacaTransaksi(dynamic data) {
    return _daftarDari(data)
        .map(TransaksiSoftskill.dariJson)
        .whereType<TransaksiSoftskill>()
        .toList(growable: false)
      ..sort(_urutTerbaru);
  }

  TransaksiSoftskill? _bacaSatuTransaksi(dynamic data) {
    if (data is Map) {
      final calon = data['transaksi'] ?? data['item'] ?? data;
      return TransaksiSoftskill.dariJson(calon);
    }
    if (data is List && data.isNotEmpty) {
      return TransaksiSoftskill.dariJson(data.first);
    }
    return null;
  }

  List<dynamic> _daftarDari(dynamic data) {
    if (data is List) return data;
    if (data is Map) {
      for (final kunci in const [
        'data',
        'transaksi',
        'riwayat',
        'antrian',
        'master',
        'kegiatan',
        'items',
        'rows',
      ]) {
        final nilai = data[kunci];
        if (nilai is List) return nilai;
      }
    }
    return const [];
  }

  // ==========================================================================
  // DATA DEMO
  // ==========================================================================

  static const List<MasterKegiatan> _demoMaster = <MasterKegiatan>[
    // Tridarma PT
    MasterKegiatan(
      id: 'demo-m1',
      kategori: SoftskillKategori.tridarma,
      nama: 'Seminar Nasional Keuangan & Perbankan',
      penyelenggara: 'STIE Latifah Mubarokiyah',
      poin: 10,
    ),
    MasterKegiatan(
      id: 'demo-m2',
      kategori: SoftskillKategori.tridarma,
      nama: 'Workshop Metodologi Riset',
      penyelenggara: 'LPPM STIELM',
      poin: 8,
    ),
    MasterKegiatan(
      id: 'demo-m3',
      kategori: SoftskillKategori.tridarma,
      nama: 'Pengabdian Masyarakat',
      penyelenggara: 'LPPM STIELM',
      poin: 15,
    ),
    MasterKegiatan(
      id: 'demo-m4',
      kategori: SoftskillKategori.tridarma,
      nama: 'Magang / Praktik Kerja Lapangan',
      penyelenggara: 'Mitra Industri',
      poin: 10,
    ),

    // Organisasi Kemahasiswaan
    MasterKegiatan(
      id: 'demo-m5',
      kategori: SoftskillKategori.organisasi,
      nama: 'Pengurus Himpunan Mahasiswa',
      penyelenggara: 'HIMA',
      poin: 15,
    ),
    MasterKegiatan(
      id: 'demo-m6',
      kategori: SoftskillKategori.organisasi,
      nama: 'Panitia Kegiatan Kampus',
      penyelenggara: 'Kemahasiswaan',
      poin: 8,
    ),
    MasterKegiatan(
      id: 'demo-m7',
      kategori: SoftskillKategori.organisasi,
      nama: 'Anggota Unit Kegiatan Mahasiswa',
      penyelenggara: 'UKM',
      poin: 5,
    ),
    MasterKegiatan(
      id: 'demo-m8',
      kategori: SoftskillKategori.organisasi,
      nama: 'Rapat Anggota Tahunan',
      penyelenggara: 'HIMA',
      poin: 2,
    ),

    // Pendidikan Tasawuf
    MasterKegiatan(
      id: 'demo-m9',
      kategori: SoftskillKategori.tasawuf,
      nama: 'Pelatihan Tasawuf Angkatan',
      penyelenggara: 'PPKPT',
      poin: 20,
    ),
    MasterKegiatan(
      id: 'demo-m10',
      kategori: SoftskillKategori.tasawuf,
      nama: 'Kajian Rutin Tasawuf',
      penyelenggara: 'PPKPT',
      poin: 5,
    ),
    MasterKegiatan(
      id: 'demo-m11',
      kategori: SoftskillKategori.tasawuf,
      nama: 'Retreat Spiritual',
      penyelenggara: 'PPKPT',
      poin: 10,
    ),
    MasterKegiatan(
      id: 'demo-m12',
      kategori: SoftskillKategori.tasawuf,
      nama: 'Khataman Al-Qur\'an',
      penyelenggara: 'PPKPT',
      poin: 5,
    ),
  ];

  Future<List<TransaksiSoftskill>> _muatDemo({
    required String npm,
    required String nama,
    required String prodi,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await _pastikanSeedMahasiswa(prefs, npm: npm, nama: nama, prodi: prodi);
    await _pastikanSeedFiksi(prefs);
    return _bacaDemo(prefs);
  }

  Future<void> _pastikanSeedMahasiswa(
    SharedPreferences prefs, {
    required String npm,
    required String nama,
    required String prodi,
  }) async {
    final kunci = 'softskill_demo_seed_mhs_$npm';
    if (prefs.getBool(kunci) ?? false) return;

    final semua = await _bacaDemo(prefs);
    final prodiTampil = prodi.trim().isEmpty ? kJudulKp : prodi.trim();
    final sekarang = DateTime.now();

    semua.addAll([
      TransaksiSoftskill(
        id: 'demo-$npm-1',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodiTampil,
        kegiatanId: 'demo-m1',
        kategori: SoftskillKategori.tridarma,
        namaKegiatan: 'Seminar Nasional Keuangan & Perbankan',
        poinDiajukan: 10,
        poinFinal: 10,
        status: SoftskillStatus.disetujui,
        semester: 5,
        tahunAkademik: '2025/2026',
        tanggalKegiatan: sekarang.subtract(const Duration(days: 42)),
        buktiNama: 'sertifikat-seminar.pdf',
        catatanMahasiswa: 'Sertifikat terlampir.',
        catatanVerifikator: 'Sesuai dengan daftar peserta.',
        verifikatorNama: 'Dr. Ahmad Syarif',
        createdAt: sekarang.subtract(const Duration(days: 40)),
        updatedAt: sekarang.subtract(const Duration(days: 38)),
      ),
      TransaksiSoftskill(
        id: 'demo-$npm-2',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodiTampil,
        kegiatanId: 'demo-m5',
        kategori: SoftskillKategori.organisasi,
        namaKegiatan: 'Pengurus Himpunan Mahasiswa',
        poinDiajukan: 15,
        poinFinal: 15,
        status: SoftskillStatus.disetujui,
        semester: 5,
        tahunAkademik: '2025/2026',
        tanggalKegiatan: sekarang.subtract(const Duration(days: 80)),
        buktiNama: 'sk-hima.pdf',
        catatanVerifikator: 'SK pengurus sah.',
        verifikatorNama: 'Dr. Ahmad Syarif',
        createdAt: sekarang.subtract(const Duration(days: 78)),
        updatedAt: sekarang.subtract(const Duration(days: 75)),
      ),
      TransaksiSoftskill(
        id: 'demo-$npm-3',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodiTampil,
        kegiatanId: 'demo-m11',
        kategori: SoftskillKategori.tasawuf,
        namaKegiatan: 'Retreat Spiritual',
        poinDiajukan: 10,
        poinFinal: 10,
        status: SoftskillStatus.disetujui,
        semester: 4,
        tahunAkademik: '2025/2026',
        tanggalKegiatan: sekarang.subtract(const Duration(days: 120)),
        buktiNama: 'sertifikat-retreat.pdf',
        verifikatorNama: 'Ust. Hasan Basri',
        createdAt: sekarang.subtract(const Duration(days: 118)),
        updatedAt: sekarang.subtract(const Duration(days: 115)),
      ),
      TransaksiSoftskill(
        id: 'demo-$npm-4',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodiTampil,
        kegiatanId: 'demo-m9',
        kategori: SoftskillKategori.tasawuf,
        namaKegiatan: 'Pelatihan Tasawuf Angkatan',
        poinDiajukan: 20,
        status: SoftskillStatus.menunggu,
        semester: 5,
        tahunAkademik: '2026/2027',
        tanggalKegiatan: sekarang.subtract(const Duration(days: 6)),
        buktiNama: 'sertifikat-pelatihan-tasawuf.pdf',
        catatanMahasiswa: 'Kegiatan wajib angkatan.',
        createdAt: sekarang.subtract(const Duration(days: 5)),
        updatedAt: sekarang.subtract(const Duration(days: 5)),
      ),
      TransaksiSoftskill(
        id: 'demo-$npm-5',
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodiTampil,
        kegiatanId: 'demo-m6',
        kategori: SoftskillKategori.organisasi,
        namaKegiatan: 'Panitia Kegiatan Kampus',
        poinDiajukan: 8,
        status: SoftskillStatus.ditolak,
        semester: 5,
        tahunAkademik: '2025/2026',
        tanggalKegiatan: sekarang.subtract(const Duration(days: 60)),
        buktiNama: 'surat-tugas-panitia.pdf',
        catatanVerifikator:
            'Surat tugas tidak mencantumkan nama mahasiswa. Mohon ajukan dengan bukti yang benar.',
        verifikatorNama: 'Dr. Ahmad Syarif',
        createdAt: sekarang.subtract(const Duration(days: 58)),
        updatedAt: sekarang.subtract(const Duration(days: 55)),
      ),
    ]);

    await _tulisDemo(prefs, semua);
    await prefs.setBool(kunci, true);
  }

  Future<void> _pastikanSeedFiksi(SharedPreferences prefs) async {
    if (prefs.getBool(_kunciSeedFiksi) ?? false) return;

    final semua = await _bacaDemo(prefs);
    final sekarang = DateTime.now();

    TransaksiSoftskill buat({
      required String id,
      required String npm,
      required String nama,
      required String prodi,
      required int semester,
      required MasterKegiatan kegiatan,
      required SoftskillStatus status,
      int? poinFinal,
      String? catatanVerifikator,
      String? verifikator,
      int hariLalu = 10,
    }) {
      return TransaksiSoftskill(
        id: id,
        mahasiswaNpm: npm,
        mahasiswaNama: nama,
        prodi: prodi,
        kegiatanId: kegiatan.id,
        kategori: kegiatan.kategori,
        namaKegiatan: kegiatan.nama,
        poinDiajukan: kegiatan.poin,
        poinFinal: poinFinal,
        status: status,
        semester: semester,
        tahunAkademik: '2026/2027',
        tanggalKegiatan: sekarang.subtract(Duration(days: hariLalu + 3)),
        buktiNama: 'bukti-${kegiatan.id}.pdf',
        catatanMahasiswa: status == SoftskillStatus.menunggu
            ? 'Mohon diverifikasi, terima kasih.'
            : null,
        catatanVerifikator: catatanVerifikator,
        verifikatorNama: verifikator,
        createdAt: sekarang.subtract(Duration(days: hariLalu)),
        updatedAt: sekarang.subtract(Duration(days: hariLalu)),
      );
    }

    MasterKegiatan cari(String id) => _demoMaster.firstWhere((k) => k.id == id);

    semua.addAll([
      // Ahmad Fauzi — pengajuan yang menunggu.
      buat(
        id: 'demo-fiksi-a1',
        npm: '20230012',
        nama: 'Ahmad Fauzi',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m2'),
        status: SoftskillStatus.disetujui,
        poinFinal: 8,
        catatanVerifikator: 'Sertifikat sah.',
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 50,
      ),
      buat(
        id: 'demo-fiksi-a2',
        npm: '20230012',
        nama: 'Ahmad Fauzi',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m6'),
        status: SoftskillStatus.disetujui,
        poinFinal: 8,
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 45,
      ),
      buat(
        id: 'demo-fiksi-a3',
        npm: '20230012',
        nama: 'Ahmad Fauzi',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m10'),
        status: SoftskillStatus.disetujui,
        poinFinal: 5,
        verifikator: 'Ust. Hasan Basri',
        hariLalu: 40,
      ),
      buat(
        id: 'demo-fiksi-a4',
        npm: '20230012',
        nama: 'Ahmad Fauzi',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m1'),
        status: SoftskillStatus.menunggu,
        hariLalu: 2,
      ),

      // Siti Aminah — pengajuan Tasawuf 20 poin.
      buat(
        id: 'demo-fiksi-s1',
        npm: '20230045',
        nama: 'Siti Aminah',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m1'),
        status: SoftskillStatus.disetujui,
        poinFinal: 10,
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 60,
      ),
      buat(
        id: 'demo-fiksi-s2',
        npm: '20230045',
        nama: 'Siti Aminah',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m5'),
        status: SoftskillStatus.disetujui,
        poinFinal: 15,
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 55,
      ),
      buat(
        id: 'demo-fiksi-s3',
        npm: '20230045',
        nama: 'Siti Aminah',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m10'),
        status: SoftskillStatus.disetujui,
        poinFinal: 5,
        verifikator: 'Ust. Hasan Basri',
        hariLalu: 35,
      ),
      buat(
        id: 'demo-fiksi-s4',
        npm: '20230045',
        nama: 'Siti Aminah',
        prodi: kJudulKp,
        semester: 6,
        kegiatan: cari('demo-m9'),
        status: SoftskillStatus.menunggu,
        hariLalu: 1,
      ),

      // Rizky Pratama — mahasiswa S1, pengajuan Organisasi.
      buat(
        id: 'demo-fiksi-r1',
        npm: '20220078',
        nama: 'Rizky Pratama',
        prodi: kJudulS1,
        semester: 7,
        kegiatan: cari('demo-m1'),
        status: SoftskillStatus.disetujui,
        poinFinal: 10,
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 70,
      ),
      buat(
        id: 'demo-fiksi-r2',
        npm: '20220078',
        nama: 'Rizky Pratama',
        prodi: kJudulS1,
        semester: 7,
        kegiatan: cari('demo-m6'),
        status: SoftskillStatus.disetujui,
        poinFinal: 8,
        verifikator: 'Dr. Ahmad Syarif',
        hariLalu: 65,
      ),
      buat(
        id: 'demo-fiksi-r3',
        npm: '20220078',
        nama: 'Rizky Pratama',
        prodi: kJudulS1,
        semester: 7,
        kegiatan: cari('demo-m11'),
        status: SoftskillStatus.disetujui,
        poinFinal: 10,
        verifikator: 'Ust. Hasan Basri',
        hariLalu: 60,
      ),
      buat(
        id: 'demo-fiksi-r4',
        npm: '20220078',
        nama: 'Rizky Pratama',
        prodi: kJudulS1,
        semester: 7,
        kegiatan: cari('demo-m5'),
        status: SoftskillStatus.menunggu,
        hariLalu: 3,
      ),
    ]);

    await _tulisDemo(prefs, semua);
    await prefs.setBool(_kunciSeedFiksi, true);
  }

  Future<List<TransaksiSoftskill>> _bacaDemo(SharedPreferences prefs) async {
    final mentah = prefs.getString(_kunciDemo);
    if (mentah == null || mentah.trim().isEmpty) {
      return <TransaksiSoftskill>[];
    }
    try {
      final data = jsonDecode(mentah);
      final daftar = data is List
          ? data
          : (data is Map && data['transaksi'] is List
              ? data['transaksi'] as List
              : const []);
      return daftar
          .map(TransaksiSoftskill.dariJson)
          .whereType<TransaksiSoftskill>()
          .toList();
    } catch (e) {
      debugPrint('⚠️ Data demo softskill rusak, dimulai dari kosong: $e');
      return <TransaksiSoftskill>[];
    }
  }

  Future<void> _tulisDemo(
    SharedPreferences prefs,
    List<TransaksiSoftskill> daftar,
  ) async {
    await prefs.setString(
      _kunciDemo,
      jsonEncode({
        'transaksi': daftar.map((t) => t.toJson()).toList(),
      }),
    );
  }

  void _sisipkanLokal(TransaksiSoftskill transaksi) {
    _gantiDi(_riwayat, transaksi);
    _gantiDi(_antrian, transaksi);
    _riwayat.sort(_urutTerbaru);
    _antrian.sort(_urutTerbaru);
  }

  void _gantiLokal(TransaksiSoftskill transaksi) {
    _sisipkanLokal(transaksi);
  }

  void _gantiDi(List<TransaksiSoftskill> daftar, TransaksiSoftskill transaksi) {
    final i = daftar.indexWhere((t) => t.id == transaksi.id);
    if (i >= 0) {
      daftar[i] = transaksi;
    } else {
      daftar.add(transaksi);
    }
  }

  // ==========================================================================
  // BANTUAN
  // ==========================================================================

  String? _validasiPengajuan({
    required MasterKegiatan kegiatan,
    required DateTime tanggalKegiatan,
    Uint8List? buktiBytes,
    String? buktiNama,
    bool punyaBuktiLama = false,
  }) {
    if (!kegiatan.aktif) return 'Kegiatan ini sudah tidak aktif.';
    final hariIni = DateTime.now();
    final batas = DateTime(hariIni.year, hariIni.month, hariIni.day);
    final tanggal = DateTime(
      tanggalKegiatan.year,
      tanggalKegiatan.month,
      tanggalKegiatan.day,
    );
    if (tanggal.isAfter(batas)) {
      return 'Tanggal kegiatan tidak boleh di masa depan.';
    }
    if (buktiBytes != null && buktiBytes.length > batasBuktiBytes) {
      return 'Ukuran bukti melebihi 4 MB.';
    }
    final adaBukti = buktiBytes != null ||
        (buktiNama ?? '').trim().isNotEmpty ||
        punyaBuktiLama;
    if (kegiatan.wajibBukti && !adaBukti) {
      return 'Bukti kegiatan wajib dilampirkan.';
    }
    return null;
  }

  String _pesanVerifikasi(SoftskillStatus aksi, TransaksiSoftskill t) {
    return switch (aksi) {
      SoftskillStatus.disetujui =>
        'Pengajuan ${t.mahasiswaNama} disetujui (+${t.poinDihitung} poin).',
      SoftskillStatus.revisi =>
        'Pengajuan ${t.mahasiswaNama} dikembalikan untuk diperbaiki.',
      SoftskillStatus.ditolak => 'Pengajuan ${t.mahasiswaNama} ditolak.',
      SoftskillStatus.menunggu => 'Status pengajuan diperbarui.',
    };
  }

  String? _namaBukti(String? nama, Uint8List? bytes) {
    final bersih = (nama ?? '').trim();
    if (bersih.isNotEmpty) return bersih;
    if (bytes != null) return 'bukti.jpg';
    return null;
  }

  String? _rapikan(String? teks) {
    final bersih = (teks ?? '').trim();
    return bersih.isEmpty ? null : bersih;
  }

  String _pesanRingkas(Object e) {
    if (e is SoftskillException) return e.pesan;
    final teks = e.toString();
    return teks.startsWith('Exception: ') ? teks.substring(11) : teks;
  }

  static int _urutTerbaru(TransaksiSoftskill a, TransaksiSoftskill b) {
    final aWaktu = a.createdAt ?? a.tanggalKegiatan ?? DateTime(1970);
    final bWaktu = b.createdAt ?? b.tanggalKegiatan ?? DateTime(1970);
    return bWaktu.compareTo(aWaktu);
  }
}
