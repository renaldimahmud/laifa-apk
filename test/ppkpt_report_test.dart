// Mengunci pembacaan & penyaringan laporan PPKPT (lib/models/ppkpt_report.dart).
//
// Yang dijaga di sini tidak memunculkan galat kalau salah — yang terjadi hanya
// laporan yang hilang dari daftar, atau tautan bukti yang aneh dilempar ke
// peluncur URL:
//
// 1. Bentuk baris dari database (jsonb) tidak boleh menjatuhkan layar admin
//    hanya karena satu kolom kosong atau hilang.
// 2. Status dicocokkan tanpa membedakan besar-kecil huruf, dan status yang
//    tidak dikenal TETAP muncul (dikelompokkan sebagai "Lainnya") — laporan
//    tidak boleh tersembunyi hanya karena nilainya tidak ada di daftar.
// 3. Hanya tautan http/https yang dianggap aman dibuka.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/models/ppkpt_report.dart';

Map<String, dynamic> baris({
  dynamic id = 7,
  dynamic reporterNpm = '2065',
  dynamic reporterNama = 'Renaldi',
  dynamic kategori = 'Perundungan / Bullying',
  dynamic kronologi = 'Kejadian terjadi di kelas.',
  dynamic bukti,
  dynamic status = 'Menunggu Verifikasi',
  dynamic createdAt = '2026-10-17T07:00:00Z',
}) {
  return <String, dynamic>{
    'id': id,
    'reporter_npm': reporterNpm,
    'reporter_nama': reporterNama,
    'kategori_kasus': kategori,
    'kronologi': kronologi,
    'bukti_url': bukti,
    'status': status,
    'created_at': createdAt,
  };
}

PpkptReport laporan(String status, {String id = '1'}) =>
    PpkptReport.fromMap(baris(id: id, status: status));

void main() {
  group('PpkptReport.fromMap', () {
    test('membaca seluruh kolom', () {
      final r = PpkptReport.fromMap(baris(
        id: 12,
        bukti: 'https://drive.google.com/x',
        createdAt: '2026-10-17T07:30:00Z',
      ));

      expect(r.id, '12'); // bigint menjadi teks
      expect(r.reporterNpm, '2065');
      expect(r.reporterNama, 'Renaldi');
      expect(r.kategoriKasus, 'Perundungan / Bullying');
      expect(r.kronologi, 'Kejadian terjadi di kelas.');
      expect(r.buktiUrl, 'https://drive.google.com/x');
      expect(r.status, 'Menunggu Verifikasi');
      expect(r.createdAt, DateTime.utc(2026, 10, 17, 7, 30));
    });

    test('id uuid juga menjadi teks', () {
      final r = PpkptReport.fromMap(baris(id: '0f8fad5b-d9cb-469f-a165-70867728950e'));
      expect(r.id, '0f8fad5b-d9cb-469f-a165-70867728950e');
    });

    test('kolom kosong/hilang memakai nilai wajar, tidak melempar', () {
      final r = PpkptReport.fromMap(<String, dynamic>{});

      expect(r.id, '');
      expect(r.reporterNpm, '');
      expect(r.reporterNama, 'Tanpa Nama');
      expect(r.kategoriKasus, 'Tanpa Kategori');
      expect(r.kronologi, '');
      expect(r.buktiUrl, isNull);
      expect(r.status, 'Menunggu Verifikasi');
      expect(r.createdAt, isNull);
    });

    test('created_at boleh DateTime, teks tidak sah menjadi null', () {
      final waktu = DateTime.utc(2026, 1, 2, 3, 4);
      expect(
        PpkptReport.fromMap(baris(createdAt: waktu)).createdAt,
        waktu,
      );
      expect(
        PpkptReport.fromMap(baris(createdAt: 'bukan tanggal')).createdAt,
        isNull,
      );
    });
  });

  group('buktiAman', () {
    test('hanya http/https yang dianggap aman', () {
      expect(PpkptReport.fromMap(baris(bukti: 'https://contoh/x')).buktiAman,
          'https://contoh/x');
      expect(PpkptReport.fromMap(baris(bukti: 'http://contoh/x')).buktiAman,
          'http://contoh/x');
      expect(PpkptReport.fromMap(baris(bukti: 'ftp://contoh/x')).buktiAman,
          isNull);
      expect(
          PpkptReport.fromMap(baris(bukti: 'javascript:alert(1)')).buktiAman,
          isNull);
      expect(PpkptReport.fromMap(baris(bukti: 'lihat folder saya')).buktiAman,
          isNull);
      expect(PpkptReport.fromMap(baris(bukti: null)).buktiAman, isNull);
    });
  });

  group('saringLaporan', () {
    final daftar = [
      laporan('Menunggu Verifikasi', id: '1'),
      laporan('Diproses', id: '2'),
      laporan('Selesai', id: '3'),
      laporan('Ditangguhkan', id: '4'),
    ];

    test('Semua atau kosong mengembalikan seluruh laporan', () {
      expect(saringLaporan(daftar, 'Semua').length, 4);
      expect(saringLaporan(daftar, '').length, 4);
    });

    test('status dicocokkan tanpa membedakan besar-kecil huruf', () {
      expect(saringLaporan(daftar, 'diproses').map((l) => l.id), ['2']);
      expect(saringLaporan(daftar, ' MENUNGGU VERIFIKASI ').map((l) => l.id), ['1']);
    });

    test('status tak dikenal tetap bisa disaring, dan yang tidak ada = kosong',
        () {
      expect(saringLaporan(daftar, 'Ditangguhkan').map((l) => l.id), ['4']);
      expect(saringLaporan(daftar, 'Tidak Ada'), isEmpty);
      expect(saringLaporan(const [], 'Semua'), isEmpty);
    });
  });

  group('hitungPerStatus', () {
    test('menghitung status dikenal dan mengelompokkan yang lain', () {
      final hasil = hitungPerStatus([
        laporan('Menunggu Verifikasi'),
        laporan('Menunggu Verifikasi'),
        laporan('Diproses'),
        laporan('Ditangguhkan'),
      ]);

      expect(hasil['Menunggu Verifikasi'], 2);
      expect(hasil['Diproses'], 1);
      expect(hasil['Selesai'], 0);
      expect(hasil['Lainnya'], 1);
    });

    test('daftar kosong menghasilkan nol, bukan galat', () {
      final hasil = hitungPerStatus(const []);
      expect(hasil['Menunggu Verifikasi'], 0);
      expect(hasil['Lainnya'], 0);
    });
  });
}
