import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/softskill.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import '../../services/softskill_service.dart';
import '../../widgets/net_image.dart';
import '../softskill/softskill_style.dart';

/// Antrian verifikasi poin softskill untuk dosen/admin.
///
/// Tampilan memakai bahasa desain yang sama dengan menu Kemahasiswaan:
/// latar abu terang, kartu mengapung, segmented control, dan tipografi tegas.
/// Logika verifikasi tidak berubah — hanya presentasinya.
class AdminSoftskillVerifikasiScreen extends StatefulWidget {
  const AdminSoftskillVerifikasiScreen({super.key});

  @override
  State<AdminSoftskillVerifikasiScreen> createState() =>
      _AdminSoftskillVerifikasiScreenState();
}

class _AdminSoftskillVerifikasiScreenState
    extends State<AdminSoftskillVerifikasiScreen> {
  final _cari = TextEditingController();

  SoftskillStatus? _status = SoftskillStatus.menunggu;
  SoftskillKategori? _kategori;
  bool _sudahMuat = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  String get _verifikatorNpm {
    final admin = context.read<AdminService>();
    final auth = context.read<AuthService>();
    final dariAdmin = (admin.adminNpm ?? '').trim();
    if (dariAdmin.isNotEmpty) return dariAdmin;
    return (auth.currentNpm ?? 'admin').trim();
  }

  Future<void> _muat() async {
    final service = context.read<SoftskillService>();
    await service.muatAntrian(verifikatorNpm: _verifikatorNpm);
    if (mounted) setState(() => _sudahMuat = true);
  }

  bool get _bolehVerifikasi {
    final service = context.read<SoftskillService>();
    if (service.modeDemo) return true;

    final admin = context.read<AdminService>();
    final auth = context.read<AuthService>();
    final role = (auth.currentRole ?? '').toLowerCase();
    final npm = (auth.currentNpm ?? '').toLowerCase();
    return admin.isAdminLoggedIn ||
        role.contains('dosen') ||
        role.contains('admin') ||
        npm == 'admin';
  }

  Future<void> _bukaDetail(TransaksiSoftskill transaksi) async {
    final aksi = await Navigator.push<SoftskillStatus>(
      context,
      MaterialPageRoute(
        builder: (_) => AdminSoftskillVerifikasiDetailScreen(
          transaksi: transaksi,
          verifikatorNpm: _verifikatorNpm,
        ),
      ),
    );

    if (aksi == null || !mounted) return;
    await _muat();
    if (!mounted) return;

    final pesan = switch (aksi) {
      SoftskillStatus.disetujui => 'Pengajuan disetujui.',
      SoftskillStatus.revisi => 'Pengajuan dikembalikan untuk diperbaiki.',
      SoftskillStatus.ditolak => 'Pengajuan ditolak.',
      SoftskillStatus.menunggu => 'Status diperbarui.',
    };
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(pesan)));
  }

  List<TransaksiSoftskill> _terfilter(List<TransaksiSoftskill> semua) {
    final kata = _cari.text.trim().toLowerCase();
    return semua.where((t) {
      if (_status != null && t.status != _status) return false;
      if (_kategori != null && t.kategori != _kategori) return false;
      if (kata.isEmpty) return true;
      return t.mahasiswaNama.toLowerCase().contains(kata) ||
          t.mahasiswaNpm.toLowerCase().contains(kata) ||
          t.namaKegiatan.toLowerCase().contains(kata);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SoftskillService>();
    final semua = service.antrian;
    final daftar = _terfilter(semua);
    final jumlah = ringkasanStatus(semua);
    final g = _Gaya.dari(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: g.gelap ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: g.latar,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _muat,
            color: g.aksen,
            backgroundColor: g.permukaan,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _TombolBulat(
                              ikon: Icons.arrow_back_ios_new_rounded,
                              onTap: () => Navigator.maybePop(context),
                              g: g,
                            ),
                            const Spacer(),
                            _PilVerifikator(g: g),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Verifikasi Softskill',
                          style: TextStyle(
                            fontSize: 30,
                            height: 1.07,
                            letterSpacing: -0.9,
                            fontWeight: FontWeight.w800,
                            color: g.teks,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'Tinjau data, bukti, dan dampak poin sebelum '
                          'memberi keputusan.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: g.teksSekunder,
                          ),
                        ),
                        if (_bolehVerifikasi && _sudahMuat) ...[
                          const SizedBox(height: 20),
                          if (service.modeDemo) _BannerDemo(g: g),
                          if ((service.galat ?? '').isNotEmpty)
                            _BannerGalat(
                              g: g,
                              pesan: service.galat!,
                              onCobaLagi: _muat,
                            ),
                          _RingkasanAntrianPremium(jumlah: jumlah, g: g),
                          const SizedBox(height: 16),
                          _KolomCari(
                            controller: _cari,
                            onChanged: (_) => setState(() {}),
                            onClear: () {
                              _cari.clear();
                              setState(() {});
                            },
                            g: g,
                          ),
                          const SizedBox(height: 12),
                          _SegmenStatus(
                            pilihan: _status,
                            jumlah: jumlah,
                            onPilih: (v) => setState(() => _status = v),
                            g: g,
                          ),
                          const SizedBox(height: 10),
                          _PilKategoriFilter(
                            pilihan: _kategori,
                            onPilih: (v) => setState(() => _kategori = v),
                            g: g,
                          ),
                          const SizedBox(height: 22),
                          Row(
                            children: [
                              Text(
                                'Antrian Pengajuan',
                                style: TextStyle(
                                  fontSize: 20,
                                  letterSpacing: -0.3,
                                  fontWeight: FontWeight.w700,
                                  color: g.teks,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${daftar.length} pengajuan',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: g.teksSekunder,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                ),
                if (!_bolehVerifikasi)
                  SliverToBoxAdapter(
                    child: _AksesDitolak(g: g),
                  )
                else if (!_sudahMuat)
                  SliverToBoxAdapter(
                    child: _Memuat(g: g, teks: 'Memuat antrian…'),
                  )
                else if (daftar.isEmpty)
                  SliverToBoxAdapter(
                    child: _Kosong(g: g, status: _status),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final transaksi = daftar[index];
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: index == daftar.length - 1 ? 0 : 12,
                            ),
                            child: _KartuAntrianPremium(
                              transaksi: transaksi,
                              g: g,
                              onTap: () => _bukaDetail(transaksi),
                            ),
                          );
                        },
                        childCount: daftar.length,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// DETAIL PENGAJUAN
// =============================================================================

class AdminSoftskillVerifikasiDetailScreen extends StatefulWidget {
  final TransaksiSoftskill transaksi;
  final String verifikatorNpm;

  const AdminSoftskillVerifikasiDetailScreen({
    super.key,
    required this.transaksi,
    required this.verifikatorNpm,
  });

  @override
  State<AdminSoftskillVerifikasiDetailScreen> createState() =>
      _AdminSoftskillVerifikasiDetailScreenState();
}

class _AdminSoftskillVerifikasiDetailScreenState
    extends State<AdminSoftskillVerifikasiDetailScreen> {
  ProgresSoftskill? _progres;
  bool _memuatProgres = true;
  bool _mengirim = false;

  TransaksiSoftskill get _t => widget.transaksi;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muatProgres());
  }

  Future<void> _muatProgres() async {
    final service = context.read<SoftskillService>();
    final progres = await service.progresMahasiswa(_t.mahasiswaNpm);
    if (!mounted) return;
    setState(() {
      _progres = progres;
      _memuatProgres = false;
    });
  }

  ProgresSoftskill? get _proyeksi {
    final p = _progres;
    if (p == null || _t.status != SoftskillStatus.menunggu) return null;
    return p.tambahPoin(_t.kategori, _t.poinDiajukan);
  }

  Future<void> _dialogSetujui() async {
    final ctrlPoin = TextEditingController(text: '${_t.poinDiajukan}');
    final ctrlCatatan = TextEditingController();
    String? galat;

    final hasil = await showDialog<({int poin, String catatan})>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialog) {
          final dg = _Gaya.dari(dialogCtx);
          return AlertDialog(
            backgroundColor: dg.permukaan,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              'Setujui Pengajuan',
              style: TextStyle(
                fontSize: 18,
                letterSpacing: -0.3,
                fontWeight: FontWeight.w800,
                color: dg.teks,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Poin diajukan ${_t.poinDiajukan}. Poin boleh dikurangi, '
                    'tetapi tidak boleh melebihi poin yang diajukan.',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.45,
                      color: dg.teksSekunder,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Label(teks: 'Poin disetujui', g: dg),
                  TextField(
                    controller: ctrlPoin,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: dg.teks,
                    ),
                    decoration: _dekorasiDialog(
                      dg,
                      suffix: 'maks. ${_t.poinDiajukan}',
                    ),
                  ),
                  const SizedBox(height: 14),
                  _Label(teks: 'Catatan (opsional)', g: dg),
                  TextField(
                    controller: ctrlCatatan,
                    maxLines: 2,
                    maxLength: 200,
                    style: TextStyle(fontSize: 13, color: dg.teks),
                    decoration: _dekorasiDialog(dg),
                  ),
                  if (galat != null)
                    Text(
                      galat!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: _merah,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text(
                  'Batal',
                  style: TextStyle(
                    color: dg.teksSekunder,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _hijau,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  final n = int.tryParse(ctrlPoin.text.trim());
                  if (n == null || n < 0 || n > _t.poinDiajukan) {
                    setDialog(() {
                      galat = 'Poin harus antara 0 dan ${_t.poinDiajukan}.';
                    });
                    return;
                  }
                  Navigator.pop(dialogCtx, (
                    poin: n,
                    catatan: ctrlCatatan.text.trim(),
                  ));
                },
                child: const Text(
                  'Setujui',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );

    ctrlPoin.dispose();
    ctrlCatatan.dispose();
    if (hasil == null || !mounted) return;
    await _kirim(
      SoftskillStatus.disetujui,
      poin: hasil.poin,
      catatan: hasil.catatan,
    );
  }

  Future<void> _dialogCatatan(SoftskillStatus aksi) async {
    final ctrl = TextEditingController();
    String? galat;
    final judul =
        aksi == SoftskillStatus.revisi ? 'Minta Perbaikan' : 'Tolak Pengajuan';
    final label = aksi == SoftskillStatus.revisi
        ? 'Apa yang harus diperbaiki?'
        : 'Alasan penolakan';
    final warna = aksi == SoftskillStatus.revisi ? _indigo : _merah;

    final catatan = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialog) {
          final dg = _Gaya.dari(dialogCtx);
          return AlertDialog(
            backgroundColor: dg.permukaan,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              judul,
              style: TextStyle(
                fontSize: 18,
                letterSpacing: -0.3,
                fontWeight: FontWeight.w800,
                color: dg.teks,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catatan ini akan dibaca mahasiswa, jadi tuliskan dengan '
                  'jelas (minimal 5 karakter).',
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.45,
                    color: dg.teksSekunder,
                  ),
                ),
                const SizedBox(height: 14),
                _Label(teks: label, g: dg),
                TextField(
                  controller: ctrl,
                  maxLines: 3,
                  maxLength: 300,
                  autofocus: true,
                  style: TextStyle(fontSize: 13, color: dg.teks),
                  decoration: _dekorasiDialog(dg),
                ),
                if (galat != null)
                  Text(
                    galat!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: _merah,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: Text(
                  'Batal',
                  style: TextStyle(
                    color: dg.teksSekunder,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: warna,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () {
                  final teks = ctrl.text.trim();
                  if (teks.length < 5) {
                    setDialog(() => galat = 'Catatan minimal 5 karakter.');
                    return;
                  }
                  Navigator.pop(dialogCtx, teks);
                },
                child: Text(
                  aksi == SoftskillStatus.revisi ? 'Minta Revisi' : 'Tolak',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          );
        },
      ),
    );

    ctrl.dispose();
    if (catatan == null || !mounted) return;
    await _kirim(aksi, catatan: catatan);
  }

  Future<void> _kirim(
    SoftskillStatus aksi, {
    int? poin,
    String? catatan,
  }) async {
    if (_mengirim) return;

    final admin = context.read<AdminService>();
    final auth = context.read<AuthService>();
    final namaAdmin = (admin.adminName ?? '').trim();
    final verifikatorNama =
        namaAdmin.isNotEmpty ? namaAdmin : (auth.currentNama ?? 'Dosen').trim();

    setState(() => _mengirim = true);

    final hasil = await context.read<SoftskillService>().verifikasi(
          transaksi: _t,
          verifikatorNpm: widget.verifikatorNpm,
          verifikatorNama: verifikatorNama,
          aksi: aksi,
          poin: poin,
          catatan: catatan,
        );

    if (!mounted) return;

    if (hasil.berhasil) {
      Navigator.pop(context, aksi);
      return;
    }

    setState(() => _mengirim = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(hasil.pesan),
        backgroundColor: _merah,
      ),
    );
  }

  Future<void> _bukaBukti() async {
    final teks = (_t.buktiUrl ?? '').trim();
    final uri = Uri.tryParse(teks);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Tautan bukti tidak tersedia. Di mode demo hanya nama berkas '
            'yang disimpan.',
          ),
        ),
      );
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan bukti tidak dapat dibuka.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = _Gaya.dari(context);
    final menunggu = _t.status == SoftskillStatus.menunggu;
    final proyeksi = _proyeksi;
    final adaBukti =
        (_t.buktiNama ?? '').isNotEmpty || (_t.buktiUrl ?? '').isNotEmpty;
    final urlBukti = _urlGambar(_t.buktiUrl);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: g.gelap ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: g.latar,
        body: SafeArea(
          bottom: false,
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              Row(
                children: [
                  _TombolBulat(
                    ikon: Icons.arrow_back_ios_new_rounded,
                    onTap: () => Navigator.maybePop(context),
                    g: g,
                  ),
                  const Spacer(),
                  _PilStatusBadge(status: _t.status, g: g, besar: true),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Verifikasi Pengajuan',
                style: TextStyle(
                  fontSize: 28,
                  height: 1.08,
                  letterSpacing: -0.8,
                  fontWeight: FontWeight.w800,
                  color: g.teks,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Periksa data dan bukti sebelum memberi keputusan.',
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.4,
                  color: g.teksSekunder,
                ),
              ),
              const SizedBox(height: 20),
              _KartuMahasiswa(transaksi: _t, g: g),
              const SizedBox(height: 14),
              _KartuProgresPremium(
                progres: _progres,
                proyeksi: proyeksi,
                memuat: _memuatProgres,
                g: g,
              ),
              const SizedBox(height: 22),
              _JudulBagian(teks: 'Detail Kegiatan', g: g),
              _KartuInfo(transaksi: _t, g: g),
              if (adaBukti) ...[
                const SizedBox(height: 22),
                _JudulBagian(teks: 'Bukti Kegiatan', g: g),
                _KartuBukti(
                  transaksi: _t,
                  urlGambar: urlBukti,
                  onBuka: _bukaBukti,
                  g: g,
                ),
              ],
              if ((_t.catatanMahasiswa ?? '').isNotEmpty) ...[
                const SizedBox(height: 22),
                _JudulBagian(teks: 'Catatan Mahasiswa', g: g),
                _KartuCatatan(teks: _t.catatanMahasiswa!, g: g),
              ],
              if ((_t.catatanVerifikator ?? '').isNotEmpty) ...[
                const SizedBox(height: 22),
                _JudulBagian(teks: 'Catatan Verifikator', g: g),
                _KartuCatatan(
                  teks: _t.catatanVerifikator!,
                  warna: _warnaStatus(_t.status),
                  penulis: _t.verifikatorNama,
                  g: g,
                ),
              ],
              if (!menunggu) ...[
                const SizedBox(height: 18),
                _KotakStatusPremium(
                  ikon: _t.status.ikon,
                  warna: _warnaStatus(_t.status),
                  teks: 'Pengajuan ini sudah diputus: ${_t.status.label}.',
                  g: g,
                ),
              ],
            ],
          ),
        ),
        bottomNavigationBar: menunggu
            ? _BilahAksi(
                mengirim: _mengirim,
                onTolak: () => _dialogCatatan(SoftskillStatus.ditolak),
                onRevisi: () => _dialogCatatan(SoftskillStatus.revisi),
                onSetujui: _dialogSetujui,
                g: g,
              )
            : null,
      ),
    );
  }

  bool _adalahGambar(String? nama) {
    final n = (nama ?? '').toLowerCase();
    return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png');
  }

  /// Drive "view" bukan gambar langsung; ubah ke endpoint thumbnail supaya
  /// bisa dipakai NetImage. Tautan lain dibiarkan apa adanya selama http(s).
  String? _urlGambar(String? url) {
    final teks = (url ?? '').trim();
    if (teks.isEmpty) return null;
    final uri = Uri.tryParse(teks);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return null;
    }
    if (teks.contains('drive.google.com/file/d/')) {
      final m = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(teks);
      if (m != null) {
        return 'https://drive.google.com/thumbnail?id=${m.group(1)}&sz=w900';
      }
    }
    if (teks.contains('id=')) {
      return teks;
    }
    if (_adalahGambar(teks) || teks.contains('thumbnail')) return teks;
    return null;
  }
}

