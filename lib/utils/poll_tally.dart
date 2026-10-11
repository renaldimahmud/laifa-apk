// Aturan rekapan survei — murni, tanpa Flutter, supaya bisa dikunci unit test
// (lihat test/poll_tally_test.dart).
//
// Dipisahkan dari kartunya karena hitungan yang salah di sini tidak muncul
// sebagai galat: yang terlihat hanya angka yang keliru, dan tidak ada yang
// menyadarinya sampai ada yang mempertanyakan hasil survei.

import '../models/chat_poll.dart';

/// Batas jumlah opsi. Cukup untuk pertanyaan seperti "jam berapa?" tanpa
/// membuat kartunya setinggi layar.
const int kBatasOpsi = 10;

/// Batas panjang pertanyaan.
const int kBatasPertanyaan = 200;

/// Batas panjang satu opsi.
const int kBatasOpsiTeks = 80;

/// Batas panjang jawaban teks yang diketik anggota.
const int kBatasJawabanTeks = 500;

/// Jumlah suara per opsi, sepanjang [options]. Suara yang menunjuk indeks di
/// luar jangkauan diabaikan — bukan dilempar — sebab itu bisa terjadi kalau
/// jumlah opsi pernah disunting langsung di database.
///
/// Satu orang dihitung SEKALI, memakai baris pertamanya — sama seperti
/// [suaraSaya], yang juga mengambil baris pertama. Baris kembar hanya mungkin
/// ada di database yang belum sempat memasang indeks uniknya, dan tanpa
/// penjagaan ini bilah opsinya melebihkan angka sementara catatan
/// "n orang menjawab" di sebelahnya tidak — dua angka yang bertentangan di
/// satu kartu yang sama, tanpa sebab yang bisa dijelaskan pembacanya.
List<int> hitungPerOpsi(ChatPoll poll, List<ChatPollVote> votes) {
  final hasil = List<int>.filled(poll.options.length, 0);
  final sudahDihitung = <String>{};
  for (final v in votes) {
    final i = v.optionIndex;
    if (i == null) continue;
    if (i < 0 || i >= hasil.length) continue;
    if (!sudahDihitung.add(v.voterNpm.trim())) continue;
    hasil[i] += 1;
  }
  return hasil;
}

/// Nama pemilih sebuah opsi, urut sebagaimana suaranya terbaca.
///
/// Satu orang hanya muncul sekali walau barisnya sempat tertulis dua kali —
/// pertahanan terhadap database yang belum sempat memasang indeks uniknya.
List<String> namaPemilihOpsi(List<ChatPollVote> votes, int indeks) {
  final terlihat = <String>{};
  final nama = <String>[];
  for (final v in votes) {
    if (v.optionIndex != indeks) continue;
    if (!terlihat.add(v.voterNpm)) continue;
    final bersih = v.voterName.trim();
    nama.add(bersih.isEmpty ? 'Pengguna' : bersih);
  }
  return nama;
}

/// Suara milik [npm], atau null bila belum menjawab.
ChatPollVote? suaraSaya(List<ChatPollVote> votes, String npm) {
  final bersih = npm.trim();
  for (final v in votes) {
    if (v.voterNpm.trim() == bersih) return v;
  }
  return null;
}

/// Berapa orang yang sudah menjawab — dihitung per orang, bukan per baris.
///
/// Menghitung baris akan melebihkan jumlahnya begitu ada orang yang memilih
/// opsi sekaligus menulis jawaban teks, karena itu satu baris yang sama.
int jumlahPenjawab(List<ChatPollVote> votes) {
  final orang = <String>{};
  for (final v in votes) {
    orang.add(v.voterNpm.trim());
  }
  return orang.length;
}

/// Jawaban teks yang masuk, terbaru lebih dulu.
List<ChatPollVote> jawabanTeks(List<ChatPollVote> votes) {
  final hasil = votes.where((v) => v.hasText).toList();
  hasil.sort((a, b) {
    final wa = a.updatedAt ?? a.createdAt;
    final wb = b.updatedAt ?? b.createdAt;
    return wb.compareTo(wa);
  });
  return hasil;
}

/// Siapa saja yang boleh menutup atau menyematkan survei ini.
///
/// Admin grup, dan pembuatnya sendiri. Pembuatnya ikut disebut supaya survei
/// tidak tersangkut selamanya bila orang itu kemudian dilepas dari admin.
bool bolehMengelolaSurvei({
  required ChatPoll poll,
  required String myNpm,
  required bool isAdmin,
}) {
  if (isAdmin) return true;
  return poll.createdBy.trim() == myNpm.trim();
}

/// Hasil pemeriksaan isian survei sebelum dikirim.
class HasilValidasiSurvei {
  final String? galat;

  /// Opsi yang sudah dirapikan: dipangkas, yang kosong dibuang, duplikat
  /// dibuang dengan urutan kemunculan pertama dipertahankan.
  final List<String> opsi;

  const HasilValidasiSurvei({this.galat, this.opsi = const <String>[]});

  bool get valid => galat == null;
}

/// Merapikan sekaligus memeriksa isian lembar "Buat Survei".
///
/// Dikembalikan sebagai satu nilai, bukan lemparan, supaya lembar itu bisa
/// menampilkan pesannya apa adanya di bawah kolom yang salah.
HasilValidasiSurvei validasiSurvei({
  required String pertanyaan,
  required List<String> opsi,
  required bool allowText,
}) {
  final tanya = pertanyaan.trim();
  if (tanya.isEmpty) {
    return const HasilValidasiSurvei(galat: 'Pertanyaan survei wajib diisi.');
  }
  if (tanya.length > kBatasPertanyaan) {
    return const HasilValidasiSurvei(
      galat: 'Pertanyaan terlalu panjang (maksimal $kBatasPertanyaan huruf).',
    );
  }

  final bersih = <String>[];
  for (final mentah in opsi) {
    final teks = mentah.trim();
    if (teks.isEmpty) continue;
    // Duplikat dibuang diam-diam: dua opsi berbunyi sama persis hanya akan
    // membingungkan pemilih, dan menghitungnya terpisah menghasilkan rekapan
    // yang tidak masuk akal.
    if (bersih.contains(teks)) continue;
    if (teks.length > kBatasOpsiTeks) {
      return const HasilValidasiSurvei(
        galat: 'Ada opsi yang terlalu panjang (maksimal $kBatasOpsiTeks huruf).',
      );
    }
    bersih.add(teks);
  }

  if (bersih.length > kBatasOpsi) {
    return const HasilValidasiSurvei(galat: 'Opsi maksimal $kBatasOpsi buah.');
  }

  if (bersih.isEmpty && !allowText) {
    return const HasilValidasiSurvei(
      galat: 'Isi minimal satu opsi, atau nyalakan "Boleh menulis jawaban sendiri".',
    );
  }

  return HasilValidasiSurvei(opsi: bersih);
}
