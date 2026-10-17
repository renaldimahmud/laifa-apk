// Pengurai berkas CSV anggota — murni, tanpa Flutter, supaya bisa dikunci unit
// test (lihat test/member_csv_test.dart).
//
// Yang diuji di sini BUKAN "berkas yang rapi bisa dibaca", melainkan
// berkas-berkas yang keluar dari Excel sehari-hari dan GAGAL dengan cara yang
// tidak memunculkan galat apa pun:
//
// 1. Excel berbahasa Indonesia memisahkan kolom dengan `;`, bukan `,`, dan
//    sering menulis baris `sep=;` di baris pertama.
// 2. Excel menyimpan "CSV" sebagai Windows-1252, bukan UTF-8. Salah decode
//    tidak menggagalkan apa pun — nama orang hanya berubah diam-diam.
// 3. Excel mengubah User ID panjang menjadi notasi ilmiah (2,10101E+06) dan
//    memakan angka nol di depan. Kalau lolos, yang dibuat adalah anggota
//    dengan User ID yang salah, dan tidak ada satu pun galat yang muncul.
// 4. BOM UTF-16 dari "Unicode Text" akan terbaca sebagai teks ber-NUL tanpa
//    satu pun pengecualian, sehingga judul kolom tidak dikenali dan seluruh
//    berkas tampak kosong.
//
// Semua bentuk itu diurus DI SINI, bukan di layar, supaya layarnya cukup
// menampilkan hasilnya.

import 'dart:convert';

import 'chat_semester.dart' show angkatanDariNim, prodiDariNim;
import 'prodi_rules.dart';

/// Judul kolom contoh. Dipakai tombol "Salin contoh judul" di layar impor,
/// supaya admin tahu bentuk berkas yang benar sebelum memilih berkas.
const String kContohJudulCsv = 'npm,nama,prodi,status,angkatan,tahun_lulus';

/// Satu baris data yang sudah dibaca.
class BarisAnggotaCsv {
  /// Nomor baris di dalam BERKAS (baris judul = 1). Dipakai untuk menunjukkan
  /// ke admin baris mana yang harus diperbaiki — bukan nomor urut data,
  /// sebab berkasnya akan dibuka di Excel yang memakai nomor baris sungguhan.
  final int nomorBaris;

  final String npm;
  final String nama;
  final String prodi;
  final String status;
  final String? angkatan;
  final String? tahunLulus;
  final bool alumni;

  /// Hal-hal yang membuat baris ini TIDAK boleh dikirim ke server.
  final List<String> masalah;

  /// Hal-hal yang perlu diketahui admin, tetapi tidak menghalangi impor.
  final List<String> catatan;

  const BarisAnggotaCsv({
    required this.nomorBaris,
    required this.npm,
    required this.nama,
    required this.prodi,
    required this.status,
    this.angkatan,
    this.tahunLulus,
    this.alumni = false,
    this.masalah = const <String>[],
    this.catatan = const <String>[],
  });

  bool get siap => masalah.isEmpty;

  /// Bentuk yang dikirim ke `admin_import_members` (jsonb).
  ///
  /// Kunci-kuncinya ditulis di SATU tempat ini saja, supaya tidak ada
  /// kesempatan layar dan fungsi SQL berbeda pendapat soal namanya.
  Map<String, dynamic> untukRpc() => <String, dynamic>{
        'npm': npm,
        'nama': nama,
        'prodi': prodi,
        'status': status,
        'alumni': alumni,
        'angkatan': angkatan,
        'tahun_lulus': tahunLulus,
      };
}

/// Hasil penguraian satu berkas.
class HasilCsvAnggota {
  final List<BarisAnggotaCsv> baris;

  /// Masalah tingkat BERKAS (bukan per baris). Selama daftar ini tidak kosong,
  /// tidak ada baris yang boleh dikirim: yang salah adalah berkasnya.
  final List<String> masalahBerkas;

  /// Judul kolom yang dikenali, untuk ditampilkan di pratinjau.
  final List<String> kolomDikenali;

  /// Judul kolom yang tidak dikenal — ditampilkan, bukan disembunyikan, supaya
  /// admin tahu ada kolom yang isinya tidak terpakai.
  final List<String> kolomDiabaikan;

  /// Catatan tingkat berkas: perlu diketahui, tetapi TIDAK menghalangi impor.
  /// Berbeda dari [masalahBerkas] yang membuat seluruh berkas tidak boleh
  /// dikirim.
  final List<String> catatanBerkas;

