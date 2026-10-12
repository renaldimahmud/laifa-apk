// Aturan pengelompokan daftar kontak obrolan menurut semester dan program studi
// — murni, tanpa Flutter, supaya bisa dikunci unit test
// (lihat test/chat_semester_test.dart).
//
// Dipisahkan dari layarnya karena hitungan yang salah di sini tidak muncul
// sebagai galat: yang terlihat hanya orang yang mendarat di tab yang keliru,
// dan itu tidak ada yang menyadarinya sampai ada yang mencarinya lama.
//
// Dua sumber dipakai, dan urutannya penting:
//   * `members.prodi` — otoritatif, tapi baru terbaca setelah cache prodi
//     termuat, dan hanya ada untuk orang yang masih terdaftar;
//   * bentuk NIM itu sendiri — selalu tersedia. NIM mahasiswa 7 digit berbentuk
//     <2 digit tahun masuk><2 digit kode prodi><3 digit nomor>, dan kode prodi
//     itu sudah diuji cocok 100% dengan kolom `prodi` di database
//     (01 = Manajemen (S1), 02 = KP (D3), 03 = Manajemen (S2)).
//
// Karena itu fungsi di berkas ini dirancang TOTAL: selalu mengembalikan
// kelompok, tidak pernah null dan tidak pernah melempar. Kontak yang prodinya
// belum terbaca tidak boleh hilang dari daftar, dan tidak boleh pula berpindah
// tab di depan mata pemakainya begitu cache-nya tiba.

const String kJudulS1 = 'Manajemen (S1)';
const String kJudulKp = 'KP (D3)';
const String kJudulS2 = 'Manajemen (S2)';
const String kJudulAlumni = 'Alumni';
const String kJudulLainnya = 'Lainnya';
const String kJudulStaf = 'Dosen & Staf';

/// Semester terakhir program sarjana (S1) empat tahun. Di atas ini dianggap
/// alumni.
const int kSemesterAlumniS1 = 8;

/// Semester terakhir program vokasi D3 (KP) tiga tahun.
///
/// SENGAJA berbeda dari S1: D3 hanya enam semester, jadi angkatan yang di S1
/// masih duduk di semester 7 sudah lulus di KP. Menyamakan keduanya membuat
/// "Smt 7" berisi mahasiswa KP yang sebenarnya sudah alumni.
const int kSemesterAlumniKp = 6;

/// Bulan pertama semester ganjil. Indonesia: ganjil Agustus–Januari, genap
/// Februari–Juli.
const int kBulanAwalGanjil = 8;

final RegExp _polaNimMahasiswa = RegExp(r'^\d{7}$');

/// Tahun ajaran yang sedang berjalan pada [saat].
///
/// Dipakai sebagai titik tolak semester supaya nilainya tidak perlu diperbarui
/// tiap tahun: September 2027 angkatan 2026 otomatis membaca "Smt 3".
int tahunAjaran(DateTime saat) =>
    saat.month >= kBulanAwalGanjil ? saat.year : saat.year - 1;

/// Tahun masuk yang terbaca dari NIM, atau null bila [npm] bukan NIM mahasiswa
/// (NIDN dosen 10 digit, dosen lama 4 digit, staf 5 digit, 'admin', 'guest').
int? angkatanDariNim(String npm) {
  final bersih = npm.trim();
  if (!_polaNimMahasiswa.hasMatch(bersih)) return null;
  return 2000 + int.parse(bersih.substring(0, 2));
}

/// Program studi yang terbaca dari kode di NIM, atau null bila bukan salah satu
/// yang dikenal.
String? prodiDariNim(String npm) {
  final bersih = npm.trim();
  if (!_polaNimMahasiswa.hasMatch(bersih)) return null;
  switch (bersih.substring(2, 4)) {
    case '01':
      return kJudulS1;
    case '02':
      return kJudulKp;
    case '03':
      return kJudulS2;
  }
  return null;
}