// =============================================================================
// Gaya warna
// =============================================================================

const Color _hijau = Color(0xFF34C759);
const Color _oranye = Color(0xFFFF9F0A);
const Color _merah = Color(0xFFFF3B30);
const Color _indigo = Color(0xFF5E5CE6);

class _Gaya {
  final bool gelap;
  final Color latar;
  final Color permukaan;
  final Color permukaanLembut;
  final Color teks;
  final Color teksSekunder;
  final Color garis;
  final Color aksen;

  const _Gaya({
    required this.gelap,
    required this.latar,
    required this.permukaan,
    required this.permukaanLembut,
    required this.teks,
    required this.teksSekunder,
    required this.garis,
    required this.aksen,
  });

  factory _Gaya.dari(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;
    return _Gaya(
      gelap: gelap,
      latar: gelap ? const Color(0xFF000000) : const Color(0xFFF5F5F7),
      permukaan: gelap ? const Color(0xFF1C1C1E) : Colors.white,
      permukaanLembut:
          gelap ? const Color(0xFF2C2C2E) : const Color(0xFFE9E9EE),
      teks: gelap ? Colors.white : const Color(0xFF1D1D1F),
      teksSekunder: gelap ? const Color(0xFFA1A1A6) : const Color(0xFF6E6E73),
      garis: gelap ? const Color(0xFF38383A) : const Color(0xFFE5E5EA),
      aksen: gelap ? const Color(0xFF0A84FF) : const Color(0xFF0071E3),
    );
  }
}

