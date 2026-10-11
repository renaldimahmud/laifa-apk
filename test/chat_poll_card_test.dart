// Mengunci kartu survei (lib/widgets/chat_poll_card.dart).
//
// Yang paling berharga di sini bukan "kartunya tampil", melainkan dua hal yang
// tidak akan terlihat sampai ada pengguna yang mengeluh:
//
// 1. KETIKAN TIDAK BOLEH HILANG. Daftar pesan dibangun ulang setiap 2 detik
//    oleh stream obrolan. Kalau kartu ini kehilangan State-nya — atau kalau
//    kolom teksnya disemai ulang dari server — jawaban yang sedang diketik akan
//    lenyap di tengah kalimat. Tesnya: ketik, bangun ulang, periksa.
//
// 2. KARTU HARUS TERSUSUN DI RUANG SEMPIT. Ia hidup di dalam gelembung obrolan
//    yang lebarnya dibatasi dan tingginya bebas. Kesalahan tata letak di sini
//    muncul sebagai layar merah, bukan sebagai tampilan yang jelek.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:perpus_stielm/models/chat_poll.dart';
import 'package:perpus_stielm/widgets/chat_poll_card.dart';

ChatPoll _survei({
  List<String> opsi = const ['Jam 07:00', 'Jam 08:00', 'Jam 13:00'],
  bool allowText = true,
  bool closed = false,
  bool pinned = false,
  String createdBy = '111',
}) {
  return ChatPoll(
    id: 'p1',
    groupId: 'g1',
    messageId: 'm1',
    question: 'Setuju masuk kelas jam berapa?',
    options: opsi,
    allowText: allowText,
    createdBy: createdBy,
    createdByName: 'Uci',
    createdAt: DateTime.utc(2026, 10, 12, 8),
    closedAt: closed ? DateTime.utc(2026, 10, 12, 12) : null,
    pinned: pinned,
  );
}

ChatPollVote _suara(String npm, {int? opsi, String? teks, String nama = ''}) {
  return ChatPollVote(
    pollId: 'p1',
    voterNpm: npm,
    voterName: nama.isEmpty ? 'Nama $npm' : nama,
    optionIndex: opsi,
    answerText: teks,
    createdAt: DateTime.utc(2026, 10, 12, 9),
  );
}

