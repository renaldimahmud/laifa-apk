// Penyimpanan jejak "sudah dilihat" — bagian yang murni (tanpa
// SharedPreferences), supaya bentuk datanya bisa dikunci unit test.
//
// Jejak ini tumbuh setiap kali pemakai menggulir, jadi dua hal harus benar:
//   * JSON yang rusak TIDAK boleh menjatuhkan beranda — jejak hanyalah
//     pelengkap urutan, bukan data pokok;
//   * ukurannya dibatasi, dan yang dibuang adalah yang paling lama dilihat.
//     Tanpa batas, satu tahun pemakaian berarti ribuan id yang ditulis ulang
//     ke disk setiap beberapa detik.

import 'dart:convert';

/// Jumlah entri jejak yang disimpan. Linimasa hanya memuat 120 kiriman
/// terbaru, jadi 500 sudah jauh lebih dari cukup untuk memutar giliran.
const int kBatasJejakDilihat = 500;

String encodeJejakDilihat(Map<String, DateTime> jejak) => jsonEncode(<String, String>{
      for (final e in jejak.entries) e.key: e.value.toUtc().toIso8601String(),
    });

Map<String, DateTime> decodeJejakDilihat(String? teks) {
  if (teks == null || teks.trim().isEmpty) return <String, DateTime>{};
  try {
    final mentah = jsonDecode(teks);
    if (mentah is! Map) return <String, DateTime>{};
    final hasil = <String, DateTime>{};
    for (final e in mentah.entries) {
      final id = e.key.toString().trim();
      if (id.isEmpty) continue;
      final waktu = DateTime.tryParse(e.value.toString());
      if (waktu != null) hasil[id] = waktu.toUtc();
    }
    return hasil;
  } catch (_) {
    // JSON rusak (mis. tulisan terpotong saat aplikasi dimatikan) diperlakukan
    // seperti jejak kosong: urutan kembali ke "terbaru di atas", bukan galat.
    return <String, DateTime>{};
  }
}

/// Menambahkan [idBaru] ke jejak, lalu memangkasnya bila melewati [batas].
///
/// Yang dibuang adalah waktu yang PALING LAMA — justru itu yang paling tidak
/// berguna sebagai penentu giliran.
Map<String, DateTime> gabungJejakDilihat(
  Map<String, DateTime> lama,
  Iterable<String> idBaru,
  DateTime saat, {
  int batas = kBatasJejakDilihat,
}) {
  final hasil = Map<String, DateTime>.from(lama);
  for (final id in idBaru) {
    final bersih = id.trim();
    if (bersih.isNotEmpty) hasil[bersih] = saat;
  }
  if (hasil.length <= batas) return hasil;

  final urut = hasil.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return <String, DateTime>{
    for (final e in urut.take(batas)) e.key: e.value,
  };
}
