// Mengunci perilaku layar Tambah Anggota (lib/screens/admin/admin_member_form.dart).
//
// Yang diuji di sini adalah dua hal yang tidak akan memunculkan galat apa pun
// kalau salah — hanya data yang tersimpan berbeda dari yang dilihat admin:
//
// 1. Angkatan HARUS terlihat di mode Tambah. Ia terisi sendiri dari bentuk NIM
//    (2501045 -> angkatan 2025), dan nilai yang tersimpan tanpa pernah tampil
//    adalah keadaan yang justru dihindari di proyek ini. Uji ini menjaga agar
//    kolomnya tidak kembali disembunyikan di balik sakelar Alumni.
// 2. Program studi yang ditebak dari NIM harus BENAR-BENAR berpindah di layar,
//    bukan hanya berubah di variabel. `DropdownButtonFormField` menyimpan
//    pilihannya di keadaan internal dan tidak mengikuti `initialValue` yang
//    berubah; karena itu kolomnya diberi `key` — dan uji ini yang membuktikan
//    kuncinya bekerja.
// 3. Validasi menolak User ID/Nama kosong SEBELUM menyentuh server.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:perpus_stielm/models/member.dart';
import 'package:perpus_stielm/screens/admin/admin_member_form.dart';
import 'package:perpus_stielm/services/admin_service.dart';
import 'package:perpus_stielm/utils/prodi_rules.dart';

Widget _layar() {
  return ChangeNotifierProvider<AdminService>(
    create: (_) => AdminService(),
    child: const MaterialApp(home: AdminMemberFormScreen()),
  );
}

void main() {
  group('Tambah Anggota — isian otomatis dari NIM', () {
    testWidgets('angkatan selalu terlihat di mode Tambah', (tester) async {
      await tester.pumpWidget(_layar());

      expect(find.text('Angkatan (tahun masuk)'), findsOneWidget);
      expect(find.text('Alumni STIELM'), findsOneWidget);
      // Tahun lulus baru masuk akal setelah penanda alumni menyala.
      expect(find.text('Tahun lulus'), findsNothing);
    });

    testWidgets('NIM 7 digit mengisi program studi dan angkatan', (tester) async {
      await tester.pumpWidget(_layar());

      await tester.enterText(find.byType(TextFormField).first, '2501045');
      await tester.pumpAndSettle();

      // Program studi: pilihannya benar-benar berpindah di layar.
      expect(find.text(kJudulS1), findsOneWidget);
      // Angkatan: terlihat dan terisi 2025.
      expect(find.text('2025'), findsOneWidget);
    });

    testWidgets('NIM yang bukan bentuk mahasiswa tidak mengarang prodi',
        (tester) async {
      await tester.pumpWidget(_layar());

      await tester.enterText(find.byType(TextFormField).first, '0405049502');
      await tester.pumpAndSettle();

      // Tetap di nilai bawaan, dan angkatan tidak dikarang.
      expect(find.text(kProdiUmum), findsOneWidget);
      expect(find.text('2025'), findsNothing);
    });
  });

  group('Tambah Anggota — validasi', () {
    testWidgets('User ID dan Nama kosong ditolak tanpa menghubungi server',
        (tester) async {
      await tester.pumpWidget(_layar());

      // Tombolnya ada di bawah lipatan layar uji (800x600), jadi digulirkan
      // dulu — persis seperti admin yang menggulir form di HP.
      await tester.ensureVisible(find.text('TAMBAH ANGGOTA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TAMBAH ANGGOTA'));
      await tester.pumpAndSettle();

      expect(find.text('User ID tidak boleh kosong'), findsOneWidget);
      expect(find.text('Nama tidak boleh kosong'), findsOneWidget);
      // Tidak ada dialog sandi: validasi berhenti sebelum langkah itu.
      expect(find.text('Sandi Admin'), findsNothing);
    });

    testWidgets('User ID berspasi ditolak', (tester) async {
      await tester.pumpWidget(_layar());

      await tester.enterText(find.byType(TextFormField).first, '2501 045');
      await tester.enterText(find.byType(TextFormField).at(1), 'Ana');
      await tester.ensureVisible(find.text('TAMBAH ANGGOTA'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('TAMBAH ANGGOTA'));
      await tester.pumpAndSettle();

      expect(find.text('User ID tidak boleh berspasi'), findsOneWidget);
      expect(find.text('Sandi Admin'), findsNothing);
    });
  });

  group('Ubah Data Anggota', () {
    testWidgets('memuat data anggota dan mengunci User ID', (tester) async {
      await tester.pumpWidget(ChangeNotifierProvider<AdminService>(
        create: (_) => AdminService(),
        child: MaterialApp(
          home: AdminMemberFormScreen(
            member: Member(
              npm: '2502001',
              name: 'Uji Ubah',
              prodi: kJudulKp,
              status: 'Aktif',
            ),
          ),
        ),
      ));

      expect(find.text('Ubah Data Anggota'), findsOneWidget);
      expect(find.text('SIMPAN PERUBAHAN'), findsOneWidget);
      expect(find.text(kJudulKp), findsOneWidget);

      // User ID tampil tetapi tidak bisa diketik: ia kunci barisnya.
      final userField = tester.widget<TextFormField>(find.byType(TextFormField).first);
      expect(userField.enabled, isFalse);

      // Alumni tidak ditawarkan di layar ini — ia punya bagiannya sendiri
      // di lembar detail, dan menggandakannya berarti dua penulis.
      expect(find.text('Alumni STIELM'), findsNothing);
    });
  });
}
