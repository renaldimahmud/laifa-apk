// Aturan stiker obrolan — murni, tanpa Flutter dan tanpa Supabase, supaya bisa
// dikunci unit test (lihat test/sticker_rules_test.dart).
//
// Dipisahkan dari layar karena satu aturan di sini gampang dilanggar tanpa
// sengaja, dan pelanggarannya tidak pernah muncul sebagai galat:
//
//   1. Jenis gambar WAJIB ditebak dari isi berkas, bukan dari namanya. Nama
//      berkas datang dari pengguna, dan `.webp` yang sebenarnya PDF akan
//      tersimpan dengan Content-Type yang salah — gambarnya lalu gagal dimuat
//      di PWA tanpa sebab yang kelihatan.
//   2. `imageExtensionFromBytes` di lib/utils/image_pick.dart TIDAK bisa
//      dipakai di sini: cadangannya `'jpg'`, jadi apa pun yang tidak dikenali
//      — termasuk PDF — lolos sebagai gambar. Di sini tidak ada cadangan:
//      yang tidak dikenali berarti null, dan null berarti ditolak.
//   3. Nama berkas dari pengguna tidak pernah masuk ke jalur penyimpanan.
//      Kuncinya diturunkan dari isi berkas, sehingga berkas dengan nama aneh
//      (berisi '/', '..', atau spasi) tidak bisa menyusup ke struktur folder,
//      dan gambar yang sama persis otomatis menempati satu berkas saja.

import 'package:crypto/crypto.dart';

/// Batas ukuran berkas stiker.
///
/// 512 KB dipilih supaya stiker tetap "ringan" dalam arti yang paling
/// langsung: yang diunduh tiap kali grid pemilih dibuka. Stiker WhatsApp
/// umumnya 50-200 KB, jadi batas ini lapang untuk pemakaian wajar dan hanya
/// menahan berkas yang memang kebesaran — misalnya foto kamera yang dikira
/// stiker.
///
/// Tidak ada batas dimensi terpisah. Yang menentukan biaya menggambar adalah
/// hasil dekode, dan itu sudah dikunci `memCacheWidth`/`memCacheHeight` di
/// setiap tempat stiker digambar (grid maupun gelembung).
const int kBatasStikerBytes = 512 * 1024;