Color _warnaStatus(SoftskillStatus status) => switch (status) {
      SoftskillStatus.menunggu => _oranye,
      SoftskillStatus.revisi => _indigo,
      SoftskillStatus.disetujui => _hijau,
      SoftskillStatus.ditolak => _merah,
    };

Color _warnaKategori(SoftskillKategori kategori) => switch (kategori) {
      SoftskillKategori.tridarma => const Color(0xFF0A84FF),
      SoftskillKategori.organisasi => _oranye,
      SoftskillKategori.tasawuf => _hijau,
    };

Color _warnaProgres(bool lulus) => lulus ? _hijau : _oranye;

String _tanggalRingkas(DateTime? tanggal) {
  if (tanggal == null) return '-';
  const bulan = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];
  return '${tanggal.day} ${bulan[tanggal.month - 1]} ${tanggal.year}';
}

// =============================================================================
// Komponen layar daftar
// =============================================================================

class _TombolBulat extends StatelessWidget {
  final IconData ikon;
  final VoidCallback onTap;
  final _Gaya g;

  const _TombolBulat({
    required this.ikon,
    required this.onTap,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: g.permukaan,
        shape: BoxShape.circle,
        border: Border.all(color: g.garis.withValues(alpha: 0.8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.28 : 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Icon(ikon, size: 17, color: g.teks),
        ),
      ),
    );
  }
}

