// Mengunci gestur geser-ke-kanan untuk membalas (lib/widgets/swipe_to_reply.dart).
//
// Dua hal yang tidak kelihatan saat mencoba aplikasi dengan jari:
//
// 1. Geseran PENDEK tidak boleh membalas. Tanpa ambang, menyenggol gelembung
//    sambil menggulir akan mengisi mode balas diam-diam, dan pengguna baru
//    sadar setelah pesannya terkirim membawa kutipan yang tidak diniatkan.
//
// 2. Geseran dengan MOUSE harus diabaikan sepenuhnya. Di web, menyeret di atas
//    teks adalah cara menyeleksi teks; kalau gelembung ikut menyerobot, yang
//    rusak adalah kebiasaan yang jauh lebih sering dipakai daripada membalas.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/widgets/swipe_to_reply.dart';

Widget _bungkus({required VoidCallback onReply, bool enabled = true}) {
  return MaterialApp(
    home: Scaffold(
      body: SwipeToReply(
        enabled: enabled,
        onReply: onReply,
        child: const SizedBox(
          key: ValueKey('gelembung'),
          width: 240,
          height: 48,
          child: ColoredBox(color: Color(0xFF0D47A1)),
        ),
      ),
    ),
  );
}

/// Menyeret [jarak] piksel ke kanan memakai jenis penunjuk tertentu.
Future<void> _geser(WidgetTester tester, double jarak, PointerDeviceKind kind) async {
  final tengah = tester.getCenter(find.byType(SwipeToReply));
  final gesture = await tester.startGesture(tengah, kind: kind);
  // Beberapa langkah kecil supaya pengenal drag benar-benar menganggapnya
  // geseran, bukan ketukan.
  for (var i = 0; i < 8; i++) {
    await gesture.moveBy(Offset(jarak / 8, 0));
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('geseran sentuh yang cukup jauh memicu balasan', (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++));

    await _geser(tester, 80, PointerDeviceKind.touch);

    expect(balasan, 1);
  });

  testWidgets('geseran pendek tidak memicu balasan', (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++));

    await _geser(tester, 20, PointerDeviceKind.touch);

    expect(balasan, 0);
  });

  // Geseran kedua di gelembung yang sama harus diukur dari nol lagi.
  //
  // Di aplikasi, gelembungnya ber-`ValueKey(msg.id)`, jadi State-nya — beserta
  // angka geseran yang tersimpan di dalamnya — bertahan melewati penyegaran
  // daftar pesan tiap dua detik. Kalau angkanya tidak direset, sentuhan
  // berikutnya hanya perlu bergerak dua piksel untuk dianggap balasan, dan
  // gelembungnya melompat sejauh geseran lama begitu disentuh. Tes lain tidak
  // menangkapnya karena masing-masing membangun widget baru lalu menggeser
  // sekali saja.
  testWidgets('geseran pendek tetap tidak memicu balasan setelah geseran penuh',
      (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++));

    await _geser(tester, 80, PointerDeviceKind.touch);
    expect(balasan, 1, reason: 'geseran pertama memang harus membalas');

    balasan = 0;
    await _geser(tester, 20, PointerDeviceKind.touch);

    expect(balasan, 0);
  });

  testWidgets('geseran dengan mouse diabaikan', (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++));

    await _geser(tester, 120, PointerDeviceKind.mouse);

    expect(balasan, 0);
  });

  testWidgets('geseran dengan pena tetap jalan', (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++));

    await _geser(tester, 80, PointerDeviceKind.stylus);

    expect(balasan, 1);
  });

  testWidgets('saat dimatikan, gesturnya tidak ada sama sekali', (tester) async {
    var balasan = 0;
    await tester.pumpWidget(_bungkus(onReply: () => balasan++, enabled: false));

    await _geser(tester, 200, PointerDeviceKind.touch);

    expect(balasan, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('anaknya benar-benar digambar', (tester) async {
    await tester.pumpWidget(_bungkus(onReply: () {}));

    expect(find.byKey(const ValueKey('gelembung')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
