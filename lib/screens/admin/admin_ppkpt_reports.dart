import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/ppkpt_report.dart';
import '../../services/admin_service.dart';
import '../../widgets/admin_password_prompt.dart';

/// Daftar laporan pengaduan PPKPT Hotline untuk admin.
///
/// **Hanya membaca.** Status laporan sengaja tidak diubah dari aplikasi; bila
/// kelak diperlukan, jalurnya satu fungsi tambahan bergaya sama di
/// supabase/ppkpt_admin.sql.
///
/// Isi pengaduan adalah data paling sensitif di aplikasi ini. Karena itu
/// tabelnya tidak bisa dibaca klien sama sekali — daftar ini datang dari
/// fungsi yang memeriksa sandi admin DI DALAM database. Kalau fungsi itu belum
/// dipasang, layar menampilkan berkas SQL yang harus dijalankan, bukan daftar
/// kosong yang menyesatkan.
class AdminPpkptReportsScreen extends StatefulWidget {
  const AdminPpkptReportsScreen({super.key});

  @override
  State<AdminPpkptReportsScreen> createState() => _AdminPpkptReportsScreenState();
}

class _AdminPpkptReportsScreenState extends State<AdminPpkptReportsScreen> {
  static const Color _merahTua = Color(0xFF881337);
  static const Color _latar = Color(0xFFFDF2F4);

  List<PpkptReport>? _laporan;
  int _total = 0;
  String _filter = 'Semua';
  bool _memuat = false;
  String? _galat;
  bool _perluSandi = false;

  @override
  void initState() {
    super.initState();
    // Dialog sandi tidak boleh dibuka di tengah initState.
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  Future<void> _muat() async {
    if (_memuat) return;

    final adminService = Provider.of<AdminService>(context, listen: false);
    if (!adminService.punyaSandiAdmin) {
      final lanjut = await pastikanSandiAdmin(context);
      if (!mounted) return;
      if (!lanjut) {
        setState(() => _perluSandi = true);
        return;
      }
    }

    setState(() {
      _memuat = true;
      _galat = null;
      _perluSandi = false;
    });

    final hasil = await adminService.fetchPpktReports(limit: 200);
    if (!mounted) return;

    if (hasil.berhasil) {
      final data = hasil.data ?? const <String, dynamic>{};
      final mentah = data['laporan'];
      final daftar = mentah is List
          ? mentah
              .whereType<Map>()
              .map((e) => PpkptReport.fromMap(Map<String, dynamic>.from(e)))
              .toList()
          : <PpkptReport>[];
      setState(() {
        _laporan = daftar;
        _total = int.tryParse('${data['total'] ?? daftar.length}') ?? daftar.length;
        _memuat = false;
      });
    } else {
      setState(() {
        _memuat = false;
        _galat = hasil.pesan;
      });
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _latar,
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.shield_rounded, size: 20),
            SizedBox(width: 8),
            Text(
              'PPKPT Hotline',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        backgroundColor: _merahTua,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Muat ulang',
            onPressed: _memuat ? null : _muat,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _merahTua,
        onRefresh: _muat,
        child: _isi(),
      ),
    );
  }

