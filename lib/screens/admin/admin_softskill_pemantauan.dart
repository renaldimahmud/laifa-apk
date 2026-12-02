import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/member.dart';
import '../../models/softskill.dart';
import '../../services/admin_service.dart';
import '../../services/auth_service.dart';
import '../../services/softskill_service.dart';
import '../../utils/softskill_rules.dart';
import '../../widgets/apple_dock.dart';

/// Pemantauan poin softskill + pengingat massal.
///
/// Dibuat untuk menjawab satu pertanyaan yang paling sering ditanyakan
/// kemahasiswaan: "siapa yang belum punya poin sama sekali?". Daftar mahasiswa
/// diambil dari `members`, sedangkan total poin dari transaksi softskill yang
/// sudah dimuat layar verifikasi. Tidak ada percakapan privat di sini —
/// pengingat hanya menulis notifikasi yang mengarah ke dashboard softskill.
class AdminSoftskillPemantauanScreen extends StatefulWidget {
  const AdminSoftskillPemantauanScreen({super.key});

  @override
  State<AdminSoftskillPemantauanScreen> createState() =>
      _AdminSoftskillPemantauanScreenState();
}

enum _Filter { semua, belumAda, belumLulus, lulus }

class _Baris {
  final Member member;
  final ProgresSoftskill progres;
  final int menunggu;
  final int jumlahPengajuan;

  const _Baris({
    required this.member,
    required this.progres,
    required this.menunggu,
    required this.jumlahPengajuan,
  });

  bool get belumAda => progres.total <= 0;
  bool get lulus => progres.lulus;
  bool get bisaDiingatkan => !lulus;
}

