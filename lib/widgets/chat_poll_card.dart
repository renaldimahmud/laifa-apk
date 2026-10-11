import 'package:flutter/material.dart';

import '../models/chat_poll.dart';
import '../utils/poll_tally.dart';

/// Warna aksen kartu survei, senada dengan gelembung obrolan.
const Color _aksen = Color(0xFF0D47A1);

/// Kartu survei di dalam riwayat obrolan grup.
///
/// Stateful karena ia memiliki sendiri kolom jawaban teksnya. Itu bukan
/// kerapian belaka: daftar pesan dibangun ulang setiap 2 detik oleh stream
/// obrolan, dan pengendali teks yang dibuat di dalam `build` akan ikut dibuang
/// bersama ketikan pengguna. Kartu ini harus dipasang dengan kunci yang stabil
/// supaya State-nya bertahan melewati pembangunan ulang itu.
///
/// Kartu ini TIDAK memanggil layanan apa pun. Semua aksi diteruskan lewat
/// callback, sehingga bisa diuji tanpa Supabase.
class ChatPollCard extends StatefulWidget {
  const ChatPollCard({
    super.key,
    required this.poll,
    required this.votes,
    required this.myNpm,
    this.memberCount = 0,
    this.bolehMengelola = false,
    this.onVote,
    this.onClosePoll,
    this.onPin,
  });

  final ChatPoll poll;
  final List<ChatPollVote> votes;
  final String myNpm;

  /// Penyebut pada "n dari m anggota menjawab". 0 atau kurang menyembunyikan
  /// bagian "dari m" — lebih baik daripada menulis "dari 0 anggota".
  final int memberCount;

  /// Admin grup atau pembuat surveinya.
  final bool bolehMengelola;

  /// [optionIndex] dan [answerText] dikirim keduanya supaya memilih opsi tidak
  /// menghapus jawaban teks yang sudah ditulis, dan sebaliknya.
  final void Function({int? optionIndex, String? answerText})? onVote;
  final VoidCallback? onClosePoll;
  final VoidCallback? onPin;

  @override
  State<ChatPollCard> createState() => _ChatPollCardState();
}

class _ChatPollCardState extends State<ChatPollCard> {
  final TextEditingController _teksCtrl = TextEditingController();

  /// Sekali pengguna mengetik, kolomnya tidak boleh ditimpa lagi oleh data
  /// dari server — kalau tidak, ketikan yang sedang berjalan akan lenyap di
  /// tengah kalimat begitu daftar pesan menyegar sendiri.
  bool _pernahMengetik = false;

  @override
  void initState() {
    super.initState();
    _semaiTeks();
  }

  @override
  void didUpdateWidget(covariant ChatPollCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Jawaban yang tersimpan dari server baru diketahui setelah kartunya
    // terlanjur tampil. Disemai hanya bila pengguna belum mengetik apa pun.
    _semaiTeks();
  }

  void _semaiTeks() {
    if (_pernahMengetik) return;
    if (_teksCtrl.text.isNotEmpty) return;
    final tersimpan = suaraSaya(widget.votes, widget.myNpm)?.answerText;
    if (tersimpan != null && tersimpan.isNotEmpty) {
      _teksCtrl.text = tersimpan;
    }
  }

  @override
  void dispose() {
    _teksCtrl.dispose();
    super.dispose();
  }

  /// Teks jawaban yang akan ikut terkirim.
  ///
  /// Bila kolomnya sedang kosong, jawaban yang sudah tersimpan di server
  /// dipakai kembali — kalau tidak, menekan opsi akan menghapus jawaban teks
  /// yang sudah ditulis, karena keduanya menempati satu baris yang sama.
  String? _teksUntukDikirim() {
    final diketik = _teksCtrl.text.trim();
    if (diketik.isNotEmpty) return diketik;
    final tersimpan = suaraSaya(widget.votes, widget.myNpm)?.answerText?.trim();
    return (tersimpan == null || tersimpan.isEmpty) ? null : tersimpan;
  }

  void _kirimTeks() {
    final teks = _teksCtrl.text.trim();
    if (teks.isEmpty || widget.onVote == null) return;
    final pilihan = suaraSaya(widget.votes, widget.myNpm)?.optionIndex;
    widget.onVote!(optionIndex: pilihan, answerText: teks);
  }

