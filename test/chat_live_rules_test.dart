// Mengunci aturan cache obrolan (helper murni di chat_service.dart).
//
// Yang dijaga di sini tidak memunculkan galat kalau salah — yang terjadi hanya
// pesan yang hilang, dobel, atau layar yang terus dibangun ulang:
//
// 1. Pesan yang sama tidak boleh muncul dua kali (realtime dan pengambilan
//    berkala bisa mengirim baris yang sama).
// 2. Urutan harus memakai WAKTU, bukan teks: `created_at` bisa berbentuk
//    '...Z' atau '... +00:00', dan urutan abjadnya tidak sama.
// 3. Perubahan status baca TIDAK boleh membangun ulang daftar pesan — ruang
//    obrolan tidak menggambar status baca.
// 4. Hitungan grup wajib disaring per ruang oleh pemanggilnya; tanpa itu pesan
//    grup lain ikut terhitung dan tidak ada yang menyadarinya.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/models/chat_group.dart';
import 'package:perpus_stielm/services/chat_service.dart';

final DateTime dasar = DateTime.utc(2026, 10, 17, 12);

ChatMessage pesan(
  String id, {
  DateTime? waktu,
  String isi = 'halo',
  bool dibaca = false,
  String pengirim = '1111',
  String penerima = '2065',
  String? lampiran,
  String? tipeLampiran,
  bool disunting = false,
  bool ditarik = false,
  String? kutipan,
  String? pollId,
  String? productId,
}) {
  return ChatMessage(
    id: id,
    roomId: '1111_2065',
    senderNpm: pengirim,
    senderName: 'Pengirim',
    receiverNpm: penerima,
    receiverName: 'Penerima',
    content: isi,
    attachmentUrl: lampiran,
    attachmentType: tipeLampiran,
    isEdited: disunting,
    isDeleted: ditarik,
    isRead: dibaca,
    createdAt: waktu ?? dasar,
    replyToId: kutipan,
    pollId: pollId,
    productId: productId,
  );
}

