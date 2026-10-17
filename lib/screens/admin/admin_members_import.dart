import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../services/admin_service.dart';
import '../../utils/member_csv.dart';
import '../../widgets/admin_password_prompt.dart';

/// Impor anggota borongan dari berkas CSV.
///
/// Alurnya sengaja berhenti di PRATINJAU lebih dulu: berkas yang keluar dari
/// Excel sering benar isinya tetapi salah bentuknya (pemisah titik koma, User ID
/// berubah jadi notasi ilmiah, kolom bernama lain), dan sekali impor berjalan
/// tidak ada yang bisa dibatalkan. Admin melihat dulu berapa yang akan
/// ditambahkan, berapa yang dilewati, dan APA yang bermasalah — sebelum satu
/// baris pun dikirim.
class AdminMembersImportScreen extends StatefulWidget {
  const AdminMembersImportScreen({super.key});

  @override
  State<AdminMembersImportScreen> createState() => _AdminMembersImportScreenState();
}

class _AdminMembersImportScreenState extends State<AdminMembersImportScreen> {
  /// Batas ukuran berkas yang dibaca. Berkas CSV anggota yang wajar berukuran
  /// puluhan kilobyte; beberapa megabyte berarti ada yang salah pilih, dan
  /// `readAsBytes()` menyalin seluruh isinya ke memori sebelum sempat ditolak.
  static const int kBatasBerkasBytes = 5 * 1024 * 1024;

  HasilCsvAnggota? _hasil;
  String? _namaBerkas;
  bool _perbarui = false;
  bool _mengimpor = false;
  bool _selesai = false;

  /// Balasan server dari impor terakhir (jumlah dibuat/diubah/dilewati).
  Map<String, dynamic>? _balasanTerakhir;

