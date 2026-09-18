import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../constants/api_constants.dart';
import '../../services/admin_service.dart';

class BukuFisik {
  final String id;
  final String title;
  final String author;
  final String rak;
  final int stok;

  BukuFisik({
    required this.id,
    required this.title,
    required this.author,
    required this.rak,
    required this.stok,
  });

  factory BukuFisik.fromJson(Map<String, dynamic> json) => BukuFisik(
        id: json['id']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        author: json['author']?.toString() ?? '',
        rak: json['rak']?.toString() ?? '',
        stok: int.tryParse(json['stok']?.toString() ?? '1') ?? 1,
      );
}

class AdminAddBorrowingScreen extends StatefulWidget {
  const AdminAddBorrowingScreen({super.key});

  @override
  State<AdminAddBorrowingScreen> createState() => _AdminAddBorrowingScreenState();
}

class _AdminAddBorrowingScreenState extends State<AdminAddBorrowingScreen> {
  String? _selectedNpm;
  BukuFisik? _selectedBuku;
  final DateTime _borrowDate = DateTime.now();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 7));
  bool _isSubmitting = false;

  List<BukuFisik> _daftarBuku = [];
  bool _isLoadingBooks = false;
  String? _booksError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AdminService>().fetchMembers();
      _fetchPhysicalBooks();
    });
  }

  Future<void> _fetchPhysicalBooks() async {
    setState(() {
      _isLoadingBooks = true;
      _booksError = null;
    });

    final client = HttpClient();
    try {
      debugPrint('📚 [Buku Fisik] Mengirim POST awal ke GAS...');
      final request = await client.postUrl(Uri.parse(ApiConstants.gasMainUrl));
      request.followRedirects = false;
      request.headers.contentType = ContentType("application", "json", charset: "utf-8");
      request.write(jsonEncode({'action': 'get_physical_books'}));

      var response = await request.close();
      String responseBody = '';

      // Tangani redirect 302 dari GAS: ambil header Location lalu fetch via GET
      if (response.statusCode == 302 || response.statusCode == 301) {
        final redirectUrl = response.headers.value(HttpHeaders.locationHeader);
        debugPrint('📚 [Buku Fisik] Redirect 302 terdeteksi. Target: $redirectUrl');

        if (redirectUrl == null || redirectUrl.isEmpty) {
          throw Exception('Header Location redirect kosong dari GAS');
        }

        final getReq = await client.getUrl(Uri.parse(redirectUrl));
        response = await getReq.close();
      }

      responseBody = await response.transform(utf8.decoder).join();
      debugPrint('📚 [Buku Fisik] Status akhir: ${response.statusCode}, panjang data: ${responseBody.length}');

      final decoded = jsonDecode(responseBody);
      final List rawList = (decoded is Map && decoded['data'] is List)
          ? decoded['data']
          : (decoded is List ? decoded : []);

      final Map<String, BukuFisik> uniqueBooks = {};
      for (var item in rawList) {
        final b = BukuFisik.fromJson(Map<String, dynamic>.from(item));
        if (b.title.trim().isEmpty) continue;

        if (!uniqueBooks.containsKey(b.title.trim())) {
          uniqueBooks[b.title.trim()] = b;
        } else {
          final existing = uniqueBooks[b.title.trim()]!;
          final newRak = (existing.rak.isNotEmpty && !existing.rak.contains(b.rak))
              ? '${existing.rak}, ${b.rak}'
              : existing.rak;
          uniqueBooks[b.title.trim()] = BukuFisik(
            id: existing.id,
            title: existing.title,
            author: existing.author,
            rak: newRak,
            stok: existing.stok + b.stok,
          );
        }
      }

      if (mounted) {
        setState(() {
          _daftarBuku = uniqueBooks.values.toList();
          _isLoadingBooks = false;
        });
        debugPrint('✅ [Buku Fisik] Berhasil agregasi: ${_daftarBuku.length} judul unik siap dipilih');
      }
    } catch (e) {
      debugPrint('❌ [Buku Fisik] Gagal: $e');
      if (mounted) {
        setState(() {
          _booksError = e.toString();
          _isLoadingBooks = false;
        });
      }
    } finally {
      client.close();
    }
  }

  void _showMemberSearchPicker(List<dynamic> members) {
    final seen = <String>{};
    final uniqueMembers = members
        .where((m) => m.npm.toString().trim().isNotEmpty && seen.add(m.npm.toString().trim()))
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = uniqueMembers.where((m) {
              final q = query.toLowerCase();
              return m.nama.toString().toLowerCase().contains(q) ||
                  m.npm.toString().toLowerCase().contains(q);
            }).toList();

            return AnimatedPadding(
              duration: const Duration(milliseconds: 150),
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Material(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                clipBehavior: Clip.antiAlias,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: MediaQuery.of(context).size.height * 0.70,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Pilih Anggota Perpustakaan',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            autofocus: false,
                            decoration: InputDecoration(
                              hintText: 'Cari Nama atau NPM...',
                              prefixIcon: const Icon(Icons.search, color: Color(0xFF0D47A1)),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (val) => setModalState(() => query = val),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: filtered.isEmpty
                                ? const Center(child: Text('Anggota tidak ditemukan'))
                                : ListView.separated(
                                    itemCount: filtered.length,
                                    separatorBuilder: (_, __) => const Divider(height: 1),
                                    itemBuilder: (context, idx) {
                                      final m = filtered[idx];
                                      final isSelected = _selectedNpm == m.npm.toString().trim();
                                      return ListTile(
                                        leading: CircleAvatar(
                                          backgroundColor: isSelected
                                              ? const Color(0xFF0D47A1)
                                              : const Color(0xFF0D47A1).withValues(alpha: 0.1),
                                          child: Icon(
                                            Icons.person,
                                            color: isSelected ? Colors.white : const Color(0xFF0D47A1),
                                            size: 20,
                                          ),
                                        ),
                                        title: Text(m.nama.toString(), style: const TextStyle(fontWeight: FontWeight.w600)),
                                        subtitle: Text('User ID: ${m.npm}', style: const TextStyle(fontSize: 12)),
                                        trailing: isSelected
                                            ? const Icon(Icons.check_circle, color: Color(0xFF0D47A1))
                                            : null,
                                        onTap: () {
                                          setState(() => _selectedNpm = m.npm.toString().trim());
                                          Navigator.pop(ctx);
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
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

  void _showBookSearchPicker() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        String query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = _daftarBuku.where((b) {
              final q = query.toLowerCase();
              return b.title.toLowerCase().contains(q) ||
                  b.rak.toLowerCase().contains(q);
            }).toList();

            return AnimatedPadding(
              duration: const Duration(milliseconds: 150),
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
              child: Material(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                clipBehavior: Clip.antiAlias,
                child: SafeArea(
                  top: false,
                  child: SizedBox(
                    height: MediaQuery.of(context).size.height * 0.70,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Pilih Buku Fisik',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              IconButton(
                                icon: const Icon(Icons.close),
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          TextField(
                            autofocus: false,
                            decoration: InputDecoration(
                              hintText: 'Cari Judul atau Rak Buku...',
                              prefixIcon: const Icon(Icons.search, color: Color(0xFF0D47A1)),
                              filled: true,
                              fillColor: Colors.grey.shade100,
                              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide.none,
                              ),
                            ),
                            onChanged: (val) => setModalState(() => query = val),
                          ),
                          const SizedBox(height: 12),
                          Expanded(
                            child: _daftarBuku.isEmpty && _isLoadingBooks
                                ? const Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CircularProgressIndicator(),
                                        SizedBox(height: 12),
                                        Text('Sedang memuat data...'),
                                      ],
                                    ),
                                  )
                                : filtered.isEmpty
                                    ? const Center(child: Text('Buku fisik tidak ditemukan'))
                                    : ListView.separated(
                                        itemCount: filtered.length,
                                        separatorBuilder: (_, __) => const Divider(height: 1),
                                        itemBuilder: (context, idx) {
                                          final b = filtered[idx];
                                          final isSelected = _selectedBuku?.title == b.title;
                                          final isAvailable = b.stok > 0;

                                          return ListTile(
                                            enabled: isAvailable,
                                            leading: CircleAvatar(
                                              backgroundColor: isAvailable
                                                  ? (isSelected ? const Color(0xFF0D47A1) : Colors.teal.shade50)
                                                  : Colors.grey.shade200,
                                              child: Icon(
                                                Icons.menu_book_rounded,
                                                color: isAvailable
                                                    ? (isSelected ? Colors.white : Colors.teal.shade700)
                                                    : Colors.grey,
                                                size: 20,
                                              ),
                                            ),
                                            title: Text(
                                              b.title,
                                              style: TextStyle(
                                                fontWeight: FontWeight.w600,
                                                color: isAvailable ? Colors.black87 : Colors.grey,
                                              ),
                                            ),
                                            subtitle: Text(
                                              '${b.rak.isNotEmpty ? "[${b.rak}] • " : ""}${isAvailable ? "Stok: ${b.stok}" : "Stok Habis"}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: isAvailable ? Colors.teal.shade800 : Colors.red,
                                                fontWeight: isAvailable ? FontWeight.normal : FontWeight.bold,
                                              ),
                                            ),
                                            trailing: isSelected
                                                ? const Icon(Icons.check_circle, color: Color(0xFF0D47A1))
                                                : null,
                                            onTap: isAvailable
                                                ? () {
                                                    setState(() => _selectedBuku = b);
                                                    Navigator.pop(ctx);
                                                  }
                                                : null,
                                          );
                                        },
                                      ),
                          ),
                        ],
                      ),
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

  Future<void> _submitBorrowing() async {
    if (_selectedNpm == null || _selectedBuku == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Harap pilih anggota dan buku terlebih dahulu!')),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final adminService = context.read<AdminService>();

    final success = await adminService.addBorrowing(
      _selectedNpm!,
      _selectedBuku!.title,
      DateFormat('dd/MM/yyyy').format(_borrowDate),
      DateFormat('dd/MM/yyyy').format(_dueDate),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Peminjaman berhasil disimpan!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(adminService.errorMessage ?? 'Gagal menyimpan peminjaman'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final adminService = context.watch<AdminService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tambah Peminjaman', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Pilih Anggota (Nama - NPM)', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            InkWell(
              onTap: () => _showMemberSearchPicker(adminService.members),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade400),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.person_search_rounded, color: Color(0xFF0D47A1), size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _selectedNpm != null
                            ? (() {
                                final m = adminService.members.firstWhere(
                                  (e) => e.npm.toString().trim() == _selectedNpm,
                                  orElse: () => adminService.members.first,
                                );
                                return '${m.nama} (${m.npm})';
                              })()
                            : 'Pilih Mahasiswa (Ketik nama / NPM)...',
                        style: TextStyle(
                          fontSize: 15,
                          color: _selectedNpm != null ? Colors.black87 : Colors.black54,
                          fontWeight: _selectedNpm != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Icon(Icons.arrow_drop_down, color: Colors.grey),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text('Pilih Buku Fisik', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            InkWell(
              onTap: _isLoadingBooks ? null : _showBookSearchPicker,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade400),
                ),
                child: Row(
                  children: [
                    _isLoadingBooks
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.search_rounded, color: Color(0xFF0D47A1), size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        _isLoadingBooks
                            ? 'Sedang memuat katalog buku fisik...'
                            : _booksError != null
                                ? 'Gagal memuat buku (Klik ikon refresh)'
                                : _selectedBuku != null
                                    ? '${_selectedBuku!.title} [${_selectedBuku!.rak}]'
                                    : 'Pilih Buku Fisik (Ketik judul / rak)...',
                        style: TextStyle(
                          fontSize: 15,
                          color: _booksError != null
                              ? Colors.red
                              : _selectedBuku != null
                                  ? Colors.black87
                                  : Colors.black54,
                          fontWeight: _selectedBuku != null ? FontWeight.w600 : FontWeight.normal,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_booksError != null)
                      IconButton(
                        icon: const Icon(Icons.refresh, color: Colors.red),
                        onPressed: _fetchPhysicalBooks,
                      )
                    else
                      const Icon(Icons.arrow_drop_down, color: Colors.grey),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Tanggal Pinjam', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Text(
                          DateFormat('dd/MM/yyyy').format(_borrowDate),
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Batas Peminjaman', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      InkWell(
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: _dueDate,
                            firstDate: _borrowDate,
                            lastDate: _borrowDate.add(const Duration(days: 60)),
                          );
                          if (picked != null) {
                            setState(() => _dueDate = picked);
                          }
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF0D47A1)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                DateFormat('dd/MM/yyyy').format(_dueDate),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                              ),
                              const Icon(Icons.calendar_month_outlined, size: 20, color: Color(0xFF0D47A1)),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 36),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitBorrowing,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isSubmitting
                    ? const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text(
                        'Simpan Peminjaman',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
