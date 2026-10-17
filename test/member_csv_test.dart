// Mengunci pengurai berkas CSV anggota (lib/utils/member_csv.dart).
//
// Yang diuji di sini BUKAN "berkas yang rapi bisa dibaca", melainkan
// berkas-berkas yang keluar dari Excel sehari-hari dan salah dengan cara yang
// TIDAK memunculkan galat apa pun — hanya anggota yang datanya keliru, atau
// berkas yang diam-diam terbaca kosong:
//
// 1. Excel berbahasa Indonesia memisahkan kolom dengan `;` dan menulis baris
//    `sep=;` di paling atas. Keduanya harus dikenali, sebab berkas yang salah
//    tebak pemisahnya terbaca sebagai satu kolom raksasa: judul "User ID" tidak
//    ketemu, dan admin hanya melihat pesan "kolom User ID tidak ditemukan" untuk
//    berkas yang sebenarnya baik-baik saja.
// 2. Excel di Windows menyimpan CSV sebagai Windows-1252. Decode yang salah
//    tidak melempar apa pun — nama orang hanya berubah diam-diam.
// 3. Excel mengubah User ID panjang menjadi notasi ilmiah dan memakan angka nol
//    di depan. Kalau lolos, yang dibuat adalah akun dengan User ID yang salah
//    dan tidak ada satu pun galat yang muncul.
// 4. BOM UTF-16 ("Unicode Text") akan terbaca sebagai teks ber-NUL tanpa
//    pengecualian — seluruh berkas tampak kosong tanpa sebab yang jelas.

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/member_csv.dart';
import 'package:perpus_stielm/utils/prodi_rules.dart';

