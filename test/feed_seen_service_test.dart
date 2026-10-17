// Mengunci layanan jejak "sudah dilihat" (lib/services/feed_seen_service.dart).
//
// Yang dijaga:
// 1. Kunci per User ID, dan SATU instance per User ID — beranda muncul di
//    beberapa layar sekaligus, dan peta per-layar akan saling menimpa.
// 2. Penulisan ditunda: menggulir satu layar penuh menandai belasan kiriman,
//    dan menulis ke disk belasan kali dalam beberapa detik itu pemborosan.
// 3. Jejak tidak tumbuh tanpa batas.
// 4. Data rusak di disk diperlakukan sebagai jejak kosong, bukan galat.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/services/feed_seen_service.dart';
import 'package:perpus_stielm/utils/feed_seen_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    FeedSeenService.lupakanSemua();
  });

  tearDown(FeedSeenService.lupakanSemua);

  test('satu instance per User ID, dan npm dirapikan', () async {
    final satu = FeedSeenService.untuk('1001');
    final dua = FeedSeenService.untuk('  1001 ');
    expect(identical(satu, dua), isTrue);

    satu.tandai('7', DateTime.utc(2026, 10, 17));
    await satu.flush();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('seen_feed_posts_1001'), isNotNull);
    // Pengguna lain tidak ikut terisi.
    expect(FeedSeenService.untuk('1002').jejak, isEmpty);
  });

  test('muat memulihkan jejak yang sudah tersimpan', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'seen_feed_posts_1001': '{"3":"2026-10-17T00:00:00.000Z"}',
    });

    final layanan = FeedSeenService.untuk('1001');
    await layanan.muat();

    expect(layanan.jejak.keys, ['3']);
    expect(layanan.jejak['3'], DateTime.utc(2026, 10, 17));
  });

  test('menandai belum menulis sebelum dituntaskan; flush menulis sekali', () async {
    final prefs = await SharedPreferences.getInstance();
    final layanan = FeedSeenService.untuk('1001');
    await layanan.muat();

    layanan.tandai('a', DateTime.utc(2026, 10, 17));
    layanan.tandai('b', DateTime.utc(2026, 10, 17));
    expect(prefs.getString('seen_feed_posts_1001'), isNull,
        reason: 'penulisan ditunda, bukan per kartu');

    await layanan.flush();
    final isi = decodeJejakDilihat(prefs.getString('seen_feed_posts_1001'));
    expect(isi.keys.toSet(), {'a', 'b'});
  });

  test('jejak dipangkas ke 500 entri terbaru', () async {
    final layanan = FeedSeenService.untuk('1001');
    await layanan.muat();

    final awal = DateTime.utc(2026, 1, 1);
    for (var i = 0; i < 550; i++) {
      layanan.tandai('id$i', awal.add(Duration(seconds: i)));
    }
    await layanan.flush();

    expect(layanan.jejak.length, kBatasJejakDilihat);
    expect(layanan.jejak.containsKey('id49'), isFalse);
    expect(layanan.jejak.containsKey('id50'), isTrue);
    expect(layanan.jejak.containsKey('id549'), isTrue);
  });

  test('JSON rusak di disk tidak melempar, mulai dari kosong', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'seen_feed_posts_1001': '{ rusak',
    });

    final layanan = FeedSeenService.untuk('1001');
    await layanan.muat();

    expect(layanan.jejak, isEmpty);
  });

  test('npm kosong tidak menulis apa pun', () async {
    final layanan = FeedSeenService.untuk('');
    await layanan.muat();

    layanan.tandai('a', DateTime.utc(2026, 10, 17));
    await layanan.flush();

    final prefs = await SharedPreferences.getInstance();
    final kunciKosong = prefs
        .getKeys()
        .where((k) => k.startsWith('seen_feed_posts_'))
        .toList();
    expect(kunciKosong, isEmpty);
  });

  test('sudahDilihatBaru membedakan yang baru dan yang lama', () async {
    final layanan = FeedSeenService.untuk('1001');
    await layanan.muat();

    layanan.tandai('baru', DateTime.now());
    layanan.tandai('lama', DateTime.now().subtract(const Duration(hours: 2)));
    await layanan.flush();

    expect(layanan.sudahDilihatBaru('baru'), isTrue);
    expect(layanan.sudahDilihatBaru('lama'), isFalse);
    expect(layanan.sudahDilihatBaru('tidak-ada'), isFalse);
  });
}
