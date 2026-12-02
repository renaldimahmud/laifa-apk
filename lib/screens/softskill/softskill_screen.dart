import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/softskill.dart';
import '../../services/auth_service.dart';
import '../../services/notification_listener_service.dart';
import '../../services/softskill_service.dart';
import '../../utils/softskill_rules.dart';
import '../../widgets/apple_dock.dart';
import 'softskill_form_screen.dart';
import 'softskill_style.dart';
import 'softskill_widgets.dart';

/// Dashboard poin softskill milik mahasiswa.
///
/// Angka yang ditampilkan berasal dari SATU fungsi murni
/// (`ProgresSoftskill.hitung`) yang juga dipakai layar dosen — jadi definisi
/// "lulus" tidak bisa berbeda antara yang dilihat mahasiswa dan yang dilihat
/// verifikator.
class SoftskillScreen extends StatefulWidget {
  const SoftskillScreen({super.key});

  @override
  State<SoftskillScreen> createState() => _SoftskillScreenState();
}

class _SoftskillScreenState extends State<SoftskillScreen> {
  SoftskillStatus? _filter;
  bool _sudahMuat = false;
  bool _menyegarkan = false;
  Timer? _timerSegar;

  final ScrollController _gulir = ScrollController();
  final GlobalKey _kunciKategori = GlobalKey();
  final GlobalKey _kunciRiwayat = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());

    // Keputusan dosen sampai lewat notifikasi Supabase. Begitu notifikasi
    // softskill terlihat, riwayat diambil ulang sehingga total poin bertambah
    // tanpa perlu menutup layar. Timer 30 detik hanya jaring pengaman bila
    // notifikasi gagal terkirim.
    NotificationListenerService.softskillRevision.addListener(_saatReviewBaru);
    _timerSegar = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _muatRiwayat(),
    );
  }

  @override
  void dispose() {
    NotificationListenerService.softskillRevision
        .removeListener(_saatReviewBaru);
    _timerSegar?.cancel();
    _gulir.dispose();
    super.dispose();
  }

  /// Dipakai dock bawah untuk melompat ke bagian yang dituju tanpa harus
  /// menggulir panjang di layar PWA yang sempit.
  void _keBagian(GlobalKey kunci) {
    final konteks = kunci.currentContext;
    if (konteks == null) return;
    Scrollable.ensureVisible(
      konteks,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      alignment: 0.06,
    );
  }

  void _keAtas() {
    if (!_gulir.hasClients) return;
    _gulir.animateTo(
      0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void _saatReviewBaru() => _muatRiwayat();

  /// Menyegarkan riwayat saja; master kegiatan tidak perlu diunduh lagi.
  Future<void> _muatRiwayat() async {
    if (!mounted || _menyegarkan) return;

    final auth = context.read<AuthService>();
    if (!bolehMengisiSoftskill(
      role: auth.currentRole,
      prodi: auth.currentProdi,
      alumni: auth.currentIsAlumni,
    )) {
      return;
    }
    final npm = (auth.currentNpm ?? '').trim();
    if (npm.isEmpty) return;

    _menyegarkan = true;
    try {
      await context.read<SoftskillService>().muatRiwayatSaja(
            npm: npm,
            prodi: (auth.currentProdi ?? 'Umum').trim(),
          );
    } finally {
      _menyegarkan = false;
    }
  }

  Future<void> _muat() async {
    if (!mounted) return;

    final auth = context.read<AuthService>();
    final service = context.read<SoftskillService>();
    final npm = (auth.currentNpm ?? '').trim();

    // Jangan memuat (dan jangan mengisi data demo) untuk akun non-mahasiswa.
    if (!bolehMengisiSoftskill(
      role: auth.currentRole,
      prodi: auth.currentProdi,
      alumni: auth.currentIsAlumni,
    )) {
      if (mounted) setState(() => _sudahMuat = true);
      return;
    }

    if (npm.isEmpty) {
      setState(() => _sudahMuat = true);
      return;
    }

    await service.muatUntukMahasiswa(
      npm: npm,
      nama: (auth.currentNama ?? 'Mahasiswa').trim(),
      prodi: (auth.currentProdi ?? 'Umum').trim(),
    );

    if (mounted) setState(() => _sudahMuat = true);
  }

  Future<void> _muatUlangDemo() async {
    final auth = context.read<AuthService>();
    final service = context.read<SoftskillService>();
    final npm = (auth.currentNpm ?? '').trim();
    if (npm.isEmpty) return;

    await service.muatUlangDemo(
      npm: npm,
      nama: (auth.currentNama ?? 'Mahasiswa').trim(),
      prodi: (auth.currentProdi ?? 'Umum').trim(),
    );
    if (mounted) setState(() {});
  }

  Future<void> _bukaForm({TransaksiSoftskill? perbaikan}) async {
    final hasil = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => SoftskillFormScreen(perbaikan: perbaikan),
      ),
    );
    if (hasil == true) {
      await _muat();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            perbaikan == null
                ? 'Pengajuan terkirim dan menunggu verifikasi.'
                : 'Perbaikan terkirim dan menunggu verifikasi ulang.',
          ),
        ),
      );
    }
  }

  Future<void> _bukaDetail(TransaksiSoftskill transaksi) async {
    final hasil = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DetailRiwayatSheet(transaksi: transaksi),
    );

    if (hasil == 'perbaiki' && mounted) {
      await _bukaForm(perbaikan: transaksi);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SoftskillService>();
    final auth = context.watch<AuthService>();
    final npm = (auth.currentNpm ?? '').trim();

    final bolehIsi = bolehMengisiSoftskill(
      role: auth.currentRole,
      prodi: auth.currentProdi,
      alumni: auth.currentIsAlumni,
    );

    if (!bolehIsi) {
      return Scaffold(
        appBar: AppBar(
          title: const Row(
            children: [
              Icon(Icons.workspace_premium_rounded, size: 20),
              SizedBox(width: 8),
              Text(
                'Poin Softskill',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
              ),
            ],
          ),
        ),
        body: const SoftskillKhususMahasiswa(),
      );
    }

    final progres = service.progresUntuk(npm);
    final riwayat = saringRiwayat(service.riwayat, _filter);
    final jumlah = ringkasanStatus(service.riwayat);
    // Syarat datang dari server PER PROGRAM STUDI. Jangan menuliskannya mati
    // sebagai "Keuangan Perbankan"; mahasiswa S1/S2 akan membaca syarat prodi
    // yang bukan miliknya.
    final prodi = (auth.currentProdi ?? '').trim();
    final keteranganSyarat =
        prodi.isEmpty ? 'Syarat poin program studi Anda' : 'Syarat $prodi';

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.workspace_premium_rounded, size: 20),
            SizedBox(width: 8),
            Text(
              'Poin Softskill',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Segarkan',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _muat,
          ),
          if (service.modeDemo)
            PopupMenuButton<String>(
              tooltip: 'Menu demo',
              onSelected: (nilai) {
                if (nilai == 'muat-ulang') _muatUlangDemo();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'muat-ulang',
                  child: Row(
                    children: [
                      Icon(Icons.restart_alt_rounded, size: 18),
                      SizedBox(width: 8),
                      Text('Muat ulang data demo'),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: !_sudahMuat || (service.memuat && !service.sudahAdaData)
          ? const _MemuatSoftskill()
          : Stack(
              children: [
                RefreshIndicator(
                  onRefresh: _muat,
                  color: softskillBiru,
                  child: ListView(
                    controller: _gulir,
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    // Ruang bawah memberi tempat dock kaca supaya kartu
                    // terakhir tidak tertutup saat digulir sampai habis.
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 150),
                    children: [
                      if (service.modeDemo)
                        SoftskillDemoBanner(onMuatUlang: _muatUlangDemo),
                      if ((service.galat ?? '').isNotEmpty)
                        SoftskillGalatBanner(
                          pesan: service.galat!,
                          onCobaLagi: _muat,
                        ),
                      _KartuTotal(progres: progres),
                      const SizedBox(height: 16),
                      if (progres.poinMenunggu > 0)
                        _CatatanMenunggu(poin: progres.poinMenunggu),
                      SoftskillJudulBagian(
                        key: _kunciKategori,
                        judul: 'Rincian Kategori',
                        keterangan: keteranganSyarat,
                        ikon: Icons.donut_small_rounded,
                      ),
                      for (final r in progres.rincian) ...[
                        SoftskillKategoriTile(progres: r),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 18),
                      SizedBox(
                        height: 50,
                        child: FilledButton.icon(
                          onPressed: () => _bukaForm(),
                          style: FilledButton.styleFrom(
                            backgroundColor: softskillBiru,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          icon: const Icon(Icons.add_rounded, size: 20),
                          label: const Text(
                            'Tambah Kegiatan',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 22),
                      SoftskillJudulBagian(
                        key: _kunciRiwayat,
                        judul: 'Riwayat Pengajuan',
                        keterangan: '${service.riwayat.length} pengajuan',
                        ikon: Icons.history_rounded,
                      ),
                      _PenyaringStatus(
                        pilihan: _filter,
                        jumlah: jumlah,
                        onPilih: (nilai) => setState(() => _filter = nilai),
                      ),
                      const SizedBox(height: 10),
                      if (riwayat.isEmpty)
                        SoftskillKosong(
                          ikon: Icons.inbox_rounded,
                          judul: _filter == null
                              ? 'Belum ada pengajuan'
                              : 'Tidak ada pengajuan ${_filter!.label.toLowerCase()}',
                          keterangan: _filter == null
                              ? 'Kegiatan yang sudah diajukan akan muncul di sini.'
                              : 'Coba pilih status lain untuk melihat riwayat.',
                        )
                      else
                        for (final t in riwayat) ...[
                          _KartuRiwayat(
                            transaksi: t,
                            onTap: () => _bukaDetail(t),
                          ),
                          const SizedBox(height: 8),
                        ],
                    ],
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: SafeArea(
                    top: false,
                    child: AppleDock(
                      items: [
                        AppleDockItem(
                          icon: Icons.donut_small_rounded,
                          label: 'Ringkasan',
                          color: softskillBiru,
                          onTap: _keAtas,
                        ),
                        AppleDockItem(
                          icon: Icons.category_rounded,
                          label: 'Kategori',
                          color: const Color(0xFF5E5CE6),
                          onTap: () => _keBagian(_kunciKategori),
                        ),
                        AppleDockItem(
                          icon: Icons.history_rounded,
                          label: 'Riwayat',
                          color: const Color(0xFFFF9F0A),
                          badge: jumlah[SoftskillStatus.menunggu] ?? 0,
                          onTap: () => _keBagian(_kunciRiwayat),
                        ),
                        AppleDockItem(
                          icon: Icons.add_rounded,
                          label: 'Tambah',
                          color: const Color(0xFF34C759),
                          onTap: () => _bukaForm(),
                        ),
                        AppleDockItem(
                          icon: Icons.refresh_rounded,
                          label: 'Segarkan',
                          color: const Color(0xFF30B0C7),
                          onTap: _muat,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _MemuatSoftskill extends StatelessWidget {
  const _MemuatSoftskill();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: softskillBiru),
            SizedBox(height: 14),
            Text(
              'Memuat poin softskill…',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

class _KartuTotal extends StatelessWidget {
  final ProgresSoftskill progres;

  const _KartuTotal({required this.progres});

  String get _pesan {
    if (progres.lulus) {
      return 'Semua syarat kelulusan terpenuhi. Poin tetap dapat ditambah '
          'sebagai kegiatan pendukung.';
    }
    if (progres.penghambat.isNotEmpty) {
      final rincian = progres.penghambat
          .map((r) => '${r.kategori.labelPendek} kurang ${r.kurang} poin')
          .join(' · ');
      return 'Masih kurang: $rincian.';
    }
    return 'Kurang ${progres.poinKurangTotal} poin dari total '
        '${progres.syarat.total} poin.';
  }

  @override
  Widget build(BuildContext context) {
    final lulus = progres.lulus;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [softskillBiru, softskillBiruMuda],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: softskillBiru.withValues(alpha: 0.24),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Positioned(
                right: -26,
                top: -38,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
              ),
              Positioned(
                left: -34,
                bottom: -54,
                child: Container(
                  width: 130,
                  height: 130,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                ),
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TOTAL POIN SOFTSKILL',
                          style: TextStyle(
                            fontSize: 9.5,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.72),
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              '${progres.total}',
                              style: const TextStyle(
                                fontSize: 36,
                                height: 1,
                                fontWeight: FontWeight.w900,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              ' / ${progres.syarat.total}',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: Colors.white.withValues(alpha: 0.68),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                lulus
                                    ? Icons.verified_rounded
                                    : Icons.pending_actions_rounded,
                                size: 13,
                                color: Colors.white,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                lulus ? 'LULUS' : 'BELUM LULUS',
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.7,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 9),
                        Text(
                          _pesan,
                          style: TextStyle(
                            fontSize: 10.6,
                            height: 1.4,
                            color: Colors.white.withValues(alpha: 0.82),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  _LingkaranProgres(
                    persen: progres.persen,
                    lulus: lulus,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in progres.rincian) _PilKategori(progres: r),
            ],
          ),
        ],
      ),
    );
  }
}

class _LingkaranProgres extends StatelessWidget {
  final double persen;
  final bool lulus;

  const _LingkaranProgres({required this.persen, required this.lulus});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 106,
      height: 106,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: (persen / 100).clamp(0.0, 1.0),
              strokeWidth: 9,
              strokeCap: StrokeCap.round,
              backgroundColor: Colors.white.withValues(alpha: 0.18),
              valueColor: AlwaysStoppedAnimation<Color>(
                lulus ? const Color(0xFF86EFAC) : Colors.white,
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${persen.round()}%',
                style: const TextStyle(
                  fontSize: 23,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'progres',
                style: TextStyle(
                  fontSize: 8.5,
                  letterSpacing: 0.4,
                  color: Colors.white.withValues(alpha: 0.7),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pil ringkas di kartu total: memastikan ketiga syarat kategori terlihat
/// tanpa harus menggulir ke bagian rincian.
class _PilKategori extends StatelessWidget {
  final ProgresKategori progres;

  const _PilKategori({required this.progres});

  @override
  Widget build(BuildContext context) {
    final cukup = progres.cukup;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: cukup ? 0.13 : 0.20),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: cukup ? 0.20 : 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(progres.kategori.ikon, size: 12, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            '${progres.kategori.labelPendek} ${progres.poin}/${progres.minimum}',
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.1,
            ),
          ),
          if (!cukup) ...[
            const SizedBox(width: 3),
            const Icon(
              Icons.priority_high_rounded,
              size: 11,
              color: Color(0xFFFFE08A),
            ),
          ],
        ],
      ),
    );
  }
}

class _CatatanMenunggu extends StatelessWidget {
  final int poin;

  const _CatatanMenunggu({required this.poin});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            size: 17,
            color: Color(0xFFB45309),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$poin poin sedang menunggu verifikasi dan belum dihitung '
              'ke progres.',
              style: const TextStyle(
                fontSize: 10.7,
                height: 1.35,
                color: Color(0xFF92400E),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PenyaringStatus extends StatelessWidget {
  final SoftskillStatus? pilihan;
  final Map<SoftskillStatus, int> jumlah;
  final ValueChanged<SoftskillStatus?> onPilih;

  const _PenyaringStatus({
    required this.pilihan,
    required this.jumlah,
    required this.onPilih,
  });

  @override
  Widget build(BuildContext context) {
    final total = jumlah.values.fold<int>(0, (a, b) => a + b);
    final item = <Widget>[
      _chip(context, null, 'Semua', total),
      for (final status in SoftskillStatus.values)
        _chip(context, status, status.label, jumlah[status] ?? 0),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (var i = 0; i < item.length; i++) ...[
            item[i],
            if (i != item.length - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  Widget _chip(
    BuildContext context,
    SoftskillStatus? status,
    String label,
    int angka,
  ) {
    final terpilih = pilihan == status;
    final scheme = Theme.of(context).colorScheme;
    return ChoiceChip(
      selected: terpilih,
      onSelected: (_) => onPilih(status),
      showCheckmark: false,
      visualDensity: VisualDensity.compact,
      labelPadding: const EdgeInsets.symmetric(horizontal: 2),
      label: Text(
        angka > 0 ? '$label $angka' : label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: terpilih ? FontWeight.w700 : FontWeight.w500,
          color: terpilih ? Colors.white : scheme.onSurfaceVariant,
        ),
      ),
      selectedColor: status?.warna ?? softskillBiru,
      backgroundColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
      side: BorderSide(
        color: terpilih
            ? Colors.transparent
            : scheme.outlineVariant.withValues(alpha: 0.5),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    );
  }
}

class _KartuRiwayat extends StatelessWidget {
  final TransaksiSoftskill transaksi;
  final VoidCallback onTap;

  const _KartuRiwayat({required this.transaksi, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disetujui = transaksi.status == SoftskillStatus.disetujui;

    return SoftskillCard(
      onTap: onTap,
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: transaksi.kategori.warnaMuda,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  transaksi.kategori.ikon,
                  size: 22,
                  color: transaksi.kategori.warna,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  transaksi.namaKegiatan,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.4,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    disetujui
                        ? '+${transaksi.poinTampil}'
                        : '${transaksi.poinDiajukan} poin',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: disetujui
                          ? const Color(0xFF15803D)
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  SoftskillStatusBadge(status: transaksi.status),
                ],
              ),
            ],
          ),
          const SizedBox(height: 9),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SoftskillKategoriBadge(kategori: transaksi.kategori),
              _MetaSoftskill(
                ikon: Icons.event_note_rounded,
                teks: transaksi.ringkasanSemester,
              ),
              _MetaSoftskill(
                ikon: Icons.calendar_today_rounded,
                teks: tanggalRingkas(transaksi.tanggalKegiatan),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DetailRiwayatSheet extends StatelessWidget {
  final TransaksiSoftskill transaksi;

  const _DetailRiwayatSheet({required this.transaksi});

  Future<void> _bukaBukti(BuildContext context) async {
    final teks = (transaksi.buktiUrl ?? '').trim();
    final uri = Uri.tryParse(teks);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Tautan bukti tidak tersedia di mode demo.'),
        ),
      );
      return;
    }
    final bisa = await canLaunchUrl(uri);
    if (!bisa) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tautan bukti tidak dapat dibuka.')),
      );
      return;
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final disetujui = transaksi.status == SoftskillStatus.disetujui;
    final revisi = transaksi.status == SoftskillStatus.revisi;
    final adaBukti = (transaksi.buktiNama ?? '').isNotEmpty ||
        (transaksi.buktiUrl ?? '').isNotEmpty;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          bottom: 20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: transaksi.kategori.warnaMuda,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      transaksi.kategori.ikon,
                      color: transaksi.kategori.warna,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaksi.namaKegiatan,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Row(
                          children: [
                            SoftskillKategoriBadge(
                              kategori: transaksi.kategori,
                              ringkas: false,
                            ),
                            const SizedBox(width: 6),
                            SoftskillStatusBadge(status: transaksi.status),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SoftskillCard(
                child: Column(
                  children: [
                    SoftskillInfoBaris(
                      label: 'Poin diajukan',
                      nilai: '${transaksi.poinDiajukan} poin',
                    ),
                    if (disetujui)
                      SoftskillInfoBaris(
                        label: 'Poin disetujui',
                        nilai: '${transaksi.poinTampil} poin',
                        warnaNilai: const Color(0xFF15803D),
                      ),
                    SoftskillInfoBaris(
                      label: 'Tanggal kegiatan',
                      nilai: tanggalRingkas(transaksi.tanggalKegiatan),
                    ),
                    SoftskillInfoBaris(
                      label: 'Semester',
                      nilai: transaksi.ringkasanSemester,
                    ),
                    SoftskillInfoBaris(
                      label: 'Diajukan pada',
                      nilai: tanggalRingkas(transaksi.createdAt),
                    ),
                    if ((transaksi.verifikatorNama ?? '').isNotEmpty)
                      SoftskillInfoBaris(
                        label: 'Verifikator',
                        nilai: transaksi.verifikatorNama!,
                      ),
                  ],
                ),
              ),
              if (adaBukti) ...[
                const SizedBox(height: 12),
                SoftskillBerkasTile(
                  nama: (transaksi.buktiNama ?? '').isNotEmpty
                      ? transaksi.buktiNama!
                      : 'Bukti kegiatan',
                  keterangan: (transaksi.buktiUrl ?? '').isNotEmpty
                      ? 'Ketuk untuk membuka tautan bukti'
                      : 'Lampiran tersimpan di backend',
                  gambar: (transaksi.buktiNama ?? '').toLowerCase().endsWith(
                            '.jpg',
                          ) ||
                      (transaksi.buktiNama ?? '').toLowerCase().endsWith(
                            '.jpeg',
                          ) ||
                      (transaksi.buktiNama ?? '').toLowerCase().endsWith(
                            '.png',
                          ),
                  onBuka: () => _bukaBukti(context),
                ),
              ],
              if ((transaksi.catatanMahasiswa ?? '').isNotEmpty) ...[
                const SizedBox(height: 14),
                _BlokCatatan(
                  judul: 'Catatan Anda',
                  isi: transaksi.catatanMahasiswa!,
                  warna: scheme.primary,
                ),
              ],
              if ((transaksi.catatanVerifikator ?? '').isNotEmpty) ...[
                const SizedBox(height: 10),
                _BlokCatatan(
                  judul: 'Catatan Verifikator',
                  isi: transaksi.catatanVerifikator!,
                  warna: transaksi.status.warna,
                ),
              ],
              if (transaksi.status == SoftskillStatus.menunggu) ...[
                const SizedBox(height: 14),
                const _KotakStatus(
                  ikon: Icons.hourglass_top_rounded,
                  warna: Color(0xFFB45309),
                  teks:
                      'Pengajuan sedang menunggu verifikasi dosen. Poin belum '
                      'dihitung ke progres.',
                ),
              ],
              if (disetujui) ...[
                const SizedBox(height: 14),
                _KotakStatus(
                  ikon: Icons.check_circle_rounded,
                  warna: const Color(0xFF15803D),
                  teks:
                      'Pengajuan disetujui. ${transaksi.poinTampil} poin sudah '
                      'dihitung ke progres Anda.',
                ),
              ],
              if (transaksi.status == SoftskillStatus.ditolak) ...[
                const SizedBox(height: 14),
                const _KotakStatus(
                  ikon: Icons.cancel_rounded,
                  warna: Color(0xFFB91C1C),
                  teks:
                      'Pengajuan ditolak. Silakan ajukan kegiatan ini kembali '
                      'dengan bukti yang benar.',
                ),
              ],
              if (revisi) ...[
                const SizedBox(height: 14),
                const _KotakStatus(
                  ikon: Icons.edit_note_rounded,
                  warna: Color(0xFFC2410C),
                  teks:
                      'Dosen meminta perbaikan. Perbaiki data atau bukti, lalu '
                      'kirim ulang.',
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(context, 'perbaiki'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFC2410C),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                    ),
                    icon: const Icon(Icons.edit_rounded, size: 18),
                    label: const Text(
                      'Perbaiki Pengajuan',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _BlokCatatan extends StatelessWidget {
  final String judul;
  final String isi;
  final Color warna;

  const _BlokCatatan({
    required this.judul,
    required this.isi,
    required this.warna,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: warna.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            judul,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: warna,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            isi,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.45,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _KotakStatus extends StatelessWidget {
  final IconData ikon;
  final Color warna;
  final String teks;

  const _KotakStatus({
    required this.ikon,
    required this.warna,
    required this.teks,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: warna.withValues(alpha: 0.22)),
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
                fontSize: 10.8,
                height: 1.4,
                color: warna,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keterangan kecil (semester/tanggal) yang tidak boleh terpotong.
class _MetaSoftskill extends StatelessWidget {
  final IconData ikon;
  final String teks;

  const _MetaSoftskill({required this.ikon, required this.teks});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikon, size: 11.5, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(
          teks,
          style: TextStyle(fontSize: 10, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
