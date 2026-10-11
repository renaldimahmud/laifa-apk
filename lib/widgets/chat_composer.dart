import 'package:flutter/material.dart';

/// Bilah ketik pesan di ruang obrolan.
///
/// Bentuknya dirancang dengan satu patokan: **kolom ketik tidak boleh berebut
/// lebar dengan deretan ikon.**
///
/// Sebelumnya gambar, lokasi, dan survei masing-masing punya tombol sendiri di
/// sebelah kiri kolom ketik. Setiap tombol memakan tepat 48 px, dan di grup
/// milik admin — tempat keempatnya muncul sekaligus — kolom ketiknya tinggal
/// 104 px di layar 360 px, yaitu sekitar 10 huruf sebelum teksnya bergulir.
/// Menambah stiker sebagai tombol tersendiri membuatnya makin sempit.
///
/// Sekarang yang tersisa di luar kolom ketik hanya DUA tombol:
///
///     [ 📎 ]  [ Tulis pesan...            🙂 ]  [ ➤ ]
///
///   * `📎` membuka lembar lampiran berlabel (Gambar / Lokasi / Survei).
///     Label dipakai, bukan deretan ikon telanjang: "Bagikan Lokasi" langsung
///     terbaca, sedangkan ikon peta harus ditebak lebih dulu. Lembar ini juga
///     memuat keterangan singkat tiap pilihan, dan Survei hanya muncul untuk
///     admin grup.
///   * `🙂` menyatu DI DALAM kotak ketik, di tepi kanan, tempat yang sama
///     dengan tombol serupa di aplikasi pesan lain. Karena berada di dalam
///     kotak, ia tidak mempersempit bilahnya — hanya menempel di ujung baris
///     tempat teks memang sudah harus berhenti.
///
/// Hasilnya kolom ketiknya lebih dari dua kali lebih lega, dan yang lebih
/// penting: menambah jenis lampiran baru tidak lagi memakan lebarnya. Cukup
/// tambah satu baris di lembar lampiran.
///
/// Tidak memanggil layanan apa pun — semua aksi lewat callback, sehingga tata
/// letaknya bisa diuji tanpa Supabase (lihat test/chat_composer_test.dart).
class ChatComposer extends StatelessWidget {
  const ChatComposer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.isLocked,
    required this.onLampiran,
    required this.onStiker,
    required this.onKirim,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Menahan tombol lampiran dan stiker selama ada unggahan atau pencarian
  /// lokasi yang sedang berjalan. Tombol kirim sengaja tidak ikut ditahan:
  /// menahan tombol yang tidak melakukan apa-apa saat kotaknya kosong hanya
  /// membuat bilahnya terlihat rusak.
  final bool isLocked;

  final VoidCallback onLampiran;
  final VoidCallback onStiker;
  final VoidCallback onKirim;

  static const Color _aksen = Color(0xFF0D47A1);

  /// Lebar satu tombol ikon bawaan Flutter. Dipakai di tes tata letak.
  static const double sisiTombol = 48;

  @override
  Widget build(BuildContext context) {
    final warna = isLocked ? Colors.grey : _aksen;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: Theme.of(context).cardColor,
      child: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: IconButton(
                // Penjepit kertas, bukan tanda "+". Keduanya sama-sama lazim,
                // tetapi penjepit kertas sudah berarti "lampiran" bagi hampir
                // semua orang tanpa perlu ditebak — dan ikon yang sama dipakai
                // di kepala lembar lampirannya, sehingga keduanya terbaca
                // sebagai satu hal.
                icon: Icon(Icons.attach_file_rounded, color: warna),
                tooltip: 'Lampiran',
                onPressed: isLocked ? null : onLampiran,
              ),
            ),
            Expanded(child: _kolomKetik(warna)),
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: IconButton(
                icon: Icon(Icons.send_rounded, color: warna),
                tooltip: 'Kirim',
                onPressed: onKirim,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kolomKetik(Color warna) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              keyboardType: TextInputType.multiline,
              minLines: 1,
              maxLines: 5,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Tulis pesan...',
                hintStyle: TextStyle(color: Colors.grey, fontSize: 13.5),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.fromLTRB(14, 10, 4, 10),
              ),
            ),
          ),
          // Tombol stiker tinggal DI DALAM kotak ketik. Ukurannya dijepit 40 px
          // (bawaan Flutter 48) supaya kotaknya tidak ikut meninggi saat
          // pesannya satu baris.
          Padding(
            padding: const EdgeInsets.only(right: 3, bottom: 3),
            child: IconButton(
              icon: Icon(Icons.emoji_emotions_outlined, color: warna, size: 22),
              tooltip: 'Kirim Stiker',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              onPressed: isLocked ? null : onStiker,
            ),
          ),
        ],
      ),
    );
  }
}
