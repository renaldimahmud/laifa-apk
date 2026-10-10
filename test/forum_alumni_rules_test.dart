// Mengunci aturan grup Forum Alumni (lib/screens/feed_screen.dart).
//
// Alasan tes ini ada: kesalahan di sini TIDAK muncul sebagai galat, hanya
// sebagai daftar kiriman yang salah — mis. membuka Forum Alumni lalu ikut
// melihat seluruh kiriman grup Umum. Penyebabnya dulu ada di `norm()`:
// 'Forum Alumni' tidak mengandung s1/d3/kp/s2, jadi ia jatuh ke 'umum' dan
// bertabrakan dengan grup 'Umum' yang sesungguhnya. Tes ini yang menahan
// supaya urutan pemeriksaan itu tidak dikembalikan.
//
// Nama grup di bawah disalin dari nilai yang benar-benar dipakai aplikasi
// (_mainGroups di feed_screen.dart dan kolom teks feed_posts."group").

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/screens/feed_screen.dart';

void main() {
  group('Pil kategori', () {
    test('Forum Alumni punya pilnya sendiri, persis lima dan berurutan', () {
      expect(subCategoriesFor(kForumAlumniGroup), <String>[
        'Semua',
        'Berita STIELM',
        'Silaturahmi',
        'Info Bisnis',
        'Lowongan Kerja',
      ]);
    });

    test('Forum Alumni tidak mewarisi pil grup Umum', () {
      final umum = subCategoriesFor('Umum');
      expect(umum, isNot(equals(subCategoriesFor(kForumAlumniGroup))));
      expect(umum.contains('Lowongan Kerja'), isFalse);
    });

    test('grup prodi tidak ikut berubah', () {
      expect(subCategoriesFor('Manajemen (S1)').first, 'Semua');
      expect(subCategoriesFor('Manajemen (S1)').contains('Akademik'), isTrue);
      expect(subCategoriesFor('KP (D3)').first, 'Semua');
      expect(subCategoriesFor('Manajemen (S2)').contains('Tesis'), isTrue);
    });

    test('setiap daftar selalu diawali Semua dan tanpa duplikat', () {
      for (final g in ['Umum', kForumAlumniGroup, 'Manajemen (S1)', 'KP (D3)', 'Manajemen (S2)']) {
        final cats = subCategoriesFor(g);
        expect(cats.first, 'Semua', reason: 'grup $g');
        expect(cats.toSet().length, cats.length, reason: 'grup $g ada duplikat');
      }
    });
  });

  group('Pengenalan nama grup', () {
    test('isForumAlumniGroup mengabaikan besar-kecil huruf dan spasi tepi', () {
      expect(isForumAlumniGroup('Forum Alumni'), isTrue);
      expect(isForumAlumniGroup('forum alumni'), isTrue);
      expect(isForumAlumniGroup('  FORUM ALUMNI  '), isTrue);
      expect(isForumAlumniGroup('Umum'), isFalse);
      expect(isForumAlumniGroup('Manajemen (S1)'), isFalse);
    });

    test('kunci pembanding tiap grup berbeda satu sama lain', () {
      final keys = [
        normalizeFeedGroup('Umum'),
        normalizeFeedGroup('Manajemen (S1)'),
        normalizeFeedGroup('KP (D3)'),
        normalizeFeedGroup('Manajemen (S2)'),
        normalizeFeedGroup(kForumAlumniGroup),
      ];
      expect(keys.toSet().length, keys.length,
          reason: 'ada dua grup yang menghasilkan kunci sama: $keys');
    });

    test('Forum Alumni TIDAK bertabrakan dengan Umum (inti perbaikan)', () {
      expect(
        normalizeFeedGroup(kForumAlumniGroup),
        isNot(normalizeFeedGroup('Umum')),
      );
    });

    test('kunci grup lain sesuai jenjangnya', () {
      expect(normalizeFeedGroup('Umum'), 'umum');
      expect(normalizeFeedGroup('Manajemen (S1)'), 's1');
      expect(normalizeFeedGroup('KP (D3)'), 'd3');
      expect(normalizeFeedGroup('Manajemen (S2)'), 's2');
      expect(normalizeFeedGroup(kForumAlumniGroup), 'alumni');
    });
  });
}
