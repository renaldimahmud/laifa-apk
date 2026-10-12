// Mengunci draf pesan pembuka BUMK Marketplace
// (lib/utils/chat_produk.dart).
//
// Draf ini satu-satunya keterangan yang diterima penjual tentang barang mana
// yang ditanyakan — ruang obrolan tidak punya kartu produk, dan penjual tidak
// bisa melihat layar pembeli. Karena itu isinya diuji sampai ke baris kosong
// yang tidak boleh muncul: "💰 " yang menggantung atau "null" di tengah pesan
// membuat penjual mengira aplikasinya rusak.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/chat_produk.dart';

void main() {
  group('Format rupiah', () {
    test('memberi titik tiap tiga angka', () {
      expect(formatRupiah(85000), 'Rp 85.000');
      expect(formatRupiah(5000), 'Rp 5.000');
      expect(formatRupiah(1000000), 'Rp 1.000.000');
      expect(formatRupiah(999), 'Rp 999');
    });

    test('angka yang tidak bulat dibulatkan', () {
      expect(formatRupiah(5000.6), 'Rp 5.001');
    });
  });

  group('Draf lengkap', () {
    test('membawa pertanyaan baku dan identitas barangnya', () {
      final draf = drafTanyaProduk(
        judul: 'Buku Manajemen Keuangan Edisi 4',
        harga: 'Rp 85.000',
        kondisi: 'Bagus',
        lokasi: 'Perpus',
        deskripsi: 'Kondisi 90% bersih tanpa coretan stabilo tebal.',
      );

      expect(draf, contains('apakah ini masih ada?'));
      expect(draf, contains('Buku Manajemen Keuangan Edisi 4'));
      expect(draf, contains('Rp 85.000'));
      expect(draf, contains('Bagus • Perpus'));
      expect(draf, contains('Kondisi 90% bersih'));
    });

    test('nomor iklan tidak lagi ditulis — kartunya sudah membawa tautannya', () {
      final draf = drafTanyaProduk(judul: 'Kalkulator');
      expect(draf, isNot(contains('Iklan BUMK')));
    });

    test('pertanyaan bakunya ada di baris pertama', () {
      final draf = drafTanyaProduk(judul: 'Kalkulator', harga: 'Rp 20.000');
      expect(draf.split('\n').first, 'Halo, apakah ini masih ada? 😊');
    });

    test('judul dan harga terpisah barisnya', () {
      final draf = drafTanyaProduk(judul: 'Kalkulator', harga: 'Rp 20.000');
      expect(draf, contains('📦 Kalkulator'));
      expect(draf, contains('💰 Rp 20.000'));
    });
  });

  group('Bagian yang boleh tidak ada', () {
    test('harga kosong tidak meninggalkan baris menggantung', () {
      final draf = drafTanyaProduk(judul: 'Kalkulator', harga: '  ');
      expect(draf, isNot(contains('💰')));
      expect(draf, isNot(contains('null')));
      expect(draf, contains('📦 Kalkulator'));
    });

    test('kondisi saja, atau lokasi saja, tetap terbaca', () {
      expect(drafTanyaProduk(judul: 'Meja', kondisi: 'Bekas'),
          contains('📍 Bekas'));
      expect(drafTanyaProduk(judul: 'Meja', lokasi: 'Perpus'),
          contains('📍 Perpus'));
    });

    test('keterangan kosong tidak ikut ditulis', () {
      final draf = drafTanyaProduk(judul: 'Meja', deskripsi: '   ');
      expect(draf, isNot(contains('📝')));
      expect(draf, isNot(contains('null')));
    });

    test('judul kosong tetap menghasilkan kalimat yang masuk akal', () {
      final draf = drafTanyaProduk(judul: '   ');
      expect(draf, contains('📦 Barang ini'));
    });

    test('semua bagian kosong: hanya pertanyaan baku yang terkirim', () {
      final draf = drafTanyaProduk(judul: '');
      expect(draf.trim(), 'Halo, apakah ini masih ada? 😊\n\n📦 Barang ini');
    });
  });

  group('Cuplikan keterangan', () {
    test('baris baru dan spasi berturut-turut dirapatkan', () {
      expect(
        cuplikanKeterangan('Baris satu\n\n  Baris   dua\n'),
        'Baris satu Baris dua',
      );
    });

    test('dipotong pada batasnya, dengan elipsis', () {
      final panjang = 'a' * 300;
      final hasil = cuplikanKeterangan(panjang);
      expect(hasil.length, kBatasCuplikanKeterangan + 1);
      expect(hasil.endsWith('…'), isTrue);
    });

    test('yang pendek tidak dipotong dan tidak diberi elipsis', () {
      expect(cuplikanKeterangan('Pendek saja'), 'Pendek saja');
      expect(cuplikanKeterangan('Pendek saja'), isNot(contains('…')));
    });

    test('spasi di ujung potongan tidak ikut terbawa', () {
      final hasil = cuplikanKeterangan('${'kata ' * 40}akhir');
      expect(hasil.endsWith(' …'), isFalse);
    });

    test('keterangan kosong menghasilkan string kosong', () {
      expect(cuplikanKeterangan(''), '');
      expect(cuplikanKeterangan('   \n  '), '');
    });
  });

  group('Ringkasan barang dari baris bumk_products', () {
    test('membaca id, nama, harga, dan foto utamanya', () {
      final ringkasan = ringkasanProduk({
        'id': 13,
        'title': 'keripik pisang',
        'price': 5000,
        'image_urls': ['https://contoh/1.jpg', 'https://contoh/2.jpg'],
      });

      expect(ringkasan.id, '13');
      expect(ringkasan.judul, 'keripik pisang');
      expect(ringkasan.harga, 'Rp 5.000');
      expect(ringkasan.gambar, 'https://contoh/1.jpg');
    });

    test('image_url tunggal dipakai bila image_urls tidak ada', () {
      expect(
        ringkasanProduk({'id': '9', 'title': 'OS deepin', 'image_url': 'https://contoh/a.jpg'}).gambar,
        'https://contoh/a.jpg',
      );
    });

    test('daftar foto yang isinya kosong diabaikan, bukan dijadikan gambar', () {
      final ringkasan = ringkasanProduk({
        'id': '9',
        'title': 'OS deepin',
        'image_urls': ['', '  ', 'https://contoh/b.jpg'],
      });
      expect(ringkasan.gambar, 'https://contoh/b.jpg');
    });

    test('harga berbentuk teks tetap terbaca', () {
      expect(ringkasanProduk({'id': '1', 'title': 'Meja', 'price': '75000'}).harga, 'Rp 75.000');
    });

    test('iklan tanpa judul menjadi "Barang", bukan kosong', () {
      expect(ringkasanProduk({'id': '1'}).judul, 'Barang');
    });

    test('iklan tanpa harga dan tanpa foto tidak mengarang nilai', () {
      final ringkasan = ringkasanProduk({'id': '1', 'title': 'Meja'});
      expect(ringkasan.harga, isEmpty);
      expect(ringkasan.gambar, isNull);
    });

    test('id boleh diambil dari luar barisnya', () {
      expect(ringkasanProduk({'title': 'Meja'}, idFallback: '77').id, '77');
    });
  });

  group('Isi teks pesan kartu barang', () {
    test('membawa nama dan harganya supaya terbaca aplikasi versi lama', () {
      expect(
        isiPesanKartuProduk(const RingkasanProduk(id: '1', judul: 'keripik pisang', harga: 'Rp 5.000')),
        'keripik pisang — Rp 5.000',
      );
    });

    test('tanpa harga hanya namanya', () {
      expect(
        isiPesanKartuProduk(const RingkasanProduk(id: '1', judul: 'Meja', harga: '')),
        'Meja',
      );
    });

    test('tanpa nama tetap berbunyi "Barang"', () {
      expect(
        isiPesanKartuProduk(const RingkasanProduk(id: '1', judul: '  ', harga: 'Rp 1.000')),
        'Barang — Rp 1.000',
      );
    });
  });
}