  @override
  Widget build(BuildContext context) {
    final poll = widget.poll;
    final votes = widget.votes;
    final perOpsi = hitungPerOpsi(poll, votes);
    final suaraTerbanyak = perOpsi.isEmpty
        ? 0
        : perOpsi.reduce((a, b) => a > b ? a : b);
    final saya = suaraSaya(votes, widget.myNpm);
    final penjawab = jumlahPenjawab(votes);
    final bolehIsi = poll.canVote && widget.onVote != null;
    final jawaban = jawabanTeks(votes);

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 340),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _kepala(poll),
          if (poll.hasOptions) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 2),
              child: Column(
                children: [
                  for (var i = 0; i < poll.options.length; i++)
                    _barisOpsi(
                      indeks: i,
                      label: poll.options[i],
                      jumlah: perOpsi[i],
                      terbanyak: suaraTerbanyak,
                      dipilih: saya?.optionIndex == i,
                      bolehIsi: bolehIsi,
                    ),
                ],
              ),
            ),
          ],
          if (poll.allowText && !poll.isClosed) ...[
            const Divider(height: 1),
            _kolomTeks(bolehIsi: bolehIsi),
          ],
          if (jawaban.isNotEmpty) ...[
            const Divider(height: 1),
            _daftarJawabanTeks(jawaban),
          ],
          const Divider(height: 1),
          _kaki(penjawab: penjawab),
          if (widget.bolehMengelola) _aksiAdmin(poll),
        ],
      ),
    );
  }

  // ── Kepala ────────────────────────────────────────────────────────────────

  Widget _kepala(ChatPoll poll) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
      decoration: const BoxDecoration(
        color: Color(0xFFE8EFF9),
        borderRadius: BorderRadius.vertical(top: Radius.circular(11)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.poll_outlined, size: 14, color: _aksen),
              const SizedBox(width: 5),
              const Text(
                'SURVEI',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                  color: _aksen,
                ),
              ),
              const Spacer(),
              if (poll.pinned) ...[
                const Icon(Icons.push_pin, size: 12, color: _aksen),
                const SizedBox(width: 3),
                const Text(
                  'Tersemat',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: _aksen),
                ),
                const SizedBox(width: 6),
              ],
              if (poll.isClosed)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    'Ditutup',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.grey.shade800),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            poll.question,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: Color(0xFF152238),
              height: 1.25,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'oleh ${poll.createdByName.trim().isEmpty ? 'Pengguna' : poll.createdByName.trim()}',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
          ),
        ],
      ),
    );
  }

  // ── Opsi ──────────────────────────────────────────────────────────────────

  Widget _barisOpsi({
    required int indeks,
    required String label,
    required int jumlah,
    required int terbanyak,
    required bool dipilih,
    required bool bolehIsi,
  }) {
    // Bilah proporsi diukur terhadap opsi terkuat, bukan terhadap seluruh
    // suara: pada survei bercabang banyak, skala terhadap total membuat semua
    // bilah tampak hampir kosong.
    final fraksi = terbanyak <= 0 ? 0.0 : jumlah / terbanyak;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: bolehIsi
              ? () => widget.onVote!(optionIndex: indeks, answerText: _teksUntukDikirim())
              : null,
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: dipilih ? _aksen : Colors.grey.shade300,
                width: dipilih ? 1.4 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              // Bilah proporsinya digambar sebagai lapisan latar, bukan sebagai
              // widget bersebelahan — dengan begitu tingginya otomatis persis
              // setinggi barisnya, termasuk saat labelnya panjang.
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: fraksi,
                        heightFactor: 1,
                        child: ColoredBox(
                          color: dipilih ? _aksen.withAlpha(38) : const Color(0xFF0D47A1).withAlpha(18),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      children: [
                        Icon(
                          dipilih ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                          size: 17,
                          color: dipilih ? _aksen : Colors.grey.shade500,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: dipilih ? FontWeight.w700 : FontWeight.w500,
                              color: const Color(0xFF152238),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$jumlah',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: jumlah > 0 ? _aksen : Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Jawaban teks ──────────────────────────────────────────────────────────

  Widget _kolomTeks({required bool bolehIsi}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: TextField(
                controller: _teksCtrl,
                enabled: bolehIsi,
                minLines: 1,
                maxLines: 3,
                maxLength: kBatasJawabanTeks,
                onChanged: (_) {
                  if (!_pernahMengetik) _pernahMengetik = true;
                },
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'Tulis jawaban Anda...',
                  hintStyle: TextStyle(color: Colors.grey, fontSize: 12.5),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 9),
                  counterText: '',
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.send_rounded, size: 20),
            color: _aksen,
            tooltip: 'Kirim jawaban',
            onPressed: bolehIsi ? _kirimTeks : null,
          ),
        ],
      ),
    );
  }

  Widget _daftarJawabanTeks(List<ChatPollVote> jawaban) {
    const maksTampil = 3;
    final tampil = jawaban.take(maksTampil).toList();
    final sisa = jawaban.length - tampil.length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.edit_note, size: 14, color: Colors.grey.shade700),
              const SizedBox(width: 4),
              Text(
                'Jawaban tertulis (${jawaban.length})',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final v in tampil)
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: RichText(
                text: TextSpan(
                  style: const TextStyle(fontSize: 12.5, color: Color(0xFF152238), height: 1.3),
                  children: [
                    TextSpan(
                      text: '${v.voterName.trim().isEmpty ? 'Pengguna' : v.voterName.trim()}: ',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(text: v.answerText ?? ''),
                  ],
                ),
              ),
            ),
          if (sisa > 0)
            Text(
              'dan $sisa jawaban lain',
              style: TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: Colors.grey.shade600),
            ),
        ],
      ),
    );
  }

  // ── Kaki ──────────────────────────────────────────────────────────────────

  Widget _kaki({required int penjawab}) {
    final adaAnggota = widget.memberCount > 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
      child: Row(
        children: [
          Icon(
            widget.poll.isClosed ? Icons.lock_outline : Icons.how_to_vote_outlined,
            size: 13,
            color: Colors.grey.shade700,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              adaAnggota
                  ? '$penjawab dari ${widget.memberCount} anggota menjawab'
                  : '$penjawab orang menjawab',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
            ),
          ),
          if (widget.poll.isClosed)
            Flexible(
              child: Text(
                'Tidak menerima suara lagi',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 10.5, fontStyle: FontStyle.italic, color: Colors.grey.shade600),
              ),
            ),
        ],
      ),
    );
  }

  // ── Aksi admin ────────────────────────────────────────────────────────────

  Widget _aksiAdmin(ChatPoll poll) {
    // Pemisahnya berupa Divider tersendiri, BUKAN `Border(top:)` pada kotak
    // bersudut bulat ini: Flutter menolak border yang tidak seragam begitu
    // sudutnya dibulatkan ("A borderRadius can only be given on borders with
    // uniform colors"), dan galatnya muncul saat menggambar.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Divider(height: 1, color: Colors.grey.shade200),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.grey.shade50,
            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(11)),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: Row(
            children: [
              // Keduanya dibungkus Expanded supaya berbagi lebar kartu. Tanpa
              // itu, dua label ini meluber keluar kartu — dan kartunya memang
              // sempit: di dalam gelembung obrolan lebarnya hanya 78% layar.
              Expanded(
                child: _tombolAksi(
                  ikon: poll.pinned ? Icons.push_pin_outlined : Icons.push_pin,
                  label: poll.pinned ? 'Lepas semat' : 'Sematkan',
                  warna: _aksen,
                  onPressed: widget.onPin,
                ),
              ),
              if (!poll.isClosed)
                Expanded(
                  child: _tombolAksi(
                    ikon: Icons.lock_outline,
                    label: 'Tutup',
                    warna: Colors.red.shade700,
                    onPressed: widget.onClosePoll,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Satu tombol aksi admin. Labelnya memakai Flexible supaya bisa memendek
  /// sendiri, bukan memaksa kartunya melebar.
  Widget _tombolAksi({
    required IconData ikon,
    required String label,
    required Color warna,
    required VoidCallback? onPressed,
  }) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: warna,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ikon, size: 15),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
