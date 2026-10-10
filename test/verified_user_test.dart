// Mengunci aturan centang biru (lib/services/chat_service.dart).
//
// Alasan tes ini ada: kolom `role` di tabel `chat_profiles` berisi 'Mahasiswa'
// untuk SEMUA orang — 95 dari 95 baris pada 2026-10-10, termasuk dosen dan
// admin — karena `syncUserProfile` dulu selalu menulis role bawaan. Selama
// 'Mahasiswa' diperlakukan sebagai penolakan, centangnya tidak akan pernah
// muncul. Aturannya kini bersandar pada bentuk User ID; tes ini yang menahan
// supaya tidak ada yang mengembalikannya ke kolom itu.
//
// Nilai npm di bawah disalin dari isi tabel yang sebenarnya.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/services/chat_service.dart';

void main() {
  test('NPM mahasiswa 7 digit tidak dapat centang', () {
    for (final npm in ['2501040', '2201069', '2401068', '2201002']) {
      expect(
        ChatService.isVerifiedUser('Mahasiswa', npm),
        isFalse,
        reason: 'npm $npm',
      );
    }
  });

  test('dosen 4 digit dapat centang, walau kolom role bilang Mahasiswa', () {
    for (final npm in ['3000', '2065', '2063', '2068']) {
      expect(
        ChatService.isVerifiedUser('Mahasiswa', npm),
        isTrue,
        reason: 'npm $npm',
      );
    }
  });

  test('NIDN 10 digit dapat centang', () {
    for (final npm in ['0405049502', '0421018201', '0430068708']) {
      expect(ChatService.isVerifiedUser('Mahasiswa', npm), isTrue);
    }
  });

  test('admin dan staf dapat centang', () {
    expect(ChatService.isVerifiedUser('Mahasiswa', 'admin_master'), isTrue);
    expect(ChatService.isVerifiedUser(null, 'admin'), isTrue);
    expect(ChatService.isVerifiedUser('Staf Perpustakaan', '12345'), isTrue);
  });

  test('akun tamu dan npm kosong tidak dapat centang', () {
    expect(ChatService.isVerifiedUser('Mahasiswa', 'guest'), isFalse);
    expect(ChatService.isVerifiedUser('Mahasiswa', '   '), isFalse);
  });

  test('role yang benar tetap dihormati sebagai penanda positif', () {
    // Kalau kolomnya suatu saat benar-benar terisi, role-lah yang menang.
    expect(ChatService.isVerifiedUser('Dosen', '2201069'), isTrue);
    expect(ChatService.isVerifiedUser('Admin Perpus', '2501040'), isTrue);
  });
}
