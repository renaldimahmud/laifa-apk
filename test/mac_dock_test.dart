// Mengunci bentuk cangkang dock (lib/widgets/mac_dock.dart).
//
// Alasan tes ini ada: pil dock sempat tampil di tengah layar, bukan menempel di
// dasar, dan body-nya ikut terhimpit. Penyebabnya pembungkus `Center` yang
// dipakai untuk membatasi lebar pil di jendela lebar: slot bottomNavigationBar
// diberi constraint setinggi layar penuh, dan `Center` mengisi seluruh tinggi
// itu. Tes pertama memastikan bentuk sekarang menempel di dasar dan tingginya
// hanya setinggi pil; tes kedua memaku perilaku Flutter yang jadi jebakannya,
// supaya jangan sampai terpasang lagi.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/widgets/dock_metrics.dart';
import 'package:perpus_stielm/widgets/mac_dock.dart';

void main() {
  testWidgets('pil dock menempel di dasar, tingginya hanya setinggi pil', (tester) async {
    final kunciIsi = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: const SizedBox.expand(),
          bottomNavigationBar: MacDockShell(
            child: SizedBox(key: kunciIsi, height: kDockPillHeight),
          ),
        ),
      ),
    );

    final scaffold = tester.getRect(find.byType(Scaffold));
    final shell = tester.getRect(find.byType(MacDockShell));
    final isi = tester.getRect(find.byKey(kunciIsi));

    // Menempel di dasar layar — bukan terdorong ke tengah.
    expect(shell.bottom, scaffold.bottom);
    // Tingginya hanya pil ditambah margin bawahnya, bukan setinggi layar.
    expect(shell.height, kDockPillHeight + kDockBottomMargin);
    // Isi pil tidak ikut melar, tingginya tetap seperti yang diminta pemanggil
    // — dikurangi 2 px karena garis tepi kaca 1 px di sisi atas dan bawah.
    expect(isi.height, kDockPillHeight - 2);
  });

  testWidgets('jebakan yang dihindari: Center di slot bottomNavigationBar melar setinggi layar',
      (tester) async {
    final kunciIsi = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: Center(
            child: SizedBox(key: kunciIsi, height: kDockPillHeight, width: 120),
          ),
        ),
      ),
    );

    final layar = tester.getSize(find.byType(Scaffold));
    final isi = tester.getRect(find.byKey(kunciIsi));

    // Ini perilaku Flutter, bukan keinginan kita — dan inilah yang dulu membuat
    // dock tampil di tengah. Kalau suatu saat Flutter mengubahnya, tes ini yang
    // memberi tahu lebih dulu, bukan kejutan di perangkat pengguna.
    expect(isi.center.dy, closeTo(layar.height / 2, 1));
    expect(tester.getSize(find.byType(Center)).height, greaterThan(kDockPillHeight * 2));
  });
}
