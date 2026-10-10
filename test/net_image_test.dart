// Mengunci kebijakan jalur render gambar di web (lihat lib/widgets/net_image.dart).
//
// Alasan kebijakan ini ada: mesin Flutter 3.47 mengosongkan `src` elemen <img>
// begitu handle ui.Image terakhir dilepas, sedangkan SkPicture yang masih
// ditahan RepaintBoundary tetap memakai SkImage dari elemen itu — akibatnya foto
// tercetak hitam setelah navigasi. Karena itu jalur elemen <img> hanya boleh
// dipakai kalau permintaan byte memang tidak mungkin dilakukan peramban, yaitu
// host yang mengalihkan lintas asal tanpa header CORS. Test ini gagal kalau ada
// yang menambahkan host ke daftar itu tanpa alasan, atau menghapus HttpGet dari
// jalur umum.

import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/widgets/net_image.dart';

void main() {
  group('jalurRenderWeb', () {
    test('host biasa memakai HttpGet (byte lalu dekode)', () {
      // Foto linimasa, BUMK, dan avatar: satu kasus per asal.
      expect(
        jalurRenderWeb(
          'https://api.perpusstielm.my.id/storage/v1/object/public/campus-media/feed/1.jpg',
        ),
        ImageRenderMethodForWeb.HttpGet,
      );
      expect(
        jalurRenderWeb('https://img.youtube.com/vi/abc123/hqdefault.jpg'),
        ImageRenderMethodForWeb.HttpGet,
      );
      expect(
        jalurRenderWeb('https://images.unsplash.com/photo-123'),
        ImageRenderMethodForWeb.HttpGet,
      );
    });

    test('sampul Google Drive tetap memakai elemen <img>', () {
      // Permintaan lintas asalnya ditolak peramban (302 tanpa
      // Access-Control-Allow-Origin), jadi HttpGet akan menampilkan ikon rusak.
      expect(
        jalurRenderWeb('https://drive.google.com/thumbnail?id=FILEID&sz=w600'),
        ImageRenderMethodForWeb.HtmlImage,
      );
      expect(
        jalurRenderWeb('https://drive.google.com/thumbnail?id=FILEID&sz=w300'),
        ImageRenderMethodForWeb.HtmlImage,
      );
    });

    test('host tanpa CORS lain tidak ikut tertarik', () {
      // Penjagaan terhadap daftar hitam yang melar: hanya drive.google.com.
      expect(
        jalurRenderWeb('https://lh3.googleusercontent.com/d/FILEID=w600'),
        ImageRenderMethodForWeb.HttpGet,
      );
    });
  });
}
