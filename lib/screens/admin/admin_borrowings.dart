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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminService>(context, listen: false).fetchAllBorrowings();
    });
  }

  @override
  Widget build(BuildContext context) {
    final adminService = Provider.of<AdminService>(context);

    List<Borrowing> filtered = adminService.allBorrowings.where((b) {
      if (_statusFilter == 'Semua') return true;
      if (_statusFilter == 'Aktif') return b.status == 'active';
      if (_statusFilter == 'Terlambat') return b.status == 'overdue';
      if (_statusFilter == 'Kembali') return b.status == 'returned';
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('📖 Kelola Peminjaman'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle),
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
            icon: const Icon(Icons.refresh),
            onPressed: () => adminService.fetchAllBorrowings(),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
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
          Expanded(
            child: adminService.isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? const Center(
                        child: Text('Tidak ada data peminjaman.', style: TextStyle(color: Colors.grey)),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) => _buildBorrowingCard(filtered[index], adminService),
                      ),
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
      selectedColor: const Color(0xFF0D47A1).withOpacity(0.2),
      checkmarkColor: const Color(0xFF0D47A1),
    );
  }

  Widget _buildBorrowingCard(Borrowing borrowing, AdminService adminService) {
    Color statusColor;
    String statusText;

    switch (borrowing.status) {
      case 'returned':
        statusColor = Colors.grey;
        statusText = 'Kembali';
        break;
      case 'overdue':
        statusColor = Colors.red;
        statusText = 'Terlambat';
        break;
      default:
        statusColor = Colors.green;
        statusText = 'Aktif';
    }

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      elevation: 2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    borrowing.bookTitle,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Peminjam: ${borrowing.studentNpm}',
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.event, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  'Pinjam: ${_formatDate(borrowing.borrowDate)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(width: 16),
                const Icon(Icons.event_busy, size: 14, color: Colors.grey),
                const SizedBox(width: 4),
                Text(
                  'Jatuh Tempo: ${_formatDate(borrowing.dueDate)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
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
                      color: borrowing.daysOverdue > 0 ? Colors.red : Colors.orange,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _handleReturn(borrowing.id, adminService),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Kembalikan'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0D47A1),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
            if (borrowing.status == 'returned')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  'Dikembalikan pada: ${_formatDate(borrowing.returnDate)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime? date) {
    if (date == null) return '-';
    return '${date.day}/${date.month}/${date.year}';
  }

  void _handleReturn(String id, AdminService adminService) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Kembalikan Buku?'),
        content: const Text('Apakah Anda yakin mahasiswa sudah mengembalikan buku ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Ya, Kembali'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final success = await adminService.returnBook(id);
      if (success && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Buku berhasil dikembalikan'),
            backgroundColor: Colors.green,
          ),
        );
        adminService.fetchAllBorrowings();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('❌ Gagal mengembalikan buku'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}