class _PilVerifikator extends StatelessWidget {
  final _Gaya g;

  const _PilVerifikator({required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: _hijau,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            'Verifikator',
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: g.teksSekunder,
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerDemo extends StatelessWidget {
  final _Gaya g;

  const _BannerDemo({required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _oranye.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _oranye.withValues(alpha: 0.22)),
      ),
      child: const Row(
        children: [
          Icon(Icons.science_rounded, size: 19, color: _oranye),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Mode demo — backend GAS belum terhubung. Perubahan hanya '
              'tersimpan di HP ini.',
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: _oranye,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BannerGalat extends StatelessWidget {
  final _Gaya g;
  final String pesan;
  final VoidCallback onCobaLagi;

  const _BannerGalat({
    required this.g,
    required this.pesan,
    required this.onCobaLagi,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _merah.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _merah.withValues(alpha: 0.20)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 19, color: _merah),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: _merah,
              ),
            ),
          ),
          TextButton(
            onPressed: onCobaLagi,
            style: TextButton.styleFrom(
              foregroundColor: _merah,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Coba lagi', style: TextStyle(fontSize: 10.5)),
          ),
        ],
      ),
    );
  }
}

class _RingkasanAntrianPremium extends StatelessWidget {
  final Map<SoftskillStatus, int> jumlah;
  final _Gaya g;

