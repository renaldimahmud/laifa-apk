import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/softskill.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import '../../services/softskill_service.dart';
import '../../utils/softskill_rules.dart';
import '../softskill/softskill_style.dart';
import '../softskill/softskill_widgets.dart';

/// Hak prerogatif super admin: mengubah bobot MAK pada master kegiatan.
///
/// Perubahan hanya berlaku untuk pengajuan berikutnya. Transaksi yang sudah
/// diputus menyimpan poin finalnya sendiri, jadi riwayat mahasiswa tidak
/// berubah diam-diam saat bobot dikoreksi.
class AdminSoftskillBobotScreen extends StatefulWidget {
  const AdminSoftskillBobotScreen({super.key});

  @override
  State<AdminSoftskillBobotScreen> createState() =>
      _AdminSoftskillBobotScreenState();
}

class _AdminSoftskillBobotScreenState extends State<AdminSoftskillBobotScreen> {
  bool _memuat = true;
  String? _galat;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _muat());
  }

  AuthService get _auth => context.read<AuthService>();

  AdminService get _admin => context.read<AdminService>();

  /// Login admin menyimpan nama/NPM di [AdminService], sedangkan login biasa
  /// di [AuthService]. Keduanya diperiksa supaya Bambang tetap dikenali
  /// sebagai super admin lewat pintu masuk mana pun.
  String get _nama {
    final dariAuth = (_auth.currentNama ?? '').trim();
    return dariAuth.isNotEmpty ? dariAuth : (_admin.adminName ?? '').trim();
  }

  String get _npm {
    final dariAuth = (_auth.currentNpm ?? '').trim();
    return dariAuth.isNotEmpty ? dariAuth : (_admin.adminNpm ?? '').trim();
  }

  bool get _superAdmin {
    final role = (_auth.currentRole ?? '').trim().isNotEmpty
        ? _auth.currentRole
        : (_admin.isAdminLoggedIn ? 'Admin' : null);
    return adalahSuperAdminSoftskill(nama: _nama, role: role);
  }

  Future<void> _muat() async {
    if (!_superAdmin) {
      if (mounted) setState(() => _memuat = false);
      return;
    }

    final service = context.read<SoftskillService>();
    await service.muatMaster(
      prodi: '',
      npm: _npm,
      semua: true,
    );
    if (!mounted) return;
    setState(() {
      _memuat = false;
      _galat = service.galat;
    });
  }

  Future<void> _ubah(MasterKegiatan kegiatan) async {
    final ctrl = TextEditingController(text: '${kegiatan.poin}');
    String? galat;
    final service = context.read<SoftskillService>();

    final poin = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialog) {
          return AlertDialog(
            title: const Text('Ubah Bobot MAK'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kegiatan.nama,
                    style: const TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Nilai MAK',
                      helperText:
                          '$kPoinMinSoftskill – $kPoinMaksSoftskill poin',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (nilai) {
                      final n = int.tryParse(nilai.trim());
                      if (n == null ||
                          n < kPoinMinSoftskill ||
                          n > kPoinMaksSoftskill) {
                        setDialog(
                          () => galat = 'Nilai harus antara '
                              '$kPoinMinSoftskill dan $kPoinMaksSoftskill.',
                        );
                        return;
                      }
                      Navigator.pop(dialogCtx, n);
                    },
                  ),
                  if (galat != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      galat!,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogCtx),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: () {
                  final n = int.tryParse(ctrl.text.trim());
                  if (n == null ||
                      n < kPoinMinSoftskill ||
                      n > kPoinMaksSoftskill) {
                    setDialog(
                      () => galat = 'Nilai harus antara '
                          '$kPoinMinSoftskill dan $kPoinMaksSoftskill.',
                    );
                    return;
                  }
                  Navigator.pop(dialogCtx, n);
                },
                child: const Text('Simpan'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();

    if (poin == null || poin == kegiatan.poin || !mounted) return;

    final hasil = await service.ubahBobot(
      kegiatanId: kegiatan.id,
      poin: poin,
      superAdminNama: _nama,
      superAdminNpm: _npm,
    );

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(hasil.pesan),
        backgroundColor: hasil.berhasil ? null : Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<SoftskillService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Bobot MAK',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: !_superAdmin
          ? const _AksesSuperAdmin()
          : _memuat
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _muat,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      const _PitaPrerogatif(),
                      if ((_galat ?? '').isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _KotakGalat(pesan: _galat!),
                      ],
                      for (final kategori in SoftskillKategori.values) ...[
                        const SizedBox(height: 18),
                        SoftskillJudulBagian(
                          judul: kategori.label,
                          keterangan:
                              '${service.kegiatanUntuk(kategori: kategori).length} kegiatan',
                          ikon: kategori.ikon,
                        ),
                        for (final k in service.kegiatanUntuk(
                          kategori: kategori,
                        )) ...[
                          _BarisKegiatan(
                            kegiatan: k,
                            onUbah: () => _ubah(k),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                    ],
                  ),
                ),
    );
  }
}

class _PitaPrerogatif extends StatelessWidget {
  const _PitaPrerogatif();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: softskillBiru.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: softskillBiru.withValues(alpha: 0.18)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.gavel_rounded, size: 20, color: softskillBiru),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Hak prerogatif super admin. Bobot MAK berlaku untuk pengajuan '
              'berikutnya; pengajuan yang sudah diputus tetap memakai poin '
              'yang tercatat saat itu.',
              style: TextStyle(
                fontSize: 11,
                height: 1.45,
                fontWeight: FontWeight.w600,
                color: softskillBiru,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarisKegiatan extends StatelessWidget {
  final MasterKegiatan kegiatan;
  final VoidCallback onUbah;

  const _BarisKegiatan({required this.kegiatan, required this.onUbah});

  @override
  Widget build(BuildContext context) {
    return SoftskillCard(
      onTap: onUbah,
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: kegiatan.kategori.warnaMuda,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              kegiatan.kategori.ikon,
              size: 19,
              color: kegiatan.kategori.warna,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              kegiatan.nama,
              style: const TextStyle(
                fontSize: 11.8,
                height: 1.35,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: softskillBiru.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${kegiatan.poin}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: softskillBiru,
              ),
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.edit_rounded,
            size: 16,
            color: Color(0xFF6E6E73),
          ),
        ],
      ),
    );
  }
}

class _AksesSuperAdmin extends StatelessWidget {
  const _AksesSuperAdmin();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 48, color: Color(0xFFB91C1C)),
            SizedBox(height: 14),
            Text(
              'Hak prerogatif super admin',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            SizedBox(height: 6),
            Text(
              'Hanya super admin softskill yang boleh mengubah bobot MAK.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, height: 1.45),
            ),
          ],
        ),
      ),
    );
  }
}

class _KotakGalat extends StatelessWidget {
  final String pesan;

  const _KotakGalat({required this.pesan});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        pesan,
        style: const TextStyle(
          fontSize: 11,
          height: 1.4,
          fontWeight: FontWeight.w600,
          color: Color(0xFF991B1B),
        ),
      ),
    );
  }
}
