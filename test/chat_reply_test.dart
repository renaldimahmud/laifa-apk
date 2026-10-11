// Mengunci aturan kutipan balasan obrolan (lib/utils/chat_reply.dart).
//
// Yang paling penting di sini BUKAN panjang potongan atau rapi tidaknya teks,
// melainkan dua hal yang kalau meleset tidak memunculkan galat apa pun — hanya
// kebocoran yang tidak terlihat siapa pun:
//
// 1. Kutipan berbagi lokasi tidak boleh memuat koordinat. Fitur tarik-otomatis
//    lokasi 2 jam ada demi privasi; koordinat yang ikut tersalin ke kutipan
//    akan tersimpan permanen di database dan membatalkan fitur itu diam-diam.
// 2. Kutipan gambar tidak boleh memuat tautan berkasnya.
//
// Keduanya sulit terlihat saat menguji manual: kutipannya tampak wajar-wajar
// saja, karena `content` memang berisi "lat,lng" pada pesan lokasi.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/chat_reply.dart';

void main() {
  group('pratinjauKutipan', () {
    test('lokasi tidak pernah membocorkan koordinat atau tautan peta', () {
      final pratinjau = pratinjauKutipan(
        attachmentType: 'location',
        content: '-6.912345,107.609876',
        isDeleted: false,
        isLocationExpired: false,
      );

      expect(pratinjau, 'Lokasi');
      expect(pratinjau.contains('-6.91'), isFalse);
      expect(pratinjau.contains('map'), isFalse);
      expect(pratinjau.contains(','), isFalse);
    });

    test('gambar tidak pernah membocorkan tautan berkasnya', () {
      final pratinjau = pratinjauKutipan(
        attachmentType: 'image',
        // `content` pesan gambar berisi "Mengirim gambar"; tautan sesungguhnya
        // ada di attachment_url yang tidak pernah sampai ke fungsi ini.
        content: 'Mengirim gambar',
        isDeleted: false,
        isLocationExpired: false,
      );

      expect(pratinjau, 'Foto');
    });

    test('berkas memakai nama berkasnya', () {
      expect(
        pratinjauKutipan(
          attachmentType: 'file',
          content: 'laporan-ppkpt-2026.pdf',
          isDeleted: false,
          isLocationExpired: false,
        ),
        'laporan-ppkpt-2026.pdf',
      );
    });

    test('berkas tanpa nama tetap punya label', () {
      expect(
        pratinjauKutipan(
          attachmentType: 'file',
          content: '',
          isDeleted: false,
          isLocationExpired: false,
        ),
        'Berkas',
      );
    });

    test('pesan yang ditarik menampilkan keterangan, bukan isinya', () {
      expect(
        pratinjauKutipan(
          attachmentType: null,
          content: 'rahasia yang sudah ditarik',
          isDeleted: true,
          isLocationExpired: false,
        ),
        'Pesan ini telah ditarik',
      );
    });

    test('lokasi kedaluwarsa sama diperlakukan seperti pesan ditarik', () {
      // Kalau aturan ini tidak ikut, kutipan akan memperlihatkan "Lokasi" untuk
      // lokasi yang di layar sudah tampak ditarik.
      expect(
        pratinjauKutipan(
          attachmentType: 'location',
          content: '-6.9,107.6',
          isDeleted: false,
          isLocationExpired: true,
        ),
        'Pesan ini telah ditarik',
      );
    });

    test('baris baru diratakan jadi satu baris', () {
      expect(
        pratinjauKutipan(
          attachmentType: null,
          content: 'baris satu\nbaris dua\n\n  baris tiga  ',
          isDeleted: false,
          isLocationExpired: false,
        ),
        'baris satu baris dua baris tiga',
      );
    });

    test('teks panjang dipotong tepat di batas, berakhiran elipsis', () {
      final panjang = 'a' * (kBatasKutipan + 50);
      final pratinjau = pratinjauKutipan(
        attachmentType: null,
        content: panjang,
        isDeleted: false,
        isLocationExpired: false,
      );

      expect(pratinjau.length, kBatasKutipan + 1); // +1 untuk '…'
      expect(pratinjau.endsWith('…'), isTrue);
    });

    test('teks tepat sepanjang batas tidak dipotong', () {
      final pas = 'b' * kBatasKutipan;
      final pratinjau = pratinjauKutipan(
        attachmentType: null,
        content: pas,
        isDeleted: false,
        isLocationExpired: false,
      );

      expect(pratinjau, pas);
      expect(pratinjau.endsWith('…'), isFalse);
    });

    test('pesan teks kosong tetap menghasilkan kutipan kosong, bukan null', () {
      expect(
        pratinjauKutipan(
          attachmentType: null,
          content: null,
          isDeleted: false,
          isLocationExpired: false,
        ),
        '',
      );
    });
  });

  group('jenisKutipan', () {
    test('mengikuti jenis lampiran pesan asal', () {
      expect(
        jenisKutipan(attachmentType: null, isDeleted: false, isLocationExpired: false),
        'text',
      );
      expect(
        jenisKutipan(attachmentType: 'image', isDeleted: false, isLocationExpired: false),
        'image',
      );
      expect(
        jenisKutipan(attachmentType: 'file', isDeleted: false, isLocationExpired: false),
        'file',
      );
      expect(
        jenisKutipan(attachmentType: 'location', isDeleted: false, isLocationExpired: false),
        'location',
      );
      expect(
        jenisKutipan(attachmentType: 'poll', isDeleted: false, isLocationExpired: false),
        'poll',
      );
      expect(
        jenisKutipan(attachmentType: 'sticker', isDeleted: false, isLocationExpired: false),
        'sticker',
      );
    });

    test('kutipan survei memakai pertanyaannya sebagai pratinjau', () {
      // Pada pesan survei, `content` sengaja berisi pertanyaannya — jadi
      // kutipannya terbaca apa adanya tanpa aturan tambahan.
      expect(
        pratinjauKutipan(
          attachmentType: 'poll',
          content: 'Setuju masuk kelas jam berapa?',
          isDeleted: false,
          isLocationExpired: false,
        ),
        'Setuju masuk kelas jam berapa?',
      );
    });

    test('stiker menghasilkan label harfiah, bukan tautan gambarnya', () {
      // Sama bahayanya dengan gambar dan lokasi kalau dibiarkan: `content`
      // pada pesan stiker hanya berisi kata "Stiker" (diisi agar aplikasi versi
      // lama menampilkan sesuatu yang masuk akal), sedangkan tautan gambarnya
      // ada di `attachment_url` yang panjang. Kutipan yang menyalin tautan itu
      // akan memperbesar setiap baris yang membalas stiker tersebut.
      final pratinjau = pratinjauKutipan(
        attachmentType: 'sticker',
        content: 'Stiker',
        isDeleted: false,
        isLocationExpired: false,
      );

      expect(pratinjau, 'Stiker');
      expect(pratinjau.contains('http'), isFalse);
      expect(pratinjau.contains('.webp'), isFalse);
    });

    test('yang ditarik jadi "deleted", menang atas jenis lampirannya', () {
      expect(
        jenisKutipan(attachmentType: 'image', isDeleted: true, isLocationExpired: false),
        'deleted',
      );
      expect(
        jenisKutipan(attachmentType: 'location', isDeleted: false, isLocationExpired: true),
        'deleted',
      );
    });
  });

  group('kedaluwarsaLokasi', () {
    final dikirim = DateTime.utc(2026, 10, 12, 8, 0);

    test('belum 120 menit belum kedaluwarsa', () {
      expect(
        kedaluwarsaLokasi(
          createdAt: dikirim,
          now: dikirim.add(const Duration(minutes: 119)),
          attachmentType: 'location',
        ),
        isFalse,
      );
    });

    test('tepat 120 menit sudah kedaluwarsa', () {
      expect(
        kedaluwarsaLokasi(
          createdAt: dikirim,
          now: dikirim.add(const Duration(minutes: 120)),
          attachmentType: 'location',
        ),
        isTrue,
      );
    });

    test('pesan biasa tidak pernah dianggap lokasi kedaluwarsa', () {
      expect(
        kedaluwarsaLokasi(
          createdAt: dikirim,
          now: dikirim.add(const Duration(days: 30)),
          attachmentType: null,
        ),
        isFalse,
      );
    });

    test('waktu lokal dibandingkan sebagai UTC, bukan sebagai dinding jam', () {
      // createdAt selalu datang sebagai UTC dari server, tetapi pengujian
      // dilakukan di zona waktu apa pun — perbandingannya harus tetap benar.
      final lokal = dikirim.add(const Duration(hours: 7)).toLocal();
      expect(
        kedaluwarsaLokasi(
          createdAt: lokal,
          now: lokal.add(const Duration(minutes: 121)),
          attachmentType: 'location',
        ),
        isTrue,
      );
    });
  });

  group('labelPengirimKutipan', () {
    test('pesan sendiri selalu tertulis "Anda"', () {
      expect(labelPengirimKutipan(isMe: true, senderName: 'Renaldi Mahmud'), 'Anda');
    });

    test('pesan orang lain memakai namanya', () {
      expect(labelPengirimKutipan(isMe: false, senderName: 'Uci'), 'Uci');
    });

    test('nama kosong tidak menyisakan kutipan tanpa pengirim', () {
      expect(labelPengirimKutipan(isMe: false, senderName: '   '), 'Pengguna');
    });
  });
}