  const HasilCsvAnggota({
    this.baris = const <BarisAnggotaCsv>[],
    this.masalahBerkas = const <String>[],
    this.kolomDikenali = const <String>[],
    this.kolomDiabaikan = const <String>[],
    this.catatanBerkas = const <String>[],
  });

  /// true bila berkasnya sendiri sudah cukup untuk dikirim ke server.
  bool get bisaDilanjutkan => masalahBerkas.isEmpty && siap.isNotEmpty;

  List<BarisAnggotaCsv> get siap =>
      baris.where((b) => b.siap).toList(growable: false);

  List<BarisAnggotaCsv> get bermasalah =>
      baris.where((b) => !b.siap).toList(growable: false);
}

// ===========================================================================
// Pembacaan berkas
// ===========================================================================

/// Mengurai ISI berkas (byte), lengkap dengan urusan encoding.
///
/// Dipisahkan dari [uraiTeksCsvAnggota] supaya penanganan encoding — bagian
/// yang paling gampang salah dan paling sulit terlihat salahnya — bisa diuji
/// tanpa menyentuh pemilih berkas.
HasilCsvAnggota uraiBerkasCsvAnggota(List<int> bytes) {
  if (bytes.length >= 2) {
    final b0 = bytes[0];
    final b1 = bytes[1];
    // BOM UTF-16. Tanpa pemeriksaan ini, isinya terbaca sebagai teks ber-NUL:
    // judul kolomnya tidak dikenali, dan yang terlihat hanya "tidak ada kolom
    // User ID" — pesan yang menyesatkan untuk berkas yang sebenarnya baik-baik
    // saja. Lebih jujur menolaknya sambil menyebut sebabnya.
    if ((b0 == 0xFF && b1 == 0xFE) || (b0 == 0xFE && b1 == 0xFF)) {
      return const HasilCsvAnggota(masalahBerkas: <String>[
        'Berkas ini tersimpan sebagai UTF-16 ("Unicode Text" di Excel). '
            'Simpan ulang sebagai "CSV (Comma delimited)" atau "CSV UTF-8", '
            'lalu pilih berkasnya lagi.',
      ]);
    }
  }

  String teks;
  try {
    teks = utf8.decode(bytes);
  } on FormatException {
    // Excel di Windows menyimpan CSV sebagai Windows-1252. latin1 tidak pernah
    // melempar dan memetakan 1:1 ke byte, jadi huruf beraksen tetap utuh —
    // berbeda dari utf8.decode(allowMalformed: true) yang diam-diam
    // menggantinya dengan tanda tanya pengganti.
    teks = latin1.decode(bytes);
  }
  return uraiTeksCsvAnggota(teks);
}