/// Semester yang sedang ditempuh angkatan [angkatan] pada [saat].
///
/// Bisa bernilai di luar 1..8 (0 atau negatif untuk tahun angkatan di depan
/// tahun berjalan, dan >8 untuk yang sudah lama) — pemanggil yang memutuskan
/// artinya.
int semesterSaat(int angkatan, DateTime saat) {
  final selisih = tahunAjaran(saat) - angkatan;
  return 2 * selisih + (saat.month >= kBulanAwalGanjil ? 1 : 2);
}

/// Satu tab di baris header daftar obrolan.
class TabObrolan {
  /// Kunci tetap tab ini, dipakai sebagai penanda pilihan yang sedang aktif.
  /// Nilainya TIDAK ikut berubah saat daftarnya menyegar sendiri, sehingga
  /// pilihan pemakainya tidak melompat saat ada pesan baru masuk.
  final String kunci;

  /// Teks di dalam pil, mis. 'Smt 3', 'S2', 'Alumni'.
  final String label;

  /// Baris keterangan kecil di bawah baris pil, mis. 'Angkatan 2025'.
  final String keterangan;

  /// Urutan tab dari kiri ke kanan. Tab "Grup" sengaja tidak diwakili di sini —
  /// itu urusan layarnya, dan selalu paling kiri.
  final int urutan;

  const TabObrolan({
    required this.kunci,
    required this.label,
    required this.keterangan,
    required this.urutan,
  });
}

/// Tempat sebuah kontak diletakkan: tab mana, dan sub-judul apa di dalamnya.
class KelompokKontak {
  final TabObrolan tab;

  /// Sub-judul di dalam tab. Diisi HANYA pada tab semester, yang memuat lebih
  /// dari satu program studi sekaligus; tab yang isinya satu kelompok
  /// (S2, Alumni, Dosen & Staf, Grup) tidak perlu memecah dirinya sendiri.
  final String? subJudul;

  /// Urutan sub-judul di dalam satu tab (S1 sebelum KP).
  final int urutanSub;

  /// Keterangan kelas orang ini untuk dipasang di ATAS Namanya.
  ///
  /// Dipakai tab "Terbaru", yang mencampur seluruh kelompok dalam satu daftar
  /// berurut waktu: di sana nama saja tidak menerangkan apa-apa, sebab yang
  /// dicari justru "ini mahasiswa semester berapa, ya?". Di tab per semester
  /// keterangan ini tidak digambar karena pilnya sudah mengatakannya.
  final String keterangan;

  const KelompokKontak({
    required this.tab,
    this.subJudul,
    this.urutanSub = 0,
    this.keterangan = '',
  });
}

const TabObrolan _tabS2 = TabObrolan(
  kunci: 's2',
  label: 'S2',
  keterangan: 'Manajemen (S2) · semua angkatan digabung',
  urutan: 200,
);

const TabObrolan _tabLainnya = TabObrolan(
  kunci: 'lainnya',
  label: kJudulLainnya,
  keterangan: 'NIM-nya belum bisa dibaca sebagai angkatan mana pun',
  urutan: 250,
);

const TabObrolan _tabStaf = TabObrolan(
  kunci: 'dosen-staf',
  label: kJudulStaf,
  keterangan: 'Dosen, staf, dan pengurus',
  urutan: 300,
);

const KelompokKontak _kelompokLainnya =
    KelompokKontak(tab: _tabLainnya, keterangan: kJudulLainnya);
const KelompokKontak _kelompokStaf =
    KelompokKontak(tab: _tabStaf, keterangan: kJudulStaf);

/// Kelompok S2. Angkatannya ikut ditulis di keterangan baris karena S2 memang
/// digabung — tanpa itu, satu daftar S2 dari beberapa angkatan tampak seperti
/// kekeliruan.
KelompokKontak _kelompokS2(int angkatan) => KelompokKontak(
      tab: _tabS2,
      keterangan: '$kJudulS2 · Angkatan $angkatan',
    );

