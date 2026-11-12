/// Pemuat gambar jaringan untuk seluruh aplikasi.
///
/// Kenapa berkas ini ada: di PWA, `CachedNetworkImage` bawaannya memakai jalur
/// `ImageRenderMethodForWeb.HtmlImage`, yaitu `ui_web.createImageCodecFromUrl`
/// yang menggantungkan gambar pada elemen `<img>`. Mesin Flutter 3.47 masih
/// mengosongkan `src` elemen itu begitu handle `ui.Image` Dart terakhir dilepas
/// (`ImageElementImageSource._doClose` di engine, lihat flutter/flutter#191800),
/// padahal `SkPicture` yang masih ditahan RepaintBoundary — dan linimasa memang
/// menahannya, `addRepaintBoundaries: true` + `cacheExtent: 2500` — masih
/// menyimpan SkImage lazy dari elemen tersebut. Begitu picture itu di-raster
/// ulang setelah navigasi, teksturnya diunggah dari elemen kosong dan gambar
/// tercetak hitam atau tidak tercetak sama sekali. Itu sebabnya di PWA foto
/// linimasa berubah gelap/hilang tiap kali tombol kembali ditekan.
///
/// Di web karena itu gambar diambil sebagai byte lalu didekode (`HttpGet`):
/// hasilnya `SkImage` asli tanpa elemen `<img>`, jadi kebal masalah di atas.
/// Bonusnya `memCacheWidth`/`memCacheHeight` ikut berlaku — pada jalur
/// `HtmlImage` keduanya diabaikan sehingga setiap foto naik ke GPU seukuran
/// berkas aslinya.
///
/// Satu lagi yang wajib, dan letaknya BUKAN di berkas ini: `cached_network_image`
/// sebelum 4.0.5 mendekode ulang gambar statis setiap kali pendengar gambar
/// dipasang kembali. Itu terjadi justru pada kasus yang dilaporkan pengguna —
/// buka foto penuh layar, lalu kembali: daftar linimasa dibangun ulang, dan foto
/// lain di kiriman yang sama tampil kosong (paling parah di peramban Firefox
/// dan Safari). Versi 4.0.5 berhenti mendekode ulang; jangan turunkan batas
/// versinya di `pubspec.yaml`.
///
/// Android/iOS tidak tersentuh: pembaca IO (`_image_loader.dart` pada paket
/// `cached_network_image`) tidak pernah melihat parameter ini, jadi nilainya
/// benar-benar no-op di APK.
library;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

/// Host yang terpaksa tetap memakai jalur elemen `<img>`.
///
/// `drive.google.com/thumbnail?id=...` mengalihkan lintas asal (302) ke
/// `lh3.googleusercontent.com` dan respons pengalihannya tidak membawa
/// `Access-Control-Allow-Origin`, jadi permintaan ber-mode CORS ditolak
/// peramban. Sampul buku dan foto dosen memakai host ini; kalau dipaksa lewat
/// `HttpGet` keduanya berubah jadi ikon rusak di PWA. Di sini keduanya
/// dibiarkan persis seperti sebelumnya.
const List<String> _hostTanpaCors = ['drive.google.com'];

/// Memilih jalur render gambar untuk peramban.
///
/// Terbuka untuk tes (`test/net_image_test.dart`) supaya kebijakan host di
/// bawah ini terkunci; jangan dipanggil dari luar berkas ini.
@visibleForTesting
ImageRenderMethodForWeb jalurRenderWeb(String url) {
  if (_hostTanpaCors.any(url.contains)) {
    return ImageRenderMethodForWeb.HtmlImage;
  }
  return ImageRenderMethodForWeb.HttpGet;
}

ImageRenderMethodForWeb _jalurRender(String url) =>
    kIsWeb ? jalurRenderWeb(url) : ImageRenderMethodForWeb.HtmlImage;

/// Gambar dari jaringan, pintu masuk tunggal untuk seluruh aplikasi.
///
/// Nama parameternya sengaja sama dengan [CachedNetworkImage] supaya bisa
/// dipakai bergantian tanpa mengubah argumen di pemanggil. Perilaku placeholder,
/// animasi fade-in, penanganan galat, dan ukuran kotak seluruhnya tetap
/// dikerjakan [CachedNetworkImage]; yang berbeda hanya jalur render di web.
class NetImage extends StatelessWidget {
  final String imageUrl;
  final BoxFit? fit;
  final double? width;
  final double? height;
  final Alignment alignment;
  final int? memCacheWidth;
  final int? memCacheHeight;
  final Duration fadeInDuration;
  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;

  const NetImage({
    super.key,
    required this.imageUrl,
    this.fit,
    this.width,
    this.height,
    this.alignment = Alignment.center,
    this.memCacheWidth,
    this.memCacheHeight,
    this.fadeInDuration = const Duration(milliseconds: 500),
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    return CachedNetworkImage(
      imageUrl: imageUrl,
      fit: fit,
      width: width,
      height: height,
      alignment: alignment,
      memCacheWidth: memCacheWidth,
      memCacheHeight: memCacheHeight,
      fadeInDuration: fadeInDuration,
      placeholder: placeholder,
      errorWidget: errorWidget,
      imageRenderMethodForWeb: _jalurRender(imageUrl),
    );
  }
}

/// Padanan [NetImage] untuk tempat yang butuh [ImageProvider] mentah, misalnya
/// [DecorationImage] yang tidak menerima widget.
ImageProvider netImageProvider(String url) {
  return CachedNetworkImageProvider(
    url,
    imageRenderMethodForWeb: _jalurRender(url),
  );
}