  const _RingkasanAntrianPremium({
    required this.jumlah,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    final item = <(SoftskillStatus, int)>[
      (SoftskillStatus.menunggu, jumlah[SoftskillStatus.menunggu] ?? 0),
      (SoftskillStatus.revisi, jumlah[SoftskillStatus.revisi] ?? 0),
      (SoftskillStatus.disetujui, jumlah[SoftskillStatus.disetujui] ?? 0),
      (SoftskillStatus.ditolak, jumlah[SoftskillStatus.ditolak] ?? 0),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          for (var i = 0; i < item.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 40,
                color: g.garis.withValues(alpha: 0.7),
              ),
            Expanded(
              child: _StatAntrian(
                status: item[i].$1,
                angka: item[i].$2,
                g: g,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatAntrian extends StatelessWidget {
  final SoftskillStatus status;
  final int angka;
  final _Gaya g;

  const _StatAntrian({
    required this.status,
    required this.angka,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    final warna = _warnaStatus(status);
    return Column(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: warna.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(status.ikon, size: 15, color: warna),
        ),
        const SizedBox(height: 7),
        Text(
          '$angka',
          style: TextStyle(
            fontSize: 20,
            height: 1.05,
            fontWeight: FontWeight.w800,
            color: warna,
          ),
        ),
        const SizedBox(height: 1),
        Text(
          status.label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w600,
            color: g.teksSekunder,
          ),
        ),
      ],
    );
  }
}

class _KolomCari extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;
  final _Gaya g;

  const _KolomCari({
    required this.controller,
    required this.onChanged,
    required this.onClear,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 19, color: g.teksSekunder),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(fontSize: 14, color: g.teks),
              cursorColor: g.aksen,
              decoration: InputDecoration(
                hintText: 'Cari nama, NPM, atau kegiatan',
                hintStyle: TextStyle(fontSize: 14, color: g.teksSekunder),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            GestureDetector(
              onTap: onClear,
              child: Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  color: g.teksSekunder.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: g.teksSekunder,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegmenStatus extends StatelessWidget {
  final SoftskillStatus? pilihan;
  final Map<SoftskillStatus, int> jumlah;
  final ValueChanged<SoftskillStatus?> onPilih;
  final _Gaya g;

  const _SegmenStatus({
    required this.pilihan,
    required this.jumlah,
    required this.onPilih,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    final total = jumlah.values.fold<int>(0, (a, b) => a + b);
    final opsi = <(SoftskillStatus?, String, int)>[
      (null, 'Semua', total),
      for (final s in SoftskillStatus.values) (s, s.label, jumlah[s] ?? 0),
    ];

    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(14),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in opsi)
              GestureDetector(
                onTap: () => onPilih(o.$1),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: o.$1 == pilihan ? g.permukaan : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: o.$1 == pilihan
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: g.gelap ? 0.25 : 0.08,
                              ),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (o.$1 != null) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _warnaStatus(o.$1!),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        o.$2,
                        style: TextStyle(
                          fontSize: 12,
                          letterSpacing: -0.1,
                          fontWeight: o.$1 == pilihan
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: o.$1 == pilihan ? g.teks : g.teksSekunder,
                        ),
                      ),
                      if (o.$3 > 0) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: o.$1 == pilihan
                                ? g.permukaanLembut
                                : g.garis.withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${o.$3}',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: g.teksSekunder,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PilKategoriFilter extends StatelessWidget {
  final SoftskillKategori? pilihan;
  final ValueChanged<SoftskillKategori?> onPilih;
  final _Gaya g;

  const _PilKategoriFilter({
    required this.pilihan,
    required this.onPilih,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          _PilFilter(
            teks: 'Semua Kategori',
            warna: g.aksen,
            terpilih: pilihan == null,
            onTap: () => onPilih(null),
            g: g,
          ),
          for (final k in SoftskillKategori.values) ...[
            const SizedBox(width: 8),
            _PilFilter(
              teks: k.labelPendek,
              ikon: k.ikon,
              warna: _warnaKategori(k),
              terpilih: pilihan == k,
              onTap: () => onPilih(k),
              g: g,
            ),
          ],
        ],
      ),
    );
  }
}

class _PilFilter extends StatelessWidget {
  final String teks;
  final IconData? ikon;
  final Color warna;
  final bool terpilih;
  final VoidCallback onTap;
  final _Gaya g;

  const _PilFilter({
    required this.teks,
    required this.warna,
    required this.terpilih,
    required this.onTap,
    required this.g,
    this.ikon,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: terpilih ? warna : g.permukaan,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color:
                terpilih ? Colors.transparent : g.garis.withValues(alpha: 0.7),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ikon != null) ...[
              Icon(
                ikon,
                size: 14,
                color: terpilih ? Colors.white : warna,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              teks,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: terpilih ? Colors.white : g.teksSekunder,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuAntrianPremium extends StatelessWidget {
  final TransaksiSoftskill transaksi;
  final _Gaya g;
  final VoidCallback onTap;

  const _KartuAntrianPremium({
    required this.transaksi,
    required this.g,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final warna = _warnaKategori(transaksi.kategori);

    return Container(
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    _AvatarPremium(nama: transaksi.mahasiswaNama, g: g),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  transaksi.mahasiswaNama,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: g.teks,
                                  ),
                                ),
                              ),
                              if (transaksi.status !=
                                  SoftskillStatus.menunggu) ...[
                                const SizedBox(width: 6),
                                _PilStatusBadge(
                                  status: transaksi.status,
                                  g: g,
                                  padat: true,
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${transaksi.mahasiswaNpm}'
                            '${(transaksi.prodi ?? '').isEmpty ? '' : ' · ${transaksi.prodi}'}'
                            ' · Smt ${transaksi.semester}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              color: g.teksSekunder,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '+${transaksi.poinDiajukan}',
                          style: TextStyle(
                            fontSize: 20,
                            height: 1.05,
                            fontWeight: FontWeight.w800,
                            color: warna,
                          ),
                        ),
                        Text(
                          'poin',
                          style: TextStyle(
                            fontSize: 9.5,
                            color: g.teksSekunder,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(transaksi.kategori.ikon, size: 17, color: warna),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          transaksi.namaKegiatan,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: g.teks,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      _PilKategori(
                        kategori: transaksi.kategori,
                        warna: warna,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 11),
                Row(
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 12,
                      color: g.teksSekunder,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _tanggalRingkas(transaksi.tanggalKegiatan),
                      style: TextStyle(
                        fontSize: 10.5,
                        color: g.teksSekunder,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'Lihat detail',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: g.aksen,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 16,
                      color: g.aksen,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AvatarPremium extends StatelessWidget {
  final String nama;
  final _Gaya g;

  const _AvatarPremium({required this.nama, required this.g});

  String get _inisial {
    final bagian =
        nama.trim().split(RegExp(r'\s+')).where((b) => b.isNotEmpty).toList();
    if (bagian.isEmpty) return '?';
    if (bagian.length == 1) {
      return bagian.first.substring(0, 1).toUpperCase();
    }
    return (bagian[0].substring(0, 1) + bagian[1].substring(0, 1))
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [g.aksen, _indigo],
        ),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Text(
        _inisial,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

class _PilKategori extends StatelessWidget {
  final SoftskillKategori kategori;
  final Color warna;

  const _PilKategori({required this.kategori, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        kategori.labelPendek,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: warna,
        ),
      ),
    );
  }
}

class _PilStatusBadge extends StatelessWidget {
  final SoftskillStatus status;
  final _Gaya g;
  final bool padat;
  final bool besar;

  const _PilStatusBadge({
    required this.status,
    required this.g,
    this.padat = false,
    this.besar = false,
  });

  @override
  Widget build(BuildContext context) {
    final warna = _warnaStatus(status);
    final tinggi = besar ? 32.0 : (padat ? 22.0 : 26.0);
    return Container(
      height: tinggi,
      padding: EdgeInsets.symmetric(horizontal: besar ? 11 : 8),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.ikon, size: besar ? 14 : 11, color: warna),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: besar ? 11 : 9.5,
              fontWeight: FontWeight.w700,
              color: warna,
            ),
          ),
        ],
      ),
    );
  }
}

class _Memuat extends StatelessWidget {
  final _Gaya g;
  final String teks;

  const _Memuat({required this.g, required this.teks});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 48, 28, 60),
      child: Column(
        children: [
          SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              color: g.aksen,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            teks,
            style: TextStyle(fontSize: 12, color: g.teksSekunder),
          ),
        ],
      ),
    );
  }
}

class _Kosong extends StatelessWidget {
  final _Gaya g;
  final SoftskillStatus? status;

  const _Kosong({required this.g, required this.status});

  @override
  Widget build(BuildContext context) {
    final menunggu = status == SoftskillStatus.menunggu;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 30, 28, 60),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: g.permukaanLembut,
              shape: BoxShape.circle,
              border: Border.all(color: g.garis),
            ),
            child: Icon(
              menunggu ? Icons.done_all_rounded : Icons.inbox_rounded,
              size: 32,
              color: g.teksSekunder,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            menunggu ? 'Antrian menunggu kosong' : 'Tidak ada pengajuan',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: g.teks,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            menunggu
                ? 'Semua pengajuan yang masuk sudah diputus.'
                : 'Coba ubah status, kategori, atau kata pencarian.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: g.teksSekunder,
            ),
          ),
        ],
      ),
    );
  }
}

class _AksesDitolak extends StatelessWidget {
  final _Gaya g;

