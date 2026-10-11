import 'package:flutter/gestures.dart'
    show HorizontalDragGestureRecognizer, PointerDeviceKind, PointerPanZoomStartEvent;
import 'package:flutter/material.dart';

/// Pengenal geser yang menolak mouse.
///
/// Di web, menyeret di atas teks adalah cara menyeleksi teks. Kalau pengenal
/// ini ikut menerima mouse, kebiasaan itu yang rusak — dan menyeret gelembung
/// obrolan dengan mouse bukan gestur yang wajar ditemukan siapa pun.
///
/// Menolaknya di tingkat pengenal — bukan sekadar mengabaikan hasil geserannya
/// — membuatnya tidak pernah merebut arena gestur dari seleksi teks. Di PWA
/// sentuh geseran tetap berfungsi, karena jarinya bukan mouse.
class TanpaMouseHorizontalDragRecognizer extends HorizontalDragGestureRecognizer {
  @override
  bool isPointerAllowed(PointerEvent event) =>
      event.kind != PointerDeviceKind.mouse && super.isPointerAllowed(event);

  /// Pan/zoom trackpad juga ditolak, dan ini TIDAK ikut terjawab oleh
  /// [isPointerAllowed].
  ///
  /// Peristiwa pan/zoom dari trackpad masuk lewat jalur sendiri
  /// (`addAllowedPointerPanZoom`), dan bawaannya menerimanya selama jenis
  /// perangkatnya didukung. Akibatnya menggeser dua jari di atas trackpad
  /// terbaca sebagai geseran balas — persis kebiasaan "menggeser dengan
  /// penunjuk" yang justru sedang dilindungi komentar di atas.
  @override
  bool isPointerPanZoomAllowed(PointerPanZoomStartEvent event) => false;
}

/// Geser anaknya ke kanan untuk membalas, seperti WhatsApp.
///
/// Dipasang sekali pada pembangun daftar, bukan di dalam tiap bentuk gelembung:
/// dengan begitu teks, gambar, berkas, lokasi, dan pesan yang ditarik semuanya
/// mendapat gestur yang sama tanpa disalin berulang kali.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.enabled = true,
  });

  final Widget child;
  final VoidCallback onReply;

  /// Dimatikan saat mode tandai menyala, supaya geseran tidak bertabrakan
  /// dengan ketukan pemilihan.
  final bool enabled;

  /// Jarak yang harus dilampaui supaya balasan jadi.
  static const double batasLepas = 48;

  /// Geseran berhenti di sini. Gelembung milik sendiri menempel di tepi kanan,
  /// jadi geseran yang lebih jauh hanya akan mendorongnya keluar layar.
  static const double batasGeser = 72;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> with SingleTickerProviderStateMixin {
  /// Nilai 0 berarti masih ditarik penuh, 1 berarti sudah kembali ke tempatnya.
  late final AnimationController _kembali = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(() => setState(() {}));

  /// Geseran yang sudah ditempuh jari pada sentuhan yang SEDANG berjalan.
  ///
  /// Wajib dikembalikan ke posisi yang terlihat di awal tiap sentuhan. Kalau
  /// tidak, nilainya tertinggal dari geseran sebelumnya — dan karena inilah
  /// yang dibandingkan dengan [SwipeToReply.batasLepas], sentuhan berikunya
  /// hanya perlu bergerak dua piksel untuk dianggap balasan. Gelembungnya juga
  /// melompat sejauh geseran lama begitu disentuh.
  double _dariGeser = 0;

  /// Geseran yang terlihat sekarang: penuh saat ditarik, menyusut ke nol setelah
  /// dilepas.
  double get _geseran =>
      _dariGeser * (1 - Curves.easeOut.transform(_kembali.value));

  @override
  void dispose() {
    _kembali.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;

    return RawGestureDetector(
      gestures: <Type, GestureRecognizerFactory>{
        TanpaMouseHorizontalDragRecognizer:
            GestureRecognizerFactoryWithHandlers<TanpaMouseHorizontalDragRecognizer>(
          TanpaMouseHorizontalDragRecognizer.new,
          (recognizer) {
            recognizer
              ..onStart = (_) {
                _kembali.stop();
                // Dimulai dari geseran yang benar-benar terlihat sekarang,
                // bukan dari angka sisa sentuhan sebelumnya. Dua akibatnya,
                // keduanya penting: gelembungnya tidak melompat saat disentuh,
                // dan ambang [SwipeToReply.batasLepas] diukur dari nol lagi.
                _dariGeser = _geseran;
                _kembali.value = 0;
              }
              ..onUpdate = (details) {
                setState(() {
                  _dariGeser = (_dariGeser + details.delta.dx)
                      .clamp(0.0, SwipeToReply.batasGeser);
                });
              }
              ..onEnd = (_) {
                if (_dariGeser >= SwipeToReply.batasLepas) widget.onReply();
                _kembali.forward(from: 0);
              }
              ..onCancel = () => _kembali.forward(from: 0);
          },
        ),
      },
      child: Stack(
        children: [
          if (_geseran > 0)
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: Opacity(
                  opacity: (_geseran / SwipeToReply.batasLepas).clamp(0.0, 1.0),
                  child: const Padding(
                    padding: EdgeInsets.only(left: 6),
                    child: Icon(Icons.reply_rounded, size: 20, color: Color(0xFF0D47A1)),
                  ),
                ),
              ),
            ),
          // Transform, bukan tata letak: gelembung yang bergeser tidak boleh
          // mendorong baris lain atau mengubah tinggi daftar.
          Transform.translate(
            offset: Offset(_geseran, 0),
            child: widget.child,
          ),
        ],
      ),
    );
  }
}