/// Mengurai isi berkas CSV yang sudah berbentuk teks.
HasilCsvAnggota uraiTeksCsvAnggota(String teksMentah) {
  var teks = teksMentah;
  if (teks.startsWith('﻿')) teks = teks.substring(1);
  if (teks.trim().isEmpty) {
    return const HasilCsvAnggota(
      masalahBerkas: <String>['Berkasnya kosong.'],
    );
  }

  // Baris `sep=;` khas Excel: ia memberitahu pemisah apa yang dipakai. Bila
  // tidak dibuang lebih dulu, ia ikut dianggap baris judul — dan tebakannya
  // jatuh ke pemisah yang salah, sehingga seluruh berkas terbaca sebagai satu
  // kolom raksasa.
  var geserBaris = 0;
  String pemisah;
  final sep = RegExp(r'^sep=(.)[^\S\r\n]*\r?\n', caseSensitive: false)
      .firstMatch(teks);
  if (sep != null) {
    pemisah = sep.group(1)!;
    teks = teks.substring(sep.end);
    geserBaris = 1;
  } else {
    pemisah = _tebakPemisah(_barisPertama(teks));
  }

  final rekaman = _pecahRekaman(teks, pemisah)
      .where((r) => r.field.any((f) => f.trim().isNotEmpty))
      .toList(growable: false);

  if (rekaman.isEmpty) {
    return const HasilCsvAnggota(
      masalahBerkas: <String>['Berkasnya kosong.'],
    );
  }

  // --- Judul kolom ---------------------------------------------------------
  final judul = rekaman.first.field;
  final kolom = <String, int>{};
  final dikenali = <String>[];
  final diabaikan = <String>[];
  var adaRole = false;

  for (var i = 0; i < judul.length; i++) {
    final asli = judul[i].trim();
    if (asli.isEmpty) continue;
    final kunci = _kunciKolom(asli);
    final bidang = _namaBidang[kunci] ?? (_judulPeran.contains(kunci) ? 'role' : null);

    if (bidang == null) {
      diabaikan.add(asli);
      continue;
    }
    if (bidang == 'role') {
      // Peran sengaja tidak bisa diisi dari berkas: jalur ini selalu membuat
      // anggota biasa. Disebutkan sekali di pratinjau, bukan diabaikan diam-diam.
      adaRole = true;
      continue;
    }
    kolom[bidang] = i;
    dikenali.add(asli);
  }

  if (!kolom.containsKey('npm')) {
    return HasilCsvAnggota(
      masalahBerkas: <String>[
        'Kolom User ID tidak ditemukan. Judul kolom yang dikenali: '
            '${dikenali.join(', ')}. Contoh judul yang benar: $kContohJudulCsv',
      ],
      kolomDiabaikan: diabaikan,
    );
  }
  if (!kolom.containsKey('nama')) {
    return HasilCsvAnggota(
      masalahBerkas: <String>[
        'Kolom Nama tidak ditemukan. Contoh judul yang benar: $kContohJudulCsv',
      ],
      kolomDikenali: dikenali,
      kolomDiabaikan: diabaikan,
    );
  }

  // --- Baris data ----------------------------------------------------------
  final baris = <BarisAnggotaCsv>[];
  final barisPertamaNpm = <String, int>{};

  for (var i = 1; i < rekaman.length; i++) {
    final r = rekaman[i];
    final nomor = r.baris + geserBaris;

    String ambil(String bidang) {
      final idx = kolom[bidang];
      if (idx == null || idx >= r.field.length) return '';
      return r.field[idx].trim();
    }

    var npm = _bersihkanNpm(ambil('npm'));
    final nama = ambil('nama');
    final masalah = <String>[];
    final catatan = <String>[];

    if (npm.isEmpty) {
      masalah.add('User ID kosong');
    } else if (_polaNotasiIlmiah.hasMatch(npm)) {
      masalah.add(
        'User ID "$npm" berubah jadi notasi ilmiah — format kolomnya sebagai '
        'Teks di Excel, lalu simpan ulang berkasnya',
      );
    }

    if (nama.isEmpty) masalah.add('Nama kosong');

    if (npm.isNotEmpty) {
      final sebelumnya = barisPertamaNpm[npm];
      if (sebelumnya != null) {
        masalah.add('User ID $npm muncul dua kali (sudah ada di baris $sebelumnya)');
      } else {
        barisPertamaNpm[npm] = nomor;
      }
    }

    // --- Prodi: dari berkas, kalau kosong ditebak dari bentuk User ID.
    var prodi = ambil('prodi');
    if (prodi.isEmpty) {
      final tebakan = npm.isEmpty ? null : prodiDariNim(npm);
      if (tebakan != null) {
        prodi = tebakan;
        catatan.add('Program studi ditebak dari User ID: $tebakan');
      } else {
        prodi = kProdiUmum;
        catatan.add('Program studi kosong dan tidak bisa ditebak — diisi "$kProdiUmum"');
      }
    } else {
      final kanon = prodiTersimpan(prodi);
      if (kanon != prodi) catatan.add('Program studi "$prodi" diseragamkan jadi "$kanon"');
      prodi = kanon;
    }

    // --- Angkatan: sama, dari bentuk User ID bila kosong.
    var angkatan = ambil('angkatan');
    if (angkatan.isEmpty && npm.isNotEmpty) {
      final dariNim = angkatanDariNim(npm);
      if (dariNim != null) {
        angkatan = dariNim.toString();
        catatan.add('Angkatan ditebak dari User ID: $angkatan');
      }
    }
    if (angkatan.isNotEmpty && !_polaTahun.hasMatch(angkatan)) {
      catatan.add('Angkatan "$angkatan" bukan empat angka — disimpan apa adanya');
    }

    // --- Status.
    final statusMentah = ambil('status');
    final status = _statusKanoni(statusMentah);
    if (status == null) {
      catatan.add('Status "$statusMentah" tidak dikenal — disimpan apa adanya');
    } else if (statusMentah.isNotEmpty && status != statusMentah) {
      catatan.add('Status "$statusMentah" diseragamkan jadi "$status"');
    }

    // --- Kelulusan.
    //
    // Kolom "Lulus" sering diisi tahun, sering juga diisi kata ("sudah",
    // "lulus"). Angka empat digit = tahun lulus; kata = penanda alumni saja.
    // Keduanya sama-sama berarti orang ini alumni, dan itu sejalan dengan
    // aturan yang sudah ada: tahun lulus hanya diisi bila penanda alumni
    // menyala (lihat AdminService.updateMemberAlumni).
    var alumni = _benar(ambil('alumni'));
    var tahunLulus = ambil('tahun_lulus');
    if (tahunLulus.isNotEmpty && !_polaTahun.hasMatch(tahunLulus)) {
      if (_benar(tahunLulus)) {
        alumni = true;
        tahunLulus = '';
      } else {
        catatan.add('Tahun lulus "$tahunLulus" bukan empat angka — disimpan apa adanya');
      }
    }
    if (tahunLulus.isNotEmpty) alumni = true;

    if (npm.isNotEmpty && !_polaNimMahasiswa.hasMatch(npm)) {
      catatan.add(
        'Bukan bentuk NIM mahasiswa — tetap dibuat sebagai Mahasiswa; '
        'ubah peran (role) di database setelah impor',
      );
    }

    baris.add(BarisAnggotaCsv(
      nomorBaris: nomor,
      npm: npm,
      nama: nama,
      prodi: prodi,
      status: status ?? statusMentah,
      angkatan: angkatan.isEmpty ? null : angkatan,
      tahunLulus: tahunLulus.isEmpty ? null : tahunLulus,
      alumni: alumni,
      masalah: masalah,
      catatan: catatan,
    ));
  }

  final masalahBerkas = <String>[];
  final catatanBerkas = <String>[];
  if (adaRole) {
    catatanBerkas.add(
      'Kolom "Role"/"Peran" diabaikan: anggota yang dibuat dari berkas selalu '
      'berperan Mahasiswa. Peran dosen/staf diubah di database.',
    );
  }

  // Berkas yang seluruh barisnya bermasalah tetap dilaporkan sebagai berkas
  // bermasalah, supaya layar tidak menampilkan "0 siap" tanpa penjelasan.
  if (baris.isEmpty) {
    masalahBerkas.add('Tidak ada baris data di berkas ini.');
  }

  return HasilCsvAnggota(
    baris: baris,
    masalahBerkas: masalahBerkas,
    kolomDikenali: dikenali,
    kolomDiabaikan: diabaikan,
    catatanBerkas: catatanBerkas,
  );
}

