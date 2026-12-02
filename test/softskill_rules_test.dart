import 'package:flutter_test/flutter_test.dart';
import 'package:laifa/utils/softskill_rules.dart';

void main() {
  group('bolehMengisiSoftskill', () {
    test('mahasiswa aktif boleh mengisi', () {
      expect(
        bolehMengisiSoftskill(
          role: 'Mahasiswa',
          prodi: 'KP (D3)',
        ),
        isTrue,
      );
    });

    test('role tidak membedakan besar-kecil huruf dan spasi', () {
      expect(
        bolehMengisiSoftskill(role: '  mAhAsIsWa  ', prodi: 'Manajemen (S1)'),
        isTrue,
      );
    });

    test('dosen ditolak', () {
      expect(
        bolehMengisiSoftskill(role: 'Dosen', prodi: 'Umum'),
        isFalse,
      );
    });

    test('admin ditolak', () {
      expect(
        bolehMengisiSoftskill(role: 'Admin', prodi: 'Umum'),
        isFalse,
      );
    });

    test('karyawan/staf ditolak walau role-nya tidak persis', () {
      expect(
        bolehMengisiSoftskill(role: 'Karyawan', prodi: 'Karyawan'),
        isFalse,
      );
      expect(
        bolehMengisiSoftskill(role: 'Staf Perpustakaan', prodi: 'Umum'),
        isFalse,
      );
    });

    test('alumni ditolak', () {
      expect(
        bolehMengisiSoftskill(
          role: 'Mahasiswa',
          prodi: 'Manajemen (S1)',
          alumni: true,
        ),
        isFalse,
      );
    });

    test('role Mahasiswa dengan prodi penanda non-mahasiswa ditolak', () {
      expect(
        bolehMengisiSoftskill(role: 'Mahasiswa', prodi: 'Umum'),
        isFalse,
      );
      expect(
        bolehMengisiSoftskill(role: 'Mahasiswa', prodi: 'Karyawan'),
        isFalse,
      );
    });

    test('role kosong atau tidak dikenal ditolak', () {
      expect(bolehMengisiSoftskill(role: null, prodi: 'KP (D3)'), isFalse);
      expect(bolehMengisiSoftskill(role: '', prodi: 'KP (D3)'), isFalse);
      expect(bolehMengisiSoftskill(role: 'Alumni', prodi: 'KP (D3)'), isFalse);
    });

    test('prodi kosong tetap boleh bila role-nya Mahasiswa', () {
      expect(bolehMengisiSoftskill(role: 'Mahasiswa', prodi: ''), isTrue);
    });
  });

  group('adalahSuperAdminSoftskill', () {
    test('Bambang Kurnia Nugraha sebagai dosen dikenali', () {
      expect(
        adalahSuperAdminSoftskill(
          nama: 'Bambang Kurnia Nugraha',
          role: 'Dosen',
        ),
        isTrue,
      );
    });

    test('nama tidak membedakan besar-kecil huruf, spasi, dan gelar', () {
      expect(
        adalahSuperAdminSoftskill(
          nama: '  bambang   KURNIA nugraha, S.E., M.M. ',
          role: 'dosen',
        ),
        isTrue,
      );
    });

    test('akun mahasiswa dengan nama yang sama tetap ditolak', () {
      expect(
        adalahSuperAdminSoftskill(
          nama: 'Bambang Kurnia Nugraha',
          role: 'Mahasiswa',
        ),
        isFalse,
      );
    });

    test('nama lain atau kosong ditolak', () {
      expect(
        adalahSuperAdminSoftskill(nama: 'Dosen Lain', role: 'Dosen'),
        isFalse,
      );
      expect(adalahSuperAdminSoftskill(nama: null, role: 'Admin'), isFalse);
    });
  });
}
