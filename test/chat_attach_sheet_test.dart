// Mengunci lembar lampiran obrolan (lib/screens/chat_attach_sheet.dart).
//
// Yang paling penting di sini adalah pilihan SURVEI: ia hanya boleh muncul
// untuk admin grup. Menampilkannya kepada anggota biasa bukan sekadar tata
// letak yang salah — anggotanya akan menekannya, berharap bisa membuat survei,
// lalu ditolak tanpa penjelasan. Pilihan yang pasti gagal lebih baik tidak
// ditawarkan sama sekali.
//
// Pilihan lain diuji lewat nilai yang benar-benar diterima pemanggilnya, sebab
// layar obrolan memakai nilai itu untuk menentukan aksi mana yang dijalankan.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/screens/chat_attach_sheet.dart';

/// Penampung hasil. Perlu objek tersendiri, bukan sekadar variabel lokal:
/// nilainya baru terisi SESUDAH pengguna menekan, jauh setelah fungsi pembuka
/// selesai berjalan.
class PenangkapHasil {
  JenisLampiran? nilai;
  bool sudahSelesai = false;
}

Future<PenangkapHasil> bukaLembar(
  WidgetTester tester, {
  required bool bolehSurvei,
}) async {
  final penangkap = PenangkapHasil();
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () async {
                penangkap.nilai = await showChatAttachSheet(
                  context: context,
                  bolehSurvei: bolehSurvei,
                );
                penangkap.sudahSelesai = true;
              },
              child: const Text('buka'),
            ),
          ),
        ),
      ),
    ),
  );

  await tester.tap(find.text('buka'));
  await tester.pumpAndSettle();
  return penangkap;
}

void main() {
  testWidgets('anggota biasa tidak ditawari Survei', (tester) async {
    await bukaLembar(tester, bolehSurvei: false);

    expect(find.text('Gambar'), findsOneWidget);
    expect(find.text('Lokasi'), findsOneWidget);
    expect(find.text('Survei'), findsNothing);
  });

  testWidgets('admin grup ditawari Survei', (tester) async {
    await bukaLembar(tester, bolehSurvei: true);
    expect(find.text('Survei'), findsOneWidget);
  });

  testWidgets('tiap pilihan mengembalikan jenisnya masing-masing', (tester) async {
    const daftar = <(String, JenisLampiran)>[
      ('Gambar', JenisLampiran.gambar),
      ('Lokasi', JenisLampiran.lokasi),
      ('Survei', JenisLampiran.survei),
    ];

    for (final (judul, diharapkan) in daftar) {
      final penangkap = await bukaLembar(tester, bolehSurvei: true);

      await tester.tap(find.text(judul));
      await tester.pumpAndSettle();

      expect(penangkap.sudahSelesai, isTrue, reason: '$judul tidak menutup lembar');
      expect(penangkap.nilai, diharapkan);
    }
  });

  testWidgets('menutup tanpa memilih mengembalikan null', (tester) async {
    final penangkap = await bukaLembar(tester, bolehSurvei: true);

    // Menekan area gelap di luar lembar menutupnya.
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    expect(penangkap.sudahSelesai, isTrue);
    expect(penangkap.nilai, isNull);
  });
}
