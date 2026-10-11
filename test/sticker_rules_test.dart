// Mengunci aturan stiker obrolan (lib/utils/sticker_rules.dart).
//
// Yang diuji di sini BUKAN "fungsinya jalan", melainkan kasus-kasus yang kalau
// meleset tidak memunculkan galat apa pun — hanya stiker yang tidak bisa
// dimuat, atau berkas yang salah lolos ke penyimpanan:
//
// 1. Jenis gambar ditebak dari ISI berkas. Berkas yang dinamai `.webp` padahal
//    isinya PDF harus DITOLAK. Inilah yang membedakan fungsi di sini dari
//    `imageExtensionFromBytes` yang sudah ada, yang cadangannya `'jpg'` —
//    sehingga PDF lolos sebagai gambar tanpa satu pun galat muncul.
// 2. Nama berkas dari pengguna tidak boleh menyentuh jalur penyimpanan.
//    Berkas bernama `../../evil.png` tidak boleh bisa keluar dari folder
//    `stickers/`.
// 3. Batas ukuran harus dihitung pada byte, bukan pada perkiraan.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/utils/sticker_rules.dart';

/// Kepala berkas yang sungguhan, bukan karangan: satu-satunya cara menebak
/// jenis gambar adalah membaca beberapa byte pertamanya.
final Uint8List png = Uint8List.fromList(const [
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D,
]);
final Uint8List jpg = Uint8List.fromList(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
final Uint8List gif = Uint8List.fromList(const [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);
final Uint8List webp = Uint8List.fromList(const [
  0x52, 0x49, 0x46, 0x46, // 'RIFF'
  0x24, 0x00, 0x00, 0x00, // ukuran
  0x57, 0x45, 0x42, 0x50, // 'WEBP'
  0x56, 0x50, 0x38, 0x4C,
]);

/// WAV juga berawalan 'RIFF'. Kalau pemeriksaannya cuma 'RIFF' di awal, berkas
/// audio akan lolos sebagai stiker.
final Uint8List wav = Uint8List.fromList(const [
  0x52, 0x49, 0x46, 0x46, // 'RIFF'
  0x24, 0x00, 0x00, 0x00,
  0x57, 0x41, 0x56, 0x45, // 'WAVE'
]);

final Uint8List pdf = Uint8List.fromList(const [0x25, 0x50, 0x44, 0x46, 0x2D, 0x31]);

/// Bytes PNG dengan ukuran total [panjang].
Uint8List pngSeukuran(int panjang) {
  final bytes = Uint8List(panjang);
  bytes.setRange(0, png.length, png);
  return bytes;
}

void main() {
  group('jenisGambarDariBytes', () {
    test('mengenali format yang didukung aplikasi', () {
      expect(jenisGambarDariBytes(png), 'png');
      expect(jenisGambarDariBytes(jpg), 'jpg');
      expect(jenisGambarDariBytes(gif), 'gif');
      expect(jenisGambarDariBytes(webp), 'webp');
    });

    test('menolak yang bukan gambar — TIDAK jatuh ke cadangan "jpg"', () {
      // Inilah bedanya dengan imageExtensionFromBytes. Kalau fungsi ini
      // mengembalikan 'jpg' untuk PDF, berkas PDF akan terkirim sebagai stiker
      // dan tampil sebagai kotak kosong di semua orang.
      expect(jenisGambarDariBytes(pdf), isNull);
      expect(jenisGambarDariBytes(Uint8List(0)), isNull);
      expect(jenisGambarDariBytes(Uint8List.fromList(const [0x00, 0x01, 0x02])), isNull);
    });

    test("'RIFF' saja tidak cukup — WAV bukan gambar", () {
      expect(jenisGambarDariBytes(wav), isNull);
    });

    test('berkas yang lebih pendek dari tandanya tidak melempar', () {
      // Membaca 12 byte pertama dari berkas 4 byte akan melempar kalau tidak
      // dijaga, dan galat itu muncul saat admin memilih berkas — bukan saat
      // uji.
      expect(jenisGambarDariBytes(Uint8List.fromList(const [0x52, 0x49, 0x46, 0x46])), isNull);
      expect(jenisGambarDariBytes(Uint8List.fromList(const [0x89])), isNull);
    });
  });

  group('periksaStiker', () {
    test('gambar yang wajar diterima dan menghasilkan kunci', () {
      final hasil = periksaStiker(bytes: png, namaBerkas: 'kucing.webp');
      expect(hasil.galat, isNull);
      expect(hasil.kunci, isNotNull);
      expect(hasil.jenis, 'png');
    });

    test('berkas kosong ditolak dengan pesan yang menyebut berkasnya', () {
      final hasil = periksaStiker(bytes: Uint8List(0), namaBerkas: 'kosong.png');
      expect(hasil.galat, contains('kosong.png'));
      expect(hasil.kunci, isNull);
    });

    test('berkas bernama .webp tapi isinya PDF tetap ditolak', () {
      // Kasus paling penting di berkas ini: yang diperiksa isinya, bukan
      // namanya. Kalau pemeriksaannya memakai `imageExtension` (dari nama),
      // berkas ini lolos.
      final hasil = periksaStiker(bytes: pdf, namaBerkas: 'stiker-lucu.webp');
      expect(hasil.galat, isNotNull);
      expect(hasil.kunci, isNull);
      expect(hasil.galat, contains('stiker-lucu.webp'));
    });

    test('tepat di batas ukuran masih lolos', () {
      final hasil = periksaStiker(
        bytes: pngSeukuran(kBatasStikerBytes),
        namaBerkas: 'pas.png',
      );
      expect(hasil.galat, isNull);
      expect(hasil.kunci, isNotNull);
    });

    test('satu byte melewati batas ditolak', () {
      final hasil = periksaStiker(
        bytes: pngSeukuran(kBatasStikerBytes + 1),
        namaBerkas: 'kebesaran.png',
      );
      expect(hasil.galat, isNotNull);
      expect(hasil.kunci, isNull);
      // Pesannya menyebut ukuran yang bisa ditindaklanjuti, bukan sekadar
      // "gagal".
      expect(hasil.galat, contains('KB'));
    });

    test('gambar besar yang dikompilasi dari berkas asing tetap ditolak', () {
      // Gambar 2 MB (mis. foto kamera yang dikira stiker) harus ditolak
      // sebelum diunggah — bukan setelah.
      final hasil = periksaStiker(bytes: pngSeukuran(2 * 1024 * 1024));
      expect(hasil.galat, isNotNull);
      expect(hasil.galat, contains('2.0 MB'));
    });

    test('ukuran diperiksa SETELAH jenis — non-gambar besar tetap disebut non-gambar', () {
      final besar = Uint8List(kBatasStikerBytes * 2);
      besar.setRange(0, pdf.length, pdf);
      final hasil = periksaStiker(bytes: besar, namaBerkas: 'besar.pdf');
      expect(hasil.galat, contains('bukan gambar'));
    });
  });

  group('kunciStiker', () {
    test('tidak memuat apa pun yang bisa keluar dari folder stickers/', () {
      // Nama berkas dari pengguna tidak pernah masuk ke kunci, jadi tidak ada
      // cara menyusupkan '/' atau '..' — tetapi ini justru sifat yang harus
      // dikunci, sebab satu perubahan kecil (mis. memakai nama berkas di kunci)
      // akan membukanya kembali tanpa galat apa pun.
      for (final nama in ['../../evil.png', 'folder\\jahat.png', 'nama dengan spasi.png']) {
        final hasil = periksaStiker(bytes: png, namaBerkas: nama);
        final kunci = hasil.kunci!;
        expect(kunci.contains('/'), isFalse, reason: nama);
        expect(kunci.contains('\\'), isFalse, reason: nama);
        expect(kunci.contains('..'), isFalse, reason: nama);
        expect(kunci.contains(' '), isFalse, reason: nama);
      }
    });

    test('berakhiran ekstensi hasil deteksi, bukan ekstensi nama berkas', () {
      final hasil = periksaStiker(bytes: webp, namaBerkas: 'salah-nama.jpg');
      expect(hasil.kunci!.endsWith('.webp'), isTrue);
    });

    test('deterministik: gambar yang sama menghasilkan kunci yang sama', () {
      // Inilah yang membuat stiker identik tidak menumpuk jadi banyak berkas
      // di penyimpanan.
      final a = periksaStiker(bytes: png, namaBerkas: 'satu.png').kunci;
      final b = periksaStiker(bytes: png, namaBerkas: 'dua.png').kunci;
      expect(a, b);
    });

    test('gambar berbeda menghasilkan kunci berbeda', () {
      final a = periksaStiker(bytes: png).kunci;
      final b = periksaStiker(bytes: jpg).kunci;
      expect(a, isNot(b));
    });
  });

  group('sisiStiker', () {
    test('dijepit batas atas di layar lebar', () {
      expect(sisiStiker(lebarLayar: 800), 140);
      expect(sisiStiker(lebarLayar: 400), 140); // 400 * 0.4 = 160 > 140
    });

    test('ikut mengecil di layar sempit', () {
      // Di layar 360px, 40% = 144 — masih di atas batas 140, jadi stikernya
      // masih seukuran penuh. Di layar yang lebih sempit barulah ia mengecil.
      expect(sisiStiker(lebarLayar: 360), 140);
      expect(sisiStiker(lebarLayar: 320), closeTo(128, 0.001));
      expect(sisiStiker(lebarLayar: 300), closeTo(120, 0.001));
    });

    test('tidak pernah melebihi batas, berapa pun lebar layarnya', () {
      for (final lebar in [240.0, 360.0, 411.0, 480.0, 1080.0]) {
        expect(sisiStiker(lebarLayar: lebar), lessThanOrEqualTo(140));
      }
    });

    test('maksLebar bisa diturunkan pemanggil', () {
      expect(sisiStiker(lebarLayar: 800, maksLebar: 90), 90);
    });
  });

  group('ukuranRingkas', () {
    test('menyesuaikan satuannya', () {
      expect(ukuranRingkas(512), '512 byte');
      expect(ukuranRingkas(2048), '2 KB');
      expect(ukuranRingkas(1024 * 1024), '1.0 MB');
      expect(ukuranRingkas(1536 * 1024), '1.5 MB');
    });
  });

  group('namaStikerDariBerkas', () {
    test('membuang ekstensi', () {
      expect(namaStikerDariBerkas('kucing-marah.webp'), 'kucing-marah');
      expect(namaStikerDariBerkas('stiker.PNG'), 'stiker');
    });

    test('garis bawah jadi spasi supaya enak dibaca', () {
      expect(namaStikerDariBerkas('kucing_marah_oke.png'), 'kucing marah oke');
    });

    test('nama aneh tetap menghasilkan label yang masuk akal', () {
      // Kolom `nama` di database punya bawaan 'Stiker', tetapi label kosong
      // membuat baris di layar Admin tampak rusak.
      expect(namaStikerDariBerkas(''), 'Stiker');
      expect(namaStikerDariBerkas('   '), 'Stiker');
      expect(namaStikerDariBerkas('.webp'), 'webp');
      expect(namaStikerDariBerkas('tanpa-ekstensi'), 'tanpa-ekstensi');
      expect(namaStikerDariBerkas('titik.di.akhir.'), 'titik.di.akhir');
    });
  });

  // Tinggi grid pemilih stiker. Yang dijaga di sini bukan "tampilannya bagus",
  // melainkan bahwa tingginya TIDAK pernah melebihi batas lembar: grid yang
  // lebih tinggi daripada wadahnya memunculkan garis kuning-hitam di mode
  // debug dan memotong baris terakhir di mode rilis — dua-duanya tanpa galat
  // yang bisa ditelusuri dari layar.
  group('tinggiGridStiker', () {
    const lebarLayar = 360.0;
    const maks = 400.0;

    test('papan kosong tidak memakan ruang', () {
      expect(tinggiGridStiker(jumlah: 0, lebarTersedia: lebarLayar, maksTinggi: maks), 0);
    });

    test('satu baris setinggi satu ubin, bukan setinggi layar', () {
      // 4 kolom, padding samping 16, jarak 10 -> sisi ubin (360-32-30)/4 = 74.5
      final tinggi = tinggiGridStiker(
        jumlah: 4,
        lebarTersedia: lebarLayar,
        maksTinggi: maks,
        tinggiTambahan: 20,
      );
      expect(tinggi, 74.5 + 20);
    });

    test('dua baris menambah tinggi persis satu baris lagi', () {
      final satuBaris = tinggiGridStiker(
        jumlah: 4,
        lebarTersedia: lebarLayar,
        maksTinggi: maks,
      );
      final duaBaris = tinggiGridStiker(
        jumlah: 5,
        lebarTersedia: lebarLayar,
        maksTinggi: maks,
      );
      expect(duaBaris - satuBaris, 74.5 + kJarakStiker);
    });

    test('tidak pernah melebihi batas lembar, walau stikernya ratusan', () {
      final tinggi = tinggiGridStiker(
        jumlah: 300,
        lebarTersedia: lebarLayar,
        maksTinggi: maks,
        tinggiTambahan: 20,
      );
      expect(tinggi, maks);
    });

    test('lebar yang terlalu sempit pun tidak menghasilkan tinggi negatif', () {
      final tinggi = tinggiGridStiker(
        jumlah: 8,
        lebarTersedia: 40,
        maksTinggi: maks,
      );
      expect(tinggi, maks);
    });

    // Tinggi negatif bukan sekadar tampil jelek: SizedBox menolaknya dan
    // melempar galat yang mematikan seluruh layar. Batas yang sudah habis
    // terpakai gagang dan judul harus berarti "tidak ada ruang".
    test('batas yang sudah habis berarti nol, bukan negatif', () {
      expect(tinggiGridStiker(jumlah: 8, lebarTersedia: lebarLayar, maksTinggi: -10), 0);
      expect(tinggiGridStiker(jumlah: 8, lebarTersedia: lebarLayar, maksTinggi: 0), 0);
    });
  });
}
