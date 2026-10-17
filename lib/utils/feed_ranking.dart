// Aturan urutan linimasa "bergiliran" — murni, tanpa Flutter, supaya bisa
// dikunci unit test (lihat test/feed_ranking_test.dart).
//
// Yang dijaga di sini bukan sekadar "yang baru di atas", melainkan percampuran
// empat kepentingan yang gampang saling meniadakan:
//
// 1. Sematan admin tetap di puncak. Itu keputusan pengelola, bukan giliran.
// 2. Kiriman BARU (masih di bawah 24 jam) selalu di puncak, termasuk yang sudah
//    dilihat. Tanpa ini, kiriman hari ini yang kebetulan sudah terbaca akan
//    tenggelam di bawah kiriman lama yang belum terbaca — dan beranda terasa
//    tidak lagi "yang terbaru di atas".
// 3. Kiriman yang BELUM PERNAH dilihat naik di atas yang sudah dilihat —
//    inilah inti "seperti Facebook": kiriman lama tetap punya giliran selama
//    ia belum pernah muncul di layar orang itu.
// 4. Linimasa TIDAK boleh dibalik. Rancangan pertama mengurutkan seluruh
//    kiriman yang sudah dilihat dari yang paling lama dilihat; akibatnya
//    pemakai yang baru membuka aplikasi setelah beberapa hari justru melihat
//    kiriman TERTUA di puncak. Karena itu "muncul lagi" dibatasi beberapa
//    kiriman saja dan hanya dipakai saat kiriman baru sudah menipis, sedangkan
//    sisanya tetap terbaru-dulu.

/// Kiriman yang umurnya masih di bawah ini selalu di puncak linimasa,
/// terbaru dulu, TERMASUK yang sudah pernah dilihat.
const Duration kFeedBaru = Duration(hours: 24);

/// Kiriman yang sudah dilihat boleh naik lagi setelah selama ini.
const Duration kFeedMunculLagi = Duration(days: 3);

/// Paling banyak sekian kiriman "muncul lagi" dalam satu kali susun.
///
/// Tanpa batas ini, seluruh isi linimasa yang sudah dilihat akan diurutkan
/// dari yang paling lama dilihat — dan linimasa berbalik arah.
const int kBatasMunculLagi = 5;

/// "Muncul lagi" hanya dipakai bila kiriman yang belum dilihat tinggal
/// sebanyak ini. Selama masih banyak yang benar-benar baru, tidak perlu
/// memunculkan yang lama.
const int kAmbangTanpaMunculLagi = 10;

/// Id kiriman sebagai teks. Dipakai sebagai kunci jejak "sudah dilihat".
String idKiriman(Map<String, dynamic> kiriman) =>
    (kiriman['id'] ?? '').toString().trim();

