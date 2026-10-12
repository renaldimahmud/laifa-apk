import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'dock_metrics.dart';

/// Cangkang pil kaca dock: latar blur, gradasi putih, garis tepi, dan bayangan.
/// Isinya — barisan tab — diserahkan ke pemanggil.
///
/// Sengaja dipisah dari layar linimasa supaya bentuknya bisa diuji langsung,
/// karena bentuknya pernah salah: pil dibungkus `Center` agar lebarnya dibatasi
/// di jendela lebar. Ternyata slot bottomNavigationBar diberi constraint
/// setinggi layar penuh, dan `Center` mengisi seluruh tinggi itu — pilnya
/// tampil di tengah layar, bukan menempel di dasar, dan body-nya terhimpit.
///
/// Maka bentuknya dijaga sederhana: SafeArea → Container bertinggi tetap → isi.
/// Jangan menambahkan pembungkus yang mengisi ruang (`Center`, `Align`,
/// `Expanded`, `FractionallySizedBox`) di antara keduanya tanpa `heightFactor`
/// atau tinggi eksplisit. Dikunci oleh test/mac_dock_test.dart.
class MacDockShell extends StatelessWidget {
  const MacDockShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      // SafeArea memakai nilai terbesar antara inset sistem dan minimum ini,
      // jadi dock tetap punya jarak di ponsel tanpa gesture bar. Perhitungan
      // yang sama dipakai dockClearance() untuk daftar di dalam tab.
      //
      // Jarak tepinya lebih lebar daripada sisi atas-bawahnya: kelima tab
      // berbagi lebar pil secara rata, jadi mempersempit pil berarti
      // merapatkan ikon — begitu juga dock macOS, yang lebarnya mengikuti
      // ikonnya, bukan melebar ke tepi layar.
      minimum: const EdgeInsets.fromLTRB(26, 0, 26, kDockBottomMargin),
      child: Container(
        // Bayangan dipasang di lapisan luar: ClipRRect di dalamnya akan
        // memotong bayangan apa pun yang digambar anaknya.
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kDockRadius),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.18),
              blurRadius: 26,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: const Color(0xFF0F172A).withValues(alpha: 0.05),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(kDockRadius),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: kDockBlurSigma, sigmaY: kDockBlurSigma),
            child: Container(
              height: kDockPillHeight,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(kDockRadius),
                // Putih lebih pekat di atas lalu menipis ke bawah: meniru
                // pantulan cahaya pada permukaan dock asli.
                //
                // Angkanya sengaja TIDAK pekat (dulu 0.86 -> 0.66). Di dock
                // macOS, yang menahan gambar di belakangnya adalah blur-nya,
                // bukan lapisan putihnya — putihnya hanya memberi warna susu
                // tipis di atas kaca. Menebalkan lapisan ini justru membuatnya
                // terbaca sebagai pil plastik, bukan kaca.
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.55),
                    Colors.white.withValues(alpha: 0.38),
                  ],
                ),
                // Garis tepi tetap lebih terang daripada isinya: di dock asli,
                // inilah pantulan yang menegaskan tepi kaca.
                border: Border.all(color: Colors.white.withValues(alpha: 0.60), width: 1),
              ),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}
