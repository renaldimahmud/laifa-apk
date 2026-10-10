// Mengunci angka kontrak dock kaca di layar linimasa (lib/widgets/dock_metrics.dart).
//
// Alasan tes ini ada: layar linimasa memakai `extendBody: true` supaya isi tab
// lewat di balik pil dock. Konsekuensinya daftar tidak lagi berhenti sendiri di
// atas dock, jadi setiap daftar harus menyisakan `dockClearance(context)` di
// bawahnya. Kalau angkanya berubah tanpa disadari — misalnya tinggi pil dinaikkan
// tapi ruang bawah daftar lupa ikut dinaikkan — item terakhir tiap daftar akan
// tersembunyi di balik kaca dan tidak bisa digulir ke tampilan. Tes ini menahan
// hubungan itu.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/widgets/dock_metrics.dart';

/// Mengukur dockClearance() dengan inset sistem bawah buatan.
Future<double> clearanceFor(WidgetTester tester, double systemInset) async {
  late double hasil;
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(viewPadding: EdgeInsets.only(bottom: systemInset)),
      child: Builder(
        builder: (context) {
          hasil = dockClearance(context);
          return const SizedBox.shrink();
        },
      ),
    ),
  );
  return hasil;
}

void main() {
  test('isi satu item dock muat di dalam pil', () {
    // _DockItemState menyusun ikon + jarak + titik penanda, dan angkanya
    // berasal dari berkas ini. Kalau ikonnya diperbesar tanpa menaikkan pilnya,
    // isinya melebihi pil — di perangkat pengguna itu tampak sebagai garis
    // kuning-hitam, bukan sekadar kurang enak dilihat.
    const double ruangDalamPil = kDockPillHeight - 2; // garis tepi kaca 1 px x 2
    expect(
      kDockItemContentHeight,
      lessThanOrEqualTo(ruangDalamPil),
      reason: 'kDockIconSize terlalu besar untuk kDockPillHeight',
    );
  });

  test('ikon besar tidak boleh menambah tinggi pil lebih dari 8 px', () {
    // Ikonnya naik dari 30 ke 52 px, tetapi tingginya harus dibayar oleh baris
    // label huruf yang dihapus (18 px) — bukan dengan menumbuhkan pilnya.
    // Angka 76 adalah tinggi pil saat labelnya masih ada; ambang ini menahan
    // perubahan berikutnya supaya tidak diam-diam memakan layar lebih banyak.
    expect(kDockPillHeight, lessThanOrEqualTo(84));
    expect(kDockIconSize, greaterThanOrEqualTo(44));
  });

  testWidgets('tanpa gesture bar: 102 px (80 tinggi pil + 10 margin + 12 napas)', (tester) async {
    expect(await clearanceFor(tester, 0), 102);
  });

  testWidgets('selalu menutupi tinggi pil ditambah margin bawahnya', (tester) async {
    for (final inset in <double>[0, 10, 24, 34, 48]) {
      final clearance = await clearanceFor(tester, inset);
      expect(
        clearance,
        greaterThanOrEqualTo(kDockPillHeight + kDockBottomMargin),
        reason: 'inset $inset: daftar akan berhenti di balik kaca',
      );
    }
  });

  testWidgets('ikut tumbuh saat pil mengambang di atas gesture bar', (tester) async {
    // Di ponsel berinset 34 px, dock naik 34 px dari tepi bawah — bukan 10 px
    // seperti di ponsel biasa — jadi daftar harus mundur 24 px lebih banyak.
    // Inilah yang dulu tidak tertangani karena angkanya dipatok 90.
    expect(await clearanceFor(tester, 34), kDockPillHeight + 34 + 12);
    expect(await clearanceFor(tester, 48), kDockPillHeight + 48 + 12);
  });

  testWidgets('inset kecil di bawah margin tetap memakai margin pil', (tester) async {
    // SafeArea memakai nilai terbesar, jadi inset 4 px tidak boleh membuat dock
    // menempel ke tepi bawah layar.
    expect(await clearanceFor(tester, 4), 102);
  });
}
