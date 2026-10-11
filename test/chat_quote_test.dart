// Mengunci tata letak kotak kutipan balasan (lib/widgets/chat_quote.dart).
//
// Tes ini ada karena satu hal yang tidak kelihatan dari membaca kode: bilah
// aksen kutipan digambar sebagai anak Row dengan perataan `stretch`, dan Row
// seperti itu MENGELUH bila tinggi induknya tidak terbatas. Gelembung obrolan
// tingginya memang tidak terbatas — ia tumbuh mengikuti isinya. Kalau
// IntrinsicHeight-nya hilang, yang muncul bukan hasil yang jelek, melainkan
// layar merah di ruang obrolan.
//
// Kutipan yang ditarik juga diuji di sini: isinya harus diganti keterangan,
// bukan dibiarkan memperlihatkan teks yang seharusnya sudah hilang.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/widgets/chat_quote.dart';

/// Membungkus widget dalam kolom bertinggi bebas — persis situasi aslinya di
/// dalam gelembung obrolan.
Widget _bungkus(Widget child, {bool gelap = false}) {
  return MaterialApp(
    home: Scaffold(
      body: Align(
        alignment: Alignment.centerLeft,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [child],
        ),
      ),
    ),
  );
}

void main() {
  group('ChatQuoteBubble', () {
    testWidgets('menampilkan nama pengirim dan potongan isinya', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          const ChatQuoteBubble(
            label: 'Uci',
            preview: 'besok kumpul jam 9 ya',
            jenis: 'text',
            gelap: false,
          ),
        ),
      );

      expect(find.text('Uci'), findsOneWidget);
      expect(find.text('besok kumpul jam 9 ya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tersusun tanpa galat di dalam kolom bertinggi bebas', (tester) async {
      // Inilah pemeriksaan yang sesungguhnya: kalau bilah aksennya kehilangan
      // IntrinsicHeight, barisannya gagal disusun dan galatnya tertangkap di
      // sini, bukan di layar pengguna.
      await tester.pumpWidget(
        _bungkus(
          ChatQuoteBubble(
            label: 'Renaldi Mahmud',
            preview: List<String>.filled(6, 'teks yang cukup panjang').join(' '),
            jenis: 'text',
            gelap: true,
          ),
          gelap: true,
        ),
      );

      expect(tester.takeException(), isNull);
    });

    testWidgets('kutipan yang ditarik menyembunyikan isi aslinya', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          const ChatQuoteBubble(
            label: 'Uci',
            preview: 'isi rahasia yang sudah ditarik',
            jenis: 'deleted',
            gelap: false,
          ),
        ),
      );

      expect(find.text(kKutipanDitarik), findsOneWidget);
      expect(find.textContaining('isi rahasia'), findsNothing);
    });

    testWidgets('lampiran bergambar dapat ikon, teks biasa tidak', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          const ChatQuoteBubble(
            label: 'Uci',
            preview: 'Foto',
            jenis: 'image',
            gelap: false,
          ),
        ),
      );

      expect(find.byIcon(Icons.photo_outlined), findsOneWidget);
      expect(ikonJenisKutipan('text'), isNull);
      expect(ikonJenisKutipan('deleted'), isNull);
    });

    testWidgets('kutipan survei berikon survei', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          const ChatQuoteBubble(
            label: 'Uci',
            preview: 'Setuju masuk kelas jam berapa?',
            jenis: 'poll',
            gelap: false,
          ),
        ),
      );

      expect(find.byIcon(Icons.poll_outlined), findsOneWidget);
      expect(find.text('Setuju masuk kelas jam berapa?'), findsOneWidget);
    });

    testWidgets('ketukan diteruskan ke pemanggil', (tester) async {
      var diketuk = 0;
      await tester.pumpWidget(
        _bungkus(
          ChatQuoteBubble(
            label: 'Uci',
            preview: 'besok kumpul jam 9 ya',
            jenis: 'text',
            gelap: false,
            onTap: () => diketuk++,
          ),
        ),
      );

      await tester.tap(find.byType(ChatQuoteBubble));
      expect(diketuk, 1);
    });
  });

  group('ChatReplyBanner', () {
    testWidgets('menyebut sedang membalas siapa', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          ChatReplyBanner(
            label: 'Uci',
            preview: 'besok kumpul jam 9 ya',
            jenis: 'text',
            onClose: () {},
          ),
        ),
      );

      expect(find.text('Membalas Uci'), findsOneWidget);
      expect(find.text('besok kumpul jam 9 ya'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tanda silang memanggil pembatalan', (tester) async {
      var dibatalkan = 0;
      await tester.pumpWidget(
        _bungkus(
          ChatReplyBanner(
            label: 'Uci',
            preview: 'besok kumpul jam 9 ya',
            jenis: 'text',
            onClose: () => dibatalkan++,
          ),
        ),
      );

      await tester.tap(find.byIcon(Icons.close_rounded));
      expect(dibatalkan, 1);
    });

    testWidgets('lokasi dan berkas tetap terbaca jenisnya', (tester) async {
      await tester.pumpWidget(
        _bungkus(
          ChatReplyBanner(
            label: 'Anda',
            preview: 'Lokasi',
            jenis: 'location',
            onClose: () {},
          ),
        ),
      );
      expect(find.byIcon(Icons.location_on_outlined), findsOneWidget);

      await tester.pumpWidget(
        _bungkus(
          ChatReplyBanner(
            label: 'Anda',
            preview: 'laporan.pdf',
            jenis: 'file',
            onClose: () {},
          ),
        ),
      );
      expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
    });
  });
}
