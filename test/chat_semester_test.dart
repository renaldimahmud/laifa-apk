// Mengunci aturan pengelompokan tab daftar obrolan (lib/utils/chat_semester.dart).
//
// Yang dijaga di sini bukan sekadar "26 berarti semester 1", melainkan empat
// hal yang salahnya tidak terlihat sebagai galat:
//
// 1. Semester dihitung dari tahun ajaran berjalan, bukan tabel mati. Kalau
//    rumusnya meleset, September tahun depan angkatan lama akan berlabel
//    semester yang sudah dilewati — dan tidak ada yang menyadarinya sampai ada
//    mahasiswa yang mengeluh.
// 2. Batas alumni KP lebih pendek dari S1. D3 hanya enam semester; kalau
//    disamakan, tab "Smt 7" akan berisi mahasiswa KP yang sebenarnya sudah
//    lulus.
// 3. S2 dan Alumni tidak memecah diri menjadi sub-judul prodi, sedangkan tab
//    semester harus memecah (S1 dan KP berdampingan di semester yang sama).
// 4. Fungsi ini TOTAL: kontak tidak boleh hilang dari daftar hanya karena
//    prodinya belum terbaca. Karena itu ada uji "tidak pernah melempar".

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/chat_semester.dart';

/// 12 Oktober 2026 — semester ganjil, tahun ajaran 2026.
final DateTime sekarang = DateTime(2026, 10, 12);

KelompokKontak kelompok(String npm, {String? prodi, DateTime? saat}) =>
    kelompokKontak(
      npm: npm,
      prodi: prodi,
      saat: saat ?? sekarang,
    );

