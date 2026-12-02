import 'package:flutter_test/flutter_test.dart';
import 'package:laifa/models/softskill.dart';

TransaksiSoftskill _t({
  required SoftskillKategori kategori,
  required int poin,
  SoftskillStatus status = SoftskillStatus.disetujui,
  int? poinFinal,
  String id = 'x',
}) {
  return TransaksiSoftskill(
    id: id,
    mahasiswaNpm: '20230001',
    mahasiswaNama: 'Mahasiswa Uji',
    kegiatanId: 'k-$id',
    kategori: kategori,
    namaKegiatan: 'Kegiatan $id',
    poinDiajukan: poin,
    poinFinal: poinFinal,
    status: status,
    semester: 5,
    tahunAkademik: '2026/2027',
  );
}

void main() {
  group('ProgresSoftskill.hitung', () {
    test('tepat 10/15/20 membuat mahasiswa lulus', () {
      final p = ProgresSoftskill.hitung([
        _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 10),
        _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 15),
        _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 20),
      ]);

      expect(p.total, 45);
      expect(p.lulus, isTrue);
      expect(p.totalCukup, isTrue);
      expect(p.persen, 100);
      expect(p.poinKurangTotal, 0);
    });

    test('total 45 tetapi Tasawuf 5 TIDAK lulus', () {
      final p = ProgresSoftskill.hitung([
        _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 25),
        _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 15),
        _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 5),
      ]);

      expect(p.total, 45);
      expect(p.totalCukup, isTrue);
      expect(p.lulus, isFalse);
      expect(p.penghambat.single.kategori, SoftskillKategori.tasawuf);
      expect(p.penghambat.single.kurang, 15);
      // Bar keseluruhan mengikuti kategori yang paling menghambat, bukan 100%.
      expect(p.persen, closeTo(25, 0.001));
    });

    test('Organisasi kurang 1 poin tidak bisa ditutup poin kategori lain', () {
      final p = ProgresSoftskill.hitung([
        _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 12),
        _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 14),
        _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 20),
      ]);

      expect(p.total, 46);
      expect(p.lulus, isFalse);
      expect(p.penghambat.single.kategori, SoftskillKategori.organisasi);
      expect(p.penghambat.single.kurang, 1);
    });

    test('menunggu, revisi, dan ditolak tidak dihitung', () {
      final p = ProgresSoftskill.hitung([
        _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 10),
        _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 15),
        _t(
            id: '3',
            kategori: SoftskillKategori.tasawuf,
            poin: 20,
            status: SoftskillStatus.menunggu),
        _t(
            id: '4',
            kategori: SoftskillKategori.organisasi,
            poin: 8,
            status: SoftskillStatus.revisi),
        _t(
            id: '5',
            kategori: SoftskillKategori.tridarma,
            poin: 15,
            status: SoftskillStatus.ditolak),
      ]);

      expect(p.total, 25);
      expect(p.lulus, isFalse);
      expect(p.poinMenunggu, 20);
      expect(p.untuk(SoftskillKategori.tasawuf).poin, 0);
    });

    test('poin final yang dikurangi dosen yang dipakai', () {
      final p = ProgresSoftskill.hitung([
        _t(
          id: '1',
          kategori: SoftskillKategori.tridarma,
          poin: 10,
          poinFinal: 6,
        ),
      ]);

      expect(p.total, 6);
      expect(p.untuk(SoftskillKategori.tridarma).poin, 6);
    });

    test('daftar kosong menghasilkan nol dan belum lulus', () {
      final p = ProgresSoftskill.hitung(const []);
      expect(p.total, 0);
      expect(p.lulus, isFalse);
      expect(p.persen, 0);
      expect(p.poinKurangTotal, 45);
    });

    test('proyeksi tambahPoin menghitung dampak persetujuan', () {
      final awal = ProgresSoftskill.dariPoin(
        tridarma: 10,
        organisasi: 15,
        tasawuf: 10,
      );
      expect(awal.lulus, isFalse);

      final setelah = awal.tambahPoin(SoftskillKategori.tasawuf, 10);
      expect(setelah.total, 45);
      expect(setelah.lulus, isTrue);
      expect(setelah.persen, 100);
    });

    test('syarat kustom dipakai, bukan angka 45 yang ditanam', () {
      const syarat = SyaratSoftskill(
        tridarma: 5,
        organisasi: 5,
        tasawuf: 5,
        total: 15,
      );
      final p = ProgresSoftskill.hitung(
        [
          _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 5),
          _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 5),
          _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 5),
        ],
        syarat: syarat,
      );
      expect(p.lulus, isTrue);
    });
  });

  group('Syarat per program studi', () {
    test('S1 wajib 60 poin, KP dan S2 tetap 45', () {
      expect(SyaratSoftskill.untukProdi('Manajemen (S1)').total, 60);
      expect(SyaratSoftskill.untukProdi('manajemen s1').total, 60);
      expect(SyaratSoftskill.untukProdi('KP (D3)').total, 45);
      expect(SyaratSoftskill.untukProdi('Manajemen (S2)').total, 45);
      expect(SyaratSoftskill.untukProdi('').total, 45);
    });

    test('mahasiswa S1 dengan 59 poin belum lulus', () {
      final p = ProgresSoftskill.hitung(
        [
          _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 20),
          _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 19),
          _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 20),
        ],
        syarat: SyaratSoftskill.untukProdi('Manajemen (S1)'),
      );

      expect(p.total, 59);
      expect(p.lulus, isFalse);
      expect(p.poinKurangTotal, 1);
    });

    test('mahasiswa S1 dengan tepat 60 poin lulus', () {
      final p = ProgresSoftskill.hitung(
        [
          _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 20),
          _t(id: '2', kategori: SoftskillKategori.organisasi, poin: 20),
          _t(id: '3', kategori: SoftskillKategori.tasawuf, poin: 20),
        ],
        syarat: SyaratSoftskill.untukProdi('Manajemen (S1)'),
      );

      expect(p.total, 60);
      expect(p.poinKurangTotal, 0);
      expect(p.lulus, isTrue);
    });

    test('syarat 45 dari backend dinaikkan ke 60 untuk S1', () {
      const dariBackend = SyaratSoftskill();
      final hasil = dariBackend.denganTotalMinimal('Manajemen (S1)');
      expect(hasil.total, 60);
      expect(hasil.tridarma, 10);
      expect(hasil.organisasi, 15);
      expect(hasil.tasawuf, 20);

      // KP tidak berubah dan syarat yang lebih tinggi tidak diturunkan.
      expect(hasil.denganTotalMinimal('KP (D3)').total, 60);
      const lebihTinggi = SyaratSoftskill(total: 80);
      expect(lebihTinggi.denganTotalMinimal('Manajemen (S1)').total, 80);
    });
  });

  group('pesanReviewSoftskill', () {
    test('persetujuan memuat jumlah poin dan pesan pembaruan', () {
      final pesan = pesanReviewSoftskill(
        namaKegiatan: 'Penyaji Makalah — Nasional',
        status: SoftskillStatus.disetujui,
        poin: 7,
      );
      expect(pesan, contains('disetujui'));
      expect(pesan, contains('7 poin'));
      expect(pesan, contains('diperbarui'));
    });

    test('catatan verifikator selalu ikut tampil di notifikasi', () {
      final revisi = pesanReviewSoftskill(
        namaKegiatan: 'Peserta Manakiban',
        status: SoftskillStatus.revisi,
        catatan: 'Bukti belum mencantumkan nama.',
      );
      expect(revisi, contains('Catatan: Bukti belum mencantumkan nama.'));

      final tolak = pesanReviewSoftskill(
        namaKegiatan: 'Peserta Manakiban',
        status: SoftskillStatus.ditolak,
        catatan: 'Kegiatan bukan untuk mahasiswa ini.',
      );
      expect(tolak, contains('ditolak'));
      expect(tolak, contains('Catatan: Kegiatan bukan untuk mahasiswa ini.'));
    });
  });

  group('pesanPengingatSoftskill', () {
    test('mahasiswa tanpa poin diberi tahu belum ada dan sisa target', () {
      final pesan = pesanPengingatSoftskill(
        nama: 'Siti Aminah',
        total: 0,
        target: 60,
      );
      expect(pesan, contains('Halo Siti Aminah'));
      expect(pesan, contains('belum ada'));
      expect(pesan, contains('Masih kurang 60 poin'));
      expect(pesan, contains('menu Poin Softskill'));
    });

    test('poin sebagian menyebut jumlah saat ini, target, dan poin menunggu',
        () {
      final pesan = pesanPengingatSoftskill(
        nama: 'Rizky',
        total: 30,
        target: 60,
        menunggu: 4,
      );
      expect(pesan, contains('baru 30 dari 60 poin'));
      expect(pesan, contains('4 poin sedang menunggu verifikasi'));
      expect(pesan, contains('Masih kurang 30 poin'));
    });

    test('catatan tambahan ikut terkirim', () {
      final pesan = pesanPengingatSoftskill(
        nama: 'Ahmad',
        total: 0,
        target: 45,
        catatan: 'Batas pengajuan akhir bulan.',
      );
      expect(pesan, contains('Catatan: Batas pengajuan akhir bulan.'));
    });
  });

  group('SyaratSoftskill.dariJson', () {
    test('menerima peta biasa', () {
      final s = SyaratSoftskill.dariJson({
        'tridarma': 10,
        'organisasi': 15,
        'tasawuf': 20,
        'total': 45,
      });
      expect(s.tridarma, 10);
      expect(s.organisasi, 15);
      expect(s.tasawuf, 20);
      expect(s.total, 45);
    });

    test('menerima daftar baris GSheet', () {
      final s = SyaratSoftskill.dariJson([
        {'kode': 'tridarma', 'min_poin': 12},
        {'kode': 'organisasi', 'min_poin': 16},
        {'kode': 'tasawuf', 'min_poin': 20},
        {'kode': 'total', 'min_poin': 48},
      ]);
      expect(s.tridarma, 12);
      expect(s.organisasi, 16);
      expect(s.total, 48);
    });

    test('data separuh kembali ke syarat bawaan, bukan nol', () {
      final s = SyaratSoftskill.dariJson({'tridarma': 10});
      expect(s.total, 45);
      expect(s.tasawuf, 20);
    });
  });

  group('pembaca model toleran', () {
    test('MasterKegiatan membaca kunci GSheet berhuruf besar', () {
      final k = MasterKegiatan.dariJson({
        'ID': 'K-01',
        'Kategori': 'Tridarma',
        'Nama': 'Seminar Nasional',
        'Poin': '10',
        'Wajib Bukti': 'TRUE',
        'Aktif': 'ya',
      });

      expect(k, isNotNull);
      expect(k!.id, 'K-01');
      expect(k.kategori, SoftskillKategori.tridarma);
      expect(k.poin, 10);
      expect(k.wajibBukti, isTrue);
      expect(k.aktif, isTrue);
    });

    test('TransaksiSoftskill membaca status dan angka berbentuk teks', () {
      final t = TransaksiSoftskill.dariJson({
        'ID': 'T-1',
        'NPM': '20230001',
        'Nama': 'Siti',
        'Kategori': 'Pendidikan Tasawuf',
        'Nama Kegiatan': 'Pelatihan Tasawuf',
        'Poin': '20',
        'Status': 'Menunggu Verifikasi',
        'Semester': '5',
        'Tahun Akademik': '2026/2027',
        'Tanggal Kegiatan': '2026-10-12',
      });

      expect(t, isNotNull);
      expect(t!.kategori, SoftskillKategori.tasawuf);
      expect(t.poinDiajukan, 20);
      expect(t.status, SoftskillStatus.menunggu);
      expect(t.tanggalKegiatan, DateTime(2026, 10, 12));
    });

    test('baris tanpa id/nama/poin ditolak, bukan dibuat dengan poin 0', () {
      expect(MasterKegiatan.dariJson({'Nama': 'Tanpa ID'}), isNull);
      expect(
        TransaksiSoftskill.dariJson({'id': 'T', 'npm': '1'}),
        isNull,
      );
    });
  });

  group('saringan riwayat dan ringkasan status', () {
    final daftar = [
      _t(id: '1', kategori: SoftskillKategori.tridarma, poin: 10),
      _t(
          id: '2',
          kategori: SoftskillKategori.organisasi,
          poin: 15,
          status: SoftskillStatus.menunggu),
      _t(
          id: '3',
          kategori: SoftskillKategori.tasawuf,
          poin: 20,
          status: SoftskillStatus.revisi),
      _t(
          id: '4',
          kategori: SoftskillKategori.tridarma,
          poin: 8,
          status: SoftskillStatus.ditolak),
    ];

    test('null berarti semua', () {
      expect(saringRiwayat(daftar, null).length, 4);
    });

    test('menyaring tepat satu status', () {
      expect(saringRiwayat(daftar, SoftskillStatus.menunggu).single.id, '2');
    });

    test('ringkasan menghitung setiap status', () {
      final r = ringkasanStatus(daftar);
      expect(r[SoftskillStatus.disetujui], 1);
      expect(r[SoftskillStatus.menunggu], 1);
      expect(r[SoftskillStatus.revisi], 1);
      expect(r[SoftskillStatus.ditolak], 1);
    });
  });
}
