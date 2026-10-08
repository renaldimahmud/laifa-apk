import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';

class KemahasiswaanScreen extends StatefulWidget {
  const KemahasiswaanScreen({super.key});

  @override
  State<KemahasiswaanScreen> createState() => _KemahasiswaanScreenState();
}

class _KemahasiswaanScreenState extends State<KemahasiswaanScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _docs = [];
  String _selectedCategory = 'Semua';

  final List<String> _categories = ['Semua', 'AD/ART', 'Pedoman', 'Dokumentasi'];

  @override
  void initState() {
    super.initState();
    _fetchDocs();
  }

  Future<void> _fetchDocs() async {
    setState(() => _isLoading = true);
    try {
      final res = await Supabase.instance.client
          .from('kemahasiswaan_docs')
          .select()
          .order('created_at', ascending: false);
      setState(() {
        _docs = List<Map<String, dynamic>>.from(res);
      });
    } catch (e) {
      debugPrint('Error fetch kemahasiswaan: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _openFile(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tidak dapat membuka dokumen ini.')),
        );
      }
    }
  }

  void _showAddDocDialog(BuildContext dialogCtx, AuthService auth) {
    final titleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    String category = 'AD/ART';
    bool isSubmitting = false;

    showModalBottomSheet(
      context: dialogCtx,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            left: 20,
            right: 20,
            top: 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Unggah Dokumen Kampus (Dosen)', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
              const SizedBox(height: 12),
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Judul Dokumen (Misal: AD/ART BEM 2026)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Kategori Dokumen', border: OutlineInputBorder()),
                items: ['AD/ART', 'Pedoman', 'Dokumentasi']
                    .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setModalState(() => category = val);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: urlCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tautan Berkas / Link PDF (Google Drive/Cloud)',
                  border: OutlineInputBorder(),
                  hintText: 'https://...',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Deskripsi Singkat', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0D47A1), foregroundColor: Colors.white),
                  onPressed: isSubmitting
                      ? null
                      : () async {
                          if (titleCtrl.text.trim().isEmpty || urlCtrl.text.trim().isEmpty) {
                            ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Judul dan Tautan berkas wajib diisi!')));
                            return;
                          }
                          setModalState(() => isSubmitting = true);
                          try {
                            await Supabase.instance.client.from('kemahasiswaan_docs').insert({
                              'judul': titleCtrl.text.trim(),
                              'kategori': category,
                              'deskripsi': descCtrl.text.trim(),
                              'file_url': urlCtrl.text.trim(),
                              'uploaded_by_npm': auth.currentNpm ?? '',
                              'uploaded_by_nama': auth.currentNama ?? 'Dosen',
                            });
                            if (ctx.mounted) Navigator.pop(ctx);
                            _fetchDocs();
                          } catch (e) {
                            setModalState(() => isSubmitting = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
                            }
                          }
                        },
                  icon: isSubmitting ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.cloud_upload_rounded),
                  label: Text(isSubmitting ? 'Menyimpan...' : 'Simpan & Publikasikan'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthService>(context);
    final isDosen = (auth.currentRole?.toLowerCase() == 'dosen') ||
        (auth.currentNpm != null && (auth.currentNpm!.trim().length == 4 || auth.currentNpm!.trim().length >= 10));

    final filteredDocs = _selectedCategory == 'Semua'
        ? _docs
        : _docs.where((d) => (d['kategori'] ?? '') == _selectedCategory).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Kemahasiswaan & AD/ART', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      floatingActionButton: isDosen
          ? FloatingActionButton.extended(
              onPressed: () => _showAddDocDialog(context, auth),
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_circle_outline_rounded),
              label: const Text('Tambah Berkas'),
            )
          : null,
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: Colors.white,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: isSelected,
                      label: Text(cat),
                      selectedColor: const Color(0xFF0D47A1).withValues(alpha: 0.15),
                      checkmarkColor: const Color(0xFF0D47A1),
                      labelStyle: TextStyle(
                        color: isSelected ? const Color(0xFF0D47A1) : Colors.grey.shade700,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                      onSelected: (_) => setState(() => _selectedCategory = cat),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filteredDocs.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.folder_open_rounded, size: 64, color: Colors.grey.shade400),
                            const SizedBox(height: 12),
                            Text('Belum ada dokumen di kategori ini', style: TextStyle(color: Colors.grey.shade600)),
                          ],
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _fetchDocs,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filteredDocs.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (ctx, idx) {
                            final doc = filteredDocs[idx];
                            final judul = doc['judul'] ?? 'Dokumen Tanpa Judul';
                            final kat = doc['kategori'] ?? 'AD/ART';
                            final uploader = doc['uploaded_by_nama'] ?? 'Dosen';
                            final fileUrl = doc['file_url'] ?? '';

                            return Container(
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: ListTile(
                                leading: Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: const Icon(Icons.picture_as_pdf_rounded, color: Colors.red, size: 28),
                                ),
                                title: Text(judul, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const SizedBox(height: 4),
                                    Text('Kategori: $kat • Oleh: $uploader', style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                                  ],
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.open_in_new_rounded, color: Color(0xFF0D47A1)),
                                  onPressed: () => _openFile(fileUrl),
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