Widget _bungkus(Widget kartu) {
  // Lebar dibatasi dan tinggi bebas — persis situasi aslinya sebagai satu baris
  // di dalam daftar pesan obrolan. Kartu tidak boleh disempitkan lagi daripada
  // ini: di dalam gelembung, lebarnya hanya 78% layar.
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 300,
          // Daftar pesan menggulir, jadi kartu setinggi apa pun tetap sah.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [kartu],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('menampilkan pertanyaan, opsi, dan jumlah suara', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: [
            _suara('1', opsi: 0, nama: 'Uci'),
            _suara('2', opsi: 1, nama: 'Dwi'),
            _suara('3', opsi: 1, nama: 'Sri'),
          ],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('Setuju masuk kelas jam berapa?'), findsOneWidget);
    expect(find.text('Jam 07:00'), findsOneWidget);
    expect(find.text('Jam 13:00'), findsOneWidget);
    expect(find.text('2'), findsOneWidget); // Jam 08:00
    expect(find.text('3 dari 14 anggota menjawab'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('menekan opsi meneruskan indeksnya', (tester) async {
    int? dipilih;
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: const [],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) => dipilih = optionIndex,
        ),
      ),
    );

    await tester.tap(find.text('Jam 13:00'));
    expect(dipilih, 2);
  });

  testWidgets('menekan opsi mengirim ulang jawaban teks yang sudah ditulis', (tester) async {
    // Memilih opsi TIDAK boleh menghapus jawaban teks: keduanya satu baris.
    int? opsiTerkirim;
    String? teksTerkirim;
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: [_suara('999', teks: 'boleh jam 7 asal tidak hujan')],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {
            opsiTerkirim = optionIndex;
            teksTerkirim = answerText;
          },
        ),
      ),
    );

    await tester.tap(find.text('Jam 08:00'));
    expect(opsiTerkirim, 1);
    expect(teksTerkirim, 'boleh jam 7 asal tidak hujan');
  });

  testWidgets('ketikan tidak hilang saat kartu dibangun ulang', (tester) async {
    // Inilah pemeriksaan yang sesungguhnya. Daftar pesan menyegar tiap 2 detik,
    // jadi kartu ini dibangun ulang terus-menerus selagi orang mengetik.
    Widget pohon(int suaraBaru) => _bungkus(
          ChatPollCard(
            key: const ValueKey('poll-p1'),
            poll: _survei(),
            myNpm: '999',
            votes: [_suara('1', opsi: 0), _suara('2', opsi: suaraBaru)],
            memberCount: 14,
            onVote: ({int? optionIndex, String? answerText}) {},
          ),
        );

    await tester.pumpWidget(pohon(1));
    await tester.enterText(find.byType(TextField), 'saya pilih jam 8');
    await tester.pump();

    // Penyegaran berikutnya datang dari server, membawa suara baru.
    await tester.pumpWidget(pohon(2));
    await tester.pump();

    expect(find.text('saya pilih jam 8'), findsOneWidget);
  });

  testWidgets('menekan kirim mengirim jawaban teks beserta pilihan yang ada', (tester) async {
    int? opsiTerkirim;
    String? teksTerkirim;
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: [_suara('999', opsi: 1)],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {
            opsiTerkirim = optionIndex;
            teksTerkirim = answerText;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextField), '  jam 8 ya  ');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pump();

    expect(teksTerkirim, 'jam 8 ya');
    expect(opsiTerkirim, 1);
  });

  testWidgets('jawaban tertulis tampil beserta nama penulisnya', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: [
            _suara('1', teks: 'jam 9 saja', nama: 'Uci'),
            _suara('2', teks: 'terserah', nama: 'Dwi'),
          ],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('Jawaban tertulis (2)'), findsOneWidget);
    // `findRichText` karena jawabannya digambar sebagai RichText: nama
    // penulisnya tebal, isinya biasa, dalam satu paragraf.
    expect(find.textContaining('jam 9 saja', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('survei tertutup tidak bisa diisi lagi', (tester) async {
    var dipanggil = 0;
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(closed: true),
          myNpm: '999',
          votes: [_suara('1', opsi: 1)],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) => dipanggil++,
        ),
      ),
    );

    expect(find.text('Ditutup'), findsOneWidget);
    expect(find.text('Tidak menerima suara lagi'), findsOneWidget);
    // Kolom teksnya hilang sama sekali, bukan sekadar dinonaktifkan.
    expect(find.byType(TextField), findsNothing);

    await tester.tap(find.text('Jam 07:00'));
    expect(dipanggil, 0);
  });

  testWidgets('tombol admin hanya muncul untuk yang boleh mengelola', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: const [],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('Sematkan'), findsNothing);
    expect(find.text('Tutup'), findsNothing);
  });

  testWidgets('tombol admin memanggil aksinya', (tester) async {
    var semat = 0;
    var tutup = 0;
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '111',
          votes: const [],
          memberCount: 14,
          bolehMengelola: true,
          onVote: ({int? optionIndex, String? answerText}) {},
          onPin: () => semat++,
          onClosePoll: () => tutup++,
        ),
      ),
    );

    await tester.tap(find.text('Sematkan'));
    await tester.tap(find.text('Tutup'));

    expect(semat, 1);
    expect(tutup, 1);
  });

  testWidgets('survei tersemat menampilkan penandanya', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(pinned: true),
          myNpm: '111',
          votes: const [],
          memberCount: 14,
          bolehMengelola: true,
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('Tersemat'), findsOneWidget);
  });

  testWidgets('jumlah anggota yang belum diketahui tidak menulis "dari 0"', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(),
          myNpm: '999',
          votes: [_suara('1', opsi: 0)],
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('1 orang menjawab'), findsOneWidget);
  });

  testWidgets('opsi panjang dan banyak tetap tersusun tanpa galat', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(
            opsi: List<String>.generate(
              10,
              (i) => 'Pilihan yang sengaja dibuat panjang sekali nomor $i agar membungkus',
            ),
          ),
          myNpm: '999',
          votes: [_suara('1', opsi: 3), _suara('2', opsi: 9)],
          memberCount: 40,
          bolehMengelola: true,
          onVote: ({int? optionIndex, String? answerText}) {},
          onPin: () {},
          onClosePoll: () {},
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('survei tanpa opsi, hanya jawaban teks', (tester) async {
    await tester.pumpWidget(
      _bungkus(
        ChatPollCard(
          poll: _survei(opsi: const [], allowText: true),
          myNpm: '999',
          votes: [_suara('1', teks: 'jam 8', nama: 'Uci')],
          memberCount: 14,
          onVote: ({int? optionIndex, String? answerText}) {},
        ),
      ),
    );

    expect(find.text('Setuju masuk kelas jam berapa?'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
