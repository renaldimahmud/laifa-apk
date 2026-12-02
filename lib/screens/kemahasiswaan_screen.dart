import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';
import 'admin/admin_softskill_verifikasi.dart';

/// Menu Kemahasiswaan dengan gaya dokumentasi Apple: kanvas putih bersih,
/// tipografi besar dan rapat, garis rambut tipis sebagai pemisah, tautan biru,
/// tanpa kartu mengapung maupun gradien.
///
/// Fungsi lama tidak berubah: daftar dokumen tetap dibaca dari
/// `kemahasiswaan_docs`, dosen tetap bisa menambah berkas, dan pintu masuk
/// verifikasi softskill tetap ada di atas daftar.
class KemahasiswaanScreen extends StatefulWidget {
  const KemahasiswaanScreen({super.key});

  @override
  State<KemahasiswaanScreen> createState() => _KemahasiswaanScreenState();
}

class _KemahasiswaanScreenState extends State<KemahasiswaanScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _docs = [];
  String _selectedCategory = 'Semua';
  String _query = '';

  final TextEditingController _searchController = TextEditingController();

  static const List<String> _categories = [
    'Semua',
    'AD/ART',
    'Pedoman',
    'Dokumentasi',
  ];

  @override
  void initState() {
    super.initState();
    _fetchDocs();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchDocs() async {
    setState(() => _isLoading = true);
    try {
      final res = await Supabase.instance.client
          .from('kemahasiswaan_docs')
          .select()
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() {
        _docs = List<Map<String, dynamic>>.from(res);
      });
    } catch (e) {
      debugPrint('Error fetch kemahasiswaan: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openFile(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka dokumen ini.')),
      );
    }
  }

  List<Map<String, dynamic>> get _filteredDocs {
    final kata = _query.trim().toLowerCase();
    return _docs.where((d) {
      if (_selectedCategory != 'Semua' &&
          (d['kategori'] ?? '') != _selectedCategory) {
        return false;
      }
      if (kata.isEmpty) return true;
      final isi = '${d['judul'] ?? ''} ${d['deskripsi'] ?? ''} '
              '${d['uploaded_by_nama'] ?? ''}'
          .toLowerCase();
      return isi.contains(kata);
    }).toList(growable: false);
  }

  String get _tanggalDiperbarui {
    DateTime? terbaru;
    for (final d in _docs) {
      final t = DateTime.tryParse('${d['created_at'] ?? ''}')?.toLocal();
      if (t != null && (terbaru == null || t.isAfter(terbaru))) terbaru = t;
    }
    if (terbaru == null) return '';
    return _tanggalDokumen(terbaru.toIso8601String());
  }

  void _showAddDocDialog(BuildContext dialogCtx, AuthService auth) {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    var category = 'AD/ART';
    var isSubmitting = false;

    showModalBottomSheet(
      context: dialogCtx,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final g = _Gaya.dari(ctx);
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(ctx).viewInsets.bottom,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: g.permukaan,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(20),
                  ),
                  border: Border(
                    top: BorderSide(color: g.garis, width: 0.7),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 5,
                            decoration: BoxDecoration(
                              color: g.garis,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Unggah Dokumen',
                          style: TextStyle(
                            fontSize: 26,
                            height: 1.1,
                            letterSpacing: -0.7,
                            fontWeight: FontWeight.w800,
                            color: g.teks,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Tambahkan AD/ART, pedoman, atau dokumentasi '
                          'kampus untuk seluruh civitas.',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.45,
                            color: g.teksSekunder,
                          ),
                        ),
                        const SizedBox(height: 22),
                        _Label(teks: 'Judul dokumen', g: g),
                        _KolomTeks(
                          controller: titleCtrl,
                          hint: 'Misal: AD/ART BEM 2026',
                          g: g,
                        ),
                        const SizedBox(height: 16),
                        _Label(teks: 'Kategori', g: g),
                        _PemilihKategori(
                          pilihan: category,
                          kategori: const ['AD/ART', 'Pedoman', 'Dokumentasi'],
                          onPilih: (v) => setModalState(() => category = v),
                          g: g,
                          padat: true,
                        ),
                        const SizedBox(height: 16),
                        _Label(teks: 'Tautan berkas', g: g),
                        _KolomTeks(
                          controller: urlCtrl,
                          hint: 'https://drive.google.com/...',
                          keyboardType: TextInputType.url,
                          g: g,
                        ),
                        const SizedBox(height: 16),
                        _Label(teks: 'Deskripsi singkat', g: g),
                        _KolomTeks(
                          controller: descCtrl,
                          hint: 'Opsional',
                          maxLines: 2,
                          g: g,
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: FilledButton(
                            onPressed: isSubmitting
                                ? null
                                : () async {
                                    if (titleCtrl.text.trim().isEmpty ||
                                        urlCtrl.text.trim().isEmpty) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Judul dan tautan berkas '
                                            'wajib diisi.',
                                          ),
                                        ),
                                      );
                                      return;
                                    }
                                    setModalState(() => isSubmitting = true);
                                    try {
                                      await Supabase.instance.client
                                          .from('kemahasiswaan_docs')
                                          .insert({
                                        'judul': titleCtrl.text.trim(),
                                        'kategori': category,
                                        'deskripsi': descCtrl.text.trim(),
                                        'file_url': urlCtrl.text.trim(),
                                        'uploaded_by_npm':
                                            auth.currentNpm ?? '',
                                        'uploaded_by_nama':
                                            auth.currentNama ?? 'Dosen',
                                      });
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      _fetchDocs();
                                    } catch (e) {
                                      setModalState(
                                        () => isSubmitting = false,
                                      );
                                      if (ctx.mounted) {
                                        ScaffoldMessenger.of(ctx).showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              'Gagal menyimpan: $e',
                                            ),
                                          ),
                                        );
                                      }
                                    }
                                  },
                            style: FilledButton.styleFrom(
                              backgroundColor: g.aksen,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor:
                                  g.aksen.withValues(alpha: 0.45),
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            child: isSubmitting
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text(
                                    'Simpan & Publikasikan',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Center(
                          child: TextButton(
                            onPressed:
                                isSubmitting ? null : () => Navigator.pop(ctx),
                            child: Text(
                              'Batal',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: g.tautan,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Mengelompokkan dokumen per kategori, mempertahankan urutan kategori
  /// seperti di tab. Dipakai agar daftar "Semua" tampil seperti halaman
  /// dokumentasi dengan judul bagian dan garis pemisah.
  List<MapEntry<String, List<Map<String, dynamic>>>> _grupDokumen(
    List<Map<String, dynamic>> docs,
  ) {
    final urutan = _selectedCategory == 'Semua'
        ? _categories.where((k) => k != 'Semua').toList()
        : [_selectedCategory];
    final hasil = <MapEntry<String, List<Map<String, dynamic>>>>[];
    for (final kategori in urutan) {
      final isi = docs
          .where((d) => (d['kategori'] ?? 'AD/ART') == kategori)
          .toList(growable: false);
      if (isi.isNotEmpty) hasil.add(MapEntry(kategori, isi));
    }
    // Kategori di luar daftar resmi tetap ditampilkan agar dokumen lama tidak
    // hilang dari layar.
    final dikenal = urutan.toSet();
    final lain = docs
        .where((d) => !dikenal.contains(d['kategori'] ?? 'AD/ART'))
        .toList(growable: false);
    if (lain.isNotEmpty) hasil.add(MapEntry('Lainnya', lain));
    return hasil;
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthService>(context);
    final isDosen = (auth.currentRole?.toLowerCase() == 'dosen') ||
        (auth.currentNpm != null &&
            (auth.currentNpm!.trim().length == 4 ||
                auth.currentNpm!.trim().length >= 10));
    final role = (auth.currentRole ?? '').toLowerCase();
    final bisaVerifikasiSoftskill = isDosen ||
        role.contains('admin') ||
        ((auth.currentNpm ?? '').trim().toLowerCase() == 'admin');

    final docs = _filteredDocs;
    final g = _Gaya.dari(context);
    final grup = _grupDokumen(docs);
    final diperbarui = _tanggalDiperbarui;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: g.gelap ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: g.latar,
        body: SafeArea(
          bottom: false,
          child: RefreshIndicator(
            onRefresh: _fetchDocs,
            color: g.aksen,
            backgroundColor: g.permukaan,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _BilahAtas(
                        isDosen: isDosen,
                        g: g,
                        onKembali: () => Navigator.maybePop(context),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Kemahasiswaan',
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
                              'AD/ART, pedoman, dan dokumentasi kampus '
                              'dalam satu tempat.',
                              style: TextStyle(
                                fontSize: 15.5,
                                height: 1.5,
                                color: g.teksSekunder,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              [
                                '${_docs.length} dokumen',
                                if (diperbarui.isNotEmpty)
                                  'Diperbarui $diperbarui',
                              ].join(' · '),
                              style: TextStyle(
                                fontSize: 12,
                                color: g.teksSekunder,
                              ),
                            ),
                            if (bisaVerifikasiSoftskill) ...[
                              const SizedBox(height: 22),
                              _CatatanSoftskill(
                                g: g,
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) =>
                                          const AdminSoftskillVerifikasiScreen(),
                                    ),
                                  );
                                },
                              ),
                            ],
                            const SizedBox(height: 22),
                            _KolomCari(
                              controller: _searchController,
                              onChanged: (v) => setState(() => _query = v),
                              onClear: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                              g: g,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      _PemilihKategori(
                        pilihan: _selectedCategory,
                        kategori: _categories,
                        onPilih: (v) => setState(() => _selectedCategory = v),
                        g: g,
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Text(
                              'Dokumen',
                              style: TextStyle(
                                fontSize: 21,
                                letterSpacing: -0.4,
                                fontWeight: FontWeight.w700,
                                color: g.teks,
                              ),
                            ),
                            const Spacer(),
                            if (isDosen)
                              _TautanUnggah(
                                g: g,
                                onTap: () => _showAddDocDialog(context, auth),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isLoading)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Memuat(g: g),
                  )
                else if (docs.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Kosong(
                      g: g,
                      kategori: _selectedCategory,
                      adaPencarian: _query.trim().isNotEmpty,
                    ),
                  )
                else
                  SliverList(
                    delegate: SliverChildListDelegate([
                      for (final entry in grup) ...[
                        _JudulSeksi(
                          judul: entry.key,
                          jumlah: entry.value.length,
                          g: g,
                        ),
                        for (final doc in entry.value)
                          _BarisDokumen(
                            doc: doc,
                            g: g,
                            onTap: () {
                              final url =
                                  (doc['file_url'] ?? '').toString().trim();
                              if (url.isNotEmpty) _openFile(url);
                            },
                          ),
                        const SizedBox(height: 8),
                      ],
                      const SizedBox(height: 28),
                    ]),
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
// Gaya warna — satu sumber untuk mode terang dan gelap.
// =============================================================================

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

Color _warnaKategori(String kategori) {
  switch (kategori.toLowerCase()) {
    case 'ad/art':
      return const Color(0xFF0071E3);
    case 'pedoman':
      return const Color(0xFF248A3D);
    case 'dokumentasi':
      return const Color(0xFFB25000);
    default:
      return const Color(0xFF6E6E73);
  }
}

String _tanggalDokumen(dynamic nilai) {
  final teks = (nilai ?? '').toString().trim();
  if (teks.isEmpty) return '';
  final tanggal = DateTime.tryParse(teks)?.toLocal();
  if (tanggal == null) return '';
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
// Komponen kecil
// =============================================================================

/// Bilah atas ramping ala dokumentasi Apple: panah kembali biru, remah
/// roti, dan penanda peran tanpa pil atau bayangan.
class _BilahAtas extends StatelessWidget {
  final bool isDosen;
  final _Gaya g;
  final VoidCallback onKembali;

  const _BilahAtas({
    required this.isDosen,
    required this.g,
    required this.onKembali,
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
                    text: 'Perpustakaan',
                    style: TextStyle(color: g.teksSekunder),
                  ),
                  TextSpan(
                    text: '  ›  ',
                    style: TextStyle(color: g.garis),
                  ),
                  TextSpan(
                    text: 'Kemahasiswaan',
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
          const SizedBox(width: 10),
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: isDosen ? g.tautan : const Color(0xFF34C759),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            isDosen ? 'Dosen' : 'Mahasiswa',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: g.teksSekunder,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// Catatan samping (aside) ala dokumentasi Apple, menggantikan kartu gradien.
class _CatatanSoftskill extends StatelessWidget {
  final _Gaya g;
  final VoidCallback onTap;

  const _CatatanSoftskill({required this.g, required this.onTap});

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
                    Icons.verified_user_outlined,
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
                        'VERIFIKASI',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: g.tautan,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Verifikasi Softskill',
                        style: TextStyle(
                          fontSize: 15,
                          letterSpacing: -0.2,
                          fontWeight: FontWeight.w600,
                          color: g.teks,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Tinjau pengajuan poin softskill mahasiswa.',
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
                hintText: 'Cari dokumen',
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

/// Tab kategori bergaya dokumentasi: teks, garis bawah biru pada pilihan,
/// dan satu garis rambut tipis yang membentang penuh.
class _PemilihKategori extends StatelessWidget {
  final String pilihan;
  final List<String> kategori;
  final ValueChanged<String> onPilih;
  final _Gaya g;
  final bool padat;

  const _PemilihKategori({
    required this.pilihan,
    required this.kategori,
    required this.onPilih,
    required this.g,
    this.padat = false,
  });

  @override
  Widget build(BuildContext context) {
    if (padat) return _pil(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final k in kategori)
            _TabIkon(
              label: k,
              aktif: k == pilihan,
              g: g,
              onTap: () => onPilih(k),
            ),
        ],
      ),
    );
  }

  Widget _pil(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final k in kategori)
          GestureDetector(
            onTap: () => onPilih(k),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: k == pilihan ? g.teks : Colors.transparent,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: k == pilihan ? g.teks : g.garis,
                  width: 0.8,
                ),
              ),
              child: Text(
                k,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: k == pilihan ? g.latar : g.teksSekunder,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Tampilan ikon untuk satu tab kategori, meniru ikon aplikasi Apple:
/// persegi membulat bergradien, glif putih, label di bawah, dan titik kecil
/// di bawah label saat tab aktif (seperti Dock di aplikasi ini).
class _PenampilanKategori {
  final Color awal;
  final Color akhir;
  final IconData ikon;

  const _PenampilanKategori(this.awal, this.akhir, this.ikon);

  static _PenampilanKategori dari(String kategori) {
    switch (kategori) {
      case 'AD/ART':
        return const _PenampilanKategori(
          Color(0xFF3B9CFF),
          Color(0xFF0A5BD3),
          Icons.article_rounded,
        );
      case 'Pedoman':
        return const _PenampilanKategori(
          Color(0xFF4CD964),
          Color(0xFF1E8E3E),
          Icons.menu_book_rounded,
        );
      case 'Dokumentasi':
        return const _PenampilanKategori(
          Color(0xFFFFB340),
          Color(0xFFFF7A00),
          Icons.photo_library_rounded,
        );
      default:
        return const _PenampilanKategori(
          Color(0xFF9A9AA1),
          Color(0xFF48484A),
          Icons.grid_view_rounded,
        );
    }
  }
}

class _TabIkon extends StatelessWidget {
  final String label;
  final bool aktif;
  final _Gaya g;
  final VoidCallback onTap;

  const _TabIkon({
    required this.label,
    required this.aktif,
    required this.g,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final tampilan = _PenampilanKategori.dari(label);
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
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [tampilan.awal, tampilan.akhir],
                  ),
                  borderRadius: BorderRadius.circular(15),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.18),
                    width: 0.8,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: tampilan.akhir.withValues(
                        alpha: aktif ? 0.38 : 0.16,
                      ),
                      blurRadius: aktif ? 16 : 8,
                      offset: Offset(0, aktif ? 6 : 3),
                    ),
                  ],
                ),
                child: Icon(
                  tampilan.ikon,
                  size: 26,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                letterSpacing: -0.1,
                fontWeight: aktif ? FontWeight.w700 : FontWeight.w500,
                color: aktif ? g.teks : g.teksSekunder,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: aktif ? tampilan.akhir : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TautanUnggah extends StatelessWidget {
  final _Gaya g;
  final VoidCallback onTap;

  const _TautanUnggah({required this.g, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add_rounded, size: 17, color: g.tautan),
            const SizedBox(width: 4),
            Text(
              'Unggah',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: g.tautan,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _JudulSeksi extends StatelessWidget {
  final String judul;
  final int jumlah;
  final _Gaya g;

  const _JudulSeksi({
    required this.judul,
    required this.jumlah,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
      padding: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
      ),
      child: Row(
        children: [
          Text(
            judul,
            style: TextStyle(
              fontSize: 15,
              letterSpacing: -0.2,
              fontWeight: FontWeight.w700,
              color: g.teks,
            ),
          ),
          const Spacer(),
          Text(
            '$jumlah',
            style: TextStyle(
              fontSize: 12,
              color: g.teksSekunder,
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu dokumen sebagai baris datar dengan garis rambut, bukan kartu.
class _BarisDokumen extends StatelessWidget {
  final Map<String, dynamic> doc;
  final _Gaya g;
  final VoidCallback onTap;

  const _BarisDokumen({
    required this.doc,
    required this.g,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final judul = (doc['judul'] ?? 'Dokumen tanpa judul').toString();
    final kategori = (doc['kategori'] ?? 'AD/ART').toString();
    final uploader = (doc['uploaded_by_nama'] ?? 'Dosen').toString().trim();
    final deskripsi = (doc['deskripsi'] ?? '').toString().trim();
    final tanggal = _tanggalDokumen(doc['created_at']);
    final warna = _warnaKategori(kategori);

    final meta = <String>[
      if (uploader.isNotEmpty) uploader,
      if (tanggal.isNotEmpty) tanggal,
    ].join(' · ');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            border:
                Border(bottom: BorderSide(color: g.garisLembut, width: 0.7)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: warna.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  Icons.picture_as_pdf_outlined,
                  color: warna,
                  size: 18,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      judul,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.35,
                        letterSpacing: -0.2,
                        fontWeight: FontWeight.w600,
                        color: g.tautan,
                      ),
                    ),
                    if (deskripsi.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        deskripsi,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.4,
                          color: g.teksSekunder,
                        ),
                      ),
                    ],
                    if (meta.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(
                        meta,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: g.teksSekunder,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 7),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: g.teksSekunder,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Memuat extends StatelessWidget {
  final _Gaya g;

  const _Memuat({required this.g});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              'Memuat dokumen…',
              style: TextStyle(fontSize: 13, color: g.teksSekunder),
            ),
          ],
        ),
      ),
    );
  }
}

class _Kosong extends StatelessWidget {
  final _Gaya g;
  final String kategori;
  final bool adaPencarian;

  const _Kosong({
    required this.g,
    required this.kategori,
    required this.adaPencarian,
  });

  @override
  Widget build(BuildContext context) {
    final keterangan = adaPencarian
        ? 'Coba kata kunci lain atau ubah kategori.'
        : kategori == 'Semua'
            ? 'Dokumen kemahasiswaan akan muncul di sini.'
            : 'Belum ada dokumen untuk kategori $kategori.';

    return Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(32, 20, 32, 80),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              adaPencarian
                  ? Icons.search_off_rounded
                  : Icons.description_outlined,
              size: 38,
              color: g.garis,
            ),
            const SizedBox(height: 16),
            Text(
              adaPencarian ? 'Dokumen tidak ditemukan' : 'Belum ada dokumen',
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
              keterangan,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.5,
                color: g.teksSekunder,
              ),
            ),
          ],
        ),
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
      padding: const EdgeInsets.only(left: 1, bottom: 7),
      child: Text(
        teks.toUpperCase(),
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: g.teksSekunder,
        ),
      ),
    );
  }
}

class _KolomTeks extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final _Gaya g;

  const _KolomTeks({
    required this.controller,
    required this.hint,
    required this.g,
    this.maxLines = 1,
    this.keyboardType,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      style: TextStyle(fontSize: 14, color: g.teks),
      cursorColor: g.aksen,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 14, color: g.teksSekunder),
        filled: true,
        fillColor: g.latar,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 13,
          vertical: 13,
        ),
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
      ),
    );
  }
}
