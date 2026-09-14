import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/borrowing_service.dart';
import '../services/auth_service.dart';
import '../models/borrowing.dart';

class BorrowingScreen extends StatefulWidget {
  const BorrowingScreen({super.key});

  @override
  State<BorrowingScreen> createState() => _BorrowingScreenState();
}

class _BorrowingScreenState extends State<BorrowingScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadBorrowings();
    });
  }

  Future<void> _loadBorrowings() async {
    final npm = Provider.of<AuthService>(context, listen: false).currentNpm;
    if (npm != null) {
      await Provider.of<BorrowingService>(context, listen: false).fetchBorrowings(npm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final borrowingService = Provider.of<BorrowingService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Peminjaman Saya'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: borrowingService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              color: const Color(0xFF0D47A1),
              onRefresh: _loadBorrowings,
              child: borrowingService.borrowings.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'Belum ada data peminjaman.',
                            style: TextStyle(fontSize: 14, color: Colors.grey),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      itemCount: borrowingService.borrowings.length,
                      itemBuilder: (context, index) {
                        return _buildBorrowingCard(borrowingService.borrowings[index]);
                      },
                    ),
            ),
    );
  }

  Widget _buildBorrowingCard(Borrowing borrowing) {
    Color statusColor;
    String statusText;

    switch (borrowing.status) {
      case 'returned':
        statusColor = Colors.grey;
        statusText = 'Dikembalikan';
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
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    borrowing.bookTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(color: statusColor, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            Row(
              children: [
                const Icon(Icons.calendar_today, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Text('Pinjam: ${borrowing.borrowDate.toString().split(' ')[0]}', style: const TextStyle(fontSize: 13)),
                const Spacer(),
                const Icon(Icons.event_busy, size: 16, color: Colors.grey),
                const SizedBox(width: 8),
                Text('Batas: ${borrowing.dueDate.toString().split(' ')[0]}', style: const TextStyle(fontSize: 13)),
              ],
            ),
            const SizedBox(height: 12),
            if (borrowing.status == 'active' || borrowing.status == 'overdue')
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    borrowing.daysLeft > 0
                        ? 'Tersisa ${borrowing.daysLeft} hari lagi'
                        : borrowing.daysOverdue > 0
                            ? 'Telat ${borrowing.daysOverdue} hari'
                            : 'Batas hari ini',
                    style: TextStyle(
                      color: borrowing.daysOverdue > 0 ? Colors.red : Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.amber.shade300),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline, size: 14, color: Colors.amber.shade900),
                        const SizedBox(width: 4),
                        Text(
                          'Kembalikan ke petugas',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            if (borrowing.status == 'returned')
              Text(
                'Dikembalikan pada: ${borrowing.returnDate != null ? borrowing.returnDate.toString().split(' ')[0] : '-'}',
                style: const TextStyle(color: Colors.grey, fontStyle: FontStyle.italic),
              ),
          ],
        ),
      ),
    );
  }
}
