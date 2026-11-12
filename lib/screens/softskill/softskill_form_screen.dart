import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/softskill.dart';
import '../../services/auth_service.dart';
import '../../services/softskill_service.dart';
import '../../utils/chat_semester.dart';
import '../../utils/softskill_rules.dart';
import 'softskill_style.dart';
import 'softskill_widgets.dart';

/// Form pengajuan kegiatan softskill.
///
/// Poin TIDAK dikirim dari sini: setelah kegiatan dipilih, poin hanya
/// ditampilkan (terkunci) dan server mengambilnya sendiri dari master. Klien
/// yang dimodifikasi tidak bisa mengarang poin.
class SoftskillFormScreen extends StatefulWidget {
  final TransaksiSoftskill? perbaikan;

  const SoftskillFormScreen({super.key, this.perbaikan});

  @override
  State<SoftskillFormScreen> createState() => _SoftskillFormScreenState();
}

class _SoftskillFormScreenState extends State<SoftskillFormScreen> {
  final _catatan = TextEditingController();
  final _picker = ImagePicker();

  String _npm = '';
  String _nama = 'Mahasiswa';
  String _prodi = 'Umum';

  SoftskillKategori? _kategori;
  MasterKegiatan? _kegiatan;
  DateTime? _tanggal;
  int _semester = 1;
  String? _tahun;

  Uint8List? _buktiBytes;
  String? _buktiNama;
  String? _buktiUrlLama;

  bool _mengirim = false;
  String? _galat;

  /// Hanya mahasiswa aktif yang boleh membuka dan mengirim formulir ini.
  bool _bolehIsi = false;

  bool get _perbaikan => widget.perbaikan != null;

