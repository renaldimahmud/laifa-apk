/// Ekstensi berkas (tanpa titik) dari sebuah nama berkas, dengan cadangan
/// `'jpg'`.
///
/// Dipakai jalur unggah gambar yang kini bekerja dengan BYTE, bukan `File`.
/// Dulu ekstensinya diambil dari `File.path`, dan `File` berasal dari `dart:io`
/// yang tidak berfungsi di web — sehingga seluruh jalur itu mati di PWA.
///
/// [name] biasanya datang dari `XFile.name`. Nilai aneh (tanpa titik, titik di
/// akhir, atau ekstensi kepanjangan) jatuh ke `'jpg'` supaya nama berkas di
/// storage tidak pernah rusak.
String imageExtension(String name) {
  final bersih = name.trim();
  final titik = bersih.lastIndexOf('.');
  if (titik < 0 || titik == bersih.length - 1) return 'jpg';

  final ext = bersih.substring(titik + 1).toLowerCase();
  // Ekstensi gambar wajar sepanjang 3-5 huruf. Yang lebih panjang atau kosong
  // hampir pasti bukan ekstensi, jadi lebih aman memakai cadangan.
  if (ext.isEmpty || ext.length > 5) return 'jpg';
  return ext;
}

/// Ekstensi gambar yang ditebak dari BEBERAPA BYTE PERTAMA berkasnya.
///
/// Dipakai di tempat yang hanya menyimpan isi berkasnya saja, tanpa namanya —
/// mis. daftar foto barang BUMK. Menebak dari isi lebih andal daripada
/// mengasumsikan `jpg`: berkas PNG yang disimpan dengan nama `.jpg` tetap
/// tampil di peramban, tetapi header tipe kontennya jadi keliru.
///
/// Hanya mengenali bentuk yang benar-benar dipakai aplikasi ini; sisanya jatuh
/// ke `'jpg'`, sama seperti [imageExtension].
String imageExtensionFromBytes(List<int> bytes) {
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
  // WEBP: 'RIFF' .... 'WEBP'
  if (bytes.length >= 12 &&
      mulaiDengan(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes[8] == 0x57 && bytes[9] == 0x45 && bytes[10] == 0x42 && bytes[11] == 0x50) {
    return 'webp';
  }
  return 'jpg';
}