// ===========================================================================
// Bagian dalam
// ===========================================================================

final RegExp _polaNotasiIlmiah = RegExp(r'^\d+([.,]\d+)?[eE][+-]?\d+$');
final RegExp _polaTahun = RegExp(r'^\d{4}$');
final RegExp _polaNimMahasiswa = RegExp(r'^\d{7}$');

/// Menyeragamkan judul kolom: huruf kecil, tanpa spasi/tanda baca.
String _kunciKolom(String judul) =>
    judul.trim().toLowerCase().replaceAll(RegExp(r'[\s_\-./()\[\]]+'), '');

/// Judul kolom yang dikenal, dan bidangnya di dalam [BarisAnggotaCsv].
///
/// Ditulis panjang-panjang dengan sengaja: inilah satu-satunya tempat yang
/// menentukan apakah sebuah berkas "dikenali". Judul yang tidak ada di sini
/// dilaporkan sebagai kolom yang diabaikan, bukan diam-diam dibuang.
const Map<String, String> _namaBidang = <String, String>{
  'npm': 'npm',
  'nim': 'npm',
  'nimnpm': 'npm',
  'userid': 'npm',
  'iduser': 'npm',
  'user': 'npm',
  'nomorinduk': 'npm',
  'noinduk': 'npm',
  'nomorindukmahasiswa': 'npm',
  'nama': 'nama',
  'namalengkap': 'nama',
  'name': 'nama',
  'fullname': 'nama',
  'namaanggota': 'nama',
  'prodi': 'prodi',
  'jurusan': 'prodi',
  'programstudi': 'prodi',
  'ps': 'prodi',
  'status': 'status',
  'statusakun': 'status',
  'angkatan': 'angkatan',
  'tahunmasuk': 'angkatan',
  'tahunangkatan': 'angkatan',
  'tahunlulus': 'tahun_lulus',
  'lulus': 'tahun_lulus',
  'tahunlulusan': 'tahun_lulus',
  'alumni': 'alumni',
  'alumnus': 'alumni',
  'statusalumni': 'alumni',
};

/// Judul kolom yang berarti peran. Dikenali HANYA untuk diberitahukan bahwa
/// isinya diabaikan — bukan untuk dipakai.
const Set<String> _judulPeran = <String>{'role', 'peran', 'jabatan'};

/// Membuang `'` yang ditambahkan Excel di depan teks ("'2101001").
///
/// Excel menandai kolom yang dipaksa berformat Teks dengan petik di depan, dan
/// petik itu ikut tersimpan ke dalam CSV.
String _bersihkanNpm(String mentah) {
  var teks = mentah.trim();
  if (teks.startsWith("'")) teks = teks.substring(1).trim();
  return teks;
}

