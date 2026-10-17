// Mengunci pengawas kediaman (lib/utils/feed_visibility.dart).
//
// Inilah bagian yang salahnya tidak memunculkan galat: kiriman ditandai sudah
// dilihat padahal pemakainya hanya melintas cepat, atau tidak pernah ditandai
// padahal sudah dibaca lama. Keduanya baru terasa berbulan-bulan kemudian
// sebagai "kok linimasa tidak bergiliran".
//
// Diuji dengan jam palsu milik widget test: `tester.pump(durasi)` memajukan
// waktu dan menjalankan timer, tanpa perlu menunggu satu detik sungguhan.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/feed_visibility.dart';

void main() {
  testWidgets('terlihat 1 detik penuh menandai sekali', (tester) async {
    var kali = 0;
    final awas = PengawasDwell(
      jeda: const Duration(seconds: 1),
      onLihat: () => kali++,
    );

    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(milliseconds: 999));
    expect(kali, 0, reason: 'belum cukup lama');

    await tester.pump(const Duration(milliseconds: 2));
    expect(kali, 1);

    // Pelaporan "masih terlihat" berikutnya tidak menandai ulang.
    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(seconds: 2));
    expect(kali, 1);

    awas.dispose();
  });

  testWidgets('terlihat setengah detik lalu hilang tidak menandai', (tester) async {
    var kali = 0;
    final awas = PengawasDwell(
      jeda: const Duration(seconds: 1),
      onLihat: () => kali++,
    );

    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(milliseconds: 500));
    awas.perbarui(terlihat: false);
    await tester.pump(const Duration(seconds: 2));

    expect(kali, 0, reason: 'digulir keluar sebelum cukup lama');
    awas.dispose();
  });

  testWidgets('hitungan dimulai lagi dari nol setelah hilang lalu terlihat lagi',
      (tester) async {
    var kali = 0;
    final awas = PengawasDwell(
      jeda: const Duration(seconds: 1),
      onLihat: () => kali++,
    );

    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(milliseconds: 900));
    awas.perbarui(terlihat: false);
    await tester.pump(const Duration(milliseconds: 100));

    // 900 ms pertama tidak boleh dihitung: kediamannya terputus.
    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(milliseconds: 900));
    expect(kali, 0);

    await tester.pump(const Duration(milliseconds: 200));
    expect(kali, 1);
    awas.dispose();
  });

  testWidgets('batal menghentikan hitungan dan tidak menandai', (tester) async {
    var kali = 0;
    final awas = PengawasDwell(
      jeda: const Duration(seconds: 1),
      onLihat: () => kali++,
    );

    awas.perbarui(terlihat: true);
    await tester.pump(const Duration(milliseconds: 500));
    awas.batal();
    await tester.pump(const Duration(seconds: 2));

    expect(kali, 0);
    expect(awas.berjalan, isFalse);
    awas.dispose();
  });
}
