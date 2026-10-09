import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class DosenItem {
  final String nama;
  final String? nidn;
  final String? email;
  final String imagePathOrUrl;

  const DosenItem({
    required this.nama,
    this.nidn,
    this.email,
    required this.imagePathOrUrl,
  });

  bool get hasValidNetworkImage =>
      imagePathOrUrl.startsWith('http://') || imagePathOrUrl.startsWith('https://');

  String get formattedImageUrl {
    if (imagePathOrUrl.contains('drive.google.com')) {
      final regExp1 = RegExp(r'/file/d/([a-zA-Z0-9_-]+)');
      final regExp2 = RegExp(r'/d/([a-zA-Z0-9_-]+)');
      final regExp3 = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)');

      final match = regExp1.firstMatch(imagePathOrUrl) ??
          regExp2.firstMatch(imagePathOrUrl) ??
          regExp3.firstMatch(imagePathOrUrl);

      if (match != null) {
        final id = match.group(1);
        return 'https://drive.google.com/thumbnail?id=$id&sz=w600';
      }
    }
    return imagePathOrUrl;
  }
}

class DosenScreen extends StatefulWidget {
  const DosenScreen({super.key});

  @override
  State<DosenScreen> createState() => _DosenScreenState();
}

class _DosenScreenState extends State<DosenScreen> with AutomaticKeepAliveClientMixin {
  static List<DosenItem>? _cachedDosen;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _isLoading = false;
  String? _errorMessage;

  List<DosenItem> _daftarDosen = [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (_cachedDosen != null && _cachedDosen!.isNotEmpty) {
      _daftarDosen = List.from(_cachedDosen!);
      _isLoading = false;
    } else {
      _fetchDosen();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchDosen({bool forceRefresh = false}) async {
    if (_daftarDosen.isEmpty || forceRefresh) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final response = await Supabase.instance.client
          .from('lecturers')
          .select()
          .order('nama', ascending: true);

      final items = (response as List).map((map) {
        final m = Map<String, dynamic>.from(map);
        final nama = (m['nama'] ?? m['name'] ?? '').toString().trim();
        final nidn = (m['nidn'] ?? m['nip'] ?? '').toString().trim();
        final email = (m['email'] ?? m['surel'] ?? '').toString().trim();
        final img = (m['image_url'] ?? m['foto'] ?? '').toString().trim();

        return DosenItem(
          nama: nama,
          nidn: nidn.isNotEmpty ? nidn : null,
          email: email.isNotEmpty ? email : null,
          imagePathOrUrl: img.isNotEmpty ? img : 'assets/images/depan.png',
        );
      }).where((d) => d.nama.isNotEmpty).toList();

      _cachedDosen = items;

      if (mounted) {
        setState(() {
          _daftarDosen = items;
          _isLoading = false;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (_cachedDosen != null && _cachedDosen!.isNotEmpty && _daftarDosen.isEmpty) {
        _daftarDosen = List.from(_cachedDosen!);
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = _daftarDosen.isEmpty ? 'Koneksi: $e' : null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final filteredDosen = _daftarDosen.where((dosen) {
      final query = _searchQuery.toLowerCase();
      final matchesNama = dosen.nama.toLowerCase().contains(query);
      final matchesNidn = dosen.nidn != null && dosen.nidn!.contains(query);
      final matchesEmail = dosen.email != null && dosen.email!.toLowerCase().contains(query);
      return matchesNama || matchesNidn || matchesEmail;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FB),
      appBar: AppBar(
        title: const Text(
          'Dosen STIELM',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
        ),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.sync_rounded),
            tooltip: 'Sinkronkan Data',
            onPressed: () => _fetchDosen(forceRefresh: true),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _fetchDosen(forceRefresh: true),
        color: const Color(0xFF0D47A1),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              decoration: const BoxDecoration(
                color: Color(0xFF0D47A1),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _searchQuery = value),
                  decoration: InputDecoration(
                    hintText: 'Cari nama, NIDN, atau email...',
                    hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF0D47A1), size: 22),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ),
            if (_isLoading)
              const LinearProgressIndicator(
                minHeight: 2.5,
                backgroundColor: Colors.transparent,
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF0D47A1)),
              ),
            if (_errorMessage != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                color: Colors.red.shade50,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline, size: 14, color: Colors.red.shade700),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(fontSize: 11, color: Colors.red.shade700),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: filteredDosen.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.person_search_rounded, size: 64, color: Colors.grey.shade400),
                          const SizedBox(height: 12),
                          Text(
                            _isLoading ? 'Memuat data dosen...' : 'Dosen tidak ditemukan',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.grey.shade700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isLoading ? 'Mohon tunggu sebentar' : 'Tarik ke bawah atau tekan sync untuk memuat ulang',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                      itemCount: filteredDosen.length,
                      itemBuilder: (context, index) {
                        final dosen = filteredDosen[index];
                        return _buildDosenCard(dosen);
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDosenCard(DosenItem dosen) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(color: Colors.grey.shade200, width: 0.8),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: [Color(0xFF0D47A1), Color(0xFF1976D2)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF0D47A1).withValues(alpha: 0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: ClipOval(
                  child: dosen.hasValidNetworkImage
                      ? CachedNetworkImage(
                          imageUrl: dosen.formattedImageUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => _buildAvatarFallback(),
                          errorWidget: (_, __, ___) => _buildAvatarFallback(),
                        )
                      : Image.asset(
                          'assets/images/depan.png',
                          fit: BoxFit.cover,
                          // Avatar 58x58 dikurangi padding 2 px di tiap sisi.
                          cacheWidth: 162,
                          cacheHeight: 162,
                          errorBuilder: (_, __, ___) => _buildAvatarFallback(),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    dosen.nama,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 4),
                  if (dosen.nidn != null)
                    Row(
                      children: [
                        const Icon(Icons.badge_outlined, size: 14, color: Color(0xFF0D47A1)),
                        const SizedBox(width: 5),
                        Text(
                          'NIDN: ${dosen.nidn}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  if (dosen.nidn != null && dosen.email != null)
                    const SizedBox(height: 3),
                  if (dosen.email != null)
                    Row(
                      children: [
                        const Icon(Icons.mail_outline_rounded, size: 14, color: Color(0xFF1976D2)),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(
                            dosen.email!,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.grey.shade600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarFallback() {
    return Container(
      color: Colors.white,
      child: const Icon(Icons.person, color: Color(0xFF0D47A1), size: 32),
    );
  }
}