  Widget _isi() {
    if (_perluSandi) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 60),
          Icon(Icons.lock_outline_rounded, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 14),
          const Text(
            'Sandi admin diperlukan',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          Text(
            'Laporan pengaduan hanya bisa dibaca dengan sandi admin. '
            'Sandi tidak disimpan di perangkat, jadi diminta sekali setiap '
            'aplikasi dibuka ulang.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.4, color: Colors.grey.shade700),
          ),
          const SizedBox(height: 18),
          Center(
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _merahTua,
                foregroundColor: Colors.white,
              ),
              onPressed: _muat,
              icon: const Icon(Icons.key_rounded, size: 18),
              label: const Text('Masukkan sandi admin'),
            ),
          ),
        ],
      );
    }

    if (_laporan == null && _memuat) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(height: 120),
          Center(child: CircularProgressIndicator(color: _merahTua)),
        ],
      );
    }

    if (_galat != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 40),
          Icon(Icons.cloud_off_rounded, size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          const Text(
            'Laporan gagal dimuat',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 8),
          Text(
            _galat!,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, height: 1.45, color: Colors.red.shade800),
          ),
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton(
              onPressed: _muat,
              style: ElevatedButton.styleFrom(
                backgroundColor: _merahTua,
                foregroundColor: Colors.white,
              ),
              child: const Text('Coba lagi'),
            ),
          ),
        ],
      );
    }

    final semua = _laporan ?? const <PpkptReport>[];
    final tampil = saringLaporan(semua, _filter);
    final perStatus = hitungPerStatus(semua);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // Jumlah total dari database; rincian per status dihitung dari laporan
        // yang termuat (dibatasi 200 terbaru — lihat catatan di bawah).
        _kartuRingkasan(_total, perStatus),
        const SizedBox(height: 14),
        _barisFilter(perStatus),
        const SizedBox(height: 8),
        if (tampil.isEmpty)
          _kosong(semua.isEmpty)
        else
          for (final laporan in tampil) ...[
            _kartuLaporan(laporan),
            const SizedBox(height: 10),
          ],
        if (semua.length < _total)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Menampilkan ${semua.length} dari $_total laporan terbaru.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
            ),
          ),
      ],
    );
  }

  Widget _kartuRingkasan(int total, Map<String, int> perStatus) {
    Widget angka(String label, int nilai, Color warna) {
      return Expanded(
        child: Column(
          children: [
            Text(
              '$nilai',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: warna),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, color: warna),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.report_rounded, size: 18, color: _merahTua),
              const SizedBox(width: 8),
              Text(
                '$total laporan pengaduan',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: _merahTua,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              angka('Menunggu', perStatus['Menunggu Verifikasi'] ?? 0, const Color(0xFFB45309)),
              angka('Diproses', perStatus['Diproses'] ?? 0, const Color(0xFF0D47A1)),
              angka('Selesai', perStatus['Selesai'] ?? 0, const Color(0xFF15803D)),
              if ((perStatus['Lainnya'] ?? 0) > 0)
                angka('Lainnya', perStatus['Lainnya'] ?? 0, Colors.grey.shade700),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: _latar,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lock_outline_rounded, size: 14, color: _merahTua),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Laporan bersifat rahasia dan hanya bisa dibaca dengan sandi '
                    'admin. Jangan menyebarkan isinya di luar Satgas PPKPT.',
                    style: TextStyle(fontSize: 11, height: 1.4, color: Color(0xFF4C0519)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _barisFilter(Map<String, int> perStatus) {
    final pilihan = <String>[
      'Semua',
      for (final s in kStatusPpkpt)
        if ((perStatus[s] ?? 0) > 0) s,
    ];
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: pilihan.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final p = pilihan[i];
          final aktif = p == _filter;
          return ChoiceChip(
            label: Text(p, style: const TextStyle(fontSize: 11.5)),
            selected: aktif,
            selectedColor: _merahTua,
            labelStyle: TextStyle(
              color: aktif ? Colors.white : const Color(0xFF4C0519),
              fontWeight: aktif ? FontWeight.bold : FontWeight.w600,
            ),
            backgroundColor: Colors.white,
            side: const BorderSide(color: Color(0xFFFECDD3)),
            onSelected: (_) => setState(() => _filter = p),
          );
        },
      ),
    );
  }

  Widget _kosong(bool benarBenarKosong) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Column(
        children: [
          Icon(
            benarBenarKosong ? Icons.inbox_rounded : Icons.filter_alt_off_rounded,
            size: 52,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 10),
          Text(
            benarBenarKosong
                ? 'Belum ada laporan pengaduan.'
                : 'Tidak ada laporan dengan status "$_filter".',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _kartuLaporan(PpkptReport laporan) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _bukaDetail(laporan),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFECDD3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      laporan.kategoriKasus,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: Color(0xFF4C0519),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _chipStatus(laporan.status),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 14, color: Colors.grey),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${laporan.reporterNama}${laporan.reporterNpm.isEmpty ? '' : ' · ${laporan.reporterNpm}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Colors.black87),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _waktuLaporan(laporan.createdAt),
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                laporan.kronologi.isEmpty ? '(kronologi kosong)' : laporan.kronologi,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, height: 1.4, color: Colors.black87),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  if (laporan.buktiAman != null) ...[
                    const Icon(Icons.attach_file_rounded, size: 13, color: _merahTua),
                    const SizedBox(width: 4),
                    const Text(
                      'Ada bukti pendukung',
                      style: TextStyle(fontSize: 11, color: _merahTua, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                  ] else
                    const Spacer(),
                  Icon(Icons.chevron_right_rounded, size: 18, color: Colors.grey.shade500),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _bukaDetail(PpkptReport laporan) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        minChildSize: 0.4,
        builder: (ctx, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    laporan.kategoriKasus,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF4C0519),
                    ),
                  ),
                ),
                _chipStatus(laporan.status),
              ],
            ),
            const SizedBox(height: 10),
            _barisInfo('Pelapor', laporan.reporterNama),
            _barisInfo('User ID', laporan.reporterNpm.isEmpty ? '—' : laporan.reporterNpm),
            _barisInfo('Waktu', _waktuLaporan(laporan.createdAt)),
            if (laporan.id.isNotEmpty) _barisInfo('Nomor laporan', laporan.id),
            const Divider(height: 28),
            const Text(
              'Kronologi',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            SelectableText(
              laporan.kronologi.isEmpty ? '(kronologi kosong)' : laporan.kronologi,
              style: const TextStyle(fontSize: 13, height: 1.55),
            ),
            const SizedBox(height: 18),
            if (laporan.buktiUrl != null) ...[
              const Text(
                'Bukti pendukung',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              if (laporan.buktiAman != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _merahTua,
                    side: const BorderSide(color: _merahTua),
                  ),
                  onPressed: () async {
                    final ok = await launchUrl(
                      Uri.parse(laporan.buktiAman!),
                      mode: LaunchMode.externalApplication,
                    );
                    if (!ok) {
                      _pesan('Tautan bukti tidak bisa dibuka.', galat: true);
                    }
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('Buka tautan bukti'),
                )
              else ...[
                // Tautan yang bukan http/https tidak dilempar ke peluncur URL;
                // isinya ditampilkan agar tetap bisa disalin admin.
                const Text(
                  'Tautan ini bukan alamat web yang bisa dibuka langsung:',
                  style: TextStyle(fontSize: 11.5, color: Colors.black54),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  laporan.buktiUrl!,
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: laporan.buktiUrl!));
                    _pesan('Tautan bukti disalin.');
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Salin tautan'),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _barisInfo(String label, String nilai) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
          ),
          Expanded(
            child: Text(
              nilai,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chipStatus(String status) {
    final warna = _warnaStatus(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: warna.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.isEmpty ? 'Tanpa status' : status,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: warna),
      ),
    );
  }

  static Color _warnaStatus(String status) {
    switch (status.trim().toLowerCase()) {
      case 'menunggu verifikasi':
        return const Color(0xFFB45309);
      case 'diproses':
        return const Color(0xFF0D47A1);
      case 'selesai':
        return const Color(0xFF15803D);
      default:
        return Colors.grey.shade700;
    }
  }

  static String _waktuLaporan(DateTime? waktu) {
    if (waktu == null) return '—';
    const bulan = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    final lokal = waktu.toLocal();
    final jam = lokal.hour.toString().padLeft(2, '0');
    final menit = lokal.minute.toString().padLeft(2, '0');
    return '${lokal.day} ${bulan[lokal.month - 1]} ${lokal.year} · $jam:$menit';
  }
}
