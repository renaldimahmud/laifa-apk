// Bagaimana barang BUMK Marketplace tampil DI DALAM obrolan — murni, tanpa
// Flutter, supaya bisa dikunci unit test (lihat test/chat_produk_test.dart).
//
// Dua hal yang diatur berkas ini:
//
// 1. Draf pertanyaan pembuka yang terisi di kotak ketik saat pembeli menekan
//    "Kirim pesan ke penjual". Tanpa ini obrolannya dibuka kosong, dan penjual
//    hanya melihat "Halo" tanpa tahu barang mana yang dimaksud — apalagi
//    penjual yang memasang beberapa iklan sekaligus.
// 2. Ringkasan barang (nama, harga, foto) yang dibaca dari satu baris
//    `bumk_products` untuk dipakai kartu barang di dalam obrolan. Kartunya
//    kecil dan ringan — penanda, bukan salinan layar produk.
//
// Keduanya disusun dari bagian yang boleh tidak ada: iklan tanpa harga, tanpa
// keterangan, bahkan tanpa foto tetap menghasilkan tampilan yang terbaca wajar
// — bukan teks "null" di tengah pesan.

/// Batas panjang cuplikan keterangan di dalam draf.
///
/// Keterangan iklan bisa sepanjang paragraf; menyalinnya utuh membuat pesan
/// pertama memenuhi layar penjual sebelum sampai ke intinya.
const int kBatasCuplikanKeterangan = 140;

/// Harga dalam format tampilan Indonesia: `85000` menjadi `Rp 85.000`.
String formatRupiah(num nilai) {
  final utuh = nilai.round();
  final teks = utuh.toString().replaceAllMapped(
        RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
        (Match m) => '${m[1]}.',
      );
  return 'Rp $teks';
}

/// Draf pertanyaan pembuka untuk iklan [judul].
///
/// [harga] diminta SUDAH berbentuk tampilan (mis. 'Rp 85.000') supaya aturan
/// penulisan rupiahnya tetap satu tempat — [formatRupiah].
///
/// Nomor iklannya sengaja TIDAK ikut ditulis lagi: sejak kartu barang ikut
/// terkirim ke obrolan, tautan ke iklannya sudah ada di sana, dan baris
/// "Iklan BUMK #13" hanya menambah panjang pesan tanpa menambah keterangan.
String drafTanyaProduk({
  required String judul,
  String? harga,
  String? kondisi,
  String? lokasi,
  String? deskripsi,
}) {
  final namaBarang = judul.trim().isEmpty ? 'Barang ini' : judul.trim();

  // Baris demi baris, dan yang kosong memang tidak ditambahkan sama sekali —
  // bukan dimasukkan sebagai baris kosong.
  final baris = <String>[
    'Halo, apakah ini masih ada? 😊',
    '',
    '📦 $namaBarang',
  ];

  final hargaBersih = (harga ?? '').trim();
  if (hargaBersih.isNotEmpty) baris.add('💰 $hargaBersih');

  final rincian = [
    (kondisi ?? '').trim(),
    (lokasi ?? '').trim(),
  ].where((s) => s.isNotEmpty).join(' • ');
  if (rincian.isNotEmpty) baris.add('📍 $rincian');

  final catatan = cuplikanKeterangan(deskripsi ?? '');
  if (catatan.isNotEmpty) baris.add('📝 $catatan');

  return baris.join('\n');
}

/// Keterangan iklan dirapikan menjadi satu cuplikan pendek.
///
/// Baris baru dan spasi berturut-turut dirapatkan jadi satu spasi: keterangan
/// di marketplace ditulis bertingkat-tingkat, dan kalau barisnya dibawa apa
/// adanya, pesan pembukanya jadi setinggi layar.
String cuplikanKeterangan(
  String teks, {
  int batas = kBatasCuplikanKeterangan,
}) {
  final rapat = teks.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (rapat.length <= batas) return rapat;
  return '${rapat.substring(0, batas).trimRight()}…';
}

/// Ringkasan satu barang BUMK, sependek yang dibutuhkan sebuah kartu penanda.
class RingkasanProduk {
  final String id;

  /// Nama barang. Tidak pernah kosong: iklan tanpa judul jadi 'Barang'.
  final String judul;

  /// Harga yang sudah siap tampil, mis. 'Rp 5.000'. Kosong bila iklannya
  /// memang tidak mencantumkan harga.
  final String harga;

  /// Foto utama, atau null bila iklannya tanpa foto.
  final String? gambar;

  const RingkasanProduk({
    required this.id,
    required this.judul,
    required this.harga,
    this.gambar,
  });
}

/// Membaca satu baris `bumk_products` menjadi [RingkasanProduk].
///
/// Sumber fotonya diperiksa berurutan: `image_urls` (daftar) lebih dulu, lalu
/// `image_url` (tunggal) — dua-duanya dipakai di tabel yang sama, sebab iklan
/// lama menyimpan satu URL saja.
RingkasanProduk ringkasanProduk(Map<String, dynamic> baris, {String? idFallback}) {
  final id = (baris['id'] ?? idFallback ?? '').toString().trim();
  final judulMentah = (baris['title'] ?? '').toString().trim();

  var harga = '';
  final hargaMentah = baris['price'];
  final angka = hargaMentah is num
      ? hargaMentah
      : num.tryParse((hargaMentah ?? '').toString().trim());
  if (angka != null && angka > 0) harga = formatRupiah(angka);

  // Foto utama diambil dari daftar `image_urls` bila ada isinya; kalau tidak,
  // dari `image_url`. Yang kosong dilewati, bukan dianggap foto.
  String? gambar;
  final daftar = baris['image_urls'];
  if (daftar is List) {
    for (final url in daftar) {
      final teks = (url ?? '').toString().trim();
      if (teks.isNotEmpty) {
        gambar = teks;
        break;
      }
    }
  }
  if (gambar == null) {
    final tunggal = (baris['image_url'] ?? '').toString().trim();
    if (tunggal.isNotEmpty) gambar = tunggal;
  }

  return RingkasanProduk(
    id: id,
    judul: judulMentah.isEmpty ? 'Barang' : judulMentah,
    harga: harga,
    gambar: gambar,
  );
}

/// Judul barang yang ikut ditulis ke `content` pesan kartu barang.
///
/// Pesan kartu barang SELALU membawa judulnya sebagai teks, bukan hanya
/// rujukan id: aplikasi versi lama — dan daftar obrolan, notifikasi, serta
/// kutipan balasan — membacanya sebagai pesan teks biasa, sehingga kartunya
/// tidak tampil sebagai baris kosong di sana.
String isiPesanKartuProduk(RingkasanProduk ringkasan) {
  final judul = ringkasan.judul.trim().isEmpty ? 'Barang' : ringkasan.judul.trim();
  if (ringkasan.harga.isEmpty) return judul;
  return '$judul — ${ringkasan.harga}';
}
