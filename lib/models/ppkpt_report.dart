// Satu laporan pengaduan PPKPT, beserta aturan penyaringan/penghitungan yang
// murni supaya bisa dikunci unit test (lihat test/ppkpt_report_test.dart).

/// Status yang dikenal aplikasi. Nilai lain tetap ditampilkan apa adanya,
/// tetapi dikelompokkan sebagai "Lainnya" pada ringkasan — bukan dibuang,
/// sebab laporan tidak boleh hilang hanya karena statusnya tidak dikenal.
const List<String> kStatusPpkpt = <String>[
  'Menunggu Verifikasi',
  'Diproses',
  'Selesai',
];

class PpkptReport {
  final String id;
  final String reporterNpm;
  final String reporterNama;
  final String kategoriKasus;
  final String kronologi;
  final String? buktiUrl;
  final String status;
  final DateTime? createdAt;

  const PpkptReport({
    required this.id,
    required this.reporterNpm,
    required this.reporterNama,
    required this.kategoriKasus,
    required this.kronologi,
    this.buktiUrl,
    required this.status,
    this.createdAt,
  });

  factory PpkptReport.fromMap(Map<String, dynamic> map) {
    return PpkptReport(
      // id boleh bigint maupun uuid di database; keduanya dibaca sebagai teks.
      id: (map['id'] ?? '').toString().trim(),
      reporterNpm: _teks(map['reporter_npm']),
      reporterNama: _teks(map['reporter_nama'], kosong: 'Tanpa Nama'),
      kategoriKasus: _teks(map['kategori_kasus'], kosong: 'Tanpa Kategori'),
      kronologi: _teks(map['kronologi']),
      buktiUrl: _teksAtauNull(map['bukti_url']),
      status: _teks(map['status'], kosong: 'Menunggu Verifikasi'),
      createdAt: _waktu(map['created_at']),
    );
  }

  bool get menungguVerifikasi =>
      status.trim().toLowerCase() == 'menunggu verifikasi';

  /// Tautan bukti yang aman dibuka (hanya http/https). Selain itu null —
  /// tautan aneh tidak boleh dilempar ke peluncur URL.
  String? get buktiAman {
    final url = (buktiUrl ?? '').trim();
    final rendah = url.toLowerCase();
    if (rendah.startsWith('http://') || rendah.startsWith('https://')) {
      return url;
    }
    return null;
  }
}

/// Menyaring laporan menurut status. `'Semua'` (atau kosong) berarti tanpa
/// saringan; pencocokan tidak membedakan besar-kecil huruf.
List<PpkptReport> saringLaporan(List<PpkptReport> laporan, String status) {
  final s = status.trim().toLowerCase();
  if (s.isEmpty || s == 'semua') return List<PpkptReport>.of(laporan);
  return laporan
      .where((l) => l.status.trim().toLowerCase() == s)
      .toList(growable: false);
}

/// Jumlah laporan per status yang dikenal, ditambah "Lainnya" untuk status
/// yang tidak dikenal. Status yang jumlahnya nol tetap muncul sebagai 0 —
/// pemanggil yang memutuskan mana yang perlu digambar.
Map<String, int> hitungPerStatus(
  List<PpkptReport> laporan, {
  List<String> dikenal = kStatusPpkpt,
}) {
  final hasil = <String, int>{
    for (final s in dikenal) s: 0,
    'Lainnya': 0,
  };
  for (final l in laporan) {
    final status = l.status.trim().toLowerCase();
    final cocok = dikenal.firstWhere(
      (k) => k.toLowerCase() == status,
      orElse: () => '',
    );
    final kunci = cocok.isEmpty ? 'Lainnya' : cocok;
    hasil[kunci] = (hasil[kunci] ?? 0) + 1;
  }
  return hasil;
}

/// Teks rapi dari nilai apa pun, atau [kosong] bila nilainya kosong.
String _teks(dynamic nilai, {String kosong = ''}) {
  final teks = nilai?.toString().trim() ?? '';
  return teks.isEmpty ? kosong : teks;
}

String? _teksAtauNull(dynamic nilai) {
  final teks = nilai?.toString().trim() ?? '';
  return teks.isEmpty ? null : teks;
}

DateTime? _waktu(dynamic nilai) {
  if (nilai is DateTime) return nilai;
  final teks = nilai?.toString().trim() ?? '';
  if (teks.isEmpty) return null;
  return DateTime.tryParse(teks);
}
