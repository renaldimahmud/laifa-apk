// Mengunci aturan urutan linimasa "bergiliran" (lib/utils/feed_ranking.dart).
//
// Yang dijaga di sini BUKAN "fungsi mengembalikan daftar", melainkan
// percampuran tiga kepentingan yang kalau salah tidak memunculkan galat apa
// pun — hanya linimasa yang terasa aneh dan tidak ada yang tahu kenapa:
//
// 1. Sematan admin tetap di puncak.
// 2. Kiriman yang belum pernah dilihat naik di atas yang sudah dilihat.
// 3. Linimasa TIDAK boleh dibalik. Rancangan pertama mengurutkan SELURUH
//    kiriman yang sudah dilihat dari yang paling lama dilihat, sehingga
//    pemakai yang baru membuka aplikasi setelah beberapa hari justru melihat
//    kiriman tertua di puncak. Uji "tidak ada inversi" di bawah menjaga itu.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/feed_ranking.dart';

final DateTime sekarang = DateTime.utc(2026, 10, 17, 12);

String iso(DateTime waktu) => waktu.toUtc().toIso8601String();

Map<String, dynamic> kiriman(
  String id, {
  DateTime? dibuat,
  bool? disematkan,
}) {
  return <String, dynamic>{
    'id': id,
    if (dibuat != null) 'created_at': iso(dibuat),
    if (disematkan != null) 'pinned': disematkan,
  };
}

List<String> urutan(
  List<Map<String, dynamic>> kiriman, {
  Map<String, DateTime> dilihat = const <String, DateTime>{},
  Duration jeda = kFeedMunculLagi,
  int batasMunculLagi = kBatasMunculLagi,
  int ambang = kAmbangTanpaMunculLagi,
}) {
  return urutkanLinimasa(
    kiriman: kiriman,
    dilihat: dilihat,
    sekarang: sekarang,
    jedaMunculLagi: jeda,
    batasMunculLagi: batasMunculLagi,
    ambangTanpaMunculLagi: ambang,
  ).map(idKiriman).toList();
}

