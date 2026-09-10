import 'feed_screen.dart';
import 'dosen_screen.dart';
import 'journal_screen.dart';
import 'book_location_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/book_service.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/announcement_service.dart';
import '../widgets/custom_dropdown.dart';
import '../widgets/background_slideshow.dart';
import '../widgets/contact_admin_dialog.dart';
import '../models/app_settings.dart';
import 'book_detail_screen.dart';
import 'scan_attendance_screen.dart';
import 'catalog_screen.dart';
import 'history_screen.dart';
import 'favorites_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
import 'login_screen.dart';
import 'borrowing_screen.dart';
import 'reading_stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedMenuIndex = 0; // 0: Beranda (Feed Sosial), 1: Buku Kita (Katalog Buku)
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _selectedCategory = 'Semua';
  String _selectedSort = 'Judul (A-Z)';
  bool _showFilterPanel = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<BookService>(context, listen: false).fetchBooks();
      Provider.of<AnnouncementService>(context, listen: false).fetchAnnouncements();
    });

    _searchFocusNode.addListener(() {
      if (_searchFocusNode.hasFocus && !_showFilterPanel) {
        setState(() => _showFilterPanel = true);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  String _normalizeCoverUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';

    String? fileId;
    if (trimmed.contains('drive.google.com/file/d/')) {
      final match = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    } else if (trimmed.contains('id=')) {
      final match = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    }

    if (fileId != null && fileId.isNotEmpty) {
      return 'https://drive.google.com/thumbnail?id=$fileId&sz=w600';
    }
    return trimmed;
  }

  void _refreshAll(BookService bookService) {
    bookService.fetchBooks();
    Provider.of<AnnouncementService>(context, listen: false).fetchAnnouncements();
  }

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<BookService>(context);
    final authService = Provider.of<AuthService>(context);
    final settingsService = Provider.of<SettingsService>(context);
    final announcementService = Provider.of<AnnouncementService>(context);
    final uiSettings = settingsService.appSettings;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        leading: Builder(
          builder: (context) => IconButton(
            icon: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.asset(
                'assets/images/depan.png',
                height: 30,
                width: 30,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Icon(Icons.school, color: Colors.white),
              ),
            ),
            onPressed: () => Scaffold.of(context).openDrawer(),
          ),
        ),
        title: const Text(
          'Perpustakaan STIELM',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 17,
            letterSpacing: 0.4,
          ),
        ),
        centerTitle: false,
        backgroundColor: Color(uiSettings.primaryColorValue),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.support_agent_rounded, size: 24),
            tooltip: 'Hubungi Pak Perpus',
            onPressed: () {
              showDialog(
                context: context,
                builder: (_) => const ContactAdminDialog(),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 22),
            tooltip: 'Segarkan',
            onPressed: () => _refreshAll(bookService),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'about') {
                _showAboutDialog(context);
              } else if (value == 'contact') {
                showDialog(
                  context: context,
                  builder: (_) => const ContactAdminDialog(),
                );
              } else if (value == 'logout') {
                _showLogoutDialog(context, authService);
              }
            },
            itemBuilder: (BuildContext context) => [
              const PopupMenuItem<String>(
                value: 'about',
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.black54),
                    SizedBox(width: 8),
                    Text('Tentang Perpus'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'contact',
                child: Row(
                  children: [
                    Icon(Icons.contact_support_outlined, color: Colors.black54),
                    SizedBox(width: 8),
                    Text('Hubungi Pak Perpus'),
                  ],
                ),
              ),
              const PopupMenuItem<String>(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red),
                    SizedBox(width: 8),
                    Text('Keluar', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      drawer: _buildDrawer(context),
      body: _selectedMenuIndex == 0
            ? FeedScreen(
                currentUserName: authService.currentNama ?? 'Mahasiswa',
                currentUserId: authService.currentNpm ?? 'guest',
                currentUserRole: (authService.currentNpm ?? '').toLowerCase() == 'admin'
                    ? 'Admin Perpus'
                    : 'Mahasiswa ()',
              )
            : _buildBodyWithSettings(context, bookService, authService, announcementService, uiSettings),
    );
  }

  Widget _buildBodyWithSettings(
    BuildContext context,
    BookService bookService,
    AuthService authService,
    AnnouncementService announcementService,
    AppSettings uiSettings,
  ) {
    Widget content = bookService.isLoading
        ? const Center(child: StielmHeartbeatLoader(message: 'Memuat Koleksi Buku...', subMessage: 'Menghubungkan ke server perpustakaan'))
        : Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCompactGreeting(authService),
                const SizedBox(height: 8),

                if (uiSettings.showAnnouncements && announcementService.announcements.isNotEmpty) ...[
                  _buildDynamicAnnouncement(announcementService),
                  const SizedBox(height: 8),
                ],

                if (uiSettings.showSearchBar) ...[
                  _buildModernSearchBar(uiSettings),
                  const SizedBox(height: 8),
                ],

                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildFilterSection(bookService),
                  ),
                  crossFadeState: _showFilterPanel ? CrossFadeState.showSecond : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 250),
                ),

                Expanded(
                  child: ShaderMask(
                    shaderCallback: (Rect bounds) {
                      return const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black,
                          Colors.black,
                        ],
                        stops: [0.0, 0.045, 1.0],
                      ).createShader(bounds);
                    },
                    blendMode: BlendMode.dstIn,
                    child: _buildBookListArea(context, bookService, uiSettings),
                  ),
                ),
              ],
            ),
          );

    if (uiSettings.showSlideshow) {
      return BackgroundSlideshow(
        imagePaths: const [
          'assets/images/halaman utama/a1.jpg',
          'assets/images/halaman utama/a2.jpg',
          'assets/images/halaman utama/a3.jpg',
        ],
        interval: const Duration(seconds: 5),
        child: content,
      );
    } else {
      return Container(
        decoration: BoxDecoration(
          gradient: uiSettings.useGradient
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(uiSettings.primaryColorValue).withValues(alpha: 0.85),
                    Colors.black.withValues(alpha: 0.9),
                  ],
                )
              : null,
          color: uiSettings.useGradient ? null : Color(uiSettings.primaryColorValue),
        ),
        child: content,
      );
    }
  }

  Widget _buildCompactGreeting(AuthService authService) {
    return Row(
      children: [
        Text(
          'Halo, ${authService.currentNama ?? 'Mahasiswa'}!',
          style: const TextStyle(
            fontSize: 19,
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
            shadows: [Shadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 1.5))],
          ),
        ),
        const SizedBox(width: 6),
        const Text('👋', style: TextStyle(fontSize: 16)),
      ],
    );
  }

  Widget _buildDynamicAnnouncement(AnnouncementService announcementService) {
    final latest = announcementService.announcements.first;
    final String label = (latest.priority.isNotEmpty ? latest.priority : 'INFO').toUpperCase();
    final String title = latest.title.trim();
    final String content = latest.content.trim();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showAnnouncementDetailDialog(context, latest),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: label.contains('TINGGI') || label.contains('PENTING')
                      ? Colors.red.shade600
                      : const Color(0xFF0D47A1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label.contains('TINGGI') ? 'PENTING' : label,
                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title.isNotEmpty ? '$title: $content' : content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 16, color: Colors.grey.shade500),
            ],
          ),
        ),
      ),
    );
  }

  void _showAnnouncementDetailDialog(BuildContext context, dynamic item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.campaign_rounded, color: Color(0xFF0D47A1)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.title.isNotEmpty ? item.title : 'Pengumuman Perpustakaan',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.content,
                style: const TextStyle(fontSize: 13, height: 1.5, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              if (item.date != null && item.date.isNotEmpty)
                Text(
                  'Tanggal: ${item.date}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSearchBar(AppSettings uiSettings) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                hintText: 'Cari judul, penulis, kategori...',
                hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                prefixIcon: Icon(Icons.search_rounded, size: 20, color: Color(uiSettings.primaryColorValue)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: _showFilterPanel ? const Color(0xFF0D47A1) : Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(22),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              setState(() => _showFilterPanel = !_showFilterPanel);
            },
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color: _showFilterPanel ? Colors.white : const Color(0xFF0D47A1),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterSection(BookService bookService) {
    final categories = ['Semua', ...bookService.books.map((b) => b.category.trim()).where((c) => c.isNotEmpty).toSet()];
    final sortOptions = ['Judul (A-Z)', 'Judul (Z-A)', 'Penulis', 'Ketersediaan'];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: CustomDropdown(
              label: 'Kategori',
              value: _selectedCategory,
              items: categories,
              icon: Icons.category_rounded,
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() => _selectedCategory = newValue);
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CustomDropdown(
              label: 'Urutan',
              value: _selectedSort,
              items: sortOptions,
              icon: Icons.sort_by_alpha_rounded,
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() => _selectedSort = newValue);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookListArea(
    BuildContext context,
    BookService bookService,
    AppSettings uiSettings,
  ) {
    final filteredBooks = _getFilteredBooks(bookService);

    if (filteredBooks.isEmpty) {
      return Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.search_off_rounded, color: Colors.grey, size: 20),
              SizedBox(width: 8),
              Text('Buku tidak ditemukan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.black54)),
            ],
          ),
        ),
      );
    }

    if (uiSettings.viewMode == 'grid') {
      return GridView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: uiSettings.gridColumns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.72,
        ),
        itemCount: filteredBooks.length,
        itemBuilder: (context, index) {
          return _buildBookCard(context, filteredBooks[index]);
        },
      );
    } else {
      return ListView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
        itemCount: filteredBooks.length,
        itemBuilder: (context, index) {
          return _buildBookListTile(context, filteredBooks[index]);
        },
      );
    }
  }

  List _getFilteredBooks(BookService bookService) {
    final query = _searchController.text.toLowerCase();

    List books = bookService.books.where((book) {
      final matchesQuery = query.isEmpty ||
          book.title.toLowerCase().contains(query) ||
          book.author.toLowerCase().contains(query) ||
          book.category.toLowerCase().contains(query);

      final matchesCategory = _selectedCategory == 'Semua' ||
          book.category == _selectedCategory;

      return matchesQuery && matchesCategory;
    }).toList();

    switch (_selectedSort) {
      case 'Judul (A-Z)':
        books.sort((a, b) => a.title.compareTo(b.title));
        break;
      case 'Judul (Z-A)':
        books.sort((a, b) => b.title.compareTo(a.title));
        break;
      case 'Penulis':
        books.sort((a, b) => a.author.compareTo(b.author));
        break;
      case 'Ketersediaan':
        books.sort((a, b) => b.availableCopies.compareTo(a.availableCopies));
        break;
    }

    return books;
  }

  Widget _buildBookCard(BuildContext context, dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BookDetailScreen(book: book),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Hero(
                  tag: 'book-${book.id}',
                  child: Container(
                    width: double.infinity,
                    color: Colors.blue.shade50,
                    child: directCover.isNotEmpty
                        ? Image.network(
                            directCover,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Center(
                              child: Icon(Icons.broken_image_rounded, size: 32, color: Colors.blue.shade200),
                            ),
                          )
                        : Center(
                            child: Icon(Icons.book_outlined, size: 36, color: Colors.blue.shade200),
                          ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: Color(0xFF1A237E),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            book.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: book.availableCopies > 0 ? Colors.green.shade50 : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              book.availableCopies > 0 ? 'Tersedia' : 'Habis',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                color: book.availableCopies > 0 ? Colors.green.shade700 : Colors.red.shade700,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios,
                            size: 9,
                            color: Colors.grey.shade400,
                          ),
                        ],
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

  Widget _buildBookListTile(BuildContext context, dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Container(
          width: 48,
          height: 65,
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: directCover.isNotEmpty
                ? Image.network(
                    directCover,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_rounded, color: Colors.grey),
                  )
                : const Icon(Icons.book, color: Colors.grey),
          ),
        ),
        title: Text(book.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text('${book.author} • ${book.category}', style: const TextStyle(fontSize: 11)),
        trailing: Icon(Icons.chevron_right, color: Colors.grey.shade400),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => BookDetailScreen(book: book),
            ),
          );
        },
      ),
    );
  }

  // ===========================================================================
  // DRAWER FULL EDGE-TO-EDGE, GRADASI MODERN & CENTANG SIVITAS BIRU
  // ===========================================================================
  Widget _buildDrawer(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final String currentNama = authService.currentNama ?? 'Mahasiswa';
    final String currentNpm = authService.currentNpm ?? '-';

    return Drawer(
      child: Container(
        // Latar belakang gradasi halus modern (bukan putih polos)
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFF9FBFE),
              Color(0xFFF0F4F9),
              Color(0xFFE8EEF5),
            ],
          ),
        ),
        child: Column(
          children: [
            // 1. HEADER FULL EDGE-TO-EDGE MENEMPEL KE ATAS
            Stack(
              children: [
                // Gambar Latar Belakang Kampus
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/halaman utama/a1.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(),
                  ),
                ),

                // Gradasi Hijau Zamrud ke Navy
                Positioned.fill(
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xF5063814),
                          Color(0xEB0D5322),
                          Color(0xF2083B87),
                        ],
                      ),
                    ),
                  ),
                ),

                // Konten Profil Pengguna
                Padding(
                  padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 16, 20, 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2.2),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: CircleAvatar(
                              radius: 28,
                              backgroundColor: Colors.white,
                              child: ClipOval(
                                child: Image.asset(
                                  'assets/images/depan.png',
                                  height: 40,
                                  width: 40,
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, __, ___) => const Icon(
                                    Icons.school_rounded,
                                    size: 32,
                                    color: Color(0xFF0D5322),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          // Lencana Sivitas Akademika dengan Centang Biru Terang
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0F172A).withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.35), width: 1),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.15),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.verified_rounded, color: Color(0xFF29B6F6), size: 14), // Centang Biru Terang
                                SizedBox(width: 5),
                                Text(
                                  'SIVITAS AKADEMIKA',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Text(
                        currentNama,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.2,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 6, offset: Offset(0, 2)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.32),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white24),
                        ),
                        child: Text(
                          'NPM: $currentNpm',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.95),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            // 2. DAFTAR MENU ELEGAN & RIWAYAT PEMINJAMAN
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                physics: const BouncingScrollPhysics(),
                children: [
                                                          _buildModernDrawerItem(
                      icon: Icons.dynamic_feed_rounded,
                      label: 'Beranda',
                      badgeText: 'Sosial',
                      isHighlight: _selectedMenuIndex == 0,
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _selectedMenuIndex = 0);
                      },
                    ),
                    _buildModernDrawerItem(
                      icon: Icons.auto_stories_rounded,
                      label: 'Buku Kita',
                      badgeText: 'Katalog',
                      isHighlight: _selectedMenuIndex == 1,
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _selectedMenuIndex = 1);
                      },
                    ),
                    _buildModernDrawerItem(
                      icon: Icons.badge_rounded,
                      label: 'Dosen STIELM',
                      badgeText: 'Profil',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const DosenScreen()),
                        );
                      },
                    ),
                    _buildModernDrawerItem(
                      icon: Icons.article_rounded,
                      label: 'Layanan Jurnal STIELM',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const JournalScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      icon: Icons.shelves,
                      label: 'Data Buku & Lokasi Rak',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(context, MaterialPageRoute(builder: (context) => const BookLocationScreen()));
                      },
                    ),
                  _buildModernDrawerItem(
                    icon: Icons.auto_stories_rounded,
                    label: 'Katalog Koleksi Buku',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const CatalogScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.qr_code_scanner_rounded,
                    label: 'Absen Mandiri Perpus',
                    isHighlight: true,
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const ScanAttendanceScreen(),
                        ),
                      );
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.bookmark_added_rounded,
                    label: 'Peminjaman Saya',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const BorrowingScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.insights_rounded,
                    label: 'Statistik Literasi',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ReadingStatsScreen()));
                    },
                  ),
                  // DIUBAH: Riwayat Peminjaman (Bukan Transaksi)
                  _buildModernDrawerItem(
                    icon: Icons.menu_book_rounded,
                    label: 'Riwayat Peminjaman',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.favorite_rounded,
                    label: 'Buku Tersimpan',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const FavoritesScreen()));
                    },
                  ),

                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Divider(height: 1, thickness: 1, color: Color(0xFFDDE3EA)),
                  ),

                  _buildModernDrawerItem(
                    icon: Icons.support_agent_rounded,
                    label: 'Hubungi Pak Perpus',
                    iconColor: const Color(0xFF0D47A1),
                    onTap: () {
                      Navigator.pop(context);
                      showDialog(
                        context: context,
                        builder: (_) => const ContactAdminDialog(),
                      );
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.notifications_active_rounded,
                    label: 'Warta & Notifikasi',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationsScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.tune_rounded,
                    label: 'Pengaturan Tampilan',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    icon: Icons.info_outline_rounded,
                    label: 'Tentang & Hak Cipta',
                    onTap: () {
                      Navigator.pop(context);
                      _showAboutDialog(context);
                    },
                  ),
                ],
              ),
            ),

            // 3. FOOTER LOGOUT BERKUALITAS
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                elevation: 1,
                shadowColor: Colors.black12,
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _showLogoutDialog(context, authService),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.red.shade100, width: 1.2),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(Icons.power_settings_new_rounded, color: Colors.red.shade700, size: 18),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          'Keluar Akun',
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontWeight: FontWeight.w800,
                            fontSize: 13,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModernDrawerItem({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? iconColor,
    String? badgeText,
    bool isHighlight = false,
  }) {
    final effectiveColor = iconColor ?? (isHighlight ? const Color(0xFF1B5E20) : const Color(0xFF334155));

    return Container(
      margin: const EdgeInsets.only(bottom: 5),
      decoration: BoxDecoration(
        color: isHighlight ? const Color(0xFFE8F5E9) : Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isHighlight ? const Color(0xFFA5D6A7) : const Color(0xFFE2E8F0),
          width: 0.9,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        leading: Container(
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: isHighlight ? const Color(0xFF2E7D32) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(
            icon,
            size: 18,
            color: isHighlight ? Colors.white : effectiveColor,
          ),
        ),
        title: Text(
          label,
          style: TextStyle(
            color: isHighlight ? const Color(0xFF1B5E20) : const Color(0xFF1E293B),
            fontWeight: isHighlight ? FontWeight.w800 : FontWeight.w700,
            fontSize: 12.8,
            letterSpacing: 0.15,
          ),
        ),
        trailing: badgeText != null
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF0D47A1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeText,
                  style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold),
                ),
              )
            : const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF94A3B8)),
        onTap: onTap,
        dense: true,
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                children: [
                  Container(
                    height: 140,
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [Color(0xFF0D47A1), Color(0xFF1B5E20)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                  ),
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.18,
                      child: Image.asset(
                        'assets/images/halaman utama/a1.jpg',
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox(),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 18,
                    left: 20,
                    right: 20,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: ClipOval(
                            child: Image.asset(
                              'assets/images/depan.png',
                              height: 50,
                              width: 50,
                              fit: BoxFit.contain,
                              errorBuilder: (_, __, ___) => const Icon(Icons.school, size: 40, color: Color(0xFF0D47A1)),
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'UPT PERPUSTAKAAN',
                                style: TextStyle(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                              ),
                              Text(
                                'STIE Latifah Mubarokiyah',
                                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                'Suryalaya, Tasikmalaya',
                                style: TextStyle(color: Colors.white70, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Pusat Sumber Belajar & Referensi Ilmiah',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Sistem perpustakaan digital ini dirancang untuk mempermudah seluruh sivitas akademika STIE Latifah Mubarokiyah dalam menelusuri katalog buku, mengakses buku digital (e-book), mengelola peminjaman koleksi, serta memantau statistik literasi secara mandiri.',
                      style: TextStyle(fontSize: 12, height: 1.5, color: Colors.grey.shade700),
                    ),
                    const Divider(height: 24),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.blue.shade50,
                          child: const Icon(Icons.access_time_rounded, color: Color(0xFF0D47A1), size: 18),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Jam Operasional Layanan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              SizedBox(height: 2),
                              Text('Senin – Jumat: 08:00 – 16:00 WIB\nSabtu: 08:30 – 12:00 WIB', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.green.shade50,
                          child: const Icon(Icons.location_on_rounded, color: Color(0xFF2E7D32), size: 18),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Lokasi Gedung Perpustakaan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              SizedBox(height: 2),
                              Text('Kampus STIE Latifah Mubarokiyah, Komplek Pondok Pesantren Suryalaya, Pagerageung, Kab. Tasikmalaya, Jawa Barat', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: Colors.amber.shade50,
                          child: Icon(Icons.verified_rounded, color: Colors.amber.shade800, size: 18),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Versi Aplikasi & Hak Cipta', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              SizedBox(height: 2),
                              Text('Perpus STIELM v1.0.0 • Hak Cipta © 2026 UPT Perpustakaan STIE Latifah Mubarokiyah', style: TextStyle(fontSize: 11, color: Colors.black54)),
                            ],
                          ),
                        ),
                      ],
                    ),
                                          const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Navigator.pop(context);
                            showLicensePage(
                              context: context,
                              applicationName: 'Perpus STIELM',
                              applicationVersion: '1.0.0',
                              applicationLegalese: '© 2026 UPT Perpustakaan STIE Latifah Mubarokiyah',
                              applicationIcon: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Image.asset(
                                  'assets/images/depan.png',
                                  height: 48,
                                  width: 48,
                                  errorBuilder: (_, __, ___) => const Icon(Icons.school, size: 40, color: Color(0xFF0D47A1)),
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.policy_outlined, size: 16, color: Color(0xFF0D47A1)),
                          label: const Text(
                            'Lisensi Open Source',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFF0D47A1), width: 1.2),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D47A1),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text('Tutup Informasi', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showLogoutDialog(BuildContext context, AuthService authService) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar'),
        content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () {
              authService.logout();
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

class StielmHeartbeatLoader extends StatefulWidget {
  final String? message;
  final String? subMessage;

  const StielmHeartbeatLoader({
    super.key,
    this.message,
    this.subMessage,
  });

  @override
  State<StielmHeartbeatLoader> createState() => _StielmHeartbeatLoaderState();
}

class _StielmHeartbeatLoaderState extends State<StielmHeartbeatLoader>
    with TickerProviderStateMixin {
  late AnimationController _pulseController;
  late AnimationController _rotationController;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAura;

  @override
  void initState() {
    super.initState();

    // 1. Controller untuk denyut detak jantung (Heartbeat pulse)
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.88, end: 1.06)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.06, end: 0.88)
            .chain(CurveTween(curve: Curves.easeInOutSine)),
        weight: 50,
      ),
    ]).animate(_pulseController);

    _glowAura = Tween<double>(begin: 0.15, end: 0.45).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // 2. Controller untuk loop putaran orbit mengelilingi logo
    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SizedBox(
        width: 140,
        height: 140,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Aura pendar lembut di belakang logo
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF0D47A1).withValues(alpha: _glowAura.value),
                        Colors.transparent,
                      ],
                      stops: const [0.3, 1.0],
                    ),
                  ),
                );
              },
            ),

            // Lingkaran loop berputar dinamis (Orbit ring) mengelilingi logo
            AnimatedBuilder(
              animation: _rotationController,
              builder: (context, child) {
                return Transform.rotate(
                  angle: _rotationController.value * 2 * 3.141592653589793,
                  child: CustomPaint(
                    size: const Size(125, 125),
                    painter: _ModernOrbitPainter(),
                  ),
                );
              },
            ),

            // Logo tengah dengan detak heartbeat tanpa background kaku
            AnimatedBuilder(
              animation: _pulseController,
              builder: (context, child) {
                return Transform.scale(
                  scale: _scaleAnimation.value,
                  child: Image.asset(
                    'assets/images/depan.png',
                    width: 78,
                    height: 78,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return const Icon(
                        Icons.auto_stories_rounded,
                        size: 48,
                        color: Color(0xFF0D47A1),
                      );
                    },
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

// Custom Painter untuk cincin garis orbit bergradien pendar & satelit titik neon
class _ModernOrbitPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Track cincin tipis transparan
    final trackPaint = Paint()
      ..color = const Color(0xFF0D47A1).withValues(alpha: 0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;
    canvas.drawCircle(center, radius, trackPaint);

    // Cincin loop gradien neon menyapu (Sweep Gradient Trail)
    final sweepGradient = SweepGradient(
      colors: [
        Colors.transparent,
        const Color(0xFF1E88E5).withValues(alpha: 0.3),
        const Color(0xFF00E5FF),
      ],
      stops: const [0.0, 0.65, 1.0],
    );

    final sweepPaint = Paint()
      ..shader = sweepGradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;

    canvas.drawArc(rect, 0, 4.8, false, sweepPaint);

    // Titik partikel menyala di ujung putaran
    final dotPaint = Paint()
      ..color = const Color(0xFF00E5FF)
      ..style = PaintingStyle.fill;

    // Glow pada partikel
    final glowPaint = Paint()
      ..color = const Color(0xFF00E5FF).withValues(alpha: 0.45)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0);

    final dotOffset = Offset(
      center.dx + radius * 0.99,
      center.dy,
    );

    canvas.drawCircle(dotOffset, 4.0, glowPaint);
    canvas.drawCircle(dotOffset, 2.5, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

