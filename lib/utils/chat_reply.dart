// Aturan kutipan balasan obrolan — murni, tanpa Flutter, supaya bisa dikunci
// unit test (lihat test/chat_reply_test.dart).
//
// Dipisahkan dari layar karena dua aturan di sini gampang dilanggar tanpa
// sengaja saat kodenya menempel pada widget:
//
//   1. Kutipan berbagi lokasi TIDAK BOLEH memuat koordinat. Berbagi lokasi
//      punya fitur tarik-otomatis 2 jam demi privasi; koordinat yang tersalin
//      ke kutipan akan bertahan selamanya dan membatalkan fitur itu diam-diam.
//   2. Kutipan disimpan sebagai salinan, jadi apa pun yang masuk ke sini ikut
//      tersimpan permanen di database — bukan sekadar tampilan sesaat.

/// Batas panjang potongan kutipan.
///
/// Kutipan ikut terbawa pada setiap baris `chat_messages`, termasuk 500 baris
/// yang disedot daftar obrolan tiap 3 detik. Tanpa batas ini, satu pesan
/// tiga paragraf yang dibalas akan memperbesar setiap putaran polling itu.
const int kBatasKutipan = 120;

/// Label pengirim yang ditampilkan di kutipan.
///
/// Disimpan sudah jadi ('Anda' atau nama orangnya), bukan npm, supaya kutipan
/// tidak perlu mencari ulang pesan asalnya dan tetap benar walau namanya
/// berubah.
String labelPengirimKutipan({required bool isMe, required String senderName}) {
  if (isMe) return 'Anda';
  final nama = senderName.trim();
  return nama.isEmpty ? 'Pengguna' : nama;
}

/// Lokasi yang melewati [kBatasLokasiMenit] menit sudah tampak ditarik di
/// gelembungnya, walau barisnya di database belum sempat ditandai terhapus oleh
/// sapuan otomatis.
///
/// Satu-satunya sumber aturan ini: dipakai gelembung pesan DAN kutipan, supaya
/// kutipan tidak pernah memperlihatkan lokasi yang sebenarnya sudah hilang.
const int kBatasLokasiMenit = 120;

bool kedaluwarsaLokasi({
  required DateTime createdAt,
  required DateTime now,
  String? attachmentType,
}) {
  if (attachmentType != 'location') return false;
  return now.toUtc().difference(createdAt.toUtc()).inMinutes >= kBatasLokasiMenit;
}

/// Jenis kutipan yang disimpan ke kolom `reply_to_type`.
///
/// `deleted` dipasang di dua tempat: di sini saat pesan asalnya sudah ditarik
/// sebelum dibalas (tidak mungkin — UI menolaknya), dan oleh
/// `ChatService.unsendMessage` pada balasan yang sudah terlanjur ada.
String jenisKutipan({
  String? attachmentType,
  required bool isDeleted,
  required bool isLocationExpired,
}) {
  if (isDeleted || isLocationExpired) return 'deleted';
  switch (attachmentType) {
    case 'location':
      return 'location';
    case 'image':
      return 'image';
    case 'file':
      return 'file';
    case 'poll':
      return 'poll';
    case 'sticker':
      return 'sticker';
    default:
      return 'text';
  }
}

/// Potongan isi pesan asal untuk ditampilkan di kutipan.
///
/// [isDeleted] dan [isLocationExpired] harus dihitung pemanggil lewat
/// [kedaluwarsaLokasi] supaya gelembung dan kutipan memakai aturan yang sama.
String pratinjauKutipan({
  String? attachmentType,
  String? content,
  required bool isDeleted,
  required bool isLocationExpired,
}) {
  if (isDeleted || isLocationExpired) return 'Pesan ini telah ditarik';

  switch (attachmentType) {
    case 'location':
      // HARFIAH, dan sengaja tidak memakai `content`: pada pesan lokasi
      // `content` berisi "lat,lng" dan `attachment_url` berisi tautan peta.
      // Keduanya rahasia yang justru sedang dilindungi fitur tarik lokasi.
      return 'Lokasi';
    case 'image':
      // Sama alasannya: jangan pernah menyalin `attachment_url` ke sini.
      return 'Foto';
    case 'file':
      final nama = rapatkanSatuBaris(content ?? '');
      return nama.isEmpty ? 'Berkas' : nama;
    case 'sticker':
      // HARFIAH, sama seperti 'location' dan 'image': `attachment_url` pada
      // pesan stiker berisi tautan gambarnya yang panjang, dan menyalinnya ke
      // kutipan akan memperbesar setiap baris yang membalas stiker itu.
      return 'Stiker';
    default:
      return rapatkanSatuBaris(content ?? '');
  }
}

/// Ratakan jadi satu baris lalu potong [kBatasKutipan] huruf.
///
/// Baris baru diratakan lebih dulu: teks multi-baris di dalam kotak kutipan
/// yang tingginya dipatok akan terpotong di tengah kalimat.
String rapatkanSatuBaris(String teks) {
  final rata = teks.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (rata.length <= kBatasKutipan) return rata;
  return '${rata.substring(0, kBatasKutipan)}…';
}
