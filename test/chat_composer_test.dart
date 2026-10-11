// Mengunci tata letak bilah ketik obrolan (lib/widgets/chat_composer.dart).
//
// Yang dijaga di sini bukan "widgetnya muncul", melainkan satu hal yang sudah
// pernah rusak dan rusaknya tidak terlihat sebagai galat apa pun: LEBAR KOLOM
// KETIK.
//
// Sebelumnya gambar, lokasi, survei, dan stiker masing-masing punya tombol di
// luar kolom ketik. Setiap tombol memakan tepat 48 px, dan di grup milik admin
// keempatnya muncul sekaligus — kolom ketiknya tinggal 104 px di layar 360 px,
// yaitu sekitar 10 huruf sebelum teksnya bergulir. Tidak ada satu pun peringatan
// yang muncul; yang terlihat hanya kotak ketik yang terasa sesak.
//
// Karena itu tes pertama di bawah ini mematok LEBAR MINIMUM, bukan lebar yang
// kebetulan dihasilkan hari ini. Kalau seseorang menambah tombol kelima di luar
// kolom ketik, tes inilah yang menahannya.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/widgets/chat_composer.dart';

/// Layar sempit yang umum: Android 360 dp. Di sinilah bilahnya paling sesak.
const Size kLayarSempit = Size(360, 720);

Future<void> pumpComposer(
  WidgetTester tester, {
  bool isLocked = false,
  VoidCallback? onLampiran,
  VoidCallback? onStiker,
  VoidCallback? onKirim,
  Size layar = kLayarSempit,
}) async {
  await tester.binding.setSurfaceSize(layar);
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: layar),
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: ChatComposer(
              controller: TextEditingController(),
              focusNode: FocusNode(),
              isLocked: isLocked,
              onLampiran: onLampiran ?? () {},
              onStiker: onStiker ?? () {},
              onKirim: onKirim ?? () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Lebar kotak ketiknya, tempat teks sungguhan ditulis.
double lebarKolomKetik(WidgetTester tester) =>
    tester.getSize(find.byType(TextField)).width;

/// Tombolnya sendiri, bukan widget Tooltip yang dibungkusnya — `byTooltip`
/// mengembalikan yang terakhir, dan itu bukan IconButton.
IconButton tombol(WidgetTester tester, String tooltip) {
  return tester.widget<IconButton>(
    find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
  );
}

void main() {
  group('lebar kolom ketik', () {
    testWidgets('lega di layar 360 px — paling tidak 180 px', (tester) async {
      // Terukur 203 px saat tata letak ini ditulis, dari 104 px sebelumnya.
      // Ambangnya sengaja dipasang di 180, bukan 200: 203 terlalu mepet untuk
      // dijadikan patokan, dan yang perlu ditangkap bukan selisih beberapa px
      // melainkan regresi yang sesungguhnya — menambah satu tombol lagi DI LUAR
      // kolom ketik memakan 48 px, dan 155 px akan langsung tertangkap ambang
      // ini.
      await pumpComposer(tester);
      expect(lebarKolomKetik(tester), greaterThanOrEqualTo(180));
    });

    testWidgets('tidak menyusut oleh status terkunci', (tester) async {
      // Tombol yang dinonaktifkan tetap memakan lebarnya. Kalau suatu saat
      // tombolnya disembunyikan saat terkunci, lebarnya justru bertambah —
      // yang penting tidak berkurang, karena itu berarti ada tombol baru.
      await pumpComposer(tester);
      final terbuka = lebarKolomKetik(tester);

      await pumpComposer(tester, isLocked: true);
      expect(lebarKolomKetik(tester), terbuka);
    });

    testWidgets('hanya tiga tombol ikon di seluruh bilah', (tester) async {
      // Lampiran, stiker, dan kirim. Menambah yang keempat DI LUAR kolom ketik
      // adalah persis yang dulu mempersempitnya: tiap tombol 48 px, dan di
      // layar 360 px kolom ketiknya tinggal 104 px. Kalau suatu saat tombol
      // keempat memang perlu, ubah angka di bawah sambil memeriksa ulang tes
      // lebar di atas — jangan hanya menghapus tes ini.
      await pumpComposer(tester);
      expect(find.byType(IconButton), findsNWidgets(3));
    });
  });

  group('tombol', () {
    testWidgets('lampiran, stiker, dan kirim memanggil aksinya masing-masing', (tester) async {
      var lampiran = 0;
      var stiker = 0;
      var kirim = 0;
      await pumpComposer(
        tester,
        onLampiran: () => lampiran++,
        onStiker: () => stiker++,
        onKirim: () => kirim++,
      );

      await tester.tap(find.byTooltip('Lampiran'));
      await tester.tap(find.byTooltip('Kirim Stiker'));
      await tester.tap(find.byTooltip('Kirim'));
      await tester.pump();

      expect(lampiran, 1);
      expect(stiker, 1);
      expect(kirim, 1);
    });

    testWidgets('lampiran dan stiker mati saat terkunci, kirim tetap hidup', (tester) async {
      await pumpComposer(tester, isLocked: true);

      expect(tombol(tester, 'Lampiran').onPressed, isNull);
      expect(tombol(tester, 'Kirim Stiker').onPressed, isNull);
      // Tombol kirim sengaja tidak ikut ditahan: mengirim teks tidak
      // bertabrakan dengan unggahan gambar atau pencarian lokasi.
      expect(tombol(tester, 'Kirim').onPressed, isNotNull);
    });
  });
}