/// Prodi apa adanya dari database dijadikan salah satu judul yang dikenal.
///
/// Dicocokkan tanpa membedakan besar-kecil huruf dan spasi pinggir, sebab nilai
/// ini bisa datang dari isian manual admin.
String? _prodiKanoni(String prodi) {
  switch (prodi.trim().toLowerCase()) {
    case 'manajemen (s1)':
      return kJudulS1;
    case 'kp (d3)':
      return kJudulKp;
    case 'manajemen (s2)':
      return kJudulS2;
  }
  return null;
}

/// Tab Alumni — satu tab untuk SELURUH program studi, sesuai permintaan pemilik
/// aplikasi.
///
/// Keterangannya menyebut kedua batasnya secara terpisah dan itu memang
/// disengaja: S1 lulus setelah delapan semester, KP setelah enam, jadi pada
/// tahun ajaran yang sama angkatan KP masuk alumni lebih dulu. Satu angka saja
/// akan salah untuk salah satu prodi.
TabObrolan _tabAlumni(DateTime saat) {
  final ta = tahunAjaran(saat);
  return TabObrolan(
    kunci: 'alumni',
    label: kJudulAlumni,
    keterangan: 'S1 ${ta - (kSemesterAlumniS1 ~/ 2)} ke bawah · '
        'KP ${ta - (kSemesterAlumniKp ~/ 2)} ke bawah',
    urutan: 400,
  );
}

/// Kelompok tempat sebuah kontak diletakkan.
///
/// [prodi] adalah nilai `members.prodi` bila sudah terbaca; null/'' membuat
/// prodi ditebak dari NIM.
KelompokKontak kelompokKontak({
  required String npm,
  String? prodi,
  required DateTime saat,
}) {
  final bersih = npm.trim();
  final angkatan = angkatanDariNim(bersih);

  // Bukan NIM mahasiswa: tidak ada angkatan yang bisa dibaca darinya.
  if (angkatan == null) return _kelompokStaf;

  final tercatat = (prodi ?? '').trim().toLowerCase();
  // Penanda non-mahasiswa. Diperiksa SEBELUM tebakan NIM: kalau database
  // menyebut 'Umum'/'Karyawan', baris ini memang bukan mahasiswa walau NIM-nya
  // berbentuk NIM.
  if (tercatat == 'umum' || tercatat == 'karyawan') return _kelompokStaf;

  final prodiKanon = _prodiKanoni(tercatat) ?? prodiDariNim(bersih);
  // Mahasiswa yang prodinya tak terbaca dari mana pun. Ditaruh di tab
  // tersendiri, bukan ditumpangkan ke "Dosen & Staf" — di sana ia akan terbaca
  // sebagai salah tampil, sebab seluruh isi tab itu bertanda centang biru.
  if (prodiKanon == null) return _kelompokLainnya;

  // S2 digabung seluruh angkatan: kelasnya kecil, dan yang dicari di sana
  // adalah orangnya, bukan semesternya.
  if (prodiKanon == kJudulS2) return _kelompokS2(angkatan);

  final semester = semesterSaat(angkatan, saat);

  // Tahun angkatan di depan tahun berjalan (mis. NIM berawalan '32') tidak
  // mungkin sedang menempuh semester apa pun. Lebih jujur ditaruh di "Lainnya"
  // daripada dipaksa masuk "Smt 0" atau semester negatif.
  if (semester < 1) return _kelompokLainnya;

  final batas =
      prodiKanon == kJudulS1 ? kSemesterAlumniS1 : kSemesterAlumniKp;
  if (semester > batas) {
    return KelompokKontak(
      tab: _tabAlumni(saat),
      keterangan: '$kJudulAlumni · Angkatan $angkatan',
    );
  }

  return KelompokKontak(
    tab: TabObrolan(
      kunci: 'smt-$semester',
      label: 'Smt $semester',
      keterangan: 'Angkatan $angkatan',
      urutan: 100 + semester,
    ),
    subJudul: prodiKanon,
    urutanSub: prodiKanon == kJudulS1 ? 0 : 1,
    keterangan: '$prodiKanon · Semester $semester',
  );
}
