import 'package:flutter/material.dart';

import '../models/chat_poll.dart';
import '../services/chat_poll_service.dart';
import '../theme/feed_palette.dart';
import '../utils/poll_tally.dart';

/// Membuka lembar "Buat Survei".
///
/// Mengembalikan survei yang baru dibuat, atau null bila dibatalkan/gagal.
/// Tampilannya memakai palet linimasa (FeedPalette) karena dibuka dari tab
/// Obrolan di dalam layar linimasa — sama seperti lembar "Buat Grup Baru".
Future<ChatPoll?> showCreatePollSheet({
  required BuildContext context,
  required String roomId,
  required String groupId,
  required String myNpm,
  required String myName,
}) {
  return showModalBottomSheet<ChatPoll>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => feedScoped(
      context,
      Padding(
        // Tanpa ini, kolom-kolom isian tertutup papan ketik begitu disentuh.
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: _CreatePollSheet(
          roomId: roomId,
          groupId: groupId,
          myNpm: myNpm,
          myName: myName,
        ),
      ),
    ),
  );
}

class _CreatePollSheet extends StatefulWidget {
  const _CreatePollSheet({
    required this.roomId,
    required this.groupId,
    required this.myNpm,
    required this.myName,
  });

  final String roomId;
  final String groupId;
  final String myNpm;
  final String myName;

  @override
  State<_CreatePollSheet> createState() => _CreatePollSheetState();
}

class _CreatePollSheetState extends State<_CreatePollSheet> {
  final TextEditingController _pertanyaanCtrl = TextEditingController();

  /// Dua baris opsi sudah tersedia sejak awal: survei paling sering berbentuk
  /// "setuju / tidak setuju" atau dua pilihan jam, dan mengetik di baris yang
  /// sudah ada jauh lebih cepat daripada menambah baris dulu.
  final List<TextEditingController> _opsiCtrl = [
    TextEditingController(),
    TextEditingController(),
  ];

  bool _bolehTeks = false;
  bool _isCreating = false;

  @override
  void initState() {
    super.initState();
    _pertanyaanCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _pertanyaanCtrl.dispose();
    for (final c in _opsiCtrl) {
      c.dispose();
    }
    super.dispose();
  }

  void _tambahOpsi() {
    if (_opsiCtrl.length >= kBatasOpsi) return;
    setState(() => _opsiCtrl.add(TextEditingController()));
  }

  void _hapusOpsi(int index) {
    if (_opsiCtrl.length <= 1) return;
    setState(() {
      _opsiCtrl.removeAt(index).dispose();
    });
  }

  List<String> get _opsiTeks => _opsiCtrl.map((c) => c.text).toList();

  Future<void> _buat() async {
    if (_isCreating) return;

    final periksa = validasiSurvei(
      pertanyaan: _pertanyaanCtrl.text,
      opsi: _opsiTeks,
      allowText: _bolehTeks,
    );
    if (!periksa.valid) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(periksa.galat!), backgroundColor: Colors.red),
      );
      return;
    }

    setState(() => _isCreating = true);
    try {
      final survei = await ChatPollService.createPoll(
        roomId: widget.roomId,
        groupId: widget.groupId,
        question: _pertanyaanCtrl.text.trim(),
        options: periksa.opsi,
        allowText: _bolehTeks,
        createdBy: widget.myNpm,
        createdByName: widget.myName,
      );
      if (!mounted) return;
      Navigator.pop(context, survei);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCreating = false);
      // Sebabnya ditampilkan apa adanya, bukan ditebak — sama seperti jalur
      // kirim pesan. Sebab yang paling sering: berkas SQL-nya belum dijalankan.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gagal membuat survei.\n$e\n\n'
            'Pastikan supabase/chat_polls.sql sudah dijalankan di Supabase.',
          ),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bisaBuat = _pertanyaanCtrl.text.trim().isNotEmpty && !_isCreating;
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: FeedPalette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: FeedPalette.sheetHandle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Buat Survei',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.textPrimary,
                      ),
                    ),
                  ),
                  if (_isCreating)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  _label('Pertanyaan'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _pertanyaanCtrl,
                    enabled: !_isCreating,
                    maxLines: 3,
                    minLines: 1,
                    maxLength: kBatasPertanyaan,
                    style: TextStyle(fontSize: 14, color: FeedPalette.textPrimary),
                    decoration: _dekorasi('Mis. Setuju masuk kelas jam berapa?'),
                  ),
                  const SizedBox(height: 12),
                  _label('Opsi pilihan'),
                  const SizedBox(height: 2),
                  Text(
                    'Boleh dikosongkan bila surveinya cukup dijawab dengan tulisan.',
                    style: TextStyle(fontSize: 11.5, color: FeedPalette.textMuted),
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < _opsiCtrl.length; i++) _barisOpsi(i),
                  if (_opsiCtrl.length < kBatasOpsi)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _isCreating ? null : _tambahOpsi,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Tambah opsi'),
                        style: TextButton.styleFrom(foregroundColor: FeedPalette.accent),
                      ),
                    ),
                  const SizedBox(height: 4),
                  SwitchListTile(
                    value: _bolehTeks,
                    onChanged: _isCreating ? null : (v) => setState(() => _bolehTeks = v),
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      'Boleh menulis jawaban sendiri',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: FeedPalette.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      _opsiCtrl.isEmpty
                          ? 'Wajib menyala bila tidak ada opsi sama sekali.'
                          : 'Anggota tetap boleh memilih salah satu opsi di atas.',
                      style: TextStyle(fontSize: 11.5, color: FeedPalette.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FeedPalette.accentSolid,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: bisaBuat ? _buat : null,
                    child: const Text('Kirim Survei', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String teks) => Text(
        teks,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.bold,
          color: FeedPalette.textPrimary,
        ),
      );

  InputDecoration _dekorasi(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: FeedPalette.textMuted, fontSize: 13),
        filled: true,
        fillColor: FeedPalette.surfaceHigh,
        counterStyle: TextStyle(fontSize: 10.5, color: FeedPalette.textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: FeedPalette.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: FeedPalette.border),
        ),
      );

  Widget _barisOpsi(int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _opsiCtrl[index],
              enabled: !_isCreating,
              maxLines: 1,
              maxLength: kBatasOpsiTeks,
              style: TextStyle(fontSize: 14, color: FeedPalette.textPrimary),
              decoration: _dekorasi('Opsi ${index + 1}').copyWith(counterText: ''),
            ),
          ),
          // Baris opsi terakhir tidak boleh dihapus: survei tanpa opsi apa pun
          // hanya masuk akal bila jawaban teks dinyalakan, dan itu keputusan
          // yang lebih baik diambil lewat sakelarnya daripada lewat tombol
          // hapus yang kebetulan menyisakan nol baris.
          if (_opsiCtrl.length > 1)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 18),
              tooltip: 'Batalkan pilihan',
              color: FeedPalette.textMuted,
              onPressed: _isCreating ? null : () => _hapusOpsi(index),
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }
}
