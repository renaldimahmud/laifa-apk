import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../services/borrowing_service.dart';
import '../models/borrowing.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final npm = Provider.of<AuthService>(context, listen: false).currentNpm;
      if (npm != null) {
        Provider.of<BorrowingService>(context, listen: false).fetchBorrowings(npm);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final borrowingService = Provider.of<BorrowingService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Peminjaman'),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              final npm = Provider.of<AuthService>(context, listen: false).currentNpm;
              if (npm != null) {
                borrowingService.fetchBorrowings(npm);
              }
            },
          ),
        ],
      ),
      body: borrowingService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : borrowingService.borrowings.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.history_edu_rounded, size: 80, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      const Text(
                        'Belum ada riwayat peminjaman',
                        style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 40),
                        child: Text(
                          'Buku fisik yang Anda pinjam akan tercatat secara otomatis di sini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: borrowingService.borrowings.length,
                  itemBuilder: (context, index) {
                    final item = borrowingService.borrowings[index];
                    return _buildHistoryCard(item);
                  },
                ),
    );
  }

  Widget _buildHistoryCard(Borrowing item) {
    Color statusColor;
    String statusText;

    switch (item.status.toLowerCase()) {
      case 'returned':
        statusColor = Colors.grey.shade700;
        statusText = 'Dikembalikan';
        break;
      case 'overdue':
        statusColor = Colors.red;
        statusText = 'Terlambat';
        break;
      default:
        statusColor = Colors.green;
        statusText = 'Aktif Dipinjam';
    }

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                    item.bookTitle,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: statusColor),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                const Icon(Icons.calendar_today_rounded, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Text('Tgl Pinjam: ${item.borrowDate.toString().split(' ')[0]}', style: const TextStyle(fontSize: 12, color: Colors.black87)),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.event_busy_rounded, size: 14, color: Colors.grey),
                const SizedBox(width: 6),
                Text('Batas Kembali: ${item.dueDate.toString().split(' ')[0]}', style: const TextStyle(fontSize: 12, color: Colors.black87)),
              ],
            ),
            if (item.returnDate != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.check_circle_outline_rounded, size: 14, color: Colors.green),
                  const SizedBox(width: 6),
                  Text('Dikembalikan pada: ${item.returnDate.toString().split(' ')[0]}', style: const TextStyle(fontSize: 12, color: Colors.green, fontWeight: FontWeight.w600)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}




