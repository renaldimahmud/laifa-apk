import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/softskill.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import '../../services/softskill_service.dart';
import '../../utils/softskill_rules.dart';
import '../../widgets/net_image.dart';
import '../softskill/softskill_style.dart';
import 'admin_softskill_bobot.dart';
import 'admin_softskill_pemantauan.dart';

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

  bool get _superAdmin {
    final auth = context.read<AuthService>();
    final admin = context.read<AdminService>();
    // Login admin menyimpan namanya di AdminService, bukan di AuthService.
    final nama = (auth.currentNama ?? '').trim().isNotEmpty
        ? auth.currentNama
        : admin.adminName;
    final role = (auth.currentRole ?? '').trim().isNotEmpty
        ? auth.currentRole
        : (admin.isAdminLoggedIn ? 'Admin' : null);
    return adalahSuperAdminSoftskill(nama: nama, role: role);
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
                  child: Column(
                    children: [
                      _BilahAtas(
                        awalan: 'Kemahasiswaan',
                        judul: 'Verifikasi Softskill',
                        trailing: _PenandaVerifikator(g: g),
                        onKembali: () => Navigator.maybePop(context),
                        g: g,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Verifikasi Softskill',
                              style: TextStyle(
                                fontSize: 40,
                                height: 1.04,
                                letterSpacing: -1.3,
                                fontWeight: FontWeight.w800,
                                color: g.teks,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Tinjau data, bukti, dan dampak poin sebelum '
                              'memberi keputusan.',
                              style: TextStyle(
                                fontSize: 15.5,
                                height: 1.5,
                                color: g.teksSekunder,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              '${semua.length} pengajuan · '
                              '${jumlah[SoftskillStatus.menunggu] ?? 0} '
                              'menunggu keputusan',
                              style: TextStyle(
                                fontSize: 12,
                                color: g.teksSekunder,
                              ),
                            ),
                            if (_superAdmin) ...[
                              const SizedBox(height: 22),
                              _KartuPrerogatif(
                                g: g,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const AdminSoftskillBobotScreen(),
                                    ),
                                  );
                                },
                              ),
                            ],
                            if (_bolehVerifikasi && _sudahMuat) ...[
                              const SizedBox(height: 20),
                              if (service.modeDemo) _BannerDemo(g: g),
                              if ((service.galat ?? '').isNotEmpty)
                                _BannerGalat(
                                  g: g,
                                  pesan: service.galat!,
                                  onCobaLagi: _muat,
                                ),
                              _KartuPemantauan(
                                g: g,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const AdminSoftskillPemantauanScreen(),
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 22),
                              _RingkasanAntrianPremium(
                                jumlah: jumlah,
                                g: g,
                              ),
                              const SizedBox(height: 18),
                              _KolomCari(
                                controller: _cari,
                                onChanged: (_) => setState(() {}),
                                onClear: () {
                                  _cari.clear();
                                  setState(() {});
                                },
                                g: g,
                              ),
                              const SizedBox(height: 16),
                              _SegmenStatus(
                                pilihan: _status,
                                jumlah: jumlah,
                                onPilih: (v) => setState(() => _status = v),
                                g: g,
                              ),
                              const SizedBox(height: 12),
                              _PilKategoriFilter(
                                pilihan: _kategori,
                                onPilih: (v) => setState(() => _kategori = v),
                                g: g,
                              ),
                              const SizedBox(height: 26),
                              Row(
                                children: [
                                  Text(
                                    'Antrian Pengajuan',
                                    style: TextStyle(
                                      fontSize: 21,
                                      letterSpacing: -0.4,
                                      fontWeight: FontWeight.w700,
                                      color: g.teks,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${daftar.length} pengajuan',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: g.teksSekunder,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    ],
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 36),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final transaksi = daftar[index];
                          return _KartuAntrianPremium(
                            transaksi: transaksi,
                            g: g,
                            onTap: () => _bukaDetail(transaksi),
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
    final progres = await service.progresMahasiswa(
      _t.mahasiswaNpm,
      prodi: _t.prodi,
    );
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
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Setujui Pengajuan',
              style: TextStyle(
                fontSize: 19,
                letterSpacing: -0.4,
                fontWeight: FontWeight.w700,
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
                  elevation: 0,
                  shape: const StadiumBorder(),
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
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              judul,
              style: TextStyle(
                fontSize: 19,
                letterSpacing: -0.4,
                fontWeight: FontWeight.w700,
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
                  elevation: 0,
                  shape: const StadiumBorder(),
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
            padding: EdgeInsets.zero,
            children: [
              _BilahAtas(
                awalan: 'Verifikasi Softskill',
                judul: 'Detail',
                trailing: _PenandaStatus(status: _t.status, g: g),
                onKembali: () => Navigator.maybePop(context),
                g: g,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Verifikasi Pengajuan',
                      style: TextStyle(
                        fontSize: 36,
                        height: 1.05,
                        letterSpacing: -1.1,
                        fontWeight: FontWeight.w800,
                        color: g.teks,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      menunggu
                          ? 'Periksa data dan bukti sebelum memberi keputusan.'
                          : 'Ringkasan pengajuan yang sudah diputus.',
                      style: TextStyle(
                        fontSize: 15.5,
                        height: 1.5,
                        color: g.teksSekunder,
                      ),
                    ),
                    const SizedBox(height: 22),
                    _KartuMahasiswa(transaksi: _t, g: g),
                    const SizedBox(height: 18),
                    _KartuProgresPremium(
                      progres: _progres,
                      proyeksi: proyeksi,
                      memuat: _memuatProgres,
                      g: g,
                    ),
                    const SizedBox(height: 26),
                    _JudulBagian(teks: 'Detail Kegiatan', g: g),
                    _KartuInfo(transaksi: _t, g: g),
                    if (adaBukti) ...[
                      const SizedBox(height: 26),
                      _JudulBagian(teks: 'Bukti Kegiatan', g: g),
                      _KartuBukti(
                        transaksi: _t,
                        urlGambar: urlBukti,
                        onBuka: _bukaBukti,
                        g: g,
                      ),
                    ],
                    if ((_t.catatanMahasiswa ?? '').isNotEmpty) ...[
                      const SizedBox(height: 26),
                      _JudulBagian(teks: 'Catatan Mahasiswa', g: g),
                      _KartuCatatan(teks: _t.catatanMahasiswa!, g: g),
                    ],
                    if ((_t.catatanVerifikator ?? '').isNotEmpty) ...[
                      const SizedBox(height: 26),
                      _JudulBagian(teks: 'Catatan Verifikator', g: g),
                      _KartuCatatan(
                        teks: _t.catatanVerifikator!,
                        warna: _warnaStatus(_t.status),
                        penulis: _t.verifikatorNama,
                        g: g,
                      ),
                    ],
                    if (!menunggu) ...[
                      const SizedBox(height: 22),
                      _KotakStatusPremium(
                        ikon: _t.status.ikon,
                        warna: _warnaStatus(_t.status),
                        teks:
                            'Pengajuan ini sudah diputus: ${_t.status.label}.',
                        g: g,
                      ),
                    ],
                  ],
                ),
              ),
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
  final Color garisLembut;
  final Color aksen;
  final Color tautan;

  const _Gaya({
    required this.gelap,
    required this.latar,
    required this.permukaan,
    required this.permukaanLembut,
    required this.teks,
    required this.teksSekunder,
    required this.garis,
    required this.garisLembut,
    required this.aksen,
    required this.tautan,
  });

  factory _Gaya.dari(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;
    return _Gaya(
      gelap: gelap,
      latar: gelap ? const Color(0xFF000000) : Colors.white,
      permukaan: gelap ? const Color(0xFF1C1C1E) : Colors.white,
      permukaanLembut:
          gelap ? const Color(0xFF1C1C1E) : const Color(0xFFF5F5F7),
      teks: gelap ? const Color(0xFFF5F5F7) : const Color(0xFF1D1D1F),
      teksSekunder: gelap ? const Color(0xFF86868B) : const Color(0xFF6E6E73),
      garis: gelap ? const Color(0xFF3A3A3C) : const Color(0xFFD2D2D7),
      garisLembut: gelap ? const Color(0xFF2C2C2E) : const Color(0xFFEDEDF0),
      aksen: gelap ? const Color(0xFF0A84FF) : const Color(0xFF0071E3),
      tautan: gelap ? const Color(0xFF2997FF) : const Color(0xFF0066CC),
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

/// Bilah atas ramping ala dokumentasi Apple: panah kembali biru, remah
/// roti, dan penanda peran/status tanpa pil atau bayangan.
class _BilahAtas extends StatelessWidget {
  final String awalan;
  final String judul;
  final Widget? trailing;
  final VoidCallback onKembali;
  final _Gaya g;

  const _BilahAtas({
    required this.awalan,
    required this.judul,
    required this.onKembali,
    required this.g,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: onKembali,
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                Icons.chevron_left_rounded,
                size: 28,
                color: g.tautan,
              ),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: awalan,
                    style: TextStyle(color: g.teksSekunder),
                  ),
                  TextSpan(text: '  ›  ', style: TextStyle(color: g.garis)),
                  TextSpan(
                    text: judul,
                    style: TextStyle(
                      color: g.teks,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: g.teksSekunder),
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            trailing!,
          ],
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _PenandaVerifikator extends StatelessWidget {
  final _Gaya g;

  const _PenandaVerifikator({required this.g});

  @override
  Widget build(BuildContext context) {
    return Row(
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
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: g.teksSekunder,
          ),
        ),
      ],
    );
  }
}

class _PenandaStatus extends StatelessWidget {
  final SoftskillStatus status;
  final _Gaya g;

  const _PenandaStatus({required this.status, required this.g});

  @override
  Widget build(BuildContext context) {
    final warna = _warnaStatus(status);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: warna, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          status.label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: warna,
          ),
        ),
      ],
    );
  }
}

/// Pintu masuk pemantauan poin & pengingat massal untuk semua verifikator.
class _KartuPemantauan extends StatelessWidget {
  final _Gaya g;
  final VoidCallback onTap;

  const _KartuPemantauan({required this.g, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            color: g.permukaanLembut,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.insights_outlined,
                    size: 18,
                    color: g.tautan,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PEMANTAUAN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: g.tautan,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Pemantauan & Pengingat',
                        style: TextStyle(
                          fontSize: 15,
                          letterSpacing: -0.2,
                          fontWeight: FontWeight.w600,
                          color: g.teks,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Lihat mahasiswa yang belum punya poin, kirim '
                        'pengingat langsung ke notifikasinya.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: g.teksSekunder,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: g.tautan,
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

/// Pintu masuk hak prerogatif super admin. Hanya muncul untuk nama yang
/// terdaftar di [kNamaSuperAdminSoftskill]; pemeriksaan sebenarnya juga
/// diulang di layar tujuan dan di server GAS.
class _KartuPrerogatif extends StatelessWidget {
  final _Gaya g;
  final VoidCallback onTap;

  const _KartuPrerogatif({required this.g, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Ink(
          decoration: BoxDecoration(
            color: g.permukaanLembut,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.gavel_outlined,
                    size: 18,
                    color: g.tautan,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SUPER ADMIN',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: g.tautan,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Hak Prerogatif Super Admin',
                        style: TextStyle(
                          fontSize: 15,
                          letterSpacing: -0.2,
                          fontWeight: FontWeight.w600,
                          color: g.teks,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Atur bobot MAK seluruh kegiatan softskill.',
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.45,
                          color: g.teksSekunder,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: g.tautan,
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

class _BannerDemo extends StatelessWidget {
  final _Gaya g;

  const _BannerDemo({required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _oranye.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.science_outlined, size: 17, color: _oranye),
          SizedBox(width: 9),
          Expanded(
            child: Text(
              'Mode demo — backend GAS belum terhubung. Perubahan hanya '
              'tersimpan di HP ini.',
              style: TextStyle(
                fontSize: 11.5,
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
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: _merah.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined, size: 17, color: _merah),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                fontSize: 11.5,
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
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: g.garisLembut, width: 0.7),
          bottom: BorderSide(color: g.garisLembut, width: 0.7),
        ),
      ),
      child: Row(
        children: [
          for (var i = 0; i < item.length; i++) ...[
            if (i > 0) Container(height: 30, width: 0.7, color: g.garisLembut),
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
        Text(
          '$angka',
          style: TextStyle(
            fontSize: 22,
            height: 1.05,
            letterSpacing: -0.4,
            fontWeight: FontWeight.w700,
            color: angka == 0 ? g.teksSekunder : warna,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          status.label,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w500,
            color: g.teksSekunder,
          ),
        ),
      ],
    );
  }
}

class _KolomCari extends StatefulWidget {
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
  State<_KolomCari> createState() => _KolomCariState();
}

class _KolomCariState extends State<_KolomCari> {
  final FocusNode _focus = FocusNode();
  bool _aktif = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus != _aktif) setState(() => _aktif = _focus.hasFocus);
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.g;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: g.latar,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: _aktif ? g.aksen : g.garis,
          width: _aktif ? 1.4 : 0.8,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 18, color: g.teksSekunder),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: widget.controller,
              focusNode: _focus,
              onChanged: widget.onChanged,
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
          if (widget.controller.text.isNotEmpty)
            GestureDetector(
              onTap: widget.onClear,
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: g.teksSekunder.withValues(alpha: 0.22),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: 13,
                  color: g.latar,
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

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final o in opsi)
          _TabStatusIkon(
            status: o.$1,
            label: o.$2,
            jumlah: o.$3,
            aktif: o.$1 == pilihan,
            g: g,
            onTap: () => onPilih(o.$1),
          ),
      ],
    );
  }
}

/// Tampilan ikon status ala ikon aplikasi Apple: squircle bergradien, glif
/// putih, lencana jumlah di sudut, label di bawah, dan titik aktif.
class _TabStatusIkon extends StatelessWidget {
  final SoftskillStatus? status;
  final String label;
  final int jumlah;
  final bool aktif;
  final _Gaya g;
  final VoidCallback onTap;

  const _TabStatusIkon({
    required this.status,
    required this.label,
    required this.jumlah,
    required this.aktif,
    required this.g,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (awal, akhir, ikon) = switch (status) {
      null => (
          const Color(0xFF9A9AA1),
          const Color(0xFF48484A),
          Icons.grid_view_rounded,
        ),
      SoftskillStatus.menunggu => (
          const Color(0xFFFFB340),
          const Color(0xFFFF9500),
          Icons.hourglass_top_rounded,
        ),
      SoftskillStatus.revisi => (
          const Color(0xFF8B88FF),
          const Color(0xFF5E5CE6),
          Icons.edit_note_rounded,
        ),
      SoftskillStatus.disetujui => (
          const Color(0xFF4CD964),
          const Color(0xFF248A3D),
          Icons.check_rounded,
        ),
      SoftskillStatus.ditolak => (
          const Color(0xFFFF6B63),
          const Color(0xFFD70015),
          Icons.close_rounded,
        ),
    };

    return Semantics(
      button: true,
      selected: aktif,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedScale(
              scale: aktif ? 1 : 0.94,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [awal, akhir],
                      ),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.18),
                        width: 0.8,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: akhir.withValues(alpha: aktif ? 0.34 : 0.14),
                          blurRadius: aktif ? 14 : 7,
                          offset: Offset(0, aktif ? 5 : 3),
                        ),
                      ],
                    ),
                    child: Icon(ikon, size: 22, color: Colors.white),
                  ),
                  if (jumlah > 0)
                    Positioned(
                      top: -5,
                      right: -5,
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 18),
                        height: 18,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        decoration: BoxDecoration(
                          color: akhir,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: g.latar,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          '$jumlah',
                          style: const TextStyle(
                            fontSize: 9.5,
                            height: 1,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 7),
            Text(
              label,
              style: TextStyle(
                fontSize: 10.5,
                letterSpacing: -0.1,
                fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
                color: aktif ? g.teks : g.teksSekunder,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 4.5,
              height: 4.5,
              decoration: BoxDecoration(
                color: aktif ? akhir : Colors.transparent,
                shape: BoxShape.circle,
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
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: terpilih ? g.teks : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: terpilih ? g.teks : g.garis,
            width: 0.8,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ikon != null) ...[
              Icon(
                ikon,
                size: 13,
                color: terpilih ? g.latar : warna,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              teks,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: terpilih ? g.latar : g.teksSekunder,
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

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: g.garisLembut, width: 0.7),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _AvatarPremium(nama: transaksi.mahasiswaNama, g: g),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      transaksi.mahasiswaNama,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        letterSpacing: -0.2,
                        fontWeight: FontWeight.w600,
                        color: g.teks,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${transaksi.mahasiswaNpm}'
                      '${(transaksi.prodi ?? '').isEmpty ? '' : ' · ${transaksi.prodi}'}'
                      ' · Smt ${transaksi.semester}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: g.teksSekunder,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          transaksi.kategori.ikon,
                          size: 14,
                          color: warna,
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            transaksi.namaKegiatan,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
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
                    const SizedBox(height: 7),
                    Row(
                      children: [
                        Text(
                          _tanggalRingkas(transaksi.tanggalKegiatan),
                          style: TextStyle(
                            fontSize: 11,
                            color: g.teksSekunder,
                          ),
                        ),
                        const Spacer(),
                        if (transaksi.status != SoftskillStatus.menunggu)
                          _PilStatusBadge(
                            status: transaksi.status,
                            g: g,
                            padat: true,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '+${transaksi.poinDiajukan}',
                    style: TextStyle(
                      fontSize: 17,
                      height: 1.1,
                      fontWeight: FontWeight.w700,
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
                  const SizedBox(height: 10),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 17,
                    color: g.teksSekunder,
                  ),
                ],
              ),
            ],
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
      width: 42,
      height: 42,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        shape: BoxShape.circle,
        border: Border.all(color: g.garisLembut, width: 0.7),
      ),
      child: Text(
        _inisial,
        style: TextStyle(
          color: g.teks,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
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

  const _PilStatusBadge({
    required this.status,
    required this.g,
    this.padat = false,
  });

  @override
  Widget build(BuildContext context) {
    final warna = _warnaStatus(status);
    return Container(
      height: padat ? 22 : 26,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.ikon, size: 11, color: warna),
          const SizedBox(width: 4),
          Text(
            status.label,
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

class _Memuat extends StatelessWidget {
  final _Gaya g;
  final String teks;

  const _Memuat({required this.g, required this.teks});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 44, 28, 60),
      child: Column(
        children: [
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: g.teksSekunder,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            teks,
            style: TextStyle(fontSize: 13, color: g.teksSekunder),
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
      padding: const EdgeInsets.fromLTRB(28, 34, 28, 60),
      child: Column(
        children: [
          Icon(
            menunggu ? Icons.done_all_outlined : Icons.inbox_outlined,
            size: 38,
            color: g.garis,
          ),
          const SizedBox(height: 16),
          Text(
            menunggu ? 'Antrian menunggu kosong' : 'Tidak ada pengajuan',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              letterSpacing: -0.3,
              fontWeight: FontWeight.w600,
              color: g.teks,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            menunggu
                ? 'Semua pengajuan yang masuk sudah diputus.'
                : 'Coba ubah status, kategori, atau kata pencarian.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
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
          const Icon(Icons.lock_outline_rounded, size: 38, color: _merah),
          const SizedBox(height: 16),
          Text(
            'Akses terbatas',
            style: TextStyle(
              fontSize: 17,
              letterSpacing: -0.3,
              fontWeight: FontWeight.w600,
              color: g.teks,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'Halaman verifikasi hanya untuk dosen dan administrator.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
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
      padding: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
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
                    fontSize: 17,
                    letterSpacing: -0.3,
                    fontWeight: FontWeight.w600,
                    color: g.teks,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${transaksi.mahasiswaNpm}'
                  '${(transaksi.prodi ?? '').isEmpty ? '' : ' · ${transaksi.prodi}'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: g.teksSekunder,
                  ),
                ),
                const SizedBox(height: 9),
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
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(12),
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
              color: g.permukaan,
              borderRadius: BorderRadius.circular(10),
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
              backgroundColor: g.garis.withValues(alpha: 0.6),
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
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 21,
          letterSpacing: -0.4,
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
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < baris.length; i++) ...[
            if (i > 0) Container(height: 0.7, color: g.garisLembut),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 105,
                    child: Text(
                      baris[i].$1,
                      style: TextStyle(
                        fontSize: 12,
                        color: g.teksSekunder,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      baris[i].$2,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        fontWeight: FontWeight.w500,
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
    return Column(
      children: [
        if (urlGambar != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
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
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: g.garisLembut, width: 0.7),
          bottom: BorderSide(color: g.garisLembut, width: 0.7),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: g.aksen.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              gambar ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
              size: 18,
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
        color: w == null ? g.permukaanLembut : w.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            teks,
            style: TextStyle(
              fontSize: 13,
              height: 1.55,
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
        color: warna.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(ikon, size: 17, color: warna),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              teks,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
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
            top: BorderSide(color: g.garisLembut, width: 0.7),
          ),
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
        height: 46,
        child: FilledButton(
          onPressed: onTap,
          style: FilledButton.styleFrom(
            backgroundColor: g.aksen,
            foregroundColor: Colors.white,
            disabledBackgroundColor: g.aksen.withValues(alpha: 0.45),
            elevation: 0,
            shape: const StadiumBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 10),
          ),
          child: isi,
        ),
      );
    }

    return SizedBox(
      height: 46,
      child: OutlinedButton(
        onPressed: onTap,
        style: OutlinedButton.styleFrom(
          foregroundColor: warna,
          backgroundColor: Colors.transparent,
          side: BorderSide(color: g.garis, width: 0.8),
          shape: const StadiumBorder(),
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
    fillColor: g.latar,
    contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: g.garis, width: 0.8),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: g.garis, width: 0.8),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: BorderSide(color: g.aksen, width: 1.4),
    ),
  );
}