  @override
  void initState() {
    super.initState();

    final auth = context.read<AuthService>();
    _npm = (auth.currentNpm ?? '').trim();
    _nama = (auth.currentNama ?? 'Mahasiswa').trim();
    _prodi = (auth.currentProdi ?? 'Umum').trim();
    _bolehIsi = bolehMengisiSoftskill(
      role: auth.currentRole,
      prodi: auth.currentProdi,
      alumni: auth.currentIsAlumni,
    );

    final asal = widget.perbaikan;
    if (asal != null) {
      _kategori = asal.kategori;
      _tanggal = asal.tanggalKegiatan;
      _semester = asal.semester.clamp(1, _maksSemester);
      _tahun = asal.tahunAkademik;
      _catatan.text = asal.catatanMahasiswa ?? '';
      _buktiNama = asal.buktiNama;
      _buktiUrlLama = asal.buktiUrl;
    } else {
      _semester = _semesterAwal();
      _tahun = _tahunSekarang;
    }

    if (_bolehIsi) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _muatMaster());
    }
  }

  @override
  void dispose() {
    _catatan.dispose();
    super.dispose();
  }

  int get _maksSemester {
    final p = _prodi.toLowerCase();
    if (p.contains('kp') || p.contains('d3')) return 6;
    if (p.contains('s2')) return 4;
    return 8;
  }

  int _semesterAwal() {
    final angkatan = angkatanDariNim(_npm);
    if (angkatan == null) return 1;
    return semesterSaat(angkatan, DateTime.now()).clamp(1, _maksSemester);
  }

  String get _tahunSekarang {
    final sekarang = DateTime.now();
    final mulai =
        sekarang.month >= kBulanAwalGanjil ? sekarang.year : sekarang.year - 1;
    return '$mulai/${mulai + 1}';
  }

  List<String> get _tahunPilihan {
    final sekarang = DateTime.now();
    final dasar =
        sekarang.month >= kBulanAwalGanjil ? sekarang.year : sekarang.year - 1;
    final daftar = <String>[
      for (var i = dasar + 1; i >= dasar - 4; i--) '$i/${i + 1}',
    ];
    final tahunDipakai = (widget.perbaikan?.tahunAkademik ?? '').trim();
    if (tahunDipakai.isNotEmpty && !daftar.contains(tahunDipakai)) {
      daftar.insert(0, tahunDipakai);
    }
    return daftar;
  }

  Future<void> _muatMaster() async {
    final service = context.read<SoftskillService>();
    await service.muatMaster(prodi: _prodi, npm: _npm);
    if (!mounted) return;

    final asal = widget.perbaikan;
    if (asal != null && _kegiatan == null) {
      for (final k in service.master) {
        if (k.id == asal.kegiatanId) {
          setState(() => _kegiatan = k);
          break;
        }
      }
    }
    setState(() {});
  }

  void _pilihKategori(SoftskillKategori kategori) {
    if (_kategori == kategori) return;
    setState(() {
      _kategori = kategori;
      _kegiatan = null;
      _galat = null;
    });
  }

  void _pilihKegiatan(String? id) {
    if (id == null) return;
    final daftar = _daftarKegiatan;
    MasterKegiatan? ketemu;
    for (final k in daftar) {
      if (k.id == id) {
        ketemu = k;
        break;
      }
    }
    setState(() {
      _kegiatan = ketemu;
      _galat = null;
    });
  }

  List<MasterKegiatan> get _daftarKegiatan {
    if (_kategori == null) return const [];
    return context.read<SoftskillService>().kegiatanUntuk(
          kategori: _kategori!,
          prodi: _prodi,
        );
  }

  Future<void> _pilihTanggal() async {
    final sekarang = DateTime.now();
    final hasil = await showDatePicker(
      context: context,
      initialDate: _tanggal ?? sekarang,
      firstDate: DateTime(2000),
      lastDate: sekarang,
      helpText: 'Tanggal kegiatan',
      cancelText: 'Batal',
      confirmText: 'Pilih',
    );
    if (hasil != null && mounted) {
      setState(() => _tanggal = hasil);
    }
  }

  Future<void> _pilihDariKamera(ImageSource sumber) async {
    if (_mengirim) return;
    try {
      final berkas = await _picker.pickImage(
        source: sumber,
        imageQuality: 80,
        maxWidth: 1600,
      );
      if (berkas == null) return;
      final bytes = await berkas.readAsBytes();
      if (!mounted) return;
      _pasangBukti(bytes, berkas.name);
    } catch (e) {
      _pesan('Tidak bisa mengambil gambar: $e', galat: true);
    }
  }

  Future<void> _pilihBerkas() async {
    if (_mengirim) return;
    try {
      final berkas = await FilePicker.pickFile(
        dialogTitle: 'Pilih bukti kegiatan',
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (berkas == null) return;

      final panjang = await berkas.length();
      if (panjang != null && panjang > SoftskillService.batasBuktiBytes) {
        _pesan(
          '"${berkas.name}" berukuran ${ukuranBerkasRingkas(panjang)}. '
          'Batas bukti 4 MB.',
          galat: true,
        );
        return;
      }

      final bytes = await berkas.readAsBytes();
      if (!mounted) return;
      _pasangBukti(bytes, berkas.name);
    } catch (e) {
      _pesan('Tidak bisa membuka pemilih berkas: $e', galat: true);
    }
  }

  void _pasangBukti(Uint8List bytes, String nama) {
    if (bytes.length > SoftskillService.batasBuktiBytes) {
      _pesan(
        'Ukuran bukti ${ukuranBerkasRingkas(bytes.length)} melebihi batas '
        '4 MB.',
        galat: true,
      );
      return;
    }
    setState(() {
      _buktiBytes = bytes;
      _buktiNama = nama.trim().isEmpty ? 'bukti.jpg' : nama.trim();
      _galat = null;
    });
  }

  void _hapusBukti() {
    setState(() {
      _buktiBytes = null;
      if (_perbaikan) {
        // Yang dibatalkan hanya berkas BARU. Bukti lama kembali ditampilkan,
        // sebab server memang mempertahankannya saat revisi dikirim tanpa
        // berkas baru (`simpanBukti_` di gas/softskill/Code.gs).
        _buktiNama = widget.perbaikan!.buktiNama;
        _buktiUrlLama = widget.perbaikan!.buktiUrl;
      } else {
        _buktiNama = null;
        _buktiUrlLama = null;
      }
    });
  }

  bool _adalahGambar(String? nama) {
    final n = (nama ?? '').toLowerCase();
    return n.endsWith('.jpg') || n.endsWith('.jpeg') || n.endsWith('.png');
  }

  Future<void> _bukaBuktiLama() async {
    final teks = (_buktiUrlLama ?? '').trim();
    final uri = Uri.tryParse(teks);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      _pesan('Tautan bukti lama tidak tersedia.');
      return;
    }
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _pesan('Tautan bukti lama tidak dapat dibuka.', galat: true);
    }
  }

  String? _validasi() {
    if (_kategori == null) return 'Pilih kategori kegiatan.';
    if (_kegiatan == null) return 'Pilih kegiatan yang akan diajukan.';
    if (_tanggal == null) return 'Pilih tanggal kegiatan.';
    if (_tahun == null || _tahun!.trim().isEmpty) {
      return 'Pilih tahun akademik.';
    }
    final adaBukti = _buktiBytes != null ||
        (_buktiNama ?? '').trim().isNotEmpty ||
        (_buktiUrlLama ?? '').trim().isNotEmpty;
    if (_kegiatan!.wajibBukti && !adaBukti) {
      return 'Bukti kegiatan wajib dilampirkan.';
    }
    return null;
  }

  Future<void> _kirim() async {
    if (_mengirim) return;
    if (!_bolehIsi) {
      setState(() =>
          _galat = 'Pengisian poin softskill hanya untuk mahasiswa aktif.');
      return;
    }
    FocusScope.of(context).unfocus();

    final salah = _validasi();
    if (salah != null) {
      setState(() => _galat = salah);
      return;
    }

    setState(() {
      _mengirim = true;
      _galat = null;
    });

    final service = context.read<SoftskillService>();
    final kegiatan = _kegiatan!;

    final hasil = _perbaikan
        ? await service.revisi(
            asal: widget.perbaikan!,
            kegiatan: kegiatan,
            semester: _semester,
            tahunAkademik: _tahun!,
            tanggalKegiatan: _tanggal!,
            catatan: _catatan.text,
            buktiBytes: _buktiBytes,
            buktiNama: _buktiNama,
          )
        : await service.ajukan(
            npm: _npm,
            nama: _nama,
            prodi: _prodi,
            kegiatan: kegiatan,
            semester: _semester,
            tahunAkademik: _tahun!,
            tanggalKegiatan: _tanggal!,
            catatan: _catatan.text,
            buktiBytes: _buktiBytes,
            buktiNama: _buktiNama,
          );

    if (!mounted) return;

    if (hasil.berhasil) {
      Navigator.pop(context, true);
      return;
    }

    setState(() {
      _mengirim = false;
      _galat = hasil.pesan;
    });
  }

  void _pesan(String teks, {bool galat = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(teks),
        backgroundColor: galat ? Colors.red.shade700 : null,
        duration: Duration(seconds: galat ? 5 : 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_bolehIsi) {
      return Scaffold(
        appBar: AppBar(
          title: Text(
            _perbaikan ? 'Perbaiki Pengajuan' : 'Tambah Kegiatan',
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 17,
            ),
          ),
        ),
        body: const SoftskillKhususMahasiswa(),
      );
    }

    final service = context.watch<SoftskillService>();
    final scheme = Theme.of(context).colorScheme;
    final daftar = _daftarKegiatan;
    final kegiatanValid =
        _kegiatan != null && daftar.any((k) => k.id == _kegiatan!.id);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _perbaikan ? 'Perbaiki Pengajuan' : 'Tambah Kegiatan',
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17),
        ),
      ),
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            if (service.modeDemo) const SoftskillDemoBanner(),
            if ((_galat ?? '').isNotEmpty) _KotakGalat(pesan: _galat!),
            SoftskillCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _JudulBagian(
                    ikon: Icons.category_rounded,
                    judul: 'Kategori & Kegiatan',
                    keterangan: 'Poin terisi otomatis setelah kegiatan dipilih',
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 7,
                    runSpacing: 7,
                    children: [
                      for (final kategori in SoftskillKategori.values)
                        ChoiceChip(
                          selected: _kategori == kategori,
                          onSelected: (_) => _pilihKategori(kategori),
                          showCheckmark: false,
                          avatar: Icon(
                            kategori.ikon,
                            size: 16,
                            color: _kategori == kategori
                                ? Colors.white
                                : kategori.warna,
                          ),
                          label: Text(
                            kategori.labelPendek,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _kategori == kategori
                                  ? Colors.white
                                  : scheme.onSurface,
                            ),
                          ),
                          selectedColor: kategori.warna,
                          backgroundColor: scheme.surfaceContainerHighest
                              .withValues(alpha: 0.4),
                          side: BorderSide(
                            color: _kategori == kategori
                                ? Colors.transparent
                                : scheme.outlineVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (_kategori == null)
                    const _Petunjuk(
                      teks: 'Pilih kategori terlebih dahulu untuk melihat '
                          'daftar kegiatan.',
                    )
                  else if (service.memuat && daftar.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 10),
                      child: Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                    )
                  else if (daftar.isEmpty)
                    const _Petunjuk(
                      teks: 'Belum ada kegiatan aktif untuk kategori ini. '
                          'Hubungi admin bila daftar seharusnya sudah ada.',
                      warna: Color(0xFFB45309),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest
                            .withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: kegiatanValid ? _kegiatan!.id : null,
                          isExpanded: true,
                          hint: Text(
                            'Pilih kegiatan',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                          icon: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                          items: [
                            for (final k in daftar)
                              DropdownMenuItem<String>(
                                value: k.id,
                                child: Text(
                                  '${k.nama} · ${k.poin} poin',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: scheme.onSurface,
                                  ),
                                ),
                              ),
                          ],
                          onChanged: _mengirim ? null : _pilihKegiatan,
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  _PoinOtomatis(kegiatan: _kegiatan),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftskillCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _JudulBagian(
                    ikon: Icons.event_rounded,
                    judul: 'Waktu & Semester',
                  ),
                  const SizedBox(height: 12),
                  _TanggalTile(
                    tanggal: _tanggal,
                    onTap: _mengirim ? null : _pilihTanggal,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _DropdownKotak<int>(
                          label: 'Semester',
                          nilai: _semester,
                          item: [
                            for (var i = 1; i <= _maksSemester; i++) i,
                          ],
                          teks: (i) => 'Semester $i',
                          onPilih: _mengirim
                              ? null
                              : (nilai) {
                                  if (nilai == null) return;
                                  setState(() => _semester = nilai);
                                },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _DropdownKotak<String>(
                          label: 'Tahun akademik',
                          nilai: _tahun,
                          item: _tahunPilihan,
                          teks: (t) => t,
                          onPilih: _mengirim
                              ? null
                              : (nilai) {
                                  if (nilai == null) return;
                                  setState(() => _tahun = nilai);
                                },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftskillCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _JudulBagian(
                    ikon: Icons.attach_file_rounded,
                    judul: _kegiatan?.wajibBukti == true
                        ? 'Bukti Kegiatan'
                        : 'Bukti Kegiatan (opsional)',
                    keterangan: _kegiatan?.wajibBukti == true
                        ? 'Wajib untuk kegiatan ini · maksimal 4 MB'
                        : 'Maksimal 4 MB',
                    wajib: _kegiatan?.wajibBukti == true,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _TombolBerkas(
                        ikon: Icons.photo_camera_rounded,
                        label: 'Kamera',
                        onTap: _mengirim
                            ? null
                            : () => _pilihDariKamera(ImageSource.camera),
                      ),
                      _TombolBerkas(
                        ikon: Icons.photo_library_rounded,
                        label: 'Galeri',
                        onTap: _mengirim
                            ? null
                            : () => _pilihDariKamera(ImageSource.gallery),
                      ),
                      _TombolBerkas(
                        ikon: Icons.picture_as_pdf_rounded,
                        label: 'PDF / Berkas',
                        onTap: _mengirim ? null : _pilihBerkas,
                      ),
                    ],
                  ),
                  if (_buktiBytes != null) ...[
                    const SizedBox(height: 12),
                    if (_adalahGambar(_buktiNama))
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _buktiBytes!,
                          height: 150,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => const SizedBox(),
                        ),
                      ),
                    if (_adalahGambar(_buktiNama)) const SizedBox(height: 8),
                    SoftskillBerkasTile(
                      nama: _buktiNama ?? 'Bukti kegiatan',
                      keterangan: ukuranBerkasRingkas(_buktiBytes!.length),
                      gambar: _adalahGambar(_buktiNama),
                      onHapus: _mengirim ? null : _hapusBukti,
                    ),
                  ] else if ((_buktiNama ?? '').isNotEmpty ||
                      (_buktiUrlLama ?? '').isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SoftskillBerkasTile(
                      nama: (_buktiNama ?? '').isNotEmpty
                          ? _buktiNama!
                          : 'Bukti sebelumnya',
                      keterangan: 'Lampiran tersimpan sebelumnya',
                      gambar: _adalahGambar(_buktiNama),
                      onBuka: (_buktiUrlLama ?? '').isNotEmpty
                          ? _bukaBuktiLama
                          : null,
                      // Tanpa tombol hapus: revisi tanpa berkas baru selalu
                      // mempertahankan bukti lama di server, jadi tombol itu
                      // hanya akan menghilangkan tampilannya, bukan berkasnya.
                      // Ganti dengan berkas baru bila memang ingin diganti.
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            SoftskillCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _JudulBagian(
                    ikon: Icons.notes_rounded,
                    judul: 'Catatan (opsional)',
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _catatan,
                    enabled: !_mengirim,
                    maxLines: 3,
                    maxLength: 500,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Contoh: sertifikat atas nama saya, kegiatan '
                          'diadakan oleh HIMA.',
                      hintStyle: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.all(12),
                    ),
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: _BilahKirim(
        mengirim: _mengirim,
        perbaikan: _perbaikan,
        onKirim: _kirim,
      ),
    );
  }
}

class _JudulBagian extends StatelessWidget {
  final IconData ikon;
  final String judul;
  final String? keterangan;
  final bool wajib;

  const _JudulBagian({
    required this.ikon,
    required this.judul,
    this.keterangan,
    this.wajib = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: softskillBiru.withValues(alpha: 0.09),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(ikon, size: 17, color: softskillBiru),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      judul,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (wajib)
                    const Text(
                      ' *',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFB91C1C),
                      ),
                    ),
                ],
              ),
              if (keterangan != null)
                Text(
                  keterangan!,
                  style: TextStyle(
                    fontSize: 10.3,
                    height: 1.35,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PoinOtomatis extends StatelessWidget {
  final MasterKegiatan? kegiatan;

  const _PoinOtomatis({required this.kegiatan});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ada = kegiatan != null;
    final warna = ada ? softskillBiru : scheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: ada
            ? softskillBiru.withValues(alpha: 0.06)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: ada
              ? softskillBiru.withValues(alpha: 0.20)
              : scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      child: Row(
        children: [
          Icon(
            ada ? Icons.lock_rounded : Icons.stars_rounded,
            size: 19,
            color: warna,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Poin (otomatis)',
                  style: TextStyle(
                    fontSize: 10.2,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  ada
                      ? 'Diisi dari master kegiatan · tidak dapat diubah'
                      : 'Pilih kegiatan untuk mengisi poin',
                  style: TextStyle(
                    fontSize: 9.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            ada ? '${kegiatan!.poin} poin' : '—',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w900,
              color: warna,
            ),
          ),
        ],
      ),
    );
  }
}

class _DropdownKotak<T> extends StatelessWidget {
  final String label;
  final T? nilai;
  final List<T> item;
  final String Function(T) teks;
  final ValueChanged<T?>? onPilih;

  const _DropdownKotak({
    required this.label,
    required this.nilai,
    required this.item,
    required this.teks,
    required this.onPilih,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      height: 56,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: item.contains(nilai) ? nilai : null,
          isExpanded: true,
          hint: Text(
            label,
            style: TextStyle(
              fontSize: 11.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 20,
            color: scheme.onSurfaceVariant,
          ),
          items: [
            for (final i in item)
              DropdownMenuItem<T>(
                value: i,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 8.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      teks(i),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          onChanged: onPilih,
        ),
      ),
    );
  }
}

class _TanggalTile extends StatelessWidget {
  final DateTime? tanggal;
  final VoidCallback? onTap;

  const _TanggalTile({required this.tanggal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.28),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.7),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: softskillBiru.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.calendar_today_rounded,
                  size: 17,
                  color: softskillBiru,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tanggal kegiatan',
                      style: TextStyle(
                        fontSize: 9.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      tanggal == null
                          ? 'Pilih tanggal'
                          : tanggalRingkas(tanggal),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            tanggal == null ? FontWeight.w400 : FontWeight.w600,
                        color: tanggal == null
                            ? scheme.onSurfaceVariant
                            : scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bar bawah formulir: tombol kirim tetap terlihat tanpa perlu menggulir.
class _BilahKirim extends StatelessWidget {
  final bool mengirim;
  final bool perbaikan;
  final VoidCallback onKirim;

  const _BilahKirim({
    required this.mengirim,
    required this.perbaikan,
    required this.onKirim,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: mengirim ? null : onKirim,
                style: FilledButton.styleFrom(
                  backgroundColor: softskillBiru,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: softskillBiru.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: mengirim
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Mengirim…'),
                        ],
                      )
                    : Text(
                        perbaikan ? 'KIRIM PERBAIKAN' : 'KIRIM PENGAJUAN',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.4,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Dengan mengirim, Anda menyatakan data dan bukti yang '
              'dilampirkan benar.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 9.4,
                height: 1.35,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TombolBerkas extends StatelessWidget {
  final IconData ikon;
  final String label;
  final VoidCallback? onTap;

  const _TombolBerkas({
    required this.ikon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: softskillBiru,
        backgroundColor: softskillBiru.withValues(alpha: 0.04),
        side: BorderSide(color: softskillBiru.withValues(alpha: 0.25)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(11),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        minimumSize: const Size(0, 38),
      ),
      icon: Icon(ikon, size: 17),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 10.8,
          fontWeight: FontWeight.w700,
          color: onTap == null ? scheme.onSurfaceVariant : softskillBiru,
        ),
      ),
    );
  }
}

class _Petunjuk extends StatelessWidget {
  final String teks;
  final Color? warna;

  const _Petunjuk({required this.teks, this.warna});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final w = warna ?? scheme.onSurfaceVariant;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: w.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: w.withValues(alpha: 0.16)),
      ),
      child: Text(
        teks,
        style: TextStyle(fontSize: 10.7, height: 1.4, color: w),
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
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 18, color: Color(0xFFB91C1C)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              pesan,
              style: const TextStyle(
                fontSize: 11,
                height: 1.4,
                color: Color(0xFF991B1B),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