void main() {
  group('Bentuk berkas yang aneh tetapi sah', () {
    test('baris sep=; khas Excel tidak ikut jadi baris judul', () {
      final hasil = uraiTeksCsvAnggota(
        'sep=;\r\n'
        'npm;nama;prodi\r\n'
        '2101001;Ana;Manajemen (S1)\r\n',
      );

      expect(hasil.masalahBerkas, isEmpty);
      expect(hasil.baris, hasLength(1));
      expect(hasil.baris.first.npm, '2101001');
      expect(hasil.baris.first.nama, 'Ana');
      // Nomor barisnya menyebut baris sungguhan di berkas (judul di baris 2).
      expect(hasil.baris.first.nomorBaris, 3);
    });

    test('pemisah titik koma dikenali tanpa baris sep=', () {
      final hasil = uraiTeksCsvAnggota('npm;nama\n2101001;Ana\n');
      expect(hasil.masalahBerkas, isEmpty);
      expect(hasil.baris.first.nama, 'Ana');
    });

    test('pemisah tab dikenali', () {
      final hasil = uraiTeksCsvAnggota('npm\tnama\n2101001\tAna\n');
      expect(hasil.baris.first.nama, 'Ana');
    });

    test('BOM UTF-8 dan akhir baris CRLF tidak mengganggu', () {
      final hasil = uraiTeksCsvAnggota('﻿npm,nama\r\n2101001,Ana\r\n');
      expect(hasil.masalahBerkas, isEmpty);
      expect(hasil.baris.first.npm, '2101001');
    });

    test('koma di dalam tanda petik tidak memecah kolom', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,prodi\n2101001,"Ana, S.Kom","Manajemen (S1)"\n',
      );
      expect(hasil.baris.first.nama, 'Ana, S.Kom');
    });

    test('tanda petik ganda di dalam petik dibaca sebagai satu petik', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama\n2101001,"Ana ""Nana"" Putri"\n',
      );
      expect(hasil.baris.first.nama, 'Ana "Nana" Putri');
    });

    test('baris baru di dalam tanda petik tetap satu baris data', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama\n2101001,"Ana\nPutri"\n2101002,Budi\n',
      );
      expect(hasil.baris, hasLength(2));
      expect(hasil.baris.first.nama, 'Ana\nPutri');
      // Budi ada di baris ketiga BERKAS, bukan baris data kedua.
      expect(hasil.baris.last.nomorBaris, 4);
    });

    test('petik di tengah kata (O\'Brien) tidak dianggap pembuka kutip', () {
      final hasil = uraiTeksCsvAnggota("npm,nama\n2101001,O'Brien\n2101002,Ana\n");
      expect(hasil.baris, hasLength(2));
      expect(hasil.baris.first.nama, "O'Brien");
      expect(hasil.baris.last.nama, 'Ana');
    });
  });

  group('Encoding', () {
    test('UTF-8 biasa terbaca utuh', () {
      final bytes = utf8.encode('npm,nama\n2101001,Muhammad Fauzān\n');
      final hasil = uraiBerkasCsvAnggota(bytes);
      expect(hasil.baris.first.nama, 'Muhammad Fauzān');
    });

    test('berkas Windows-1252 tetap terbaca, hurufnya tidak rusak', () {
      // 'René' dalam Windows-1252: byte 0xE9 BUKAN UTF-8 yang sah.
      final bytes = <int>[
        ...latin1.encode('npm,nama\n2101001,'),
        0x52, 0x65, 0x6E, 0xE9, 0x0A,
      ];
      final hasil = uraiBerkasCsvAnggota(bytes);

      expect(hasil.baris, hasLength(1));
      expect(hasil.baris.first.nama, 'René');
      // Kalau di-decode sebagai UTF-8 yang ditoleransi, hasilnya 'Ren�' dan
      // tidak ada satu pun galat yang muncul.
      expect(hasil.baris.first.nama.contains('�'), isFalse);
    });

    test('berkas UTF-16 ditolak dengan sebab yang jelas, bukan dibaca kosong', () {
      final bytes = <int>[0xFF, 0xFE, ...utf8.encode('npm,nama\n')];
      final hasil = uraiBerkasCsvAnggota(bytes);

      expect(hasil.baris, isEmpty);
      expect(hasil.masalahBerkas, hasLength(1));
      expect(hasil.masalahBerkas.first, contains('UTF-16'));
    });

    test('berkas kosong dilaporkan kosong', () {
      expect(uraiTeksCsvAnggota('   \n\n').masalahBerkas, isNotEmpty);
      expect(uraiBerkasCsvAnggota(<int>[]).masalahBerkas, isNotEmpty);
    });
  });

  group('Judul kolom', () {
    test('urutan kolom bebas dan nama alias diterima', () {
      final hasil = uraiTeksCsvAnggota(
        'Nama Lengkap,NIM,Jurusan,Status\nAna,2101001,Manajemen S1,aktif\n',
      );
      final b = hasil.baris.first;
      expect(b.npm, '2101001');
      expect(b.nama, 'Ana');
      expect(b.prodi, kJudulS1);
      expect(b.status, 'Aktif');
    });

    test('tanpa kolom User ID seluruh berkas ditolak, sebabnya disebut', () {
      final hasil = uraiTeksCsvAnggota('nama,prodi\nAna,Manajemen (S1)\n');
      expect(hasil.baris, isEmpty);
      expect(hasil.masalahBerkas.first, contains('User ID'));
    });

    test('tanpa kolom Nama seluruh berkas ditolak', () {
      final hasil = uraiTeksCsvAnggota('npm,prodi\n2101001,Manajemen (S1)\n');
      expect(hasil.masalahBerkas.first, contains('Nama'));
    });

    test('kolom tak dikenal dilaporkan, tidak dibuang diam-diam', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,alamat,kota\n2101001,Ana,Jl. Merdeka,Ciamis\n',
      );
      expect(hasil.kolomDiabaikan, containsAll(<String>['alamat', 'kota']));
      expect(hasil.kolomDikenali, contains('nama'));
    });

    test('kolom role diabaikan, dan hal itu diberitahukan', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,role\n2101001,Ana,Dosen\n',
      );
      expect(hasil.masalahBerkas, isEmpty);
      expect(hasil.catatanBerkas.join(' '), contains('Mahasiswa'));
      expect(hasil.baris.first.untukRpc().containsKey('role'), isFalse);
    });
  });

  group('Pembersihan nilai', () {
    test('notasi ilmiah dari Excel ditolak per baris, bukan diimpor', () {
      // Excel berbahasa Indonesia memakai koma sebagai pemisah desimal, jadi
      // bentuk yang benar-benar muncul adalah 2,10101E+06 — dan pemisah
      // kolomnya pun jadi titik koma.
      final hasil = uraiTeksCsvAnggota(
        'npm;nama\n2,10101E+06;Ana\n2101002;Budi\n',
      );
      expect(hasil.baris.first.siap, isFalse);
      expect(hasil.baris.first.masalah.join(' '), contains('notasi ilmiah'));
      // Baris yang benar tetap bisa dikirim: satu baris rusak tidak
      // menggagalkan seluruh berkas.
      expect(hasil.baris.last.siap, isTrue);
      expect(hasil.siap, hasLength(1));
    });

    test('notasi ilmiah dengan titik desimal juga ditolak', () {
      final hasil = uraiTeksCsvAnggota('npm,nama\n2.10101E+06,Ana\n');
      expect(hasil.baris.first.siap, isFalse);
      expect(hasil.baris.first.masalah.join(' '), contains('notasi ilmiah'));
    });

    test('petik depan penanda Teks dari Excel dibuang', () {
      final hasil = uraiTeksCsvAnggota("npm,nama\n'2101001,Ana\n");
      expect(hasil.baris.first.npm, '2101001');
      expect(hasil.baris.first.siap, isTrue);
    });

    test('User ID ganda di dalam berkas ditandai pada kemunculan kedua', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama\n2101001,Ana\n2101001,Ana Lain\n',
      );
      expect(hasil.baris.first.siap, isTrue);
      expect(hasil.baris.last.siap, isFalse);
      expect(hasil.baris.last.masalah.join(' '), contains('baris 2'));
    });

    test('User ID atau Nama kosong ditolak per baris', () {
      final hasil = uraiTeksCsvAnggota('npm,nama\n,Ana\n2101002,\n');
      expect(hasil.baris.first.masalah, contains('User ID kosong'));
      expect(hasil.baris.last.masalah, contains('Nama kosong'));
    });

    test('status diseragamkan, nilai asing disimpan apa adanya', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,status\n2101001,Ana,tidak aktif\n2101002,Budi,cuti\n',
      );
      expect(hasil.baris.first.status, 'Nonaktif');
      expect(hasil.baris.last.status, 'cuti');
      expect(hasil.baris.last.siap, isTrue);
    });
  });

  group('Prodi, angkatan, dan kelulusan', () {
    test('prodi kosong ditebak dari bentuk NIM', () {
      final hasil = uraiTeksCsvAnggota('npm,nama\n2501040,Ana\n');
      expect(hasil.baris.first.prodi, kJudulS1);
      expect(hasil.baris.first.angkatan, '2025');
      expect(hasil.baris.first.catatan.join(' '), contains('ditebak'));
    });

    test('prodi kosong dan NIM tak berbentuk mahasiswa jatuh ke Umum', () {
      final hasil = uraiTeksCsvAnggota('npm,nama\n0405049502,Dosen Ana\n');
      expect(hasil.baris.first.prodi, kProdiUmum);
      // Dosen/staf tidak dibuat oleh berkas ini — disebutkan, bukan disembunyikan.
      expect(hasil.baris.first.catatan.join(' '), contains('Mahasiswa'));
    });

    test('prodi yang ditulis ala kadarnya diseragamkan', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,prodi\n2101001,Ana,manajemen s1\n2101002,Budi,KP\n',
      );
      expect(hasil.baris.first.prodi, kJudulS1);
      expect(hasil.baris.last.prodi, kJudulKp);
    });

    test('prodi yang benar-benar asing disimpan apa adanya', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,prodi\n2101001,Ana,Akuntansi\n',
      );
      expect(hasil.baris.first.prodi, 'Akuntansi');
    });

    test('Umum dan Karyawan tetap dipertahankan sebagai penanda non-mahasiswa', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,prodi\n2101001,Ana,umum\n2101002,Budi,karyawan\n',
      );
      expect(hasil.baris.first.prodi, kProdiUmum);
      expect(hasil.baris.last.prodi, kProdiKaryawan);
    });

    test('angkatan yang sudah diisi tidak ditimpa tebakan NIM', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,angkatan\n2501040,Ana,2019\n',
      );
      expect(hasil.baris.first.angkatan, '2019');
    });

    test('tahun lulus menandai alumni, kolom "Lulus" berisi kata pun begitu', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,tahun_lulus\n2101001,Ana,2019\n2101002,Budi,sudah\n',
      );
      expect(hasil.baris.first.alumni, isTrue);
      expect(hasil.baris.first.tahunLulus, '2019');
      expect(hasil.baris.last.alumni, isTrue);
      // "sudah" bukan tahun: tidak disimpan sebagai tahun lulus.
      expect(hasil.baris.last.tahunLulus, isNull);
    });

    test('tanpa kolom apa pun soal kelulusan, alumni bernilai false', () {
      final hasil = uraiTeksCsvAnggota('npm,nama\n2501040,Ana\n');
      expect(hasil.baris.first.alumni, isFalse);
      expect(hasil.baris.first.tahunLulus, isNull);
    });
  });

  group('Bentuk yang dikirim ke server', () {
    test('kuncinya persis seperti yang dibaca admin_import_members', () {
      final hasil = uraiTeksCsvAnggota(
        'npm,nama,prodi,status,angkatan,tahun_lulus,alumni\n'
        '2101001,Ana,Manajemen (S1),Aktif,2019,2023,ya\n',
      );
      final row = hasil.baris.first.untukRpc();
      expect(row.keys.toSet(), <String>{
        'npm', 'nama', 'prodi', 'status', 'angkatan', 'tahun_lulus', 'alumni',
      });
      expect(row['npm'], '2101001');
      expect(row['alumni'], isTrue);
      expect(row['tahun_lulus'], '2023');
    });

    test('contoh judul yang ditawarkan ke admin benar-benar bisa dibaca', () {
      final hasil = uraiTeksCsvAnggota('$kContohJudulCsv\n2501040,Ana,,,\n');
      expect(hasil.masalahBerkas, isEmpty);
      expect(hasil.baris, hasLength(1));
      expect(hasil.baris.first.prodi, kJudulS1);
    });
  });
}
