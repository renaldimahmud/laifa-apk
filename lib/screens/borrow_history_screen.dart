import '../constants/api_constants.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:provider/provider.dart';
import '../services/auth_service.dart';

class BorrowHistoryScreen extends StatefulWidget {
  const BorrowHistoryScreen({super.key});

  @override
  State<BorrowHistoryScreen> createState() => _BorrowHistoryScreenState();
}

class _BorrowHistoryScreenState extends State<BorrowHistoryScreen> with AutomaticKeepAliveClientMixin {
  static const String apiUrl = ApiConstants.gasMainUrl;

  // CACHE STATIS BERDASARKAN NPM: Memastikan data tersimpan aman per akun
  static final Map<String, List<dynamic>> _cachedHistoryByNpm = {};

  List<dynamic> _history = [];
  bool _isLoading = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final npm = Provider.of<AuthService>(context, listen: false).currentNpm ?? '';
      if (npm.isNotEmpty && _cachedHistoryByNpm.containsKey(npm) && _cachedHistoryByNpm[npm]!.isNotEmpty) {
        setState(() {
          _history = List.from(_cachedHistoryByNpm[npm]!);
          _isLoading = false;
        });
      } else {
        _fetchHistory();
      }
    });
  }

  Future<void> _fetchHistory({bool forceRefresh = false}) async {
    final npm = Provider.of<AuthService>(context, listen: false).currentNpm;
    if (npm == null || npm.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    if (_history.isEmpty || forceRefresh) {
      setState(() => _isLoading = true);
    }

    final client = http.Client();
    try {
      var response = await client.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'get_user_history',
          'npm': npm,
        }),
      ).timeout(const Duration(seconds: 25));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final loc = response.headers['location'];
        if (loc != null) {
          response = await client.get(Uri.parse(loc)).timeout(const Duration(seconds: 20));
        }
      }

      if (response.statusCode == 200) {
        final res = jsonDecode(response.body);
        if (res['success'] == true && res['data'] != null) {
          final fetchedData = res['data'] is List ? res['data'] : [];
          _cachedHistoryByNpm[npm] = fetchedData;

          if (mounted) {
            setState(() {
              _history = fetchedData;
            });
          }
        }
      }
    } catch (_) {
      if (_cachedHistoryByNpm.containsKey(npm) && _history.isEmpty) {
        _history = List.from(_cachedHistoryByNpm[npm]!);
      }
    } finally {
      client.close();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Riwayat Peminjaman', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => _fetchHistory(forceRefresh: true),
          ),
        ],
      ),
      body: _isLoading && _history.isEmpty
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
          : RefreshIndicator(
              color: const Color(0xFF0D47A1),
              onRefresh: () => _fetchHistory(forceRefresh: true),
              child: _history.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.history_rounded, size: 64, color: Colors.grey),
                              SizedBox(height: 12),
                              Text(
                                'Belum ada riwayat peminjaman buku.',
                                style: TextStyle(color: Colors.grey, fontSize: 14, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      itemCount: _history.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final item = _history[index];
                        return _buildHistoryCard(item);
                      },
                    ),
            ),
    );
  }

  Widget _buildHistoryCard(dynamic item) {
    final title = (item['title'] ?? item['book_title'] ?? item['judul'] ?? 'Buku Tanpa Judul').toString();
    final borrowDate = (item['borrow_date'] ?? item['tanggal_pinjam'] ?? '-').toString();
    final returnDate = (item['return_date'] ?? item['tanggal_kembali'] ?? '-').toString();
    final status = (item['status'] ?? 'returned').toString().toLowerCase();

    Color statusColor;
    String statusText;

    if (status == 'dipinjam' || status == 'borrowed' || status == 'active') {
      statusColor = Colors.blue.shade700;
      statusText = 'Sedang Dipinjam';
    } else if (status == 'overdue' || status == 'terlambat') {
      statusColor = Colors.red.shade700;
      statusText = 'Terlambat';
    } else {
      statusColor = Colors.green.shade700;
      statusText = 'Selesai Dikembalikan';
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E293B).withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: statusColor, width: 0.8),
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
            const Divider(height: 20, color: Color(0xFFF1F5F9)),
            Row(
              children: [
                Icon(Icons.calendar_today_rounded, size: 14, color: Colors.grey.shade500),
                const SizedBox(width: 6),
                Text(
                  'Pinjam: $borrowDate',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
                const Spacer(),
                Icon(Icons.event_available_rounded, size: 14, color: Colors.grey.shade500),
                const SizedBox(width: 6),
                Text(
                  'Kembali: $returnDate',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
