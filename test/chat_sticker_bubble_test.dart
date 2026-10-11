// Mengunci gelembung stiker (lib/widgets/chat_sticker_bubble.dart).
//
// Yang diuji di sini adalah hal-hal yang hanya muncul saat widgetnya benar-benar
// disusun: ukuran kotaknya, dan bahwa stiker memang TIDAK bisa diketuk. Aturan
// ukurannya sendiri dikunci terpisah di test/sticker_rules_test.dart.
//
// Gambarnya sengaja TIDAK ikut diuji. Di `flutter_test` pengelola cache gambar
// butuh plugin asli (path_provider) yang tidak ada, jadi yang muncul adalah
// galat plugin — bukan perilaku aplikasi. Yang dijaga di sini justru yang tidak
// bergantung pada gambar.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/sticker_rules.dart';
import 'package:perpus_stielm/widgets/chat_sticker_bubble.dart';

const String kUrlStiker = 'https://contoh.test/stickers/kucing.webp';

Future<void> pumpBubble(
  WidgetTester tester,
  Widget bubble, {
  Size layar = const Size(800, 600),
}) async {
  await tester.binding.setSurfaceSize(layar);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: layar),
      child: MaterialApp(home: Scaffold(body: Center(child: bubble))),
    ),
  );
  // Sampai animasi pudarnya selesai, supaya tata letaknya sudah mapan.
  await tester.pumpAndSettle();
}

/// Kotak terluar milik gelembungnya — anak pertama ChatStickerBubble.
SizedBox kotakStiker(WidgetTester tester) {
  return tester.widget<SizedBox>(
    find
        .descendant(
          of: find.byType(ChatStickerBubble),
          matching: find.byType(SizedBox),
        )
        .first,
  );
}

void main() {
  group('ukuran', () {
    testWidgets('kotaknya persegi dan lebarnya mengikuti aturan', (tester) async {
      await pumpBubble(
        tester,
        const ChatStickerBubble(imageUrl: kUrlStiker),
        layar: const Size(800, 600),
      );

      final kotak = kotakStiker(tester);
      expect(kotak.width, sisiStiker(lebarLayar: 800));
      expect(kotak.height, kotak.width, reason: 'kotak stiker harus persegi');
    });

    testWidgets('mengecil di layar sempit', (tester) async {
      await pumpBubble(
        tester,
        const ChatStickerBubble(imageUrl: kUrlStiker),
        layar: const Size(300, 600),
      );

      final kotak = kotakStiker(tester);
      expect(kotak.width, lessThan(140));
      expect(kotak.width, sisiStiker(lebarLayar: 300));
    });
  });

  group('stiker sengaja tidak bisa diketuk', () {
    // Ini keputusan, bukan kelalaian: berbeda dengan lampiran gambar, mengetuk
    // stiker tidak membuka tampilan penuh layar. Stiker dibuat untuk dibaca
    // sekilas di dalam percakapan. Kalau seseorang menambahkan kembali
    // `onTap` di sini tanpa sengaja, tes inilah yang menahannya.
    testWidgets('tidak ada gestur apa pun di dalam gelembungnya', (tester) async {
      await pumpBubble(tester, const ChatStickerBubble(imageUrl: kUrlStiker));

      expect(
        find.descendant(
          of: find.byType(ChatStickerBubble),
          matching: find.byType(GestureDetector),
        ),
        findsNothing,
      );
    });

    testWidgets('mengetuknya tidak melakukan apa-apa dan tidak melempar', (tester) async {
      await pumpBubble(tester, const ChatStickerBubble(imageUrl: kUrlStiker));

      await tester.tap(find.byType(ChatStickerBubble), warnIfMissed: false);
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });

  group('tekan lama tetap sampai ke pemanggil', () {
    // Meniru persis susunan di `_buildChatBubble`: pembungkus opaque yang
    // memegang tekan lama, dengan gelembung stiker sebagai anaknya.
    //
    // Yang diuji di sini adalah ASLINYA, bukan gaya penulisannya: stiker tidak
    // punya gestur dan gambarnya dibungkus IgnorePointer selama dimuat, jadi
    // tanpa `HitTestBehavior.opaque` pada pembungkusnya tidak ada satu pun
    // bagian blok itu yang menerima sentuhan — tekan lama untuk membalas mati
    // tepat di bagian yang paling wajar ditekan, dan tidak ada galat apa pun
    // yang menunjukkannya.
    testWidgets('tekan lama pada gambarnya memicu callback', (tester) async {
      var ditekanLama = 0;
      await pumpBubble(
        tester,
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => ditekanLama++,
          child: const ChatStickerBubble(imageUrl: kUrlStiker),
        ),
      );

      // `warnIfMissed: false` disengaja, dan bukan untuk membungkam peringatan
      // yang mengganggu: peringatan itu memang benar dan justru menguatkan
      // yang sedang diuji. Kotak ChatStickerBubble sendiri TIDAK ikut masuk
      // hasil hit test — yang menerima sentuhan adalah RenderPointerListener
      // milik pembungkus opaque di atasnya. Kalau suatu saat peringatan ini
      // hilang dengan sendirinya, artinya gelembungnya mulai menyerap
      // sentuhan sendiri — dan itu tanda seseorang menambahkan gestur ke
      // dalamnya.
      await tester.longPress(find.byType(ChatStickerBubble), warnIfMissed: false);
      await tester.pump();

      expect(ditekanLama, 1);
    });
  });
}