void main() {
  group('Belum dilihat naik ke atas', () {
    test('kiriman lama yang belum dilihat mendahului kiriman yang sudah', () {
      final lama = kiriman('lama', dibuat: DateTime.utc(2026, 9, 1));
      // Dua hari: di luar jendela "baru" (24 jam), jadi yang menentukan
      // urutannya hanya status dilihat.
      final kemarin = kiriman('kemarin', dibuat: DateTime.utc(2026, 10, 15));

      expect(
        urutan([kemarin, lama], dilihat: {'kemarin': sekarang}),
        ['lama', 'kemarin'],
      );
    });

    test('di antara yang belum dilihat, yang terbaru tetap di atas', () {
      final a = kiriman('a', dibuat: DateTime.utc(2026, 9, 1));
      final b = kiriman('b', dibuat: DateTime.utc(2026, 10, 10));

      expect(urutan([a, b]), ['b', 'a']);
    });

    test('sematan admin selalu di puncak, beberapa sematan terbaru dulu', () {
      final p1 = kiriman('p1', dibuat: DateTime.utc(2026, 9, 1), disematkan: true);
      final p2 = kiriman('p2', dibuat: DateTime.utc(2026, 10, 1), disematkan: true);
      final biasa = kiriman('biasa', dibuat: DateTime.utc(2026, 10, 17));

      expect(urutan([p1, biasa, p2]), ['p2', 'p1', 'biasa']);
    });

    test('sematan tetap di atas walau sudah lama dilihat', () {
      final p = kiriman('p', dibuat: DateTime.utc(2025, 1, 1), disematkan: true);
      final baru = kiriman('baru', dibuat: DateTime.utc(2026, 10, 17));

      expect(urutan([baru, p], dilihat: {'p': sekarang}), ['p', 'baru']);
    });
  });

  group('Kiriman baru (<= 24 jam) selalu di puncak', () {
    test('walau sudah dilihat, kiriman baru tetap di atas yang belum dilihat', () {
      final baru = kiriman('baru', dibuat: sekarang.subtract(const Duration(hours: 2)));
      final lama = kiriman('lama', dibuat: sekarang.subtract(const Duration(days: 3)));

      // 'baru' sudah dilihat dan 'lama' belum; tanpa tingkat "baru", 'lama'
      // akan berada di atas. Kiriman hari ini tidak boleh tenggelam.
      expect(urutan([lama, baru], dilihat: {'baru': sekarang}), ['baru', 'lama']);
    });

    test('di dalam bagian baru, yang terbaru tetap di atas', () {
      final satu = kiriman('1', dibuat: sekarang.subtract(const Duration(hours: 1)));
      final lima = kiriman('5', dibuat: sekarang.subtract(const Duration(hours: 5)));

      expect(
        urutan([lima, satu], dilihat: {'1': sekarang, '5': sekarang}),
        ['1', '5'],
      );
    });

    test('batas 24 jam: 23 jam masih baru, 25 jam tidak', () {
      final baru = kiriman('baru', dibuat: sekarang.subtract(const Duration(hours: 23)));
      final agakLama = kiriman('agak-lama', dibuat: sekarang.subtract(const Duration(hours: 25)));
      final lamaBelumDilihat =
          kiriman('lama', dibuat: sekarang.subtract(const Duration(hours: 26)));

      expect(
        urutan(
          [agakLama, lamaBelumDilihat, baru],
          dilihat: {'baru': sekarang, 'agak-lama': sekarang},
        ),
        // 'baru' di puncak; 'agak-lama' sudah lewat 24 jam dan sudah dilihat,
        // jadi ia di bawah 'lama' yang belum pernah dilihat.
        ['baru', 'lama', 'agak-lama'],
      );
    });

    test('sematan admin tetap di atas kiriman baru', () {
      final p = kiriman('p',
          dibuat: sekarang.subtract(const Duration(days: 5)), disematkan: true);
      final baru = kiriman('baru', dibuat: sekarang.subtract(const Duration(hours: 1)));

      expect(urutan([baru, p]), ['p', 'baru']);
    });
  });

  group('Muncul lagi dibatasi, linimasa tidak dibalik', () {
    // Dua belas kiriman yang semuanya sudah dilihat lebih dari 3 hari lalu,
    // dengan waktu-dilihat yang berbeda-beda.
    List<Map<String, dynamic>> duaBelas() {
      final hasil = <Map<String, dynamic>>[];
      for (var i = 0; i < 12; i++) {
        // 'k0' paling baru, 'k11' paling tua. Semuanya LEBIH tua dari 24 jam
        // (kiriman yang masih baru punya tingkatnya sendiri di puncak).
        hasil.add(kiriman('k$i',
            dibuat: sekarang.subtract(Duration(days: i + 1, minutes: 1))));
      }
      return hasil;
    }

    Map<String, DateTime> dilihatSemua() {
      return {
        for (var i = 0; i < 12; i++)
          'k$i': sekarang.subtract(Duration(days: 4 + i)),
      };
    }

    test('paling banyak 5 yang muncul lagi, sisanya tetap terbaru dulu', () {
      final hasil = urutan(duaBelas(), dilihat: dilihatSemua());

      // Lima yang muncul lagi: yang paling lama tidak dilihat lebih dulu
      // (k11 dilihat 15 hari lalu ... k7 dilihat 11 hari lalu).
      expect(hasil.take(5), ['k11', 'k10', 'k9', 'k8', 'k7']);
      // Sisanya TIDAK ikut diurutkan dari yang paling lama dilihat; mereka
      // kembali ke "terbaru dulu" — inilah yang mencegah linimasa terbalik.
      expect(hasil.skip(5), ['k0', 'k1', 'k2', 'k3', 'k4', 'k5', 'k6']);
    });

    test('tidak ada inversi: tanpa kiriman baru, yang terbaru tetap teratas '
        'setelah lima giliran', () {
      final hasil = urutan(duaBelas(), dilihat: dilihatSemua());
      // Kiriman terbaru (k0) harus muncul sebelum kiriman yang lebih tua
      // yang tidak terpilih untuk giliran (k6).
      expect(hasil.indexOf('k0'), lessThan(hasil.indexOf('k6')));
    });

    test('bila kiriman baru sudah banyak, tidak ada yang dimunculkan lagi', () {
      final kirimanBaru = [
        for (var i = 0; i < 10; i++)
          kiriman('baru$i', dibuat: sekarang.subtract(Duration(hours: i))),
      ];
      final lama = duaBelas();
      final hasil = urutan([...kirimanBaru, ...lama], dilihat: dilihatSemua());

      // Semua yang belum dilihat lebih dulu, terbaru dulu.
      expect(hasil.take(10), [for (var i = 0; i < 10; i++) 'baru$i']);
      // Setelah itu langsung terbaru-dulu; k11 (paling tua) tidak dipindah ke
      // atas hanya karena paling lama tidak dilihat.
      expect(hasil.skip(10).take(3), ['k0', 'k1', 'k2']);
    });

    test('batas 3 hari tepat: 72 jam termasuk, 72 jam kurang 1 detik tidak', () {
      final tepat = kiriman('tepat', dibuat: DateTime.utc(2026, 10, 15));
      final belum = kiriman('belum', dibuat: DateTime.utc(2026, 10, 16));
      final dilihat = {
        'tepat': sekarang.subtract(const Duration(days: 3)),
        'belum': sekarang.subtract(const Duration(days: 3) - const Duration(seconds: 1)),
      };

      // 'tepat' masuk giliran (didahulukan), 'belum' kembali ke terbaru-dulu.
      expect(urutan([belum, tepat], dilihat: dilihat), ['tepat', 'belum']);
    });
  });

  group('Bentuk data yang tidak rapi', () {
    test('created_at rusak atau tidak ada dianggap paling tua, tidak melempar', () {
      final rusak = <String, dynamic>{'id': 'rusak', 'created_at': 'bukan tanggal'};
      final tanpa = <String, dynamic>{'id': 'tanpa'};
      final benar = kiriman('benar', dibuat: DateTime.utc(2026, 10, 1));

      final hasil = urutan([rusak, tanpa, benar]);
      expect(hasil.first, 'benar');
      expect(hasil.toSet(), {'rusak', 'tanpa', 'benar'});
    });

    test('pin tanpa kolom pinned dianggap tidak disematkan', () {
      final tanpaKolom = <String, dynamic>{
        'id': 'a',
        'created_at': iso(DateTime.utc(2026, 10, 1)),
      };
      final disematkan = kiriman('b', dibuat: DateTime.utc(2026, 1, 1), disematkan: true);

      expect(urutan([tanpaKolom, disematkan]), ['b', 'a']);
    });

    test('waktu terbit sama: urutan masukan dipertahankan (stabil)', () {
      final waktu = DateTime.utc(2026, 10, 1);
      final daftar = [
        kiriman('a', dibuat: waktu),
        kiriman('b', dibuat: waktu),
        kiriman('c', dibuat: waktu),
      ];
      expect(urutan(daftar), ['a', 'b', 'c']);
    });

    test('daftar masukan tidak diubah', () {
      final a = kiriman('a', dibuat: DateTime.utc(2026, 9, 1));
      final b = kiriman('b', dibuat: DateTime.utc(2026, 10, 1));
      final masukan = [a, b];

      urutkanLinimasa(kiriman: masukan, dilihat: const {}, sekarang: sekarang);

      expect(masukan, [a, b]);
    });
  });

  group('Penghitung dan penyusun bantuan', () {
    test('hitungBelumDilihat melewati sematan dan id kosong', () {
      final daftar = [
        kiriman('a'),
        kiriman('b'),
        kiriman('p', disematkan: true),
        <String, dynamic>{'created_at': iso(sekarang)},
      ];
      expect(hitungBelumDilihat(daftar, {'b': sekarang}), 1);
    });

    test('perluHalamanKedua: tepat di batas', () {
      expect(perluHalamanKedua(belumDilihat: 9, jumlahDimuat: 50), isTrue);
      expect(perluHalamanKedua(belumDilihat: 10, jumlahDimuat: 50), isFalse);
      // Halaman tidak penuh berarti tidak ada baris lagi di bawahnya.
      expect(perluHalamanKedua(belumDilihat: 0, jumlahDimuat: 49), isFalse);
    });

    test('urutkanMenurutPosisi: yang dikenal menurut posisi, sisanya di belakang', () {
      final a = kiriman('a', dibuat: DateTime.utc(2026, 10, 1));
      final b = kiriman('b', dibuat: DateTime.utc(2026, 10, 2));
      final asingLama = kiriman('asing-lama', dibuat: DateTime.utc(2026, 9, 1));
      final asingBaru = kiriman('asing-baru', dibuat: DateTime.utc(2026, 10, 9));

      final hasil = urutkanMenurutPosisi(
        [asingLama, a, asingBaru, b],
        {'a': 1, 'b': 0},
      ).map(idKiriman).toList();

      expect(hasil, ['b', 'a', 'asing-baru', 'asing-lama']);
    });
  });
}
