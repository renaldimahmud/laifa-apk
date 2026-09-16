import '../constants/api_constants.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class BookLocationScreen extends StatefulWidget {
  const BookLocationScreen({super.key});

  @override
  State<BookLocationScreen> createState() => _BookLocationScreenState();
}

class _BookLocationScreenState extends State<BookLocationScreen>
    with AutomaticKeepAliveClientMixin {
  static const String apiUrl = ApiConstants.gasMainUrl;

  // CACHE STATIS: Data tetap tersimpan di memori meski user berpindah menu
  static List<dynamic>? _cachedBooks;

  List<dynamic> _books = [];
  List<dynamic> _filtered = [];
  bool _isLoading = false;
  final TextEditingController _searchCtrl = TextEditingController();

  // Memastikan state halaman tidak dihancurkan saat berpindah tab
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();

    // 1. Cek cache memori terlebih dahulu
    if (_cachedBooks != null && _cachedBooks!.isNotEmpty) {
      _books = List.from(_cachedBooks!);
      _filtered = List.from(_cachedBooks!);
      _isLoading = false;
    } else {
      // 2. Jika belum pernah diambil sama sekali, baru lakukan fetch ke GAS
      _fetchBooks();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchBooks({bool forceRefresh = false}) async {
    // Jika data sudah ada dan bukan dipaksa refresh, jangan tampilkan spinner layar penuh
    if (_books.isEmpty || forceRefresh) {
      setState(() => _isLoading = true);
    }

    final client = http.Client();
    try {
      var response = await client.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_physical_books'}),
      ).timeout(const Duration(seconds: 25)); // Perpanjang timeout untuk cold-start GAS

      if (response.statusCode == 302 || response.statusCode == 301) {
        final loc = response.headers['location'];
        if (loc != null) {
          response = await client.get(Uri.parse(loc)).timeout(const Duration(seconds: 20));
        }
      }

      if (response.statusCode == 200) {
        final res = jsonDecode(response.body);
        if (res['success'] == true && res['data'] != null) {
          final fetchedData = res['data'] is List ? res['data'] : [];

          // Simpan ke cache statis aplikasi
          _cachedBooks = fetchedData;
          _books = fetchedData;
          _filter(_searchCtrl.text);
        }
      }
    } catch (e) {
      debugPrint('Error fetch buku: $e');
      // Jika fetch gagal tetapi cache lama masih ada, data lama tetap dipertahankan
      if (_cachedBooks != null && _cachedBooks!.isNotEmpty && _books.isEmpty) {
        _books = List.from(_cachedBooks!);
        _filter(_searchCtrl.text);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _filter(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        _filtered = List.from(_books);
      } else {
        final q = query.trim().toLowerCase();
        _filtered = _books.where((b) {
          final t = (b['title'] ?? b['judul'] ?? '').toString().toLowerCase();
          final r = (b['rak'] ?? b['lokasi'] ?? '').toString().toLowerCase();
          final a = (b['author'] ?? b['penulis'] ?? '').toString().toLowerCase();
          return t.contains(q) || r.contains(q) || a.contains(q);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Wajib dipanggil untuk AutomaticKeepAliveClientMixin

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: const Text(
          'Lokasi Rak & Buku Fisik',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 0.2),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => _fetchBooks(forceRefresh: true),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: _filter,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    decoration: InputDecoration(
                      hintText: 'Cari judul, penulis, atau kode rak (misal: A2)...',
                      hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                      prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF0D47A1), size: 22),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                              onPressed: () {
                                _searchCtrl.clear();
                                _filter('');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    ),
                  ),
                ),
                if (!_isLoading && _books.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Menampilkan ${_filtered.length} dari ${_books.length} koleksi',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white70, fontSize: 11.5, fontWeight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.shelves, color: Colors.white, size: 13),
                            SizedBox(width: 4),
                            Text(
                              'Area Perpustakaan',
                              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: _isLoading && _books.isEmpty
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF0D47A1)),
                  )
                : RefreshIndicator(
                    color: const Color(0xFF0D47A1),
                    onRefresh: () => _fetchBooks(forceRefresh: true),
                    child: _filtered.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 100),
                              Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.search_off_rounded, size: 64, color: Colors.grey),
                                    SizedBox(height: 12),
                                    Text(
                                      'Buku atau rak tidak ditemukan',
                                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.grey),
                                    ),
                                    SizedBox(height: 4),
                                    Text(
                                      'Coba gunakan kata kunci atau kode rak lainnya',
                                      style: TextStyle(fontSize: 12, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _filtered.length,
                            separatorBuilder: (context, index) => const SizedBox(height: 12),
                            itemBuilder: (context, index) {
                              final b = _filtered[index];
                              return _buildModernBookCard(b);
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildModernBookCard(dynamic b) {
    final title = (b['title'] ?? b['judul'] ?? '-').toString();
    final author = (b['author'] ?? b['penulis'] ?? 'Penulis Tidak Diketahui').toString();
    final rak = (b['rak'] ?? b['lokasi'] ?? '-').toString();
    final stok = int.tryParse('${b['stok'] ?? b['stock'] ?? 0}') ?? 0;
    final isAvailable = stok > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E293B).withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 68,
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0D47A1), Color(0xFF1E88E5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0D47A1).withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.shelves, color: Colors.white70, size: 18),
                  const SizedBox(height: 4),
                  const Text(
                    'LOKASI',
                    style: TextStyle(color: Colors.white60, fontSize: 8.5, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    rak,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 13,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: Color(0xFF0F172A),
                      height: 1.25,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(Icons.person_outline_rounded, size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          author,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: isAvailable ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isAvailable ? const Color(0xFF86EFAC) : const Color(0xFFFCA5A5),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isAvailable ? Icons.check_circle_rounded : Icons.cancel_rounded,
                          size: 13,
                          color: isAvailable ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isAvailable ? 'Tersedia $stok buku di perpus' : 'Stok sedang kosong',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: isAvailable ? const Color(0xFF15803D) : const Color(0xFFB91C1C),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
