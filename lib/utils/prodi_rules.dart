// Aturan penamaan program studi — SATU tempat untuk kelima nilai yang dikenal
// aplikasi.
//
// Ditulis terpisah dari layar maupun dari chat_semester.dart karena nilai
// `prodi` datang dari tiga sumber yang berbeda: isian admin, berkas CSV yang
// diimpor, dan bentuk NIM itu sendiri. Kalau penyeragamannya ditulis ulang di
// masing-masing tempat, seorang anggota bisa mendarat di tab semester yang
// berbeda hanya karena admin menulis "Manajemen s1" alih-alih
// "Manajemen (S1)" — dan tidak ada galat apa pun yang muncul untuk memberi tahu.

const String kJudulS1 = 'Manajemen (S1)';
const String kJudulKp = 'KP (D3)';
const String kJudulS2 = 'Manajemen (S2)';

/// Penanda "bukan mahasiswa". Disimpan apa adanya di kolom `prodi`.
const String kProdiUmum = 'Umum';
const String kProdiKaryawan = 'Karyawan';

/// Semua nilai yang sah untuk kolom `prodi`, urut dari yang paling sering
/// dipakai. Urutan ini juga yang dipakai daftar pilihan di layar admin.
const List<String> kPilihanProdi = <String>[
  kJudulS1,
  kJudulKp,
  kJudulS2,
  kProdiUmum,
  kProdiKaryawan,
];

/// Menyeragamkan nilai `prodi` dari mana pun menjadi salah satu dari tiga
/// program studi yang dikenal, atau null bila bukan salah satunya.
///
/// Dicocokkan setelah tanda baca dan spasi dibuang, serta tanpa membedakan
/// besar-kecil huruf, sebab nilai ini ditulis manusia: "Manajemen (S1)",
/// "manajemen s1", dan "Manajemen S1" semuanya program studi yang sama. Nama
/// yang sama ditulis berbeda di dua tempat membuat anggotanya muncul di tab
/// semester yang berbeda — dan tidak ada galat apa pun yang memberi tahu.
///
/// 'umum' dan 'karyawan' sengaja mengembalikan null: keduanya penanda "bukan
/// mahasiswa", bukan program studi — pemanggil yang memutuskan artinya (lihat
/// [prodiNonMahasiswa]).
String? prodiKanoni(String prodi) {
  switch (_kunci(prodi)) {
    case 'manajemens1':
    case 's1':
      return kJudulS1;
    case 'kpd3':
    case 'kp':
    case 'd3':
      return kJudulKp;
    case 'manajemens2':
    case 's2':
      return kJudulS2;
  }
  return null;
}

/// Bentuk pembanding: huruf kecil, tanpa spasi maupun tanda baca.
String _kunci(String teks) =>
    teks.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

/// true bila [prodi] adalah penanda "bukan mahasiswa" (`Umum`/`Karyawan`).
bool prodiNonMahasiswa(String prodi) {
  final teks = prodi.trim().toLowerCase();
  return teks == 'umum' || teks == 'karyawan';
}

/// Nilai `prodi` yang layak DISIMPAN, dari teks bebas apa pun.
///
/// Berbeda dari [prodiKanoni], fungsi ini tidak pernah mengembalikan null:
/// nilai yang belum dikenal dikembalikan apa adanya setelah dirapikan, supaya
/// tulisan admin tidak hilang diam-diam hanya karena belum ada di daftar.
/// Yang kosong menjadi [kProdiUmum] — sama dengan yang dilakukan pendaftaran
/// akun di `auth_service.dart`.
String prodiTersimpan(String prodi) {
  final bersih = prodi.trim();
  if (bersih.isEmpty) return kProdiUmum;
  if (prodiNonMahasiswa(bersih)) {
    return bersih.toLowerCase() == 'umum' ? kProdiUmum : kProdiKaryawan;
  }
  return prodiKanoni(bersih) ?? bersih;
}
