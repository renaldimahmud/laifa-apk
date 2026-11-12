import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/auth_service.dart';
import 'admin/admin_softskill_verifikasi.dart';

/// Menu Kemahasiswaan dengan tampilan ala iOS: latar abu terang, kartu
/// mengapung, judul besar, pencarian, dan segmented control.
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
                    top: Radius.circular(28),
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
                            width: 38,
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
                            fontSize: 22,
                            letterSpacing: -0.4,
                            fontWeight: FontWeight.w800,
                            color: g.teks,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          'Tambahkan AD/ART, pedoman, atau dokumentasi '
                          'kampus untuk seluruh civitas.',
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: g.teksSekunder,
                          ),
                        ),
                        const SizedBox(height: 20),
                        _Label(teks: 'Judul dokumen', g: g),
                        _KolomTeks(
                          controller: titleCtrl,
                          hint: 'Misal: AD/ART BEM 2026',
                          g: g,
                        ),
                        const SizedBox(height: 14),
                        _Label(teks: 'Kategori', g: g),
                        _PemilihKategori(
                          pilihan: category,
                          kategori: const ['AD/ART', 'Pedoman', 'Dokumentasi'],
                          onPilih: (v) => setModalState(() => category = v),
                          g: g,
                          padat: true,
                        ),
                        const SizedBox(height: 14),
                        _Label(teks: 'Tautan berkas', g: g),
                        _KolomTeks(
                          controller: urlCtrl,
                          hint: 'https://drive.google.com/...',
                          keyboardType: TextInputType.url,
                          g: g,
                        ),
                        const SizedBox(height: 14),
                        _Label(teks: 'Deskripsi singkat', g: g),
                        _KolomTeks(
                          controller: descCtrl,
                          hint: 'Opsional',
                          maxLines: 2,
                          g: g,
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          width: double.infinity,
                          height: 50,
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
                                  g.aksen.withValues(alpha: 0.5),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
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
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Center(
                          child: TextButton(
                            onPressed:
                                isSubmitting ? null : () => Navigator.pop(ctx),
                            child: Text(
                              'Batal',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: g.teksSekunder,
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

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: g.gelap ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: g.latar,
        floatingActionButton: isDosen
            ? _TombolTambah(
                onTap: () => _showAddDocDialog(context, auth),
                g: g,
              )
            : null,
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
                            _PilPeran(isDosen: isDosen, g: g),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Kemahasiswaan',
                          style: TextStyle(
                            fontSize: 32,
                            height: 1.05,
                            letterSpacing: -0.9,
                            fontWeight: FontWeight.w800,
                            color: g.teks,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          'AD/ART, pedoman, dan dokumentasi kampus dalam '
                          'satu tempat.',
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: g.teksSekunder,
                          ),
                        ),
                        const SizedBox(height: 20),
                        if (bisaVerifikasiSoftskill) ...[
                          _KartuSoftskill(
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
                          const SizedBox(height: 20),
                        ],
                        _KolomCari(
                          controller: _searchController,
                          onChanged: (v) => setState(() => _query = v),
                          onClear: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          g: g,
                        ),
                        const SizedBox(height: 12),
                        _PemilihKategori(
                          pilihan: _selectedCategory,
                          kategori: _categories,
                          onPilih: (v) => setState(() => _selectedCategory = v),
                          g: g,
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Text(
                              'Dokumen',
                              style: TextStyle(
                                fontSize: 20,
                                letterSpacing: -0.3,
                                fontWeight: FontWeight.w700,
                                color: g.teks,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${docs.length} berkas',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: g.teksSekunder,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
                    ),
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
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 110),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (context, index) {
                          final doc = docs[index];
                          return Padding(
                            padding: EdgeInsets.only(
                              bottom: index == docs.length - 1 ? 0 : 10,
                            ),
                            child: _KartuDokumen(
                              doc: doc,
                              g: g,
                              onTap: () {
                                final url =
                                    (doc['file_url'] ?? '').toString().trim();
                                if (url.isNotEmpty) _openFile(url);
                              },
                            ),
                          );
                        },
                        childCount: docs.length,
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

Color _warnaKategori(String kategori) {
  switch (kategori.toLowerCase()) {
    case 'ad/art':
      return const Color(0xFF0071E3);
    case 'pedoman':
      return const Color(0xFF34C759);
    case 'dokumentasi':
      return const Color(0xFFFF9500);
    default:
      return const Color(0xFF8E8E93);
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

class _PilPeran extends StatelessWidget {
  final bool isDosen;
  final _Gaya g;

  const _PilPeran({required this.isDosen, required this.g});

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
            decoration: BoxDecoration(
              color: isDosen ? g.aksen : const Color(0xFF34C759),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Text(
            isDosen ? 'Dosen' : 'Mahasiswa',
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

class _KartuSoftskill extends StatelessWidget {
  final _Gaya g;
  final VoidCallback onTap;

  const _KartuSoftskill({required this.g, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A84FF).withValues(alpha: 0.28),
            blurRadius: 26,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Ink(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF0A84FF), Color(0xFF5E5CE6)],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.verified_user_rounded,
                      color: Colors.white,
                      size: 25,
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Verifikasi Softskill',
                          style: TextStyle(
                            fontSize: 15.5,
                            letterSpacing: -0.2,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Tinjau pengajuan poin softskill mahasiswa',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.35,
                            color: Color(0xCCFFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
                hintText: 'Cari dokumen',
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
    return Container(
      height: padat ? 40 : 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: g.permukaanLembut,
        borderRadius: BorderRadius.circular(padat ? 12 : 14),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final k in kategori)
              GestureDetector(
                onTap: () => onPilih(k),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  alignment: Alignment.center,
                  padding: EdgeInsets.symmetric(
                    horizontal: padat ? 13 : 15,
                  ),
                  decoration: BoxDecoration(
                    color: k == pilihan ? g.permukaan : Colors.transparent,
                    borderRadius: BorderRadius.circular(padat ? 9 : 10),
                    boxShadow: k == pilihan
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
                  child: Text(
                    k,
                    style: TextStyle(
                      fontSize: padat ? 11.5 : 12.5,
                      letterSpacing: -0.1,
                      fontWeight:
                          k == pilihan ? FontWeight.w700 : FontWeight.w500,
                      color: k == pilihan ? g.teks : g.teksSekunder,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KartuDokumen extends StatelessWidget {
  final Map<String, dynamic> doc;
  final _Gaya g;
  final VoidCallback onTap;

  const _KartuDokumen({
    required this.doc,
    required this.g,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final judul = (doc['judul'] ?? 'Dokumen tanpa judul').toString();
    final kategori = (doc['kategori'] ?? 'AD/ART').toString();
    final uploader = (doc['uploaded_by_nama'] ?? 'Dosen').toString();
    final deskripsi = (doc['deskripsi'] ?? '').toString().trim();
    final tanggal = _tanggalDokumen(doc['created_at']);
    final warna = _warnaKategori(kategori);

    return Container(
      decoration: BoxDecoration(
        color: g.permukaan,
        borderRadius: BorderRadius.circular(18),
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
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: warna.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf_rounded,
                    color: warna,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        judul,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: g.teks,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _PilKategori(teks: kategori, warna: warna),
                          if (uploader.isNotEmpty)
                            _MetaDokumen(
                              ikon: Icons.person_outline_rounded,
                              teks: uploader,
                              g: g,
                            ),
                          if (tanggal.isNotEmpty)
                            _MetaDokumen(
                              ikon: Icons.calendar_today_rounded,
                              teks: tanggal,
                              g: g,
                            ),
                        ],
                      ),
                      if (deskripsi.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          deskripsi,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: g.teksSekunder,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: g.teksSekunder,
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

class _PilKategori extends StatelessWidget {
  final String teks;
  final Color warna;

  const _PilKategori({required this.teks, required this.warna});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        teks,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: warna,
        ),
      ),
    );
  }
}

class _MetaDokumen extends StatelessWidget {
  final IconData ikon;
  final String teks;
  final _Gaya g;

  const _MetaDokumen({
    required this.ikon,
    required this.teks,
    required this.g,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(ikon, size: 11.5, color: g.teksSekunder),
        const SizedBox(width: 3),
        Text(
          teks,
          style: TextStyle(fontSize: 10.5, color: g.teksSekunder),
        ),
      ],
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
        padding: const EdgeInsets.only(bottom: 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              'Memuat dokumen…',
              style: TextStyle(fontSize: 12, color: g.teksSekunder),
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
        padding: const EdgeInsets.fromLTRB(28, 24, 28, 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
                adaPencarian
                    ? Icons.search_off_rounded
                    : Icons.folder_open_rounded,
                size: 32,
                color: g.teksSekunder,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              adaPencarian ? 'Dokumen tidak ditemukan' : 'Belum ada dokumen',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: g.teks,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              keterangan,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.45,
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
        hintStyle: TextStyle(fontSize: 13, color: g.teksSekunder),
        filled: true,
        fillColor: g.permukaanLembut,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 13,
        ),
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
      ),
    );
  }
}

class _TombolTambah extends StatelessWidget {
  final VoidCallback onTap;
  final _Gaya g;

  const _TombolTambah({required this.onTap, required this.g});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: g.aksen.withValues(alpha: 0.30),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: FloatingActionButton.extended(
        onPressed: onTap,
        backgroundColor: g.aksen,
        foregroundColor: Colors.white,
        elevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: const Text(
          'Tambah Berkas',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
