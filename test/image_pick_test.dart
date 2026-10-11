// Mengunci penebak ekstensi gambar (lib/utils/image_pick.dart).
//
// Alasan tes ini ada: seluruh jalur unggah gambar dulu mengambil ekstensi dari
// `File.path`, dan `File` berasal dari `dart:io` yang tidak berfungsi di web.
// Setelah jalur itu dipindah ke byte, ekstensinya harus datang dari tempat
// lain — nama berkas, atau isi berkasnya sendiri.
//
// Kesalahan di sini tidak muncul sebagai galat: berkasnya tetap terunggah,
// hanya namanya di storage yang salah. Karena itu dikunci di sini.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/image_pick.dart';

void main() {
  group('Ekstensi dari nama berkas', () {
    test('mengambil ekstensi biasa', () {
      expect(imageExtension('foto.jpg'), 'jpg');
      expect(imageExtension('IMG_1234.png'), 'png');
      expect(imageExtension('a.b.webp'), 'webp');
    });

    test('huruf besar-kecil tidak berpengaruh', () {
      expect(imageExtension('FOTO.JPG'), 'jpg');
      expect(imageExtension('Foto.JPeG'), 'jpeg');
    });

    test('yang tidak wajar jatuh ke jpg', () {
      expect(imageExtension('foto'), 'jpg', reason: 'tanpa titik');
      expect(imageExtension('foto.'), 'jpg', reason: 'titik di akhir');
      expect(imageExtension('foto.abcdefghij'), 'jpg', reason: 'kepanjangan');
      expect(imageExtension(''), 'jpg', reason: 'kosong');
      expect(imageExtension('   '), 'jpg', reason: 'spasi saja');
    });
  });

  group('Ekstensi dari isi berkas', () {
    test('mengenali JPEG', () {
      expect(imageExtensionFromBytes(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0])), 'jpg');
    });

    test('mengenali PNG', () {
      expect(
        imageExtensionFromBytes(Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A])),
        'png',
      );
    });

    test('mengenali GIF', () {
      expect(imageExtensionFromBytes(Uint8List.fromList([0x47, 0x49, 0x46, 0x38])), 'gif');
    });

    test('mengenali WEBP', () {
      final webp = Uint8List.fromList([
        0x52, 0x49, 0x46, 0x46, // 'RIFF'
        0x00, 0x00, 0x00, 0x00, // ukuran
        0x57, 0x45, 0x42, 0x50, // 'WEBP'
      ]);
      expect(imageExtensionFromBytes(webp), 'webp');
    });

    test('isi asing atau terlalu pendek jatuh ke jpg', () {
      expect(imageExtensionFromBytes(Uint8List.fromList([])), 'jpg');
      expect(imageExtensionFromBytes(Uint8List.fromList([0x01, 0x02])), 'jpg');
      expect(imageExtensionFromBytes(Uint8List.fromList([0x50, 0x44, 0x46])), 'jpg');
    });

    test('tidak membaca melewati panjang isi', () {
      // 'RIFF' saja, tanpa empat byte 'WEBP' di belakangnya: harus aman.
      expect(imageExtensionFromBytes(Uint8List.fromList([0x52, 0x49, 0x46, 0x46])), 'jpg');
    });
  });
}
