// Mengunci bentuk penyimpanan jejak "sudah dilihat"
// (lib/utils/feed_seen_store.dart).
//
// Dua hal yang dijaga: JSON yang rusak tidak boleh menjatuhkan beranda, dan
// jejak yang tumbuh terus tidak boleh dibiarkan — yang dibuang harus yang
// paling lama dilihat, bukan yang terbaru.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/feed_seen_store.dart';

void main() {
  group('Bolak-balik teks', () {
    test('kode lalu baca mengembalikan waktu yang sama', () {
      final asli = {
        '12': DateTime.utc(2026, 10, 17, 8, 30),
        '99': DateTime.utc(2026, 1, 2),
      };
      final hasil = decodeJejakDilihat(encodeJejakDilihat(asli));

      expect(hasil.keys.toSet(), {'12', '99'});
      expect(hasil['12'], DateTime.utc(2026, 10, 17, 8, 30));
      expect(hasil['99'], DateTime.utc(2026, 1, 2));
    });

    test('kosong atau tidak ada dianggap jejak kosong', () {
      expect(decodeJejakDilihat(null), isEmpty);
      expect(decodeJejakDilihat(''), isEmpty);
      expect(decodeJejakDilihat('   '), isEmpty);
    });

    test('JSON rusak tidak melempar', () {
      expect(decodeJejakDilihat('{bukan json'), isEmpty);
      expect(decodeJejakDilihat('[1,2,3]'), isEmpty);
    });

    test('entri dengan waktu tidak sah dilewati, yang sah tetap dipakai', () {
      final hasil = decodeJejakDilihat('{"a":"bukan-waktu","b":"2026-10-17T00:00:00Z"}');
      expect(hasil.keys, ['b']);
    });
  });

  group('Penggabungan dan pemangkasan', () {
    test('id kosong diabaikan', () {
      final hasil = gabungJejakDilihat({}, ['  ', ''], DateTime.utc(2026, 1, 1));
      expect(hasil, isEmpty);
    });

    test('melewati batas: yang paling lama dilihat dibuang', () {
      final saat = DateTime.utc(2026, 10, 17);
      var jejak = <String, DateTime>{};
      // id0 dilihat paling lama, id5 paling baru.
      for (var i = 0; i < 6; i++) {
        jejak = gabungJejakDilihat(
          jejak,
          ['id$i'],
          saat.add(Duration(seconds: i)),
          batas: 4,
        );
      }

      expect(jejak.length, 4);
      expect(jejak.containsKey('id0'), isFalse);
      expect(jejak.containsKey('id1'), isFalse);
      expect(jejak.keys.toSet(), {'id2', 'id3', 'id4', 'id5'});
    });
  });
}