/// Menyeragamkan status. null berarti nilainya tidak dikenal.
String? _statusKanoni(String mentah) {
  final teks = mentah.trim().toLowerCase();
  if (teks.isEmpty) return 'Aktif';
  if (teks == 'aktif' || teks == 'active' || teks == 'ya' || teks == 'yes' ||
      teks == '1' || teks == 'true') {
    return 'Aktif';
  }
  if (teks == 'nonaktif' || teks == 'tidakaktif' || teks == 'tidak aktif' ||
      teks == 'inactive' || teks == 'tidak' || teks == 'no' || teks == '0' ||
      teks == 'false' || teks == 'suspend' || teks == 'ditangguhkan') {
    return 'Nonaktif';
  }
  return null;
}

/// Tafsir nilai "ya/tidak" dari berbagai tulisan yang lazim.
bool _benar(String mentah) {
  switch (mentah.trim().toLowerCase()) {
    case 'ya':
    case 'y':
    case 'yes':
    case 'true':
    case '1':
    case 'alumni':
    case 'alumnus':
    case 'lulus':
    case 'sudah':
      return true;
    default:
      return false;
  }
}

/// Baris pertama berkas — cukup untuk menebak pemisah.
String _barisPertama(String teks) {
  final akhir = teks.indexOf('\n');
  return akhir < 0 ? teks : teks.substring(0, akhir);
}

/// Menebak pemisah dari baris judul.
///
/// Menghitung di LUAR tanda petik: nama seperti "Manajemen, S1" tidak boleh
/// membuat berkas ber-pemisah `;` ditebak sebagai ber-pemisah `,`.
String _tebakPemisah(String baris) {
  final kandidat = <String>[',', ';', '\t'];
  var terpilih = ',';
  var terbanyak = 0;
  for (final k in kandidat) {
    final jumlah = _hitungDiLuarKutip(baris, k);
    if (jumlah > terbanyak) {
      terbanyak = jumlah;
      terpilih = k;
    }
  }
  return terpilih;
}

int _hitungDiLuarKutip(String teks, String karakter) {
  var jumlah = 0;
  var dalamKutip = false;
  for (var i = 0; i < teks.length; i++) {
    final c = teks[i];
    if (c == '"') {
      dalamKutip = !dalamKutip;
    } else if (c == karakter && !dalamKutip) {
      jumlah++;
    }
  }
  return jumlah;
}

class _Rekaman {
  final List<String> field;
  final int baris;
  const _Rekaman(this.field, this.baris);
}

/// Pemecah CSV (RFC 4180) yang juga melaporkan nomor baris tiap rekaman.
///
/// Nomor barisnya penting: satu bidang boleh memuat baris baru di dalam tanda
/// petik, sehingga "data ke-3" dan "baris ke-3" bukan hal yang sama, dan yang
/// dibuka admin di Excel adalah yang kedua.
List<_Rekaman> _pecahRekaman(String teks, String pemisah) {
  final rekaman = <_Rekaman>[];
  final field = StringBuffer();
  var baris = <String>[];
  var dalamKutip = false;
  var barisKe = 1;
  var barisRekaman = 1;

  void tutupField() {
    baris.add(field.toString());
    field.clear();
  }

  void tutupRekaman() {
    tutupField();
    rekaman.add(_Rekaman(baris, barisRekaman));
    baris = <String>[];
  }

  for (var i = 0; i < teks.length; i++) {
    final c = teks[i];
    if (dalamKutip) {
      if (c == '"') {
        if (i + 1 < teks.length && teks[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          dalamKutip = false;
        }
      } else {
        if (c == '\n') barisKe++;
        field.write(c);
      }
      continue;
    }

    if (c == '"') {
      // Petik hanya pembuka bila ia mengawali sebuah bidang; di tengah teks ia
      // dianggap huruf biasa (mis. nama O'Brien yang tidak dikutip).
      if (field.isEmpty) {
        dalamKutip = true;
      } else {
        field.write(c);
      }
    } else if (c == pemisah) {
      tutupField();
    } else if (c == '\n') {
      barisKe++;
      tutupRekaman();
      barisRekaman = barisKe;
    } else if (c == '\r') {
      // Diabaikan: pasangan CRLF ditutup oleh '\n'. CR tunggal (Mac lama)
      // memang diperlakukan sebagai pemisah bidang, bukan pemisah baris.
    } else {
      field.write(c);
    }
  }

  if (field.isNotEmpty || baris.isNotEmpty) tutupRekaman();
  return rekaman;
}