/// Waktu terbit kiriman.
///
/// PostgREST mengirim `created_at` sebagai teks ISO, tetapi nilai `DateTime`
/// juga diterima supaya fungsi ini tidak bergantung pada bentuk mentahnya.
/// Yang tidak terbaca dianggap paling tua — bukan dilempar, sebab satu baris
/// rusak tidak boleh menjatuhkan seluruh linimasa.
DateTime waktuKiriman(Map<String, dynamic> kiriman) {
  final nilai = kiriman['created_at'];
  if (nilai is DateTime) return nilai.toUtc();
  final teks = nilai?.toString().trim() ?? '';
  if (teks.isNotEmpty) {
    final waktu = DateTime.tryParse(teks);
    if (waktu != null) return waktu.toUtc();
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

/// Disematkan admin? Kolom `pinned` boleh tidak ada sama sekali (pemasangan
/// yang belum menjalankan admin_moderation_suite.sql), dan itu berarti "tidak".
bool kirimanDisematkan(Map<String, dynamic> kiriman) => kiriman['pinned'] == true;

class _Calon {
  final Map<String, dynamic> kiriman;
  final int indeks;
  final DateTime waktu;
  final bool disematkan;
  final DateTime? dilihat;

  const _Calon(this.kiriman, this.indeks, this.waktu, this.disematkan, this.dilihat);
}

/// Urutan tampil linimasa untuk satu pemakai.
///
/// [dilihat] memetakan id kiriman ke kapan terakhir ia terlihat di layar.
/// Kiriman yang tidak ada di peta itu berarti belum pernah dilihat.
/// Daftar masukan TIDAK diubah.
///
/// Susunannya: sematan admin → kiriman baru (≤ [jedaBaru], terbaru dulu) →
/// yang belum pernah dilihat → yang muncul lagi → sisanya terbaru dulu.
List<Map<String, dynamic>> urutkanLinimasa({
  required List<Map<String, dynamic>> kiriman,
  required Map<String, DateTime> dilihat,
  required DateTime sekarang,
  Duration jedaBaru = kFeedBaru,
  Duration jedaMunculLagi = kFeedMunculLagi,
  int batasMunculLagi = kBatasMunculLagi,
  int ambangTanpaMunculLagi = kAmbangTanpaMunculLagi,
}) {
  final sematan = <_Calon>[];
  final baru = <_Calon>[];
  final belum = <_Calon>[];
  final sudah = <_Calon>[];

  for (var i = 0; i < kiriman.length; i++) {
    final k = kiriman[i];
    final id = idKiriman(k);
    final calon = _Calon(
      k,
      i,
      waktuKiriman(k),
      kirimanDisematkan(k),
      id.isEmpty ? null : dilihat[id],
    );
    if (calon.disematkan) {
      sematan.add(calon);
    } else if (sekarang.difference(calon.waktu) <= jedaBaru) {
      // Kiriman baru selalu di puncak — dilihat atau belum. Waktu di masa
      // depan (jam perangkat yang meleset) juga dianggap baru, bukan dibuang.
      baru.add(calon);
    } else if (calon.dilihat == null) {
      belum.add(calon);
    } else {
      sudah.add(calon);
    }
  }

  // Terbaru dulu; seri dipecah oleh urutan asal. `List.sort` Dart TIDAK
  // stabil, jadi tanpa penentu terakhir ini dua kiriman berwaktu sama bisa
  // bertukar tempat setiap kali layar dibangun ulang.
  int terbaruDulu(_Calon a, _Calon b) {
    final w = b.waktu.compareTo(a.waktu);
    return w != 0 ? w : a.indeks - b.indeks;
  }

  sematan.sort(terbaruDulu);
  baru.sort(terbaruDulu);
  belum.sort(terbaruDulu);

  final munculLagi = <_Calon>[];
  // Kiriman baru ikut dihitung sebagai isi segar: selama puncak sudah penuh
  // kiriman hari ini, tidak perlu memunculkan yang lama.
  if (baru.length + belum.length < ambangTanpaMunculLagi) {
    final kandidat = sudah
        .where((c) => sekarang.difference(c.dilihat!) >= jedaMunculLagi)
        .toList()
      // Yang paling lama tidak dilihat lebih dulu: itulah yang "gilirannya"
      // sudah paling lama tertunda.
      ..sort((a, b) {
        final w = a.dilihat!.compareTo(b.dilihat!);
        return w != 0 ? w : a.indeks - b.indeks;
      });
    munculLagi.addAll(kandidat.take(batasMunculLagi));
  }

  final indeksMunculLagi = munculLagi.map((c) => c.indeks).toSet();
  final sisaSudah =
      sudah.where((c) => !indeksMunculLagi.contains(c.indeks)).toList()
        ..sort(terbaruDulu);

  return <Map<String, dynamic>>[
    for (final c in sematan) c.kiriman,
    for (final c in baru) c.kiriman,
    for (final c in belum) c.kiriman,
    for (final c in munculLagi) c.kiriman,
    for (final c in sisaSudah) c.kiriman,
  ];
}

/// Banyaknya kiriman yang belum pernah dilihat dan bukan sematan.
///
/// Sematan tidak dihitung: ia selalu di puncak, jadi tidak perlu diputar dan
/// tidak boleh membuat jendela data diperdalam tanpa alasan.
int hitungBelumDilihat(
  List<Map<String, dynamic>> kiriman,
  Map<String, DateTime> dilihat,
) {
  var jumlah = 0;
  for (final k in kiriman) {
    if (kirimanDisematkan(k)) continue;
    final id = idKiriman(k);
    if (id.isEmpty) continue;
    if (!dilihat.containsKey(id)) jumlah++;
  }
  return jumlah;
}

/// Menyusun hasil saringan menurut urutan yang sudah dihitung.
///
/// Pemanggil menyaring lebih dulu (grup, kategori, pencarian), lalu memakai
/// fungsi ini supaya urutan relatifnya tetap sama dengan urutan linimasa.
/// Id yang tidak dikenal — mis. kiriman yang baru dibuat dan belum ikut
/// dihitung — ditaruh di belakang, terbaru dulu, secara deterministik.
List<Map<String, dynamic>> urutkanMenurutPosisi(
  List<Map<String, dynamic>> kiriman,
  Map<String, int> posisi,
) {
  final hasil = <({Map<String, dynamic> kiriman, int pos, DateTime waktu, int indeks})>[];
  for (var i = 0; i < kiriman.length; i++) {
    final k = kiriman[i];
    hasil.add((
      kiriman: k,
      pos: posisi[idKiriman(k)] ?? 1 << 30,
      waktu: waktuKiriman(k),
      indeks: i,
    ));
  }
  hasil.sort((a, b) {
    final p = a.pos.compareTo(b.pos);
    if (p != 0) return p;
    final w = b.waktu.compareTo(a.waktu);
    return w != 0 ? w : a.indeks - b.indeks;
  });
  return [for (final h in hasil) h.kiriman];
}

/// Perlu mengambil halaman yang lebih dalam?
///
/// Hanya bila kiriman baru sudah menipis DAN halaman pertama terisi penuh —
/// halaman yang tidak penuh berarti memang tidak ada baris lagi di bawahnya.
bool perluHalamanKedua({
  required int belumDilihat,
  required int jumlahDimuat,
  int ambang = kAmbangTanpaMunculLagi,
  int ukuranHalaman = 50,
}) =>
    belumDilihat < ambang && jumlahDimuat >= ukuranHalaman;
