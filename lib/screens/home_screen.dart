import 'login_screen.dart';
import 'my_notes_screen.dart';
import 'notifications_screen.dart';
import 'settings_screen.dart';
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
import 'borrowing_screen.dart';
import 'reading_stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedMenuIndex = 0;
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
        ? const Center(child: CircularProgressIndicator())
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

  Widget _buildDrawer(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final String currentNama = authService.currentNama ?? 'Mahasiswa';
    final String currentNpm = authService.currentNpm ?? '-';

    return Drawer(
      child: Container(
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
            Stack(
              children: [
                Positioned.fill(
                  child: Image.asset(
                    'assets/images/halaman utama/a1.jpg',
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(),
                  ),
                ),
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
                                Icon(Icons.verified_rounded, color: Color(0xFF29B6F6), size: 14),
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
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                physics: const BouncingScrollPhysics(),
                children: [
                  _buildSectionHeader('Utama & Komunitas'),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/beranda_linimasa.png',
                    label: 'Beranda Linimasa',
                    isHighlight: _selectedMenuIndex == 0,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _selectedMenuIndex = 0);
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/dosen_stielm.png',
                    label: 'Dosen STIELM',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const DosenScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/absen_mandiri_perpus.png',
                    label: 'Absen Mandiri Perpus',
                    isHighlight: true,
                    iconColor: const Color(0xFF047857),
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ScanAttendanceScreen()));
                    },
                  ),

                  _buildMetaDivider(),

                  _buildSectionHeader('Layanan Perpustakaan'),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/buku_kita.png',
                    label: 'Buku Kita',
                    isHighlight: _selectedMenuIndex == 1,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _selectedMenuIndex = 1);
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/katalog_koleksi_buku.png',
                    label: 'Katalog Koleksi Buku',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const CatalogScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/data_buku_&_lokasi_rak.png',
                    label: 'Data Buku & Lokasi Rak',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const BookLocationScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/layanan_jurnal_stielm.png',
                    label: 'Layanan Jurnal STIELM',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const JournalScreen()));
                    },
                  ),

                  _buildMetaDivider(),

                  _buildSectionHeader('Aktivitas Anda'),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/peminjaman_saya.png',
                    label: 'Peminjaman Saya',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const BorrowingScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/riwayat_peminjaman.png',
                    label: 'Riwayat Peminjaman',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const HistoryScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/statistik_literasi.png',
                    label: 'Statistik Literasi',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const ReadingStatsScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/catatan_saya.png',
                    label: 'Catatan Saya',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const MyNotesScreen()));
                    },
                  ),

                  _buildMetaDivider(),

                  _buildSectionHeader('Bantuan & Informasi'),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/hubungi_pak_perpus.png',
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
                    imagePath: 'assets/images/widget_ikon/warta_&_notifikasi.png',
                    label: 'Warta & Notifikasi',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const NotificationsScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/pengaturan_tampilan.png',
                    label: 'Pengaturan Tampilan',
                    onTap: () {
                      Navigator.pop(context);
                      Navigator.push(context, MaterialPageRoute(builder: (context) => const SettingsScreen()));
                    },
                  ),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/tentang_&_hak_cipta.png',
                    label: 'Tentang & Hak Cipta',
                    onTap: () {
                      Navigator.pop(context);
                      _showAboutDialog(context);
                    },
                  ),

                  _buildMetaDivider(),

                  _buildSectionHeader('Login & Keamanan'),
                  _buildModernDrawerItem(
                    imagePath: 'assets/images/widget_ikon/keluar_akun.png',
                    label: 'Keluar Akun',
                    isDestructive: true,
                    onTap: () {
                      Navigator.pop(context);
                      _showLogoutDialog(context, authService);
                    },
                    
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: Color(0xFF64748B),
          letterSpacing: 0.2,
        ),
      ),
    );
  }

  Widget _buildMetaDivider() {
    return Container(
      height: 7,
      margin: const EdgeInsets.symmetric(vertical: 8),
      color: const Color(0xFFE2E8F0).withValues(alpha: 0.65),
    );
  }

  Widget _buildModernDrawerItem({
    IconData? icon,
    String? imagePath,
    required String label,
    required VoidCallback onTap,
    Color? iconColor,
    bool isHighlight = false,
    bool isDestructive = false,
  }) {
    final effectiveColor = isDestructive
        ? const Color(0xFFDC2626)
        : (iconColor ?? (isHighlight ? const Color(0xFF0D5322) : const Color(0xFF0F172A)));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.black.withValues(alpha: 0.05),
        highlightColor: Colors.black.withValues(alpha: 0.03),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
          child: Row(
            children: [
              SizedBox(
                width: 26,
                height: 26,
                child: Center(
                  child: imagePath != null && imagePath.isNotEmpty
                      ? Image.asset(
                          imagePath,
                          width: 26,
                          height: 26,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => Icon(
                            icon ?? Icons.image_not_supported_rounded,
                            size: 24,
                            color: effectiveColor,
                          ),
                        )
                      : Icon(
                          icon ?? Icons.circle,
                          size: 24,
                          color: effectiveColor,
                        ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w600,
                    color: effectiveColor,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                size: 22,
                color: isDestructive
                    ? const Color(0xFFDC2626).withValues(alpha: 0.5)
                    : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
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
                          child: const Icon(Icons.verified_rounded, color: Colors.amber, size: 18),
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
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.military_tech_rounded, color: Color(0xFF0D47A1), size: 22),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Mengetahui Pimpinan',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Kepala UPT Perpustakaan STIELM',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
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
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Konfirmasi Keluar', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await authService.logout();
              if (context.mounted) {
                Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