void main() {
  group('gabungPesan', () {
    test('baris yang sama tidak dobel; versi terbaru menang', () {
      final hasil = ChatService.gabungPesan(
        [pesan('a', isi: 'lama'), pesan('b')],
        [pesan('a', isi: 'baru')],
      );

      expect(hasil.map((m) => m.id), ['a', 'b']);
      expect(hasil.first.content, 'baru');
    });

    test('urut naik menurut waktu, bukan urutan kedatangan', () {
      final hasil = ChatService.gabungPesan(
        [pesan('tengah', waktu: dasar.add(const Duration(minutes: 1)))],
        [
          pesan('akhir', waktu: dasar.add(const Duration(minutes: 2))),
          pesan('awal', waktu: dasar),
        ],
      );

      expect(hasil.map((m) => m.id), ['awal', 'tengah', 'akhir']);
    });

    test('batas menyimpan pesan TERBARU, bukan yang pertama datang', () {
      final hasil = ChatService.gabungPesan(
        [
          for (var i = 0; i < 5; i++)
            pesan('p$i', waktu: dasar.add(Duration(minutes: i))),
        ],
        const <ChatMessage>[],
        batas: 3,
      );

      expect(hasil.map((m) => m.id), ['p2', 'p3', 'p4']);
    });

    test('pesan lama tidak menggeser pesan baru dari jendela', () {
      final hasil = ChatService.gabungPesan(
        [pesan('baru', waktu: dasar.add(const Duration(minutes: 5)))],
        [pesan('lama', waktu: dasar)],
        batas: 1,
      );

      expect(hasil.map((m) => m.id), ['baru']);
    });

    test('masukan kosong menghasilkan daftar kosong', () {
      expect(ChatService.gabungPesan(const [], const []), isEmpty);
    });
  });

  group('pesanTampilanSama', () {
    test('objek baru dengan medan sama dianggap sama', () {
      expect(
        ChatService.pesanTampilanSama([pesan('a')], [pesan('a')]),
        isTrue,
      );
    });

    test('perubahan status baca DIABAIKAN (tidak perlu membangun ulang)', () {
      expect(
        ChatService.pesanTampilanSama([pesan('a')], [pesan('a', dibaca: true)]),
        isTrue,
      );
    });

    test('perubahan yang benar-benar digambar terdeteksi', () {
      void beda(ChatMessage kedua) {
        expect(
          ChatService.pesanTampilanSama([pesan('a')], [kedua]),
          isFalse,
          reason: 'seharusnya terdeteksi berbeda',
        );
      }

      beda(pesan('a', isi: 'isi lain'));
      beda(pesan('a', disunting: true));
      beda(pesan('a', ditarik: true));
      beda(pesan('a', lampiran: 'https://contoh/gambar.jpg'));
      beda(pesan('a', tipeLampiran: 'image'));
      beda(pesan('a', kutipan: 'x'));
      beda(pesan('a', pollId: 'poll-1'));
      beda(pesan('a', productId: 'produk-1'));
      beda(pesan('a', waktu: dasar.add(const Duration(seconds: 1))));
      beda(pesan('b'));
    });

    test('jumlah pesan berbeda berarti berbeda', () {
      expect(
        ChatService.pesanTampilanSama([pesan('a')], [pesan('a'), pesan('b')]),
        isFalse,
      );
    });
  });

  group('adaPesanMasukBelumDibaca', () {
    test('pesan masuk yang belum dibaca terdeteksi', () {
      expect(
        ChatService.adaPesanMasukBelumDibaca([pesan('a')], '2065'),
        isTrue,
      );
    });

    test('pesan yang sudah dibaca tidak dihitung', () {
      expect(
        ChatService.adaPesanMasukBelumDibaca([pesan('a', dibaca: true)], '2065'),
        isFalse,
      );
    });

    test('pesan grup (tanpa penerima) dan kiriman sendiri diabaikan', () {
      expect(
        ChatService.adaPesanMasukBelumDibaca([
          pesan('grup', penerima: ''),
          pesan('saya', pengirim: '2065', penerima: ''),
        ], '2065'),
        isFalse,
      );
    });

    test('spasi di sekitar User ID tidak mengubah hasil', () {
      expect(
        ChatService.adaPesanMasukBelumDibaca([pesan('a', penerima: ' 2065 ')], ' 2065 '),
        isTrue,
      );
    });
  });

  group('hitungan grup harus disaring per ruang', () {
    Map<String, dynamic> barisGrup(String room, String pengirim) => {
          'room_id': room,
          'sender_npm': pengirim,
          'receiver_npm': null,
          'created_at': dasar.toIso8601String(),
        };

    test('baris grup lain ikut terhitung bila pemanggil lalai menyaring', () {
      final semua = [
        barisGrup('group_a', '1111'),
        barisGrup('group_b', '2222'),
        barisGrup('group_a', '2065'), // kiriman sendiri: tidak dihitung
      ];
      final hanyaA =
          semua.where((r) => r['room_id'] == 'group_a').toList();

      expect(
        ChatService.groupUnreadCount(hanyaA, myNpm: '2065', lastReadAt: null),
        1,
      );
      // Inilah alasan ChatListLive WAJIB menyaring per keanggotaan.
      expect(
        ChatService.groupUnreadCount(semua, myNpm: '2065', lastReadAt: null),
        2,
      );
    });

    test('pesan yang lebih tua dari last_read_at dianggap terbaca', () {
      final rows = [
        barisGrup('group_a', '1111'),
      ];
      expect(
        ChatService.groupUnreadCount(
          rows,
          myNpm: '2065',
          lastReadAt: dasar.add(const Duration(minutes: 1)),
        ),
        0,
      );
    });
  });

  group('kunci ruang', () {
    test('kunci 1:1 dirapikan, diurutkan, dan digabung', () {
      expect(ChatService.getRoomId(' B ', 'a'), 'a_b');
      expect(ChatService.getRoomId('2065', '0101'), '0101_2065');
    });

    test('kunci grup berawalan group_ dan bisa dikembalikan', () {
      expect(groupChatRoomId('abc'), 'group_abc');
      expect(groupIdFromChatRoomId('group_abc'), 'abc');
      expect(groupIdFromChatRoomId('a_b'), isNull);
      expect(groupIdFromChatRoomId('group_'), isNull);
    });
  });
}