  const _AksesDitolak({required this.g});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 40, 28, 60),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            decoration: BoxDecoration(
              color: _merah.withValues(alpha: 0.08),
              shape: BoxShape.circle,
              border: Border.all(color: _merah.withValues(alpha: 0.18)),
            ),
            child: const Icon(Icons.lock_rounded, size: 32, color: _merah),
          ),
          const SizedBox(height: 18),
          Text(
            'Akses terbatas',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: g.teks,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Halaman verifikasi hanya untuk dosen dan administrator.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: g.teksSekunder,
            ),
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Komponen layar detail
// =============================================================================

class _KartuMahasiswa extends StatelessWidget {
  final TransaksiSoftskill transaksi;
  final _Gaya g;

  const _KartuMahasiswa({required this.transaksi, required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          _AvatarPremium(nama: transaksi.mahasiswaNama, g: g),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transaksi.mahasiswaNama,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: g.teks,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${transaksi.mahasiswaNpm}'
                  '${(transaksi.prodi ?? '').isEmpty ? '' : ' · ${transaksi.prodi}'}',
                  style: TextStyle(
                    fontSize: 10.5,
                    color: g.teksSekunder,
                  ),
                ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    _PilKategori(
                      kategori: transaksi.kategori,
                      warna: _warnaKategori(transaksi.kategori),
                    ),
                    _PilStatusBadge(
                        status: transaksi.status, g: g, padat: true),
                    _PilSemester(
                      teks: transaksi.ringkasanSemester,
                      g: g,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PilSemester extends StatelessWidget {
  final String teks;
  final _Gaya g;

  const _PilSemester({required this.teks, required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w600,
          color: g.teksSekunder,
        ),
      ),
    );
  }
}

class _KartuProgresPremium extends StatelessWidget {
  final ProgresSoftskill? progres;
  final ProgresSoftskill? proyeksi;
  final bool memuat;
  final _Gaya g;

  const _KartuProgresPremium({
    required this.progres,
    required this.proyeksi,
    required this.memuat,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: memuat
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.insights_rounded, size: 18, color: g.aksen),
                    const SizedBox(width: 8),
                    Text(
                      'Progres Mahasiswa',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: g.teks,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (progres != null)
                  _BarisProgresPremium(
                    judul: 'Saat ini',
                    progres: progres!,
                    g: g,
                  ),
                if (proyeksi != null) ...[
                  const SizedBox(height: 14),
                  Container(height: 1, color: g.garis),
                  const SizedBox(height: 14),
                  _BarisProgresPremium(
                    judul: 'Setelah disetujui',
                    progres: proyeksi!,
                    g: g,
                    disorot: true,
                  ),
                  const SizedBox(height: 10),
                  _CatatanProyeksiPremium(
                    sekarang: progres,
                    sesudah: proyeksi!,
                    g: g,
                  ),
                ],
              ],
            ),
    );
  }
}

