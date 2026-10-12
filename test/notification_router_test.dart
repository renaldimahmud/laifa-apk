// Mengunci pembacaan payload notifikasi (lib/services/notification_router.dart).
//
// Yang dijaga di sini adalah payload itu sendiri, bukan tampilannya: notifikasi
// hanya dibunyikan SEKALI, dan kalau payload-nya salah baca, ketukan pemakainya
// mendarat di tempat yang keliru — atau tidak ke mana-mana, tanpa satu pun
// galat muncul. Payload yang isinya kosong pun harus ditolak di sini, bukan
// dibelokkan menjadi layar kosong.
//
// Bagian jaringan dan navigasinya tidak diuji di sini (keduanya butuh server
// dan pohon widget); yang diuji adalah keputusannya, yang seluruhnya murni.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/services/notification_router.dart';

void main() {
  group('Payload obrolan pribadi', () {
    test('membawa npm dan nama lawan bicaranya', () {
      final tujuan = NotificationRouter.uraiTujuan(
        NotificationRouter.payloadObrolan(npm: '3000', nama: 'Ujang Mulyanto'),
      );

      expect(tujuan, isNotNull);
      expect(tujuan!.jenis, NotificationRouter.kJenisObrolan);
      expect(tujuan.sasaran, '3000');
      expect(tujuan.nama, 'Ujang Mulyanto');
    });

    test('npm-nya dirapikan dari spasi', () {
      final tujuan = NotificationRouter.uraiTujuan(
        NotificationRouter.payloadObrolan(npm: '  2501040 ', nama: 'Nazwa'),
      );
      expect(tujuan!.sasaran, '2501040');
    });
  });

  group('Payload obrolan grup', () {
    test('membawa kunci ruang grup apa adanya', () {
      final tujuan = NotificationRouter.uraiTujuan(
        NotificationRouter.payloadGrup(
          roomId: 'group_3f2504e0-4f89-11d3-9a0c-0305e82c3301',
          nama: 'HMPS KP 2025',
        ),
      );

      expect(tujuan!.jenis, NotificationRouter.kJenisGrup);
      expect(tujuan.sasaran, 'group_3f2504e0-4f89-11d3-9a0c-0305e82c3301');
      expect(tujuan.nama, 'HMPS KP 2025');
    });
  });

  group('Payload komentar', () {
    test('membawa id kiriman dan id notifikasi', () {
      final tujuan = NotificationRouter.uraiTujuan(
        NotificationRouter.payloadKomentar(postId: '1234', notifId: 5678),
      );

      expect(tujuan!.jenis, NotificationRouter.kJenisKomentar);
      expect(tujuan.sasaran, '1234');
      expect(tujuan.notifId, '5678');
    });

    test('id notifikasi boleh tidak ada', () {
      final tujuan = NotificationRouter.uraiTujuan(
        NotificationRouter.payloadKomentar(postId: '1234'),
      );
      expect(tujuan!.notifId, isEmpty);
    });
  });

  group('Payload yang harus ditolak', () {
    test('kosong, null, dan bukan JSON', () {
      expect(NotificationRouter.uraiTujuan(null), isNull);
      expect(NotificationRouter.uraiTujuan(''), isNull);
      expect(NotificationRouter.uraiTujuan('   '), isNull);
      expect(NotificationRouter.uraiTujuan('bukan json'), isNull);
      expect(NotificationRouter.uraiTujuan('[1,2,3]'), isNull);
      expect(NotificationRouter.uraiTujuan('"teks"'), isNull);
    });

    test('jenis yang tidak dikenal', () {
      expect(NotificationRouter.uraiTujuan('{"jenis":"buku","id":"7"}'), isNull);
      expect(NotificationRouter.uraiTujuan('{}'), isNull);
    });

    test('sasarannya kosong — bukan alasan membuka layar kosong', () {
      expect(
        NotificationRouter.uraiTujuan(
          NotificationRouter.payloadObrolan(npm: '', nama: 'Tanpa NPM'),
        ),
        isNull,
      );
      expect(
        NotificationRouter.uraiTujuan(
          NotificationRouter.payloadGrup(roomId: '', nama: 'Grup'),
        ),
        isNull,
      );
      expect(
        NotificationRouter.uraiTujuan(
          NotificationRouter.payloadKomentar(postId: ''),
        ),
        isNull,
      );
    });

    test('payload yang belum lengkap tidak melempar', () {
      expect(NotificationRouter.uraiTujuan('{"jenis":"obrolan"}'), isNull);
      expect(NotificationRouter.uraiTujuan('{"jenis":"grup"}'), isNull);
      expect(NotificationRouter.uraiTujuan('{"jenis":"komentar"}'), isNull);
    });
  });

  group('Ketukan tanpa tujuan', () {
    test('buka() dengan payload tak dikenali tidak melempar', () async {
      await NotificationRouter.buka(null);
      await NotificationRouter.buka('');
      await NotificationRouter.buka('bukan json');
      await NotificationRouter.buka('{"jenis":"entah"}');
      // Tidak ada yang ditahan: tujuan yang tak dikenali memang dibuang.
      await NotificationRouter.prosesTertunda();
    });
  });
}
