// Pengawas "kiriman benar-benar terlihat" — murni Dart, tanpa Flutter.
//
// Dipisahkan dari layar karena inilah bagian yang salahnya TIDAK memunculkan
// galat: yang terjadi hanyalah kiriman ditandai sudah dilihat padahal pemakainya
// hanya melintas cepat, atau sebaliknya tidak pernah ditandai. Keduanya baru
// terlihat berbulan-bulan kemudian sebagai "kok linimasa tidak bergiliran".
//
// Aturannya: kiriman dianggap dilihat hanya bila terlihat terus-menerus selama
// [jeda]. Begitu ia turun di bawah ambang (digulir keluar, tab lain dibuka,
// aplikasi ke latar), timer dibatalkan — bukan dijeda.

import 'dart:async';

class PengawasDwell {
  PengawasDwell({required this.jeda, required this.onLihat});

  /// Lama kiriman harus tampil tanpa terputus sebelum ditandai.
  final Duration jeda;

  /// Dipanggil SEKALI ketika syaratnya terpenuhi.
  final void Function() onLihat;

  Timer? _timer;

  /// Sudah pernah menandai. Satu pengawas = satu tanda; pemakaian berikutnya
  /// memakai pengawas baru — di layar, pengawas dibuang begitu kirimannya
  /// keluar layar, jadi kedatangan berikutnya memulai hitungan dari nol.
  bool _selesai = false;

  /// true bila hitungan sedang berjalan.
  bool get berjalan => _timer != null;

  /// true bila sudah menandai.
  bool get selesai => _selesai;

  /// Melaporkan keadaan terlihat/tidak terlihat yang terbaru.
  void perbarui({required bool terlihat}) {
    if (_selesai) return;
    if (!terlihat) {
      batal();
      return;
    }
    if (_timer != null) return; // sudah menghitung, jangan ulang dari nol
    _timer = Timer(jeda, () {
      _timer = null;
      _selesai = true;
      onLihat();
    });
  }

  void batal() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => batal();
}