class _BarisProgresPremium extends StatelessWidget {
  final String judul;
  final ProgresSoftskill progres;
  final _Gaya g;
  final bool disorot;

  const _BarisProgresPremium({
    required this.judul,
    required this.progres,
    required this.g,
    this.disorot = false,
  });

  @override
  Widget build(BuildContext context) {
    final warna = _warnaProgres(progres.lulus);

    return Container(
      padding: disorot ? const EdgeInsets.all(11) : EdgeInsets.zero,
      decoration: disorot
          ? BoxDecoration(
              color: g.aksen.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: g.aksen.withValues(alpha: 0.10)),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                judul,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: g.teksSekunder,
                ),
              ),
              const Spacer(),
              Text(
                '${progres.total}/${progres.syarat.total}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: disorot ? warna : g.teks,
                ),
              ),
              const SizedBox(width: 6),
              _PilKecil(
                teks: progres.lulus ? 'Lulus' : 'Belum',
                warna: warna,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progres.persen / 100,
              minHeight: 8,
              backgroundColor: g.permukaanLembut,
              valueColor: AlwaysStoppedAnimation<Color>(warna),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final r in progres.rincian)
                _PilKecil(
                  teks: '${r.kategori.labelPendek} ${r.poin}/${r.minimum}',
                  warna: r.cukup ? _warnaKategori(r.kategori) : _oranye,
                  ikon: r.cukup
                      ? Icons.check_rounded
                      : Icons.priority_high_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PilKecil extends StatelessWidget {
  final String teks;
  final Color warna;
  final IconData? ikon;

  const _PilKecil({required this.teks, required this.warna, this.ikon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ikon != null) ...[
            Icon(ikon, size: 10, color: warna),
            const SizedBox(width: 3),
          ],
          Text(
            teks,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: warna,
            ),
          ),
        ],
      ),
    );
  }
}

class _CatatanProyeksiPremium extends StatelessWidget {
  final ProgresSoftskill? sekarang;
  final ProgresSoftskill sesudah;
  final _Gaya g;

  const _CatatanProyeksiPremium({
    required this.sekarang,
    required this.sesudah,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    final sudahLulus = sekarang?.lulus ?? false;
    final akanLulus = sesudah.lulus;

    final (teks, warna, ikon) = akanLulus
        ? (
            sudahLulus
                ? 'Mahasiswa sudah memenuhi syarat; pengajuan ini menjadi '
                    'poin tambahan.'
                : 'Dengan menyetujui, seluruh syarat kelulusan terpenuhi.',
            _hijau,
            Icons.celebration_rounded,
          )
        : (
            sesudah.penghambat.isEmpty
                ? 'Setelah disetujui, total poin masih kurang '
                    '${sesudah.poinKurangTotal}.'
                : 'Setelah disetujui masih kurang: '
                    '${sesudah.penghambat.map((r) => '${r.kategori.labelPendek} ${r.kurang} poin').join(' · ')}.',
            _oranye,
            Icons.info_outline_rounded,
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: warna.withValues(alpha: 0.16)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 15, color: warna),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                fontSize: 10.3,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: warna,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  final String teks;
  final _Gaya g;

  const _JudulBagian({required this.teks, required this.g});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 17,
          letterSpacing: -0.2,
          fontWeight: FontWeight.w700,
          color: g.teks,
        ),
      ),
    );
  }
}

class _KartuInfo extends StatelessWidget {
  final TransaksiSoftskill transaksi;
  final _Gaya g;

  const _KartuInfo({required this.transaksi, required this.g});

