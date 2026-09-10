import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/admin_book.dart';
import '../../services/admin_book_service.dart';
import '../../services/admin_service.dart';
import '../../services/announcement_service.dart';

import '../../widgets/admin_book_card.dart';
import '../feed_screen.dart';
import '../login_screen.dart';
import 'admin_add_book.dart';
import 'admin_announcements.dart';
import 'admin_members.dart';
import 'admin_borrowings.dart';
import 'admin_settings.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int _currentIndex = 0;

  final List<Widget> _pages = [
    const AdminDashboardHomeView(),
    const AdminMembersScreen(),
    const AdminBorrowingsScreen(),
    const AdminSettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (idx) {
          setState(() {
            _currentIndex = idx;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            selectedIcon: Icon(Icons.people),
            label: 'Anggota',
          ),
          NavigationDestination(
            icon: Icon(Icons.bookmark_outline),
            selectedIcon: Icon(Icons.bookmark),
            label: 'Peminjaman',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Setelan',
          ),
        ],
      ),
    );
  }
}

class AdminDashboardHomeView extends StatefulWidget {
  const AdminDashboardHomeView({super.key});

  @override
  State<AdminDashboardHomeView> createState() => _AdminDashboardHomeViewState();
}

class _AdminDashboardHomeViewState extends State<AdminDashboardHomeView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadDashboardData();
    });
  }

  Future<void> _loadDashboardData() async {
    final bookService = Provider.of<AdminBookService>(context, listen: false);
    // Panggil fetchAllBooks langsung dari GAS agar list buku tidak pernah kosong
    bookService.fetchAllBooks();
    final announcementService = Provider.of<AnnouncementService>(context, listen: false);
    final adminService = Provider.of<AdminService>(context, listen: false);

    try {
      final fullData = await adminService.loadDashboardFull();
      if (fullData != null) {
        // 1. Ekstrak data buku langsung ke AdminBookService
        List<dynamic>? booksList;
        if (fullData['books'] is List) {
          booksList = fullData['books'];
        } else if (fullData['data'] is Map && fullData['data']['books'] is List) {
          booksList = fullData['data']['books'];
        }

        if (booksList != null) {
          bookService.setBooksFromDashboard(booksList);
        }

        // 2. Ekstrak pengumuman langsung tanpa HTTP request terpisah
        List<dynamic>? annList;
        if (fullData['announcements'] is List) {
          annList = fullData['announcements'];
        } else if (fullData['data'] is Map && fullData['data']['announcements'] is List) {
          annList = fullData['data']['announcements'];
        }

        if (annList != null) {
          announcementService.setAnnouncementsFromDashboard(annList);
        }
      }
    } catch (e) {
      debugPrint("Error load dashboard: $e");
    }
  }

  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari Admin?'),
        content: const Text('Apakah Anda yakin ingin keluar dari mode admin?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          TextButton(
              onPressed: () async {
                final adminService = Provider.of<AdminService>(context, listen: false);
                await adminService.adminLogout();
                if (context.mounted) {
                  Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              child: const Text('Keluar', style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
    );
  }

  void _showEditDialog(BuildContext context, AdminBook book) async {
    final res = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => AdminAddBookScreen(book: book),
      ),
    );
    if (res == true && mounted) {
      _loadDashboardData();
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<AdminBookService>(context);
    final announcementService = Provider.of<AnnouncementService>(context);

    // Hitung per kategori
    final Map<String, int> categoryCount = {};
    for (var b in bookService.books) {
      final cat = (b.category.isEmpty) ? 'Umum' : b.category;
      categoryCount[cat] = (categoryCount[cat] ?? 0) + 1;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Dashboard Admin', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => _loadDashboardData(),
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            tooltip: 'Keluar',
            onPressed: () => _showLogoutConfirmation(context),
          ),
        ],
      ),
      body: bookService.isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Action buttons atas
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final res = await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminAddBookScreen()),
                            );
                            if (res == true) _loadDashboardData();
                          },
                          icon: const Icon(Icons.add_a_photo_rounded, size: 18),
                          label: const Text('Tambah Buku PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D47A1),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const AdminAnnouncementsScreen()),
                            );
                          },
                          icon: const Icon(Icons.campaign_rounded, size: 18),
                          label: const Text('Pengumuman', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF1565C0),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Statistik Card
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEFF6FF),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFDBEAFE)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0D47A1),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.menu_book_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${bookService.books.length}',
                                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                                    ),
                                    const Text('Total Buku', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    const Text('Judul Koleksi', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFFFEDD5)),
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: Colors.orange.shade700,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(Icons.campaign_rounded, color: Colors.white, size: 24),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${announcementService.announcements.length}',
                                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.orange.shade800),
                                    ),
                                    const Text('Pengumuman', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                    const Text('Aktif Tampil', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ========== HUB PENGATUR DASHBOARD PENGGUNA ==========
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFBBDEFB)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: const Icon(Icons.tune_rounded, color: Color(0xFF0D47A1), size: 18),
                                ),
                                const SizedBox(width: 8),
                                const Text(
                                  'Pengatur Fitur Pengguna',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF1E293B)),
                                ),
                              ],
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFA5D6A7)),
                              ),
                              child: const Text(
                                'Live Kontrol',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.green),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const FeedScreen(currentUserName: 'Admin Perpustakaan', currentUserRole: 'Admin', currentUserId: 'admin_master')),
                                  );
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.shield_outlined, size: 18, color: Colors.redAccent),
                                          Spacer(),
                                          Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                        ],
                                      ),
                                      SizedBox(height: 6),
                                      Text('Moderasi Sosial', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      Text('Hapus post / komentar', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('Database dosen & jurnal tersinkronisasi via Apps Script')),
                                  );
                                },
                                borderRadius: BorderRadius.circular(12),
                                child: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(Icons.menu_book_rounded, size: 18, color: Color(0xFF0D47A1)),
                                          Spacer(),
                                          Icon(Icons.arrow_forward_ios, size: 10, color: Colors.grey),
                                        ],
                                      ),
                                      SizedBox(height: 6),
                                      Text('Dosen & Jurnal', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                      Text('Cek arsip perpustakaan', style: TextStyle(fontSize: 10, color: Colors.grey)),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Koleksi per Kategori
                  InkWell(
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                        ),
                        builder: (ctx) => Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Daftar Kategori Buku',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                              ),
                              const SizedBox(height: 12),
                              Flexible(
                                child: ListView(
                                  shrinkWrap: true,
                                  children: categoryCount.entries.map((entry) => ListTile(
                                    leading: const Icon(Icons.bookmark_outline, color: Color(0xFF0D47A1)),
                                    title: Text(entry.key),
                                    trailing: Text('${entry.value} Buku', style: const TextStyle(fontWeight: FontWeight.bold)),
                                  )).toList(),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.03),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.category_rounded, color: Color(0xFF0284C7), size: 22),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Koleksi per Kategori',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${categoryCount.length} Kategori terdaftar dalam sistem',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Buka',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                                ),
                                SizedBox(width: 2),
                                Icon(Icons.arrow_forward_ios_rounded, size: 12, color: Color(0xFF0D47A1)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Daftar Katalog Buku
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '📚 Kelola Katalog Buku',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                      ),
                      Text(
                        '${bookService.books.length} Buku',
                        style: const TextStyle(color: Colors.grey, fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.7,
                    ),
                    itemCount: bookService.books.length,
                    itemBuilder: (context, index) {
                      final book = bookService.books[index];
                      return AdminBookCard(
                        book: book,
                        onEdit: () => _showEditDialog(context, book),
                      );
                    },
                  ),
                ],
              ),
            ),
    );
  }
}









