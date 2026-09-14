import '../constants/api_constants.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key});

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  static const String apiUrl = ApiConstants.gasMainUrl;

  List<dynamic> _journals = [];
  List<dynamic> _filteredJournals = [];
  bool _isLoading = true;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _fetchJournals();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchJournals() async {
    setState(() => _isLoading = true);
    final client = http.Client();
    try {
      var response = await client.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_journals'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final loc = response.headers['location'];
        if (loc != null) {
          response = await client.get(Uri.parse(loc));
        }
      }

      if (response.statusCode == 200) {
        final res = jsonDecode(response.body);
        if (res['success'] == true && res['data'] != null) {
          _journals = res['data'] is List ? res['data'] : [];
          _filter(_searchCtrl.text);
        }
      }
    } catch (_) {} finally {
      client.close();
    }
    if (mounted) setState(() => _isLoading = false);
  }

  void _filter(String query) {
    setState(() {
      if (query.trim().isEmpty) {
        _filteredJournals = List.from(_journals);
      } else {
        final q = query.trim().toLowerCase();
        _filteredJournals = _journals.where((j) {
          final t = (j['title'] ?? '').toString().toLowerCase();
          final a = (j['author'] ?? '').toString().toLowerCase();
          final c = (j['category'] ?? '').toString().toLowerCase();
          return t.contains(q) || a.contains(q) || c.contains(q);
        }).toList();
      }
    });
  }

  Future<void> _openPdf(String? rawUrl) async {
    final url = rawUrl?.trim();
    if (url == null || url.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tautan dokumen jurnal tidak tersedia')),
        );
      }
      return;
    }

    final uri = Uri.tryParse(url);
    if (uri == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Format tautan jurnal tidak valid')),
        );
      }
      return;
    }

    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka aplikasi pembaca PDF')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Layanan Jurnal STIELM', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: _fetchJournals,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            decoration: const BoxDecoration(
              color: Color(0xFF0D47A1),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
            ),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _filter,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Cari judul, penulis, atau kategori jurnal...',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                prefixIcon: const Icon(Icons.search, color: Color(0xFF0D47A1)),
                suffixIcon: _searchCtrl.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                        onPressed: () {
                          _searchCtrl.clear();
                          _filter('');
                        },
                      )
                    : null,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
                : RefreshIndicator(
                    color: const Color(0xFF0D47A1),
                    onRefresh: _fetchJournals,
                    child: _filteredJournals.isEmpty
                        ? ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: const [
                              SizedBox(height: 120),
                              Center(
                                child: Text(
                                  'Belum ada arsip jurnal ditemukan.',
                                  style: TextStyle(color: Colors.grey, fontSize: 14),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            itemCount: _filteredJournals.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final item = _filteredJournals[index];
                              final title = (item['title'] ?? '-').toString();
                              final author = (item['author'] ?? '-').toString();
                              final year = (item['year'] ?? '-').toString();
                              final category = (item['category'] ?? '-').toString();
                              final pdfUrl = item['pdf_url']?.toString();

                              return Card(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                elevation: 1.5,
                                child: ListTile(
                                  contentPadding: const EdgeInsets.all(12),
                                  leading: CircleAvatar(
                                    backgroundColor: const Color(0xFF0D47A1).withValues(alpha: 0.1),
                                    child: const Icon(Icons.article_rounded, color: Color(0xFF0D47A1)),
                                  ),
                                  title: Text(
                                    title,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 6),
                                    child: Text(
                                      'Penulis: $author\nTahun: $year • Kategori: $category',
                                      style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.35),
                                    ),
                                  ),
                                  trailing: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF0D47A1),
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    icon: const Icon(Icons.download_rounded, size: 16),
                                    label: const Text('Buka', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                    onPressed: () => _openPdf(pdfUrl),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