/// Ekstensi gambar dari BEBERAPA BYTE PERTAMA berkasnya, atau null bila
/// berkasnya bukan gambar yang didukung.
///
/// Dua hal yang membedakannya dari [imageExtensionFromBytes] di
/// lib/utils/image_pick.dart:
///
///   * ia mengenali WebP secara utuh — 'RIFF' di awal TIDAK cukup, sebab
///     format RIFF juga dipakai berkas WAV dan AVI. Byte 8-11 harus berbunyi
///     'WEBP'.
///   * ia mengembalikan null, bukan cadangan `'jpg'`. Di jalur unggah stiker,
///     "tidak dikenali" harus berarti DITOLAK.
String? jenisGambarDariBytes(List<int> bytes) {
  bool mulaiDengan(List<int> tanda) {
    if (bytes.length < tanda.length) return false;
    for (var i = 0; i < tanda.length; i++) {
      if (bytes[i] != tanda[i]) return false;
    }
    return true;
  }

  // JPEG: FF D8 FF
  if (mulaiDengan(const [0xFF, 0xD8, 0xFF])) return 'jpg';
  // PNG: 89 P N G
  if (mulaiDengan(const [0x89, 0x50, 0x4E, 0x47])) return 'png';
  // GIF: G I F
  if (mulaiDengan(const [0x47, 0x49, 0x46])) return 'gif';
  // WebP: 'RIFF' .... 'WEBP'
  if (bytes.length >= 12 &&
      mulaiDengan(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
    return 'webp';
  }
  return null;
}

/// Nama berkas di penyimpanan untuk sebuah stiker: `<sha256>.<jenis>`.
///
/// Diturunkan dari ISI berkas, bukan dari namanya. Dua akibatnya, keduanya
/// disengaja: nama berkas dari pengguna tidak pernah menyentuh jalur
/// penyimpanan, dan gambar yang sama persis selalu menempati satu berkas saja
/// walau diunggah dua kali oleh dua orang berbeda.
String kunciStiker({required List<int> bytes, required String jenis}) {
  return '${sha256.convert(bytes)}.$jenis';
}

/// Ukuran berkas dalam bentuk yang enak dibaca manusia, untuk pesan galat.
String ukuranRingkas(int byte) {
  if (byte < 1024) return '$byte byte';
  if (byte < 1024 * 1024) return '${(byte / 1024).round()} KB';
  return '${(byte / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Label stiker yang diturunkan dari nama berkasnya, tanpa ekstensi.
///
/// `kucing-marah.webp` menjadi `kucing-marah`. Ini hanya nilai awal untuk
/// kolom `nama` di layar Admin — nama berkas biasanya lebih menjelaskan
/// daripada kata "Stiker" yang seragam untuk semuanya.
String namaStikerDariBerkas(String namaBerkas) {
  final bersih = namaBerkas.trim();
  if (bersih.isEmpty) return 'Stiker';

  final titik = bersih.lastIndexOf('.');
  // Titik di posisi 0 berarti berkas tersembunyi ('.stiker'), bukan ekstensi.
  final tanpaEkstensi = (titik > 0) ? bersih.substring(0, titik) : bersih;
  final hasil = tanpaEkstensi
      // Garis bawah jadi spasi: 'kucing_marah' lebih enak dibaca sebagai
      // 'kucing marah', dan nama berkas stiker sering ditulis begitu.
      .replaceAll(RegExp(r'[_\s]+'), ' ')
      // Titik di depan dibuang: berkas bernama '.webp' akan menghasilkan label
      // '.webp' yang tidak berarti apa-apa.
      .replaceAll(RegExp(r'^\.+'), '')
      .trim();
  return hasil.isEmpty ? 'Stiker' : hasil;
}

/// Sisi kotak stiker di dalam gelembung obrolan.
///
/// Dijepit dua arah, dan keduanya punya alasan:
///
///   * batas atas 140 px, supaya satu stiker tidak mengambil alih seluruh
///     layar;
///   * 40% lebar layar, supaya di obrolan grup — tempat nama pengirim, kutipan
///     balasan, dan jam duduk di atas dan di bawah stiker — gambarnya tidak
///     mendorong semuanya ke pinggir di layar sempit.
///
/// Dipisahkan sebagai fungsi murni karena inilah satu-satunya aturan tata
/// letak stiker yang bisa salah tanpa memunculkan galat apa pun.
double sisiStiker({required double lebarLayar, double maksLebar = 140}) {
  final dariLebar = lebarLayar * 0.4;
  if (dariLebar < maksLebar) return dariLebar;
  return maksLebar;
}

/// Tata letak grid pemilih stiker.
///
/// Dipisahkan sebagai fungsi murni karena inilah satu-satunya bagian lembar
/// pemilih yang bisa salah tanpa memunculkan galat apa pun.
const int kKolomStiker = 4;
const double kJarakStiker = 10;
const double kPaddingSampingStiker = 16;

/// Tinggi yang dibutuhkan grid pemilih stiker untuk [jumlah] ubin, dijemit
/// [maksTinggi].
///
/// Tingginya dihitung SENDIRI, bukan diserahkan pada `shrinkWrap`. GridView
/// dengan `shrinkWrap` menghitung seluruh isinya sebelum digambar, sehingga
/// setiap ubin dibangun sekaligus — dan setiap ubin adalah satu permintaan
/// gambar ke jaringan. Dengan papan berisi ratusan stiker, membuka lembar ini
/// menembakkan ratusan permintaan dalam satu bingkai, lalu membeku.
///
/// Dengan tinggi yang sudah pasti, viewport-nya terbatas dan hanya ubin yang
/// terlihat yang dibangun — sementara lembarnya tetap setinggi isinya saat
/// stikernya baru dua.
double tinggiGridStiker({
  required int jumlah,
  required double lebarTersedia,
  required double maksTinggi,
  double tinggiTambahan = 0,
}) {
  if (jumlah <= 0) return 0;

  // Batas yang tidak masuk akal — misalnya layar sangat pendek sehingga tinggi
  // lembar dikurangi gagang dan judulnya habis — diperlakukan sebagai "tidak
  // ada ruang". Tinggi negatif ditolak SizedBox dan mematikan seluruh layar
  // dengan galat, bukan sekadar tampil jelek.
  if (maksTinggi <= 0) return 0;

  final sisi = (lebarTersedia - kPaddingSampingStiker * 2 - kJarakStiker * (kKolomStiker - 1)) /
      kKolomStiker;
  if (sisi <= 0) return maksTinggi;

  final baris = (jumlah + kKolomStiker - 1) ~/ kKolomStiker;
  final tinggi = baris * sisi + (baris - 1) * kJarakStiker + tinggiTambahan;
  return tinggi > maksTinggi ? maksTinggi : tinggi;
}

/// Tipe konten untuk sebuah jenis gambar hasil [jenisGambarDariBytes].
///
/// Dipasang eksplisit saat mengunggah, tidak diserahkan pada tebakan dari
/// ekstensi jalur. Kalau Content-Type-nya salah, gambar tetap tersimpan utuh
/// tetapi peramban menolak menampilkannya — dan gejalanya di PWA adalah kotak
/// kosong tanpa pesan galat yang berarti.
String mimeGambar(String jenis) {
  switch (jenis) {
    case 'webp':
      return 'image/webp';
    case 'png':
      return 'image/png';
    case 'gif':
      return 'image/gif';
    default:
      return 'image/jpeg';
  }
}

/// Hasil pemeriksaan satu berkas calon stiker.
///
/// Dibuat sebagai satu record, bukan tiga fungsi terpisah, supaya tidak
/// mungkin terlewat: memakai [kunci] tanpa memeriksa [galat] lebih dulu
/// mustahil, karena keduanya keluar dari pemanggilan yang sama.
typedef HasilPeriksaStiker = ({String? galat, String? kunci, String? jenis});

/// Memeriksa berkas calon stiker dan sekaligus menurunkan kunci
/// penyimpanannya.
///
/// [namaBerkas] hanya dipakai supaya pesan galatnya menyebut berkas yang mana.
/// Ia TIDAK pernah masuk ke [HasilPeriksaStiker.kunci].
HasilPeriksaStiker periksaStiker({
  required List<int> bytes,
  String? namaBerkas,
}) {
  final sebut = (namaBerkas ?? '').trim().isEmpty ? 'Berkas ini' : '"${namaBerkas!.trim()}"';

  if (bytes.isEmpty) {
    return (galat: '$sebut kosong, tidak ada isinya.', kunci: null, jenis: null);
  }

  final jenis = jenisGambarDariBytes(bytes);
  if (jenis == null) {
    return (
      galat: '$sebut bukan gambar yang didukung. '
          'Stiker harus berformat WebP, PNG, JPG, atau GIF.',
      kunci: null,
      jenis: null,
    );
  }

  if (bytes.length > kBatasStikerBytes) {
    return (
      galat: '$sebut berukuran ${ukuranRingkas(bytes.length)}. '
          'Batas stiker ${ukuranRingkas(kBatasStikerBytes)}.',
      kunci: null,
      jenis: null,
    );
  }

  return (galat: null, kunci: kunciStiker(bytes: bytes, jenis: jenis), jenis: jenis);
}
