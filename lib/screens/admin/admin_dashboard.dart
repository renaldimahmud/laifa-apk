import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/admin_service.dart';
import '../../theme/app_theme.dart';
import '../../services/admin_book_service.dart';
import '../../services/announcement_service.dart';
import '../../widgets/admin_book_card.dart';
import '../../models/admin_book.dart';
import 'admin_members.dart';
import 'admin_borrowings.dart';
import 'admin_settings.dart';
import 'admin_add_book.dart';
import 'admin_announcements.dart';
import 'admin_login_screen.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminBookService>(context, listen: false).fetchAllBooks();
      Provider.of<AnnouncementService>(context, listen: false).fetchAnnouncements();
      Provider.of<AdminService>(context, listen: false).fetchDashboardData();
    });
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
            onPressed: () {
              Navigator.pop(context); // Close dialog
              Provider.of<AdminService>(context, listen: false).adminLogout();
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (context) => const AdminLoginScreen()),
              );
            },
            child: const Text('Keluar', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Widget> screens = [
      AdminDashboardHomeView(onLogoutPressed: () => _showLogoutConfirmation(context)),
      const AdminMembersScreen(),
      const AdminBorrowingsScreen(),
      const AdminSettingsScreen(),
    ];

    return Theme(
      data: AppTheme.lightTheme,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (!didPop) {
            _showLogoutConfirmation(context);
          }
        },
        child: Scaffold(
          body: screens[_currentIndex],
          bottomNavigationBar: BottomNavigationBar(
            currentIndex: _currentIndex,
            onTap: (index) => setState(() => _currentIndex = index),
            type: BottomNavigationBarType.fixed,
            selectedItemColor: const Color(0xFF0D47A1),
            unselectedItemColor: Colors.grey,
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
              BottomNavigationBarItem(icon: Icon(Icons.people_rounded), label: 'Anggota'),
              BottomNavigationBarItem(icon: Icon(Icons.book_rounded), label: 'Peminjaman'),
              BottomNavigationBarItem(icon: Icon(Icons.settings_rounded), label: 'Setelan'),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminDashboardHomeView extends StatelessWidget {
  final VoidCallback onLogoutPressed;

  const AdminDashboardHomeView({super.key, required this.onLogoutPressed});

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<AdminBookService>(context);
    final announcementService = Provider.of<AnnouncementService>(context);

    // Calculate category breakdown
    final Map<String, int> categoryCount = {};
    for (var book in bookService.books) {
      final cat = book.category.isNotEmpty ? book.category : 'Lainnya';
      categoryCount[cat] = (categoryCount[cat] ?? 0) + 1;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard Admin'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              bookService.fetchAllBooks();
              announcementService.fetchAnnouncements();
            },
          ),
          IconButton(
            icon: const Icon(Icons.logout_rounded),
            onPressed: onLogoutPressed,
          ),
        ],
      ),
      body: bookService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Action Shortcut Buttons
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final res = await Navigator.push(
                              context,
                              MaterialPageRoute(builder: (context) => const AdminAddBookScreen()),
                            );
                            if (res == true) bookService.fetchAllBooks();
                          },
                          icon: const Icon(Icons.add_a_photo_rounded, size: 18),
                          label: const Text('Tambah Buku PDF', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2E7D32),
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
                              MaterialPageRoute(builder: (context) => const AdminAnnouncementsScreen()),
                            );
                          },
                          icon: const Icon(Icons.campaign_rounded, size: 18),
                          label: const Text('Pengumuman', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0D47A1),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Info Cards
                  Row(
                    children: [
                      Expanded(
                        child: _buildSummaryCard(
                          title: 'Total Buku',
                          value: '${bookService.books.length}',
                          subtitle: 'Judul Koleksi',
                          icon: Icons.auto_stories_rounded,
                          color: Colors.blue.shade800,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _buildSummaryCard(
                          title: 'Pengumuman',
                          value: '${announcementService.announcements.length}',
                          subtitle: 'Aktif Tampil',
                          icon: Icons.campaign_rounded,
                          color: Colors.amber.shade900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Category Breakdown
                  const Text(
                    '📊 Koleksi per Kategori',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: categoryCount.entries.map((e) {
                      return Chip(
                        avatar: CircleAvatar(
                          backgroundColor: const Color(0xFF0D47A1),
                          child: Text('${e.value}', style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ),
                        label: Text(e.key),
                        backgroundColor: Colors.blue.shade50,
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 24),

                  // All Books Grid with Edit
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

  Widget _buildSummaryCard({
    required String title,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(subtitle, style: const TextStyle(fontSize: 10, color: Colors.grey)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showEditDialog(BuildContext context, AdminBook book) {
    final titleController = TextEditingController(text: book.title);
    final authorController = TextEditingController(text: book.author);
    final categoryController = TextEditingController(text: book.category);
    final totalController = TextEditingController(text: book.totalCopies.toString());
    final availableController = TextEditingController(text: book.availableCopies.toString());
    final descController = TextEditingController(text: book.description);
    final coverController = TextEditingController(text: book.coverUrl);
    final pdfController = TextEditingController(text: book.pdfUrl);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit Buku'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTextField(titleController, 'Judul'),
              _buildTextField(authorController, 'Penulis'),
              _buildTextField(categoryController, 'Kategori'),
              _buildTextField(totalController, 'Stok Total', keyboardType: TextInputType.number),
              _buildTextField(availableController, 'Stok Tersedia', keyboardType: TextInputType.number),
              _buildTextField(descController, 'Deskripsi', maxLines: 3),
              _buildTextField(coverController, 'Cover URL'),
              _buildTextField(pdfController, 'PDF URL'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => _showDeleteConfirmation(context, book.id),
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          TextButton(
            onPressed: () async {
              final updatedBook = AdminBook(
                id: book.id,
                title: titleController.text,
                author: authorController.text,
                category: categoryController.text,
                totalCopies: int.tryParse(totalController.text) ?? 0,
                availableCopies: int.tryParse(availableController.text) ?? 0,
                description: descController.text,
                coverUrl: coverController.text,
                pdfUrl: pdfController.text,
              );
              final success = await Provider.of<AdminBookService>(context, listen: false).updateBook(updatedBook);
              if (success && context.mounted) {
                Navigator.pop(context);
                Provider.of<AdminBookService>(context, listen: false).fetchAllBooks();
              }
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, {TextInputType? keyboardType, int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }

  void _showDeleteConfirmation(BuildContext context, String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Buku?'),
        content: const Text('Data buku akan dihapus permanen dari sistem.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          TextButton(
            onPressed: () async {
              final success = await Provider.of<AdminBookService>(context, listen: false).deleteBook(id);
              if (success && context.mounted) {
                Navigator.pop(context);
                Navigator.pop(context);
                Provider.of<AdminBookService>(context, listen: false).fetchAllBooks();
              }
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}




