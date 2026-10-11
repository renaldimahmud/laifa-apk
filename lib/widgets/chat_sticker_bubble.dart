import 'package:flutter/material.dart';

import '../utils/sticker_rules.dart';
import 'net_image.dart';

/// Gelembung stiker di dalam riwayat obrolan.
///
/// Bentuknya sengaja TIDAK seperti gelembung pesan lain: tanpa balon warna,
/// tanpa tepi, tanpa bayangan. Stiker sudah punya latar transparan sendiri, dan
/// menaruhnya di atas balon biru/putih membuat gambarnya terlihat seperti
/// ditempel di atas kotak — bukan seperti stiker. Ini juga yang membuat stiker
/// kiriman sendiri dan kiriman orang lain tetap terlihat sama.
///
/// **Sengaja TIDAK bisa diketuk.** Berbeda dengan lampiran gambar, mengetuk
/// stiker tidak membuka tampilan penuh layar. Stiker memang dibuat untuk
/// dibaca sekilas di dalam percakapan, dan memperbesarnya justru menambah
/// langkah untuk hal yang tidak perlu. Karena itu widget ini tidak punya
/// `onTap` sama sekali — bukan sekadar tidak diisi — supaya tidak ada yang
/// menambahkannya kembali tanpa sengaja.
///
/// Kotaknya dipatok PERSEGI dengan `BoxFit.contain`. Stiker punya rasio yang
/// berbeda-beda, dan membiarkan tingginya mengikuti gambarnya membuat riwayat
/// obrolan melompat-lompat setiap kali ada gambar selesai dimuat.
///
/// Tidak memanggil layanan apa pun, sehingga bisa diuji tanpa Supabase
/// (lihat test/chat_sticker_bubble_test.dart).
class ChatStickerBubble extends StatelessWidget {
  const ChatStickerBubble({
    super.key,
    required this.imageUrl,
    this.maksLebar = 140,
  });

  final String imageUrl;

  /// Batas sisi kotaknya. Pemanggil menurunkannya di layar sempit supaya
  /// gambarnya tidak menabrak nama pengirim di obrolan grup.
  final double maksLebar;

  @override
  Widget build(BuildContext context) {
    // Di layar sempit, stiker ikut mengecil. Tanpa ini, di obrolan grup ia
    // mengambil hampir seluruh lebar dan nama pengirim di atasnya terdesak.
    // Aturannya ada di sticker_rules.dart supaya bisa dikunci unit test.
    final sisi = sisiStiker(
      lebarLayar: MediaQuery.sizeOf(context).width,
      maksLebar: maksLebar,
    );
    final dpr = MediaQuery.devicePixelRatioOf(context);

    return SizedBox(
      width: sisi,
      height: sisi,
      child: NetImage(
        imageUrl: imageUrl,
        fit: BoxFit.contain,
        // Ukuran dekode dipatok ke sisi tampilnya, bukan ke ukuran berkas.
        // Stiker 512px yang digambar 140px tidak perlu naik ke GPU seukuran
        // aslinya — di PWA parameter ini benar-benar berlaku karena NetImage
        // memakai jalur HttpGet, bukan elemen <img>.
        memCacheWidth: (sisi * dpr).round(),
        memCacheHeight: (sisi * dpr).round(),
        errorWidget: (_, __, ___) => _gagalMuat(),
      ),
    );
  }

  /// Pengganti bila gambarnya tidak bisa dimuat — misalnya stiker sudah
  /// terhapus dari penyimpanan. Ditulis apa adanya supaya tidak tampak seperti
  /// aplikasi yang rusak, dan tetap memakai ukuran kotak yang sama sehingga
  /// riwayat obrolan tidak bergeser.
  Widget _gagalMuat() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.broken_image_outlined, size: 22, color: Colors.grey.shade500),
          const SizedBox(height: 4),
          Text(
            'Stiker tidak\nbisa dimuat',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, height: 1.25, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