class _AdminSoftskillPemantauanScreenState
    extends State<AdminSoftskillPemantauanScreen> {
  static const Color _biru = Color(0xFF0D47A1);
  static const Color _oranye = Color(0xFFFF9F0A);
  static const Color _ungu = Color(0xFF5E5CE6);
  static const Color _hijau = Color(0xFF34C759);
  static const Color _merah = Color(0xFFFF453A);

  final _cari = TextEditingController();
  _Filter _filter = _Filter.belumAda;
  bool _memuat = true;
  String? _galat;

  final Set<String> _dipilih = {};
  final Set<String> _diingatkan = {};

  String _namaPengirim = 'Kemahasiswaan LAIFA';
  String _npmPengirim = 'admin';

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

  Future<void> _muat() async {
    if (!mounted) return;

    final admin = context.read<AdminService>();
    final auth = context.read<AuthService>();
    final service = context.read<SoftskillService>();

    final namaAdmin = (admin.adminName ?? '').trim();
    final namaAuth = (auth.currentNama ?? '').trim();
    _namaPengirim = namaAdmin.isNotEmpty
        ? namaAdmin
        : namaAuth.isNotEmpty
            ? namaAuth
            : 'Kemahasiswaan LAIFA';
    final npmAdmin = (admin.adminNpm ?? '').trim();
    _npmPengirim =
        npmAdmin.isNotEmpty ? npmAdmin : (auth.currentNpm ?? 'admin').trim();

    setState(() {
      _memuat = true;
      _galat = null;
    });

    try {
      await Future.wait([
        admin.members.isEmpty
            ? admin.fetchMembers()
            : admin.fetchMembers(senyap: true),
        service.muatAntrian(verifikatorNpm: _npmPengirim),
      ]);
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = service.galat ?? admin.errorMessage;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _memuat = false;
        _galat = '$e';
      });
    }
  }

  List<_Baris> _hitung(
    List<Member> anggota,
    List<TransaksiSoftskill> transaksi,
  ) {
    final perNpm = <String, List<TransaksiSoftskill>>{};
    for (final t in transaksi) {
      perNpm.putIfAbsent(t.mahasiswaNpm, () => []).add(t);
    }

    final hasil = <_Baris>[];
    for (final m in anggota) {
      if (m.nonaktif) continue;
      if (!bolehMengisiSoftskill(
        role: m.role,
        prodi: m.prodi,
        alumni: m.alumni,
      )) {
        continue;
      }

      final daftar = perNpm[m.npm] ?? const <TransaksiSoftskill>[];
      var menunggu = 0;
      for (final t in daftar) {
        if (t.status == SoftskillStatus.menunggu) menunggu += t.poinDiajukan;
      }
      hasil.add(_Baris(
        member: m,
        progres: ProgresSoftskill.hitung(
          daftar,
          syarat: SyaratSoftskill.untukProdi(m.prodi ?? ''),
        ),
        menunggu: menunggu,
        jumlahPengajuan: daftar.length,
      ));
    }

    hasil.sort((a, b) {
      final poin = a.progres.total.compareTo(b.progres.total);
      if (poin != 0) return poin;
      return a.member.name.toLowerCase().compareTo(
            b.member.name.toLowerCase(),
          );
    });
    return hasil;
  }

  List<_Baris> _terfilter(List<_Baris> semua) {
    final kata = _cari.text.trim().toLowerCase();
    return semua.where((b) {
      switch (_filter) {
        case _Filter.semua:
          break;
        case _Filter.belumAda:
          if (!b.belumAda) return false;
          break;
        case _Filter.belumLulus:
          if (b.belumAda || b.lulus) return false;
          break;
        case _Filter.lulus:
          if (!b.lulus) return false;
          break;
      }
      if (kata.isEmpty) return true;
      return b.member.name.toLowerCase().contains(kata) ||
          b.member.npm.toLowerCase().contains(kata) ||
          (b.member.prodi ?? '').toLowerCase().contains(kata);
    }).toList(growable: false);
  }

  void _pilihSemuaTampil(List<_Baris> tampil) {
    final bisa = tampil.where((b) => b.bisaDiingatkan).map((b) => b.member.npm);
    final semuaTerpilih = bisa.every(_dipilih.contains);
    setState(() {
      if (semuaTerpilih) {
        _dipilih.removeAll(bisa);
      } else {
        _dipilih.addAll(bisa);
      }
    });
  }

  void _toggle(_Baris b) {
    if (!b.bisaDiingatkan) return;
    setState(() {
      if (!_dipilih.remove(b.member.npm)) {
        _dipilih.add(b.member.npm);
      }
    });
  }

  String _pesanUntuk(_Baris b, String tambahan) {
    return pesanPengingatSoftskill(
      nama: b.member.name,
      total: b.progres.total,
      target: b.progres.syarat.total,
      menunggu: b.menunggu,
      catatan: tambahan,
    );
  }

  Future<void> _bukaPengingat({_Baris? satu}) async {
    final semua = _semuaBaris;
    final target = satu != null
        ? <_Baris>[satu]
        : semua
            .where((b) => _dipilih.contains(b.member.npm))
            .toList(growable: false);

    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pilih minimal satu mahasiswa yang belum lulus dulu.'),
        ),
      );
      return;
    }

    final ctrl = TextEditingController();
    final tambahan = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheet) {
          final contoh = _pesanUntuk(target.first, ctrl.text);
          return Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              4,
              20,
              20 + MediaQuery.of(sheetCtx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Kirim Pengingat Softskill',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  '${target.length} mahasiswa akan menerima notifikasi. '
                  'Pesan ini masuk ke notifikasi aplikasi, bukan chat privat.',
                  style: const TextStyle(fontSize: 12, height: 1.45),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  onChanged: (_) => setSheet(() {}),
                  maxLines: 3,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: 'Catatan tambahan (opsional)',
                    hintText: 'Contoh: batas pengajuan akhir bulan ini.',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _biru.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _biru.withValues(alpha: 0.14)),
                  ),
                  child: Text(
                    'Pratinjau:\n$contoh',
                    style: const TextStyle(fontSize: 11, height: 1.45),
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () => Navigator.pop(sheetCtx, ctrl.text.trim()),
                    style: FilledButton.styleFrom(
                      backgroundColor: _biru,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.notifications_active_rounded),
                    label: Text(
                      'Kirim ke ${target.length} mahasiswa',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    ctrl.dispose();

    if (tambahan == null || !mounted) return;

    final pesan = <String, String>{
      for (final b in target) b.member.npm: _pesanUntuk(b, tambahan),
    };

    final hasil = await context.read<SoftskillService>().kirimPengingat(
          pesanPerNpm: pesan,
          pengirimNpm: _npmPengirim,
          pengirimNama: _namaPengirim,
        );

    if (!mounted) return;
    if (hasil.berhasil) {
      setState(() {
        _diingatkan.addAll(pesan.keys);
        _dipilih.removeAll(pesan.keys);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(hasil.pesan),
        backgroundColor: hasil.berhasil ? null : Colors.red.shade700,
      ),
    );
  }

  /// Dibaca (bukan di-watch) supaya aman dipanggil juga dari penangan tombol,
  /// di luar fase build. Perubahan daftar tetap masuk lewat `setState` setelah
  /// `_muat` selesai atau saat filter/pencarian berubah.
  List<_Baris> get _semuaBaris {
    final admin = context.read<AdminService>();
    final service = context.read<SoftskillService>();
    return _hitung(admin.members, service.antrian);
  }

  @override
  Widget build(BuildContext context) {
    final gelap = Theme.of(context).brightness == Brightness.dark;
    final semua = _semuaBaris;
    final tampil = _terfilter(semua);

    final jumlahBelumAda = semua.where((b) => b.belumAda).length;
    final jumlahBelumLulus = semua.where((b) => !b.belumAda && !b.lulus).length;
    final jumlahLulus = semua.where((b) => b.lulus).length;
    final bisaDipilih = tampil.where((b) => b.bisaDiingatkan).toList();
    final semuaTerpilih = bisaDipilih.isNotEmpty &&
        bisaDipilih.every((b) => _dipilih.contains(b.member.npm));

    return Scaffold(
      extendBody: true,
      backgroundColor:
          gelap ? const Color(0xFF0B1220) : const Color(0xFFF2F7FF),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: gelap
                ? const [Color(0xFF0B1220), Color(0xFF111827)]
                : const [
                    Color(0xFFF2F7FF),
                    Color(0xFFEAF0FA),
                    Color(0xFFF8FAFC)
                  ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              RefreshIndicator(
                onRefresh: _muat,
                color: _biru,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 150),
                  children: [
                    _kepala(gelap),
                    const SizedBox(height: 18),
                    _kartuRingkasan(gelap, semua.length, jumlahBelumAda,
                        jumlahBelumLulus, jumlahLulus),
                    const SizedBox(height: 14),
                    _kolomCari(gelap),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text(
                          _judulFilter(),
                          style: TextStyle(
                            fontSize: 19,
                            letterSpacing: -0.3,
                            fontWeight: FontWeight.w800,
                            color:
                                gelap ? Colors.white : const Color(0xFF1D1D1F),
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: bisaDipilih.isEmpty
                              ? null
                              : () => _pilihSemuaTampil(tampil),
                          child: Text(
                            semuaTerpilih ? 'Batal pilih' : 'Pilih semua',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if ((_galat ?? '').isNotEmpty) ...[
                      _kotakGalat(_galat!),
                      const SizedBox(height: 10),
                    ],
                    if (_memuat)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 50),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (tampil.isEmpty)
                      _kosong(gelap)
                    else
                      for (final b in tampil) ...[
                        _KartuMahasiswa(
                          baris: b,
                          gelap: gelap,
                          dipilih: _dipilih.contains(b.member.npm),
                          diingatkan: _diingatkan.contains(b.member.npm),
                          onTap: () => _toggle(b),
                          onIngatkan: () => _bukaPengingat(satu: b),
                          warnaStatus: _warnaStatus(b),
                        ),
                        const SizedBox(height: 9),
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
                        icon: Icons.grid_view_rounded,
                        label: 'Semua',
                        color: _biru,
                        badge: semua.length,
                        aktif: _filter == _Filter.semua,
                        onTap: () => setState(() => _filter = _Filter.semua),
                      ),
                      AppleDockItem(
                        icon: Icons.person_search_rounded,
                        label: 'Belum ada',
                        color: _merah,
                        badge: jumlahBelumAda,
                        aktif: _filter == _Filter.belumAda,
                        onTap: () => setState(() => _filter = _Filter.belumAda),
                      ),
                      AppleDockItem(
                        icon: Icons.pending_actions_rounded,
                        label: 'Belum lulus',
                        color: _oranye,
                        badge: jumlahBelumLulus,
                        aktif: _filter == _Filter.belumLulus,
                        onTap: () =>
                            setState(() => _filter = _Filter.belumLulus),
                      ),
                      AppleDockItem(
                        icon: Icons.verified_rounded,
                        label: 'Lulus',
                        color: _hijau,
                        badge: jumlahLulus,
                        aktif: _filter == _Filter.lulus,
                        onTap: () => setState(() => _filter = _Filter.lulus),
                      ),
                      AppleDockItem(
                        icon: Icons.notifications_active_rounded,
                        label: 'Pengingat',
                        color: _ungu,
                        badge: _dipilih.length,
                        onTap: () => _bukaPengingat(),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _judulFilter() => switch (_filter) {
        _Filter.semua => 'Semua mahasiswa',
        _Filter.belumAda => 'Belum ada poin',
        _Filter.belumLulus => 'Belum lulus',
        _Filter.lulus => 'Sudah lulus',
      };

  Color _warnaStatus(_Baris b) {
    if (b.lulus) return _hijau;
    if (b.belumAda) return _merah;
    return _oranye;
  }

  Widget _kepala(bool gelap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: gelap
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.white.withValues(alpha: 0.8),
                shape: BoxShape.circle,
                border: Border.all(
                  color: gelap
                      ? Colors.white.withValues(alpha: 0.12)
                      : Colors.white,
                ),
              ),
              child: Material(
                color: Colors.transparent,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.maybePop(context),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 17,
                    color: gelap ? Colors.white : const Color(0xFF1D1D1F),
                  ),
                ),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: 'Segarkan',
              onPressed: _memuat ? null : _muat,
              icon: Icon(
                Icons.refresh_rounded,
                color: gelap ? Colors.white : const Color(0xFF1D1D1F),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          'Pemantauan Softskill',
          style: TextStyle(
            fontSize: 30,
            height: 1.06,
            letterSpacing: -0.9,
            fontWeight: FontWeight.w800,
            color: gelap ? Colors.white : const Color(0xFF1D1D1F),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          'Lihat siapa yang belum punya poin, lalu kirim pengingat yang '
          'langsung sampai ke notifikasi mahasiswa.',
          style: TextStyle(
            fontSize: 13,
            height: 1.45,
            color: gelap ? const Color(0xFFA1A1A6) : const Color(0xFF6E6E73),
          ),
        ),
      ],
    );
  }

  Widget _kartuRingkasan(
    bool gelap,
    int total,
    int belumAda,
    int belumLulus,
    int lulus,
  ) {
    final data = <(String, int, Color)>[
      ('Mahasiswa', total, _biru),
      ('Belum ada', belumAda, _merah),
      ('Belum lulus', belumLulus, _oranye),
      ('Lulus', lulus, _hijau),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
      decoration: _dekorasiKaca(gelap),
      child: Row(
        children: [
          for (var i = 0; i < data.length; i++) ...[
            if (i > 0)
              Container(
                width: 1,
                height: 38,
                color: (gelap ? Colors.white : Colors.black)
                    .withValues(alpha: 0.08),
              ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    '${data[i].$2}',
                    style: TextStyle(
                      fontSize: 21,
                      height: 1.05,
                      fontWeight: FontWeight.w800,
                      color: data[i].$3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    data[i].$1,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600,
                      color: gelap
                          ? const Color(0xFFA1A1A6)
                          : const Color(0xFF6E6E73),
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

  Widget _kolomCari(bool gelap) {
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      decoration: BoxDecoration(
        color: gelap
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (gelap ? Colors.white : Colors.black).withValues(alpha: 0.06),
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.search_rounded,
            size: 19,
            color: gelap ? const Color(0xFFA1A1A6) : const Color(0xFF6E6E73),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _cari,
              onChanged: (_) => setState(() {}),
              style: TextStyle(
                fontSize: 13.5,
                color: gelap ? Colors.white : const Color(0xFF1D1D1F),
              ),
              decoration: InputDecoration(
                hintText: 'Cari nama, NPM, atau prodi',
                hintStyle: TextStyle(
                  fontSize: 13.5,
                  color:
                      gelap ? const Color(0xFFA1A1A6) : const Color(0xFF6E6E73),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_cari.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _cari.clear();
                setState(() {});
              },
              child: const Icon(Icons.close_rounded, size: 18),
            ),
        ],
      ),
    );
  }

  Widget _kosong(bool gelap) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 46, horizontal: 24),
      decoration: _dekorasiKaca(gelap),
      child: Column(
        children: [
          Icon(
            Icons.check_circle_outline_rounded,
            size: 44,
            color: _hijau.withValues(alpha: 0.8),
          ),
          const SizedBox(height: 12),
          Text(
            'Tidak ada mahasiswa di filter ini',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: gelap ? Colors.white : const Color(0xFF1D1D1F),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Coba pilih filter lain di dock bawah, atau ubah kata pencarian.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.4,
              color: gelap ? const Color(0xFFA1A1A6) : const Color(0xFF6E6E73),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kotakGalat(String pesan) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _merah.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _merah.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 18, color: _merah),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(fontSize: 11, height: 1.4, color: _merah),
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _dekorasiKaca(bool gelap) {
    return BoxDecoration(
      color: gelap
          ? Colors.white.withValues(alpha: 0.06)
          : Colors.white.withValues(alpha: 0.82),
      borderRadius: BorderRadius.circular(22),
      border: Border.all(
        color: gelap
            ? Colors.white.withValues(alpha: 0.10)
            : Colors.white.withValues(alpha: 0.9),
      ),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: gelap ? 0.30 : 0.06),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }
}

class _KartuMahasiswa extends StatelessWidget {
  final _Baris baris;
  final bool gelap;
  final bool dipilih;
  final bool diingatkan;
  final VoidCallback onTap;
  final VoidCallback onIngatkan;
  final Color warnaStatus;

  const _KartuMahasiswa({
    required this.baris,
    required this.gelap,
    required this.dipilih,
    required this.diingatkan,
    required this.onTap,
    required this.onIngatkan,
    required this.warnaStatus,
  });

  String get _inisial {
    final bagian = baris.member.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((b) => b.isNotEmpty)
        .toList();
    if (bagian.isEmpty) return '?';
    if (bagian.length == 1) return bagian.first.substring(0, 1).toUpperCase();
    return (bagian[0].substring(0, 1) + bagian[1].substring(0, 1))
        .toUpperCase();
  }

  String get _labelStatus {
    if (baris.lulus) return 'Lulus';
    if (baris.belumAda) return 'Belum ada poin';
    return 'Belum lulus';
  }

  @override
  Widget build(BuildContext context) {
    final target = baris.progres.syarat.total;
    final total = baris.progres.total;

    return Container(
      decoration: BoxDecoration(
        color: gelap
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.white.withValues(alpha: 0.86),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dipilih
              ? warnaStatus.withValues(alpha: 0.55)
              : (gelap
                  ? Colors.white.withValues(alpha: 0.09)
                  : Colors.white.withValues(alpha: 0.9)),
          width: dipilih ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: gelap ? 0.26 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(13),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        warnaStatus,
                        warnaStatus.withValues(alpha: 0.65)
                      ],
                    ),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    _inisial,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              baris.member.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: gelap
                                    ? Colors.white
                                    : const Color(0xFF1D1D1F),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _Pil(
                            teks: _labelStatus,
                            warna: warnaStatus,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${baris.member.npm}'
                        '${(baris.member.prodi ?? '').isEmpty ? '' : ' · ${baris.member.prodi}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.3,
                          color: gelap
                              ? const Color(0xFFA1A1A6)
                              : const Color(0xFF6E6E73),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: baris.progres.persen / 100,
                          minHeight: 6,
                          backgroundColor: warnaStatus.withValues(alpha: 0.14),
                          valueColor:
                              AlwaysStoppedAnimation<Color>(warnaStatus),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '$total/$target poin',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: warnaStatus,
                            ),
                          ),
                          if (baris.menunggu > 0) ...[
                            const SizedBox(width: 6),
                            Text(
                              '+${baris.menunggu} menunggu',
                              style: TextStyle(
                                fontSize: 9.5,
                                color: gelap
                                    ? const Color(0xFFA1A1A6)
                                    : const Color(0xFF6E6E73),
                              ),
                            ),
                          ],
                          const Spacer(),
                          if (diingatkan)
                            const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.mark_email_read_rounded,
                                  size: 12,
                                  color: Color(0xFF15803D),
                                ),
                                SizedBox(width: 3),
                                Text(
                                  'Diingatkan',
                                  style: TextStyle(
                                    fontSize: 9.3,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF15803D),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Column(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: dipilih ? warnaStatus : Colors.transparent,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: dipilih
                              ? warnaStatus
                              : (gelap
                                  ? Colors.white.withValues(alpha: 0.24)
                                  : Colors.black.withValues(alpha: 0.16)),
                          width: 1.4,
                        ),
                      ),
                      child: dipilih
                          ? const Icon(Icons.check_rounded,
                              size: 15, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(height: 6),
                    if (baris.bisaDiingatkan)
                      IconButton(
                        tooltip: 'Kirim pengingat ke ${baris.member.name}',
                        onPressed: onIngatkan,
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(
                          Icons.notifications_active_outlined,
                          size: 19,
                        ),
                        color: warnaStatus,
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

class _Pil extends StatelessWidget {
  final String teks;
  final Color warna;

  const _Pil({required this.teks, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 8.8,
          fontWeight: FontWeight.w800,
          color: warna,
        ),
      ),
    );
  }
}
