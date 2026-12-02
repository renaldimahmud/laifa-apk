import 'package:flutter_test/flutter_test.dart';
import 'package:laifa/models/softskill.dart';
import 'package:laifa/utils/softskill_katalog.dart';

MasterKegiatan _cari(String id) =>
    katalogSoftskillResmi.firstWhere((k) => k.id == id);

void main() {
  group('katalog softskill resmi', () {
    test('berisi 52 kegiatan dan id-nya unik', () {
      expect(katalogSoftskillResmi.length, 52);
      final id = katalogSoftskillResmi.map((k) => k.id).toList();
      expect(id.toSet().length, id.length);
    });

    test('jumlah per kategori sesuai dokumen parameter', () {
      final perKategori = <SoftskillKategori, int>{};
      for (final k in katalogSoftskillResmi) {
        perKategori[k.kategori] = (perKategori[k.kategori] ?? 0) + 1;
      }
      expect(perKategori[SoftskillKategori.tridarma], 27);
      expect(perKategori[SoftskillKategori.organisasi], 20);
      expect(perKategori[SoftskillKategori.tasawuf], 5);
    });

    test('bobot MAK Tridarma sesuai parameter', () {
      expect(_cari('TRD-MKL-INT').poin, 9);
      expect(_cari('TRD-MKL-NAS').poin, 7);
      expect(_cari('TRD-MKL-REG').poin, 5);
      expect(_cari('TRD-MKL-INTL').poin, 4);
      expect(_cari('TRD-PUB-INT').poin, 8);
      expect(_cari('TRD-PUB-NAS').poin, 6);
      expect(_cari('TRD-PUB-REG').poin, 4);
      expect(_cari('TRD-PUB-INTL').poin, 3);
      expect(_cari('TRD-ART-INT').poin, 8);
      expect(_cari('TRD-ART-KAMPUS').poin, 2);
      expect(_cari('TRD-PESERTA-ILMIAH').poin, 5);
      expect(_cari('TRD-PESERTA-PENGMAS').poin, 4);
      expect(_cari('TRD-PESERTA-KKN').poin, 3);
      expect(_cari('TRD-PESERTA-HARNAS').poin, 2);
      expect(_cari('TRD-KOMP-INT').poin, 10);
      expect(_cari('TRD-KOMP-NAS').poin, 7);
      expect(_cari('TRD-KOMP-REG').poin, 5);
      expect(_cari('TRD-KOMP-DAERAH').poin, 3);
      expect(_cari('TRD-KOMP-INTERNAL').poin, 2);
      expect(_cari('TRD-KOMP-PESERTA').poin, 1);
      expect(_cari('TRD-MAGANG-COOP').poin, 3);
      expect(_cari('TRD-RISET-INST').poin, 5);
      expect(_cari('TRD-RISET-NONINST').poin, 3);
      expect(_cari('TRD-KERJA-TETAP').poin, 5);
      expect(_cari('TRD-KERJA-PARTTIME').poin, 3);
    });

    test('bobot MAK Organisasi sesuai parameter', () {
      expect(_cari('ORG-ANGGOTA-KETUA').poin, 7);
      expect(_cari('ORG-ANGGOTA-SEKBEN').poin, 5);
      expect(_cari('ORG-ANGGOTA-STAF').poin, 3);
      expect(_cari('ORG-KEG-@@@-PEMATERI').poin, 3);
      expect(_cari('ORG-KEG-@@@-KETUA').poin, 3);
      expect(_cari('ORG-KEG-@@@-MODERATOR').poin, 2);
      expect(_cari('ORG-KEG-@@@-SEKBEN').poin, 2);
      expect(_cari('ORG-KEG-@@@-STAF').poin, 1);
      expect(_cari('ORG-KEG-PROV-KETUA').poin, 4);
      expect(_cari('ORG-KEG-PROV-SEKBEN').poin, 3);
      expect(_cari('ORG-KEG-PROV-STAF').poin, 2);
      expect(_cari('ORG-KEG-NAS-KETUA').poin, 5);
      expect(_cari('ORG-KEG-NAS-SEKBEN').poin, 4);
      expect(_cari('ORG-KEG-NAS-STAF').poin, 3);
      expect(_cari('ORG-LD-KEPEMIMPINAN').poin, 4);
      expect(_cari('ORG-LD-ORGANISASI').poin, 2);
      expect(_cari('ORG-LD-EMOSIONAL').poin, 2);
      expect(_cari('ORG-LD-ADMINISTRASI').poin, 2);
      expect(_cari('ORG-PROMOSI-SMA').poin, 4);
      expect(_cari('ORG-PROMOSI-PAMERAN').poin, 2);
    });

    test('bobot MAK Pendidikan Tasawuf sesuai parameter', () {
      expect(_cari('TSW-MANAKIBAN-QURAN').poin, 4);
      expect(_cari('TSW-MANAKIBAN-TANBIH').poin, 4);
      expect(_cari('TSW-MANAKIBAN-TAWASUL').poin, 4);
      expect(_cari('TSW-MANAKIBAN-MANQOBAH').poin, 4);
      expect(_cari('TSW-PESERTA-MANAKIBAN').poin, 1);
    });

    test('semua kegiatan aktif dan berbobot dalam batas MAK resmi', () {
      for (final k in katalogSoftskillResmi) {
        expect(k.aktif, isTrue, reason: k.id);
        expect(k.poin, greaterThanOrEqualTo(kPoinMinSoftskill), reason: k.id);
        expect(k.poin, lessThanOrEqualTo(kPoinMaksSoftskill), reason: k.id);
        expect(k.nama.trim(), isNotEmpty, reason: k.id);
      }
    });

    test('tidak ada bobot di atas MAK tertinggi yang ditetapkan (10)', () {
      expect(kPoinMaksSoftskill, 10);
      expect(
        katalogSoftskillResmi
            .map((k) => k.poin)
            .reduce((a, b) => a > b ? a : b),
        lessThanOrEqualTo(10),
      );
    });
  });
}