void main() {
  group('Tahun ajaran', () {
    test('Agustus sampai Desember memakai tahun berjalan', () {
      expect(tahunAjaran(DateTime(2026, 8, 1)), 2026);
      expect(tahunAjaran(DateTime(2026, 12, 31)), 2026);
    });

    test('Januari sampai Juli masih tahun ajaran sebelumnya', () {
      expect(tahunAjaran(DateTime(2026, 1, 31)), 2025);
      expect(tahunAjaran(DateTime(2026, 7, 31)), 2025);
      expect(tahunAjaran(DateTime(2027, 2, 1)), 2026);
    });
  });

  group('Angkatan dari NIM', () {
    test('NIM 7 digit membaca dua digit pertama sebagai tahun masuk', () {
      expect(angkatanDariNim('2601040'), 2026);
      expect(angkatanDariNim('2501040'), 2025);
      expect(angkatanDariNim('2201001'), 2022);
    });

    test('bukan NIM mahasiswa tidak punya angkatan', () {
      expect(angkatanDariNim('0405049502'), isNull); // NIDN dosen
      expect(angkatanDariNim('3000'), isNull); // dosen lama
      expect(angkatanDariNim('30000'), isNull); // staf
      expect(angkatanDariNim('admin'), isNull);
      expect(angkatanDariNim('123456'), isNull); // 6 digit
      expect(angkatanDariNim('12345678'), isNull); // 8 digit
      expect(angkatanDariNim('250104a'), isNull); // ada hurufnya
      expect(angkatanDariNim(''), isNull);
    });

    test('kode prodi di NIM dikenali', () {
      expect(prodiDariNim('2501040'), kJudulS1);
      expect(prodiDariNim('2502001'), kJudulKp);
      expect(prodiDariNim('2503001'), kJudulS2);
      expect(prodiDariNim('2509001'), isNull);
      expect(prodiDariNim('3000'), isNull);
    });
  });

  group('Awalan NIM menjadi semester', () {
    test('26 → Smt 1, 25 → Smt 3, 24 → Smt 5, 23 → Smt 7', () {
      expect(kelompok('2601040').tab.label, 'Smt 1');
      expect(kelompok('2501040').tab.label, 'Smt 3');
      expect(kelompok('2401040').tab.label, 'Smt 5');
      expect(kelompok('2301040').tab.label, 'Smt 7');
    });

    test('keterangan tab menyebut angkatannya', () {
      expect(kelompok('2501040').tab.keterangan, 'Angkatan 2025');
    });

    test('satu semester = satu tab untuk kedua prodi', () {
      // S1 dan KP angkatan 2025 sama-sama semester 3, jadi keduanya berbagi
      // tab yang sama dan dibedakan sub-judulnya.
      final s1 = kelompok('2501040');
      final kp = kelompok('2502001');
      expect(s1.tab.kunci, kp.tab.kunci);
      expect(s1.subJudul, kJudulS1);
      expect(kp.subJudul, kJudulKp);
      expect(s1.urutanSub, lessThan(kp.urutanSub));
    });
  });

  group('Batas alumni berbeda untuk S1 dan KP', () {
    test('S1 angkatan 22 sudah alumni, 23 belum', () {
      expect(kelompok('2201001').tab.kunci, 'alumni');
      expect(kelompok('2301001').tab.kunci, 'smt-7');
    });

    test('KP angkatan 23 SUDAH alumni karena D3 hanya enam semester', () {
      // Inilah bedanya dari S1: hari ini angkatan 2023 di KP sudah menyelesaikan
      // enam semester, jadi tidak ada "Smt 7" untuk KP.
      expect(kelompok('2302002').tab.kunci, 'alumni');
      expect(kelompok('2202011').tab.kunci, 'alumni');
    });

    test('KP yang masih aktif tetap punya tab semester', () {
      expect(kelompok('2402001').tab.label, 'Smt 5');
      expect(kelompok('2502001').tab.label, 'Smt 3');
    });

    test('alumni menampung S1 dan KP jadi satu tab', () {
      final s1 = kelompok('2201001');
      final kp = kelompok('2202011');
      expect(s1.tab.kunci, kp.tab.kunci);
      expect(s1.tab.label, kJudulAlumni);
      expect(s1.subJudul, isNull);
      expect(kp.subJudul, isNull);
    });

    test('keterangan alumni menyebut kedua batas secara terpisah', () {
      expect(kelompok('2201001').tab.keterangan, contains('S1 2022'));
      expect(kelompok('2201001').tab.keterangan, contains('KP 2023'));
    });

    test('batasnya bergerak sendiri mengikuti tahun ajaran', () {
      final agustus2027 = DateTime(2027, 8, 1);
      expect(kelompok('2201001', saat: agustus2027).tab.keterangan, contains('S1 2023'));
      expect(kelompok('2201001', saat: agustus2027).tab.keterangan, contains('KP 2024'));
    });
  });

  group('Semester ikut berjalan bersama tahun ajaran', () {
    final februari2027 = DateTime(2027, 2, 1); // genap, TA 2026
    final agustus2027 = DateTime(2027, 8, 1); // ganjil, TA 2027

    test('periode genap memakai angka semester genap', () {
      expect(kelompok('2601001', saat: februari2027).tab.label, 'Smt 2');
      expect(kelompok('2501001', saat: februari2027).tab.label, 'Smt 4');
    });

    test('S1 angkatan 23 naik ke semester 8, bukan alumni', () {
      expect(kelompok('2301001', saat: februari2027).tab.label, 'Smt 8');
      expect(kelompok('2301001', saat: februari2027).tab.kunci, isNot('alumni'));
    });

    test('KP angkatan 23 sudah alumni di periode genap sekalipun', () {
      expect(kelompok('2302001', saat: februari2027).tab.kunci, 'alumni');
    });

    test('September berikutnya S1 angkatan 23 menyusul jadi alumni', () {
      expect(kelompok('2301001', saat: agustus2027).tab.kunci, 'alumni');
      expect(kelompok('2401001', saat: agustus2027).tab.label, 'Smt 7');
      expect(kelompok('2601001', saat: agustus2027).tab.label, 'Smt 3');
    });
  });

  // Rentang yang diminta pemilik aplikasi: S1 1-8, KP 1-6, S2 digabung tanpa
  // semester. Diuji SELURUH rentang, bukan hanya kedua ujungnya, sebab aturan
  // yang "hampir benar" (mis. S1 berhenti di 7, atau KP sampai 7) tetap lolos
  // dari uji batas yang hanya memeriksa satu angka.
  //
  // Catatan penting soal tampilan: pada satu tanggal, SEMUA angkatan berada di
  // paritas semester yang sama — Oktober ganjil (Smt 1, 3, 5, 7), Februari
  // genap (Smt 2, 4, 6, 8). Jadi tab yang muncul memang selalu berselang satu,
  // dan itu bukan data yang hilang: tidak ada mahasiswa di semester genap pada
  // bulan Oktober.
  group('Rentang semester lengkap', () {
    final ganjil = DateTime(2026, 10, 17); // TA 2026, semester ganjil
    final genap = DateTime(2027, 2, 17); // TA 2026, semester genap

    test('S1: semester 1 sampai 8 semuanya terjangkau', () {
      // Ganjil: 2026 -> Smt 1, 2025 -> Smt 3, 2024 -> Smt 5, 2023 -> Smt 7.
      for (final (angkatan, smt) in [(2026, 1), (2025, 3), (2024, 5), (2023, 7)]) {
        final k = kelompok('${angkatan % 100}01001', saat: ganjil);
        expect(k.tab.kunci, 'smt-$smt', reason: 'S1 angkatan $angkatan');
        expect(k.tab.label, 'Smt $smt');
      }
      // Genap: 2026 -> Smt 2, 2025 -> Smt 4, 2024 -> Smt 6, 2023 -> Smt 8.
      for (final (angkatan, smt) in [(2026, 2), (2025, 4), (2024, 6), (2023, 8)]) {
        final k = kelompok('${angkatan % 100}01001', saat: genap);
        expect(k.tab.kunci, 'smt-$smt', reason: 'S1 angkatan $angkatan');
      }
    });

    test('S1: semester 9 bukan lagi Smt 9, melainkan Alumni', () {
      // Angkatan 2022 di Oktober 2026 = semester 9.
      expect(kelompok('2201001', saat: ganjil).tab.kunci, 'alumni');
    });

    test('KP: semester 1 sampai 6 semuanya terjangkau', () {
      for (final (angkatan, smt) in [(2026, 1), (2025, 3), (2024, 5)]) {
        final k = kelompok('${angkatan % 100}02001', saat: ganjil);
        expect(k.tab.kunci, 'smt-$smt', reason: 'KP angkatan $angkatan');
      }
      for (final (angkatan, smt) in [(2026, 2), (2025, 4), (2024, 6)]) {
        final k = kelompok('${angkatan % 100}02001', saat: genap);
        expect(k.tab.kunci, 'smt-$smt', reason: 'KP angkatan $angkatan');
      }
    });

    test('KP: semester 7 bukan Smt 7, melainkan Alumni', () {
      expect(kelompok('2302001', saat: ganjil).tab.kunci, 'alumni');
    });

    test('setiap tab semester memecah sub-judul menurut prodi', () {
      final s1 = kelompok('2501001', saat: ganjil);
      final kp = kelompok('2502001', saat: ganjil);
      expect(s1.subJudul, kJudulS1);
      expect(kp.subJudul, kJudulKp);
      expect(s1.urutanSub, lessThan(kp.urutanSub)); // S1 di atas KP
    });

    test('S2 tidak ikut rentang semester, tetap satu tab gabungan', () {
      for (var th = 2026; th >= 2015; th--) {
        final k = kelompok('${th % 100}03001', saat: ganjil);
        expect(k.tab.kunci, 's2', reason: 'S2 angkatan $th');
        expect(k.subJudul, isNull);
      }
    });
  });

  group('Manajemen (S2) jadi tab sendiri tanpa semester', () {
    test('S2 berlaku untuk seluruh angkatan', () {
      expect(kelompok('2403001').tab.kunci, 's2');
      expect(kelompok('2503001').tab.kunci, 's2');
      expect(kelompok('2203001').tab.kunci, 's2');
    });

    test('S2 tidak ikut jadi alumni walau semesternya sudah lewat', () {
      expect(kelompok('2203001').tab.kunci, isNot('alumni'));
      expect(kelompok('2203001').tab.label, 'S2');
    });

    test('tab S2 tidak memecah sub-judul prodi', () {
      expect(kelompok('2403001').subJudul, isNull);
    });
  });

  group('Dosen, staf, dan yang belum bisa diklasifikasi', () {
    test('bukan NIM mahasiswa masuk Dosen & Staf', () {
      for (final npm in ['0405049502', '3000', '30000', 'admin', 'admin_master', '']) {
        expect(kelompok(npm).tab.kunci, 'dosen-staf', reason: 'npm: "$npm"');
      }
    });

    test('prodi Umum dan Karyawan masuk Dosen & Staf walau NIM 7 digit', () {
      expect(kelompok('2501040', prodi: 'Umum').tab.kunci, 'dosen-staf');
      expect(kelompok('2501040', prodi: 'Karyawan').tab.kunci, 'dosen-staf');
    });

    test('tahun angkatan tak wajar tidak dipaksa jadi semester', () {
      // NIM berawalan '32' ada di database; kalau dihitung lurus, semesternya
      // jadi negatif.
      expect(kelompok('3201001').tab.kunci, 'lainnya');
      expect(kelompok('3201001').tab.label, kJudulLainnya);
    });

    test('kode prodi tak dikenal masuk Lainnya', () {
      expect(kelompok('2509001').tab.kunci, 'lainnya');
    });

    test('prodi dari database mengalahkan tebakan NIM', () {
      expect(kelompok('2501001', prodi: 'KP (D3)').tab.label, 'Smt 3');
      expect(kelompok('2501001', prodi: 'KP (D3)').subJudul, kJudulKp);
      expect(kelompok('2501001', prodi: 'Manajemen (S2)').tab.kunci, 's2');
    });

    test('prodi dari database dicocokkan tanpa peduli spasi dan besar-kecil', () {
      expect(kelompok('2501001', prodi: ' manajemen (s1) ').subJudul, kJudulS1);
      expect(kelompok('2501001', prodi: 'KP (d3)').subJudul, kJudulKp);
    });

    test('prodi kosong jatuh ke kode NIM, bukan hilang', () {
      expect(kelompok('2501001', prodi: '').subJudul, kJudulS1);
      expect(kelompok('2502001').subJudul, kJudulKp);
    });
  });

  group('Keterangan kelas di atas nama (tab Terbaru)', () {
    test('mahasiswa semester ditulis lengkap dengan prodinya', () {
      expect(kelompok('2501040').keterangan, 'Manajemen (S1) · Semester 3');
      expect(kelompok('2502001').keterangan, 'KP (D3) · Semester 3');
      expect(kelompok('2401001').keterangan, 'Manajemen (S1) · Semester 5');
    });

    test('S2 menyebut angkatannya karena memang digabung', () {
      expect(kelompok('2503001').keterangan, 'Manajemen (S2) · Angkatan 2025');
      expect(kelompok('2203001').keterangan, 'Manajemen (S2) · Angkatan 2022');
    });

    test('alumni tetap menyebut angkatannya', () {
      expect(kelompok('2201001').keterangan, 'Alumni · Angkatan 2022');
      // KP angkatan 2023 sudah alumni karena D3 hanya enam semester.
      expect(kelompok('2302002').keterangan, 'Alumni · Angkatan 2023');
    });

    test('dosen, staf, dan sisanya memakai nama kelompoknya', () {
      expect(kelompok('3000').keterangan, kJudulStaf);
      expect(kelompok('3201001').keterangan, kJudulLainnya);
    });

    test('keterangan semester bergeser bersama tahun ajaran', () {
      expect(
        kelompok('2501001', saat: DateTime(2027, 8, 1)).keterangan,
        'Manajemen (S1) · Semester 5',
      );
    });
  });

  group('Urutan tab dari kiri ke kanan', () {
    test('semester menaik, lalu S2, Lainnya, Dosen & Staf, Alumni', () {
      final smt1 = kelompok('2601001').tab.urutan;
      final smt3 = kelompok('2501001').tab.urutan;
      final smt5 = kelompok('2401001').tab.urutan;
      final smt7 = kelompok('2301001').tab.urutan;
      final s2 = kelompok('2503001').tab.urutan;
      final lainnya = kelompok('3201001').tab.urutan;
      final staf = kelompok('3000').tab.urutan;
      final alumni = kelompok('2201001').tab.urutan;

      expect(smt1, lessThan(smt3));
      expect(smt3, lessThan(smt5));
      expect(smt5, lessThan(smt7));
      expect(smt7, lessThan(s2));
      expect(s2, lessThan(lainnya));
      expect(lainnya, lessThan(staf));
      expect(staf, lessThan(alumni), reason: 'Alumni harus paling kanan');
    });
  });

  group('Fungsi total', () {
    test('tidak pernah melempar dan selalu mengembalikan kelompok', () {
      final contoh = <String>['', ' ', 'guest', 'admin', '0', '9999999', '32',
        'abcd', '2501040', '0405049502', '0000001', '-1', '２５０１０４０'];
      for (final npm in contoh) {
        for (final prodi in <String?>[null, '', 'Umum', 'Karyawan', 'Manajemen (S1)', 'entah']) {
          final k = kelompokKontak(npm: npm, prodi: prodi, saat: sekarang);
          expect(k.tab.kunci, isNotEmpty, reason: 'npm: "$npm", prodi: "$prodi"');
          expect(k.tab.label, isNotEmpty, reason: 'npm: "$npm", prodi: "$prodi"');
        }
      }
    });
  });
}
