// Mengunci aturan rekapan survei (lib/utils/poll_tally.dart).
//
// Hitungan yang salah di sini tidak pernah muncul sebagai galat — yang terlihat
// hanya angka yang keliru. Karena itu yang diuji di sini bukan "fungsinya
// jalan", melainkan kasus-kasus yang bikin angkanya beda tanpa ada yang sadar:
//
// 1. Satu orang yang memilih opsi SEKALIGUS menulis jawaban teks. Kalau
//    penjawab dihitung per baris, "n dari m" akan melebihkan jumlahnya.
// 2. Suara yang menunjuk indeks opsi di luar jangkauan, misalnya karena jumlah
//    opsi pernah disunting langsung di database. Harus diabaikan, bukan
//    melempar — satu baris rusak tidak boleh mematikan seluruh kartu.
// 3. Baris ganda untuk satu orang dan satu survei, yang bisa ada kalau indeks
//    uniknya belum sempat terpasang.

import 'package:flutter_test/flutter_test.dart';
import 'package:perpus_stielm/models/chat_poll.dart';
import 'package:perpus_stielm/utils/poll_tally.dart';

ChatPoll survei({List<String> opsi = const ['Jam 07:00', 'Jam 08:00'], bool allowText = false}) {
  return ChatPoll(
    id: 'p1',
    groupId: 'g1',
    messageId: 'm1',
    question: 'Setuju masuk kelas jam berapa?',
    options: opsi,
    allowText: allowText,
    createdBy: '111',
    createdByName: 'Uci',
    createdAt: DateTime.utc(2026, 10, 12, 8),
  );
}

ChatPollVote suara(
  String npm, {
  int? opsi,
  String? teks,
  String nama = '',
  DateTime? at,
}) {
  return ChatPollVote(
    pollId: 'p1',
    voterNpm: npm,
    voterName: nama.isEmpty ? 'Nama $npm' : nama,
    optionIndex: opsi,
    answerText: teks,
    createdAt: at ?? DateTime.utc(2026, 10, 12, 9),
  );
}

