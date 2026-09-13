import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/admin_service.dart';
import '../../models/borrowing.dart';
import 'admin_add_borrowing.dart';

class AdminBorrowingsScreen extends StatefulWidget {
  const AdminBorrowingsScreen({super.key});

  @override
  State<AdminBorrowingsScreen> createState() => _AdminBorrowingsScreenState();
}

class _AdminBorrowingsScreenState extends State<AdminBorrowingsScreen> {
  String _statusFilter = 'Semua';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminService>(context, listen: false).fetchAllBorrowings();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDate(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _handleReturn(String borrowingId, AdminService adminService) async {
    final messenger = ScaffoldMessenger.of(context);
    final success = await adminService.returnBook(borrowingId);
    if (success) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Buku berhasil dikembalikan!'),
          backgroundColor: Colors.green,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Gagal memproses pengembalian'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _showBorrowingDetailDrawer(BuildContext context, Borrowing b, AdminService adminService) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        final borrowerDisplay = b.studentName.isNotEmpty
            ? '${b.studentName} (${b.studentNpm.isNotEmpty ? b.studentNpm : "-"})'
            : (b.studentNpm.isNotEmpty ? b.studentNpm : 'Mahasiswa');

        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Kelola Peminjaman',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.grey),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(height: 12),
              const SizedBox(height: 8),

              // Rincian Buku & Peminjam
              Text(
                b.bookTitle,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 16, color: Color(0xFF64748B)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Peminjam: $borrowerDisplay',
                      style: const TextStyle(fontSize: 13, color: Color(0xFF334155), fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.tag_rounded, size: 16, color: Color(0xFF64748B)),
                  const SizedBox(width: 6),
                  Text('ID: ${b.id}', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                ],
              ),
              const SizedBox(height: 12),

              // Jadwal Tanggal
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    Column(
                      children: [
                        const Text('Tgl Pinjam', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        const SizedBox(height: 2),
                        Text(_formatDate(b.borrowDate), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                    Container(height: 24, width: 1, color: const Color(0xFFCBD5E1)),
                    Column(
                      children: [
                        const Text('Jatuh Tempo', style: TextStyle(fontSize: 11, color: Colors.grey)),
                        const SizedBox(height: 2),
                        Text(_formatDate(b.dueDate), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                      ],
                    ),
                    if (b.returnDate != null) ...[
                      Container(height: 24, width: 1, color: const Color(0xFFCBD5E1)),
                      Column(
                        children: [
                          const Text('Tgl Kembali', style: TextStyle(fontSize: 11, color: Colors.grey)),
                          const SizedBox(height: 2),
                          Text(_formatDate(b.returnDate!), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Colors.green)),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Tombol-tombol Aksi
              if (b.status == 'active' || b.status == 'overdue') ...[
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      _handleReturn(b.id, adminService);
                    },
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                    label: const Text('Tandai Sudah Dikembalikan'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D47A1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _showDeleteConfirmation(context, b, adminService);
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                  label: const Text('Hapus Data Peminjaman', style: TextStyle(color: Colors.red)),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Colors.red),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showDeleteConfirmation(BuildContext context, Borrowing b, AdminService adminService) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Peminjaman?'),
        content: Text('Apakah Anda yakin ingin menghapus data peminjaman buku "${b.bookTitle}"? Tindakan ini tidak dapat dibatalkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
                          // Tutup bottom sheet seketika
                          Navigator.pop(context);
                          final messenger = ScaffoldMessenger.of(context);

                          // Tampilkan konfirmasi instan di layar
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Data peminjaman berhasil dihapus'),
                              backgroundColor: Colors.green,
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );

                          // Sinkronisasi ke GAS di latar belakang tanpa memblokir UI
                          adminService.deleteBorrowing(b.id).then((success) {
                            if (!success) {
                              messenger.showSnackBar(
                                const SnackBar(
                                  content: Text('Gagal sinkronisasi ke server. Data dikembalikan.'),
                                  backgroundColor: Colors.red,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            }
                          });
                        },
                        child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label) {
    return FilterChip(
      label: Text(label),
      selected: _statusFilter == label,
      onSelected: (selected) {
        setState(() => _statusFilter = label);
      },
      selectedColor: const Color(0xFF0D47A1).withValues(alpha: 0.15),
      checkmarkColor: const Color(0xFF0D47A1),
      labelStyle: TextStyle(
        color: _statusFilter == label ? const Color(0xFF0D47A1) : const Color(0xFF475569),
        fontWeight: _statusFilter == label ? FontWeight.bold : FontWeight.normal,
        fontSize: 12.5,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  Widget _buildBorrowingCard(Borrowing borrowing, AdminService adminService) {
    Color statusColor;
    String statusText;

    switch (borrowing.status) {
      case 'returned':
        statusColor = const Color(0xFF64748B);
        statusText = 'Kembali';
        break;
      case 'overdue':
        statusColor = const Color(0xFFDC2626);
        statusText = 'Terlambat';
        break;
      default:
        statusColor = const Color(0xFF16A34A);
        statusText = 'Aktif';
    }

    final borrowerDisplay = borrowing.studentName.isNotEmpty
        ? '${borrowing.studentName} (${borrowing.studentNpm.isNotEmpty ? borrowing.studentNpm : "-"})'
        : (borrowing.studentNpm.isNotEmpty ? borrowing.studentNpm : 'Mahasiswa');

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showBorrowingDetailDrawer(context, borrowing, adminService),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      borrowing.bookTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14.5,
                        color: Color(0xFF0F172A),
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.person_outline_rounded, size: 14, color: Color(0xFF64748B)),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      'Peminjam: $borrowerDisplay',
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF475569)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Icon(Icons.calendar_today_rounded, size: 13, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 4),
                  Text(
                    'Pinjam: ${_formatDate(borrowing.borrowDate)}',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.event_busy_rounded, size: 13, color: Color(0xFF94A3B8)),
                  const SizedBox(width: 4),
                  Text(
                    'Jatuh Tempo: ${_formatDate(borrowing.dueDate)}',
                    style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                  ),
                ],
              ),
              if (borrowing.status == 'returned' && borrowing.returnDate != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Dikembalikan pada: ${_formatDate(borrowing.returnDate!)}',
                  style: const TextStyle(fontSize: 11, color: Color(0xFF16A34A), fontStyle: FontStyle.italic),
                ),
              ],
              if (borrowing.status == 'active' || borrowing.status == 'overdue') ...[
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      borrowing.daysLeft > 0
                          ? 'Tersisa ${borrowing.daysLeft} hari'
                          : borrowing.daysOverdue > 0
                              ? 'Telat ${borrowing.daysOverdue} hari'
                              : 'Jatuh tempo hari ini',
                      style: TextStyle(
                        color: borrowing.daysOverdue > 0 ? Colors.red : Colors.orange.shade800,
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                      ),
                    ),
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Kelola', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
                        SizedBox(width: 2),
                        Icon(Icons.arrow_forward_ios_rounded, size: 10, color: Color(0xFF0D47A1)),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final adminService = Provider.of<AdminService>(context);

    List<Borrowing> filtered = adminService.allBorrowings.where((b) {
      // 1. Filter Status
      if (_statusFilter == 'Aktif' && b.status != 'active') return false;
      if (_statusFilter == 'Terlambat' && b.status != 'overdue') return false;
      if (_statusFilter == 'Kembali' && b.status != 'returned') return false;

      // 2. Filter Search Query (NPM, Nama, atau Judul Buku)
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchTitle = b.bookTitle.toLowerCase().contains(query);
        final matchNpm = b.studentNpm.toLowerCase().contains(query);
        final matchName = b.studentName.toLowerCase().contains(query);
        if (!matchTitle && !matchNpm && !matchName) return false;
      }

      return true;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Kelola Peminjaman', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'Tambah Peminjaman',
            onPressed: () async {
              final result = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AdminAddBorrowingScreen()),
              );
              if (result == true) {
                adminService.fetchAllBorrowings();
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => adminService.fetchAllBorrowings(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _searchController,
              onChanged: (val) => setState(() => _searchQuery = val.trim()),
              decoration: InputDecoration(
                hintText: 'Cari berdasarkan nama, NPM, atau judul...',
                hintStyle: const TextStyle(fontSize: 12.5, color: Colors.grey),
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF64748B)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF0D47A1), width: 1.5),
                ),
              ),
            ),
          ),

          // Status Filter Chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildFilterChip('Semua'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Aktif'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Terlambat'),
                  const SizedBox(width: 8),
                  _buildFilterChip('Kembali'),
                ],
              ),
            ),
          ),

          // List Data
          Expanded(
            child: adminService.isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
                : filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.inbox_rounded, size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text(
                              _searchQuery.isNotEmpty ? 'Data peminjaman tidak ditemukan.' : 'Tidak ada data peminjaman.',
                              style: const TextStyle(color: Colors.grey, fontSize: 13),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.only(bottom: 24, top: 4),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) => _buildBorrowingCard(filtered[index], adminService),
                      ),
          ),
        ],
      ),
    );
  }
}