  @override
  Widget build(BuildContext context) {
    final baris = <(String, String, Color?)>[
      ('Kegiatan', transaksi.namaKegiatan, null),
      (
        'Kategori',
        transaksi.kategori.label,
        _warnaKategori(transaksi.kategori),
      ),
      (
        'Poin diajukan',
        '${transaksi.poinDiajukan} poin',
        _warnaKategori(transaksi.kategori),
      ),
      ('Tanggal', _tanggalRingkas(transaksi.tanggalKegiatan), null),
      ('Semester', transaksi.ringkasanSemester, null),
      ('Diajukan', _tanggalRingkas(transaksi.createdAt), null),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < baris.length; i++) ...[
            if (i > 0) Container(height: 1, color: g.garis),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 105,
                    child: Text(
                      baris[i].$1,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: g.teksSekunder,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      baris[i].$2,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: baris[i].$3 ?? g.teks,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KartuBukti extends StatelessWidget {
  final TransaksiSoftskill transaksi;
  final String? urlGambar;
  final VoidCallback onBuka;
  final _Gaya g;

  const _KartuBukti({
    required this.transaksi,
    required this.urlGambar,
    required this.onBuka,
    required this.g,
  });

  bool get _gambar {
    final n = (transaksi.buktiNama ?? '').toLowerCase();
    return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png');
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: g.garis.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: g.gelap ? 0.20 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          if (urlGambar != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: NetImage(
                imageUrl: urlGambar!,
                height: 180,
                width: double.infinity,
                fit: BoxFit.cover,
                memCacheWidth: 900,
                errorWidget: (_, __, ___) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _BerkasTilePremium(
            nama: (transaksi.buktiNama ?? '').isNotEmpty
                ? transaksi.buktiNama!
                : 'Bukti kegiatan',
            keterangan: (transaksi.buktiUrl ?? '').isNotEmpty
                ? 'Ketuk untuk membuka berkas'
                : 'Nama berkas dari mode demo',
            gambar: _gambar,
            onBuka: onBuka,
            g: g,
          ),
        ],
      ),
    );
  }
}

class _BerkasTilePremium extends StatelessWidget {
  final String nama;
  final String keterangan;
  final bool gambar;
  final VoidCallback onBuka;
  final _Gaya g;

  const _BerkasTilePremium({
    required this.nama,
    required this.keterangan,
    required this.gambar,
    required this.onBuka,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: g.aksen.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              gambar ? Icons.image_rounded : Icons.picture_as_pdf_rounded,
              size: 20,
              color: g.aksen,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: g.teks,
                  ),
                ),
                Text(
                  keterangan,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: g.teksSekunder,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: onBuka,
            tooltip: 'Buka berkas',
            visualDensity: VisualDensity.compact,
            icon: Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: g.teksSekunder,
            ),
          ),
        ],
      ),
    );
  }
}

class _KartuCatatan extends StatelessWidget {
  final String teks;
  final Color? warna;
  final String? penulis;
  final _Gaya g;

  const _KartuCatatan({
    required this.teks,
    required this.g,
    this.warna,
    this.penulis,
  });

  @override
  Widget build(BuildContext context) {
    final w = warna;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: w == null ? g.permukaan : w.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: w == null
              ? g.garis.withValues(alpha: 0.7)
              : w.withValues(alpha: 0.18),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            teks,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: g.teks,
            ),
          ),
          if (penulis != null && penulis!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              '— $penulis',
              style: TextStyle(
                fontSize: 10.5,
                fontStyle: FontStyle.italic,
                color: g.teksSekunder,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KotakStatusPremium extends StatelessWidget {
  final IconData ikon;
  final Color warna;
  final String teks;
  final _Gaya g;

  const _KotakStatusPremium({
    required this.ikon,
    required this.warna,
    required this.teks,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: warna.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          Icon(ikon, size: 17, color: warna),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                fontSize: 11,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: warna,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BilahAksi extends StatelessWidget {
  final bool mengirim;
  final VoidCallback onTolak;
  final VoidCallback onRevisi;
  final VoidCallback onSetujui;
  final _Gaya g;

  const _BilahAksi({
    required this.mengirim,
    required this.onTolak,
    required this.onRevisi,
    required this.onSetujui,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(
          color: g.permukaan,
          border: Border(
            top: BorderSide(color: g.garis.withValues(alpha: 0.6)),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: g.gelap ? 0.30 : 0.05),
              blurRadius: 18,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: _TombolAksi(
                teks: 'Tolak',
                ikon: Icons.close_rounded,
                warna: _merah,
                onTap: mengirim ? null : onTolak,
                g: g,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _TombolAksi(
                teks: 'Revisi',
                ikon: Icons.edit_rounded,
                warna: _indigo,
                onTap: mengirim ? null : onRevisi,
                g: g,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _TombolAksi(
                teks: 'Setujui',
                ikon: Icons.check_rounded,
                warna: _hijau,
                onTap: mengirim ? null : onSetujui,
                g: g,
                terisi: true,
                memuat: mengirim,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TombolAksi extends StatelessWidget {
  final String teks;
  final IconData ikon;
  final Color warna;
  final VoidCallback? onTap;
  final _Gaya g;
  final bool terisi;
  final bool memuat;

  const _TombolAksi({
    required this.teks,
    required this.ikon,
    required this.warna,
    required this.onTap,
    required this.g,
    this.terisi = false,
    this.memuat = false,
  });

  @override
  Widget build(BuildContext context) {
    final isi = memuat
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(ikon, size: 16),
              const SizedBox(width: 5),
              Text(
                teks,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          );

    if (terisi) {
      return SizedBox(
        height: 48,
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: warna,
            foregroundColor: Colors.white,
            disabledBackgroundColor: warna.withValues(alpha: 0.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
          ),
          child: isi,
        ),
      );
    }

    return SizedBox(
      height: 48,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: warna,
          backgroundColor: warna.withValues(alpha: 0.06),
          side: BorderSide(color: warna.withValues(alpha: 0.30)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6),
        ),
        child: isi,
      ),
    );
  }
}

class _Label extends StatelessWidget {
  final String teks;
  final _Gaya g;

  const _Label({required this.teks, required this.g});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 7),
      child: Text(
        teks.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.7,
          color: g.teksSekunder,
        ),
      ),
    );
  }
}

InputDecoration _dekorasiDialog(_Gaya g, {String? suffix}) {
  return InputDecoration(
    suffixText: suffix,
    suffixStyle: TextStyle(fontSize: 11, color: g.teksSekunder),
    filled: true,
    fillColor: g.permukaanLembut,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: g.aksen, width: 1.4),
    ),
  );
}