void main() {
  group('hitungPerOpsi', () {
    test('menghitung suara tiap opsi', () {
      final s = survei();
      final suaraSemua = [
        suara('1', opsi: 0),
        suara('2', opsi: 1),
        suara('3', opsi: 1),
      ];

      expect(hitungPerOpsi(s, suaraSemua), [1, 2]);
    });

    test('suara yang hanya berisi jawaban teks tidak masuk hitungan opsi', () {
      final s = survei(allowText: true);
      final suaraSemua = [suara('1', opsi: 1), suara('2', teks: 'jam 9 saja')];

      expect(hitungPerOpsi(s, suaraSemua), [0, 1]);
    });

    test('indeks di luar jangkauan diabaikan, bukan melempar', () {
      final s = survei();
      final suaraSemua = [
        suara('1', opsi: 0),
        suara('2', opsi: 7), // opsi sudah tidak ada
        suara('3', opsi: -1),
      ];

      expect(hitungPerOpsi(s, suaraSemua), [1, 0]);
    });

    test('tanpa suara sama sekali hasilnya nol, bukan kosong', () {
      expect(hitungPerOpsi(survei(), const []), [0, 0]);
    });

    // Baris kembar hanya bisa ada di database yang belum memasang indeks
    // uniknya. Yang penting di sini bukan angkanya saja, melainkan bahwa
    // hitungan per opsi tidak lagi bertentangan dengan catatan "n orang
    // menjawab" yang duduk di kartu yang sama.
    test('satu orang dengan dua baris tetap dihitung sekali', () {
      final s = survei();
      final suaraSemua = [
        suara('1', opsi: 0),
        suara('1', opsi: 1), // baris kembar milik orang yang sama
        suara('2', opsi: 1),
      ];

      expect(hitungPerOpsi(s, suaraSemua), [1, 1]);
      expect(jumlahPenjawab(suaraSemua), 2);
    });
  });

  group('namaPemilihOpsi', () {
    test('mengembalikan nama pemilih satu opsi', () {
      final suaraSemua = [
        suara('1', opsi: 0, nama: 'Uci'),
        suara('2', opsi: 1, nama: 'Dwi'),
        suara('3', opsi: 0, nama: 'Sri'),
      ];

      expect(namaPemilihOpsi(suaraSemua, 0), ['Uci', 'Sri']);
      expect(namaPemilihOpsi(suaraSemua, 1), ['Dwi']);
    });

    test('satu orang yang barisnya ganda hanya muncul sekali', () {
      final suaraSemua = [
        suara('1', opsi: 0, nama: 'Uci'),
        suara('1', opsi: 0, nama: 'Uci'),
      ];

      expect(namaPemilihOpsi(suaraSemua, 0), ['Uci']);
    });

    test('nama kosong tidak menyisakan baris tanpa pemilik', () {
      expect(namaPemilihOpsi([suara('1', opsi: 0, nama: '   ')], 0), ['Pengguna']);
    });
  });

  group('suaraSaya', () {
    test('menemukan suara milik sendiri', () {
      final suaraSemua = [suara('1', opsi: 0), suara('2', opsi: 1)];
      expect(suaraSaya(suaraSemua, '2')?.optionIndex, 1);
    });

    test('belum menjawab menghasilkan null', () {
      expect(suaraSaya([suara('1', opsi: 0)], '9'), isNull);
    });

    test('spasi di npm tidak membuat suara sendiri tidak dikenali', () {
      expect(suaraSaya([suara('1', opsi: 0)], ' 1 ')?.optionIndex, 0);
    });
  });

  group('jumlahPenjawab', () {
    test('dihitung per orang, bukan per baris', () {
      // Inilah kasus yang bikin "n dari m" melebihkan: satu orang memilih opsi
      // sekaligus menulis jawaban teks. Itu tetap SATU baris dan SATU orang.
      final suaraSemua = [
        suara('1', opsi: 0, teks: 'boleh jam 7'),
        suara('2', opsi: 1),
      ];

      expect(jumlahPenjawab(suaraSemua), 2);
    });

    test('baris ganda satu orang dihitung sekali', () {
      expect(jumlahPenjawab([suara('1', opsi: 0), suara('1', opsi: 1)]), 1);
    });

    test('tidak ada suara berarti nol', () {
      expect(jumlahPenjawab(const []), 0);
    });
  });

  group('jawabanTeks', () {
    test('hanya suara yang benar-benar menulis jawaban', () {
      final suaraSemua = [
        suara('1', opsi: 0),
        suara('2', teks: 'jam 9 saja'),
        suara('3', opsi: 1, teks: 'asal tidak pagi'),
      ];

      final hasil = jawabanTeks(suaraSemua);
      expect(hasil.length, 2);
      expect(hasil.map((v) => v.voterNpm).toSet(), {'2', '3'});
    });

    test('yang terbaru lebih dulu', () {
      final suaraSemua = [
        suara('1', teks: 'lama', at: DateTime.utc(2026, 10, 12, 8)),
        suara('2', teks: 'baru', at: DateTime.utc(2026, 10, 12, 10)),
      ];

      expect(jawabanTeks(suaraSemua).first.answerText, 'baru');
    });
  });

  group('bolehMengelolaSurvei', () {
    test('admin grup selalu boleh', () {
      expect(bolehMengelolaSurvei(poll: survei(), myNpm: '999', isAdmin: true), isTrue);
    });

    test('pembuatnya boleh walau bukan admin lagi', () {
      expect(bolehMengelolaSurvei(poll: survei(), myNpm: '111', isAdmin: false), isTrue);
    });

    test('anggota biasa yang bukan pembuat tidak boleh', () {
      expect(bolehMengelolaSurvei(poll: survei(), myNpm: '222', isAdmin: false), isFalse);
    });
  });

  group('validasiSurvei', () {
    test('pertanyaan kosong ditolak', () {
      final h = validasiSurvei(pertanyaan: '   ', opsi: ['A'], allowText: false);
      expect(h.valid, isFalse);
      expect(h.galat, contains('wajib diisi'));
    });

    test('survei tanpa opsi dan tanpa izin teks ditolak', () {
      final h = validasiSurvei(pertanyaan: 'Jam berapa?', opsi: [], allowText: false);
      expect(h.valid, isFalse);
      expect(h.galat, contains('minimal satu opsi'));
    });

    test('survei tanpa opsi TAPI mengizinkan teks diterima', () {
      final h = validasiSurvei(pertanyaan: 'Jam berapa?', opsi: [], allowText: true);
      expect(h.valid, isTrue);
      expect(h.opsi, isEmpty);
    });

    test('opsi dipangkas dan yang kosong dibuang', () {
      final h = validasiSurvei(
        pertanyaan: 'Jam berapa?',
        opsi: ['  Jam 07:00  ', '', '   ', 'Jam 08:00'],
        allowText: false,
      );
      expect(h.opsi, ['Jam 07:00', 'Jam 08:00']);
    });

    test('opsi duplikat dibuang, urutan kemunculan pertama dipertahankan', () {
      final h = validasiSurvei(
        pertanyaan: 'Jam berapa?',
        opsi: ['Jam 08:00', 'Jam 07:00', 'Jam 08:00'],
        allowText: false,
      );
      expect(h.opsi, ['Jam 08:00', 'Jam 07:00']);
    });

    test('opsi melebihi batas ditolak', () {
      final banyak = List<String>.generate(kBatasOpsi + 1, (i) => 'Opsi $i');
      final h = validasiSurvei(pertanyaan: 'Pilih?', opsi: banyak, allowText: false);
      expect(h.valid, isFalse);
      expect(h.galat, contains('$kBatasOpsi'));
    });

    test('opsi terlalu panjang ditolak', () {
      final h = validasiSurvei(
        pertanyaan: 'Pilih?',
        opsi: ['x' * (kBatasOpsiTeks + 1)],
        allowText: false,
      );
      expect(h.valid, isFalse);
      expect(h.galat, contains('terlalu panjang'));
    });

    test('pertanyaan terlalu panjang ditolak', () {
      final h = validasiSurvei(
        pertanyaan: 'x' * (kBatasPertanyaan + 1),
        opsi: ['A'],
        allowText: false,
      );
      expect(h.valid, isFalse);
    });

    test('isian yang benar lolos apa adanya', () {
      final h = validasiSurvei(
        pertanyaan: '  Setuju masuk kelas jam berapa?  ',
        opsi: ['Jam 07:00', 'Jam 08:00'],
        allowText: true,
      );
      expect(h.valid, isTrue);
      expect(h.opsi, ['Jam 07:00', 'Jam 08:00']);
    });
  });

  group('ChatPoll', () {
    test('opsi yang datang sebagai teks JSON tetap terbaca', () {
      // Sebagian jalur PostgREST mengirim jsonb sebagai teks, bukan List.
      final p = ChatPoll.fromMap({
        'id': 'p1',
        'group_id': 'g1',
        'question': 'Jam berapa?',
        'options': '["Jam 07:00","Jam 08:00"]',
        'created_at': DateTime.utc(2026, 10, 12).toIso8601String(),
      });

      expect(p.options, ['Jam 07:00', 'Jam 08:00']);
      expect(p.hasOptions, isTrue);
    });

    test('opsi yang rusak menghasilkan daftar kosong, bukan lemparan', () {
      final p = ChatPoll.fromMap({
        'id': 'p1',
        'group_id': 'g1',
        'question': 'Jam berapa?',
        'options': '{bukan json}',
        'created_at': DateTime.utc(2026, 10, 12).toIso8601String(),
      });

      expect(p.options, isEmpty);
    });

    test('closed_at terisi berarti tertutup dan tidak bisa diisi', () {
      final p = ChatPoll.fromMap({
        'id': 'p1',
        'group_id': 'g1',
        'question': 'Jam berapa?',
        'options': ['A'],
        'closed_at': DateTime.utc(2026, 10, 12, 12).toIso8601String(),
        'created_at': DateTime.utc(2026, 10, 12).toIso8601String(),
      });

      expect(p.isClosed, isTrue);
      expect(p.canVote, isFalse);
    });

    test('tanpa closed_at berarti masih bisa diisi', () {
      expect(survei().canVote, isTrue);
    });

    test('survei tanpa opsi dan tanpa izin teks tidak bisa diisi', () {
      final p = survei(opsi: const []);
      expect(p.canVote, isFalse);
    });
  });
}