  /// Anggota yang sudah ada menurut daftar di layar sebelumnya, untuk menghitung
  /// perkiraan "sudah ada". Angka yang SAH tetap yang dikembalikan server
  /// sesudah impor.
  Set<String> _npmSudahAda = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final adminService = Provider.of<AdminService>(context, listen: false);
      // Dibaca ulang tanpa memblokir layar: perkiraan "sudah ada" hanya
      // berguna kalau daftarnya cukup baru.
      await adminService.fetchMembers(senyap: true);
      if (!mounted) return;
      setState(() => _npmSudahAda = adminService.members
          .map((m) => m.npm.trim())
          .where((n) => n.isNotEmpty)
          .toSet());
    });
  }

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(teks),
        backgroundColor: galat ? Colors.red.shade700 : null,
        duration: Duration(seconds: galat ? 6 : 3),
      ),
    );
  }

  // ── Memilih berkas ────────────────────────────────────────────────────────

  Future<void> _pilihBerkas() async {
    if (_mengimpor) return;

    PlatformFile? berkas;
    try {
      berkas = await FilePicker.pickFile(
        dialogTitle: 'Pilih berkas CSV anggota',
        type: FileType.custom,
        allowedExtensions: const ['csv', 'txt'],
      );
    } catch (e) {
      _pesan('Tidak bisa membuka pemilih berkas: $e', galat: true);
      return;
    }
    if (berkas == null) return; // Dibatalkan — bukan galat.

    // Ukurannya diperiksa SEBELUM isinya dibaca: `readAsBytes()` menyalin
    // seluruh berkas ke memori lebih dulu, dan di Android berkas ratusan
    // megabyte yang salah pilih berakhir sebagai aplikasi yang mati, bukan
    // pesan galat yang bisa dibaca.
    //
    // DI WEB penjagaan ini datang terlambat: pemilih berkas web memuat isinya
    // ke memori saat berkas dipilih, sebelum length() sempat berjalan. Yang
    // bisa dilakukan di sana hanyalah menolak menguraikannya, dan itulah yang
    // terjadi di bawah — bukan perlindungan, tetapi setidaknya tidak ada
    // berkas raksasa yang ikut diurai.
    final panjang = await berkas.length();
    if (panjang != null && panjang > kBatasBerkasBytes) {
      _pesan(
        '"${berkas.name}" berukuran ${_ukuran(panjang)}. '
        'Batas berkas impor ${_ukuran(kBatasBerkasBytes)}.',
        galat: true,
      );
      return;
    }

    List<int> bytes;
    try {
      bytes = await berkas.readAsBytes();
    } catch (e) {
      _pesan('Berkas tidak bisa dibaca: $e', galat: true);
      return;
    }

    final hasil = uraiBerkasCsvAnggota(bytes);
    if (!mounted) return;
    setState(() {
      _hasil = hasil;
      _namaBerkas = berkas!.name;
      _selesai = false;
    });
  }

  static String _ukuran(int bytes) {
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / 1024).round()} KB';
  }

  // ── Impor ─────────────────────────────────────────────────────────────────

  Future<void> _impor() async {
    final hasil = _hasil;
    if (hasil == null || _mengimpor) return;

    final baris = hasil.siap.map((b) => b.untukRpc()).toList();
    if (baris.isEmpty) return;

    if (!await pastikanSandiAdmin(context)) return;
    if (!mounted) return;

    setState(() => _mengimpor = true);
    final adminService = Provider.of<AdminService>(context, listen: false);

    // Satu panggilan untuk seluruh berkas — lihat AdminService.importMembers.
    final balasan = await adminService.importMembers(baris, perbarui: _perbarui);

    if (!mounted) return;
    setState(() {
      _mengimpor = false;
      _selesai = balasan.berhasil;
      _balasanTerakhir = balasan.data;
    });

    if (balasan.berhasil) {
      // Daftar anggota di layar sebelumnya ikut disegarkan oleh service; angka
      // di kartu ringkasan memakai balasan SERVER, bukan hitungan aplikasi.
      _pesan('Impor selesai.');
    } else {
      _pesan(balasan.pesan, galat: true);
    }
  }

  // ── Tampilan ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final hasil = _hasil;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Impor Anggota dari CSV'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          if (hasil != null && !_mengimpor)
            IconButton(
              icon: const Icon(Icons.restart_alt_rounded),
              tooltip: 'Lupakan berkas ini',
              onPressed: () => setState(() {
                _hasil = null;
                _namaBerkas = null;
                _selesai = false;
              }),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _petunjuk(),
          const SizedBox(height: 16),
          if (_selesai)
            _ringkasan()
          else if (hasil == null)
            _belumAdaBerkas()
          else
            _pratinjau(hasil),
        ],
      ),
      floatingActionButton: _selesai
          ? FloatingActionButton.extended(
              onPressed: () => Navigator.pop(context, true),
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Selesai'),
            )
          : null,
    );
  }

  /// Bentuk berkas yang diharapkan, ditulis apa adanya.
  ///
  /// Judul kolomnya boleh berbeda (huruf besar/kecil, "NIM", "Jurusan", dan
  /// seterusnya), tetapi admin yang tahu bentuk yang paling pasti tidak perlu
  /// memilih berkas dua kali.
  Widget _petunjuk() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDBEAFE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, size: 16, color: Color(0xFF0D47A1)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Susunan kolom bebas, dan pemisah koma maupun titik koma '
                  'sama-sama dikenali. Yang wajib ada hanya kolom User ID dan '
                  'Nama. Kolom Role/Peran diabaikan — anggota baru selalu '
                  'berperan Mahasiswa.',
                  style: TextStyle(fontSize: 11.5, height: 1.4),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFDBEAFE)),
                  ),
                  child: const Text(
                    kContohJudulCsv,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.w600,
                    ),
                    // Judulnya bisa lebih panjang dari lebar kartu di layar
                    // sempit; dibiarkan membungkus, bukan terpotong, sebab
                    // justru inilah yang sedang dibaca admin.
                    maxLines: 2,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Salin contoh judul',
                icon: const Icon(Icons.copy_rounded, size: 18),
                onPressed: () async {
                  await Clipboard.setData(const ClipboardData(text: kContohJudulCsv));
                  _pesan('Contoh judul kolom disalin. Tempel di baris pertama berkas Anda.');
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _belumAdaBerkas() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            Icon(Icons.upload_file_rounded, size: 64, color: Colors.grey.shade400),
            const SizedBox(height: 14),
            const Text(
              'Belum ada berkas yang dipilih',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            const SizedBox(height: 6),
            Text(
              'Berkas CSV-nya tidak diunggah ke mana pun sebelum Anda menekan '
              'Impor — isinya dibaca di perangkat ini dulu, dan hasilnya '
              'ditampilkan untuk diperiksa.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: _pilihBerkas,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0D47A1),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Pilih Berkas CSV'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pratinjau(HasilCsvAnggota hasil) {
    final baru = hasil.siap.where((b) => !_npmSudahAda.contains(b.npm)).length;
    final ada = hasil.siap.length - baru;
    final bermasalah = hasil.bermasalah.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _namaBerkas ?? '',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _kartuAngka('Baru', baru, const Color(0xFF059669)),
            const SizedBox(width: 8),
            _kartuAngka('Sudah ada', ada, const Color(0xFF0EA5E9)),
            const SizedBox(width: 8),
            _kartuAngka('Bermasalah', bermasalah,
                bermasalah > 0 ? const Color(0xFFDC2626) : Colors.grey),
          ],
        ),
        const SizedBox(height: 14),

        for (final masalah in hasil.masalahBerkas)
          _kotakPeringatan(teks: masalah, galat: true, ikon: Icons.error_outline),
        for (final catatan in hasil.catatanBerkas)
          _kotakPeringatan(teks: catatan, galat: false, ikon: Icons.info_outline),

        if (hasil.kolomDiabaikan.isNotEmpty)
          _kotakPeringatan(
            teks: 'Kolom yang tidak dikenal (isinya tidak ikut diimpor): '
                '${hasil.kolomDiabaikan.join(', ')}',
            galat: false,
            ikon: Icons.info_outline,
          ),

        if (bermasalah > 0) ...[
          const SizedBox(height: 4),
          const Text(
            'Baris yang bermasalah TIDAK ikut dikirim:',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
          ),
          const SizedBox(height: 6),
          ...hasil.bermasalah.take(20).map(
                (b) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    '• Baris ${b.nomorBaris}: ${b.masalah.join('; ')}',
                    style: TextStyle(fontSize: 11.5, color: Colors.red.shade800),
                  ),
                ),
              ),
          if (bermasalah > 20)
            Text(
              '…dan ${bermasalah - 20} baris bermasalah lainnya. Perbaiki '
              'berkasnya di Excel lalu pilih ulang.',
              style: TextStyle(fontSize: 11.5, color: Colors.red.shade800),
            ),
        ],

        if (ada > 0) ...[
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _perbarui,
            activeThumbColor: const Color(0xFF0D47A1),
            title: const Text(
              'Perbarui data yang sudah ada',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
            subtitle: Text(
              _perbarui
                  ? 'Nama, program studi, dan status $ada anggota yang sudah ada '
                      'akan DITIMPA isi berkas ini.'
                  : 'Mati: $ada User ID yang sudah terdaftar dilewati dan tidak '
                      'disentuh.',
              style: const TextStyle(fontSize: 11.5, height: 1.35),
            ),
            onChanged: _mengimpor ? null : (nilai) => setState(() => _perbarui = nilai),
          ),
        ],

        const SizedBox(height: 18),
        ElevatedButton.icon(
          onPressed: (_mengimpor || !hasil.bisaDilanjutkan) ? null : _impor,
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF0D47A1),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon: _mengimpor
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Icon(Icons.cloud_upload_outlined, size: 18),
          label: Text(
            _mengimpor
                ? 'Mengirim ${hasil.siap.length} baris…'
                : 'Impor ${hasil.siap.length} baris',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        if (!hasil.bisaDilanjutkan)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Belum ada baris yang bisa diimpor. Perbaiki berkasnya lalu pilih ulang.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.red.shade700),
            ),
          ),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _kartuAngka(String label, int angka, Color warna) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: warna.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: warna.withValues(alpha: 0.4)),
        ),
        child: Column(
          children: [
            Text(
              '$angka',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: warna),
            ),
            Text(label, style: TextStyle(fontSize: 11.5, color: warna)),
          ],
        ),
      ),
    );
  }

  Widget _kotakPeringatan({
    required String teks,
    required bool galat,
    required IconData ikon,
  }) {
    final warna = galat ? const Color(0xFFDC2626) : const Color(0xFF0369A1);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: warna.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 15, color: warna),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(fontSize: 11.5, height: 1.4, color: warna),
            ),
          ),
        ],
      ),
    );
  }

  /// Ringkasan sesudah impor.
  ///
  /// Angkanya diambil dari balasan SERVER, bukan dari hitungan aplikasi:
  /// di sinilah perbedaan "dilewati" dan "diperbarui" ditentukan, dan hanya
  /// database yang tahu pasti npm mana yang sudah ada saat barisnya diproses.
  Widget _ringkasan() {
    final adminService = Provider.of<AdminService>(context, listen: false);
    final data = _balasanTerakhir ?? const <String, dynamic>{};

    int angka(String kunci) => int.tryParse('${data[kunci] ?? 0}') ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFECFDF5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFA7F3D0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Color(0xFF059669)),
              SizedBox(width: 8),
              Text(
                'Impor selesai',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text('• ${angka('dibuat')} anggota baru ditambahkan',
              style: const TextStyle(fontSize: 13)),
          Text('• ${angka('diubah')} anggota diperbarui',
              style: const TextStyle(fontSize: 13)),
          Text('• ${angka('dilewati')} User ID dilewati (sudah ada)',
              style: const TextStyle(fontSize: 13)),
          if ((_hasil?.bermasalah.isNotEmpty ?? false))
            Text(
              '• ${_hasil!.bermasalah.length} baris bermasalah tidak dikirim',
              style: const TextStyle(fontSize: 13),
            ),
          const SizedBox(height: 12),
          Text(
            'Anggota baru belum bisa masuk sampai mereka aktivasi akun lewat '
            'layar Daftar (sandi awalnya adalah User ID mereka).',
            style: TextStyle(fontSize: 11.5, height: 1.4, color: Colors.green.shade900),
          ),
          const SizedBox(height: 8),
          Text(
            'Ada ${adminService.members.length} anggota terdaftar sekarang.',
            style: TextStyle(fontSize: 11.5, color: Colors.green.shade900),
          ),
        ],
      ),
    );
  }
}
