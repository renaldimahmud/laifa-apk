import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../../services/announcement_service.dart';
import '../../models/announcement.dart';

class AdminAddAnnouncementScreen extends StatefulWidget {
  final Announcement? announcement;

  const AdminAddAnnouncementScreen({super.key, this.announcement});

  @override
  State<AdminAddAnnouncementScreen> createState() => _AdminAddAnnouncementScreenState();
}

class _AdminAddAnnouncementScreenState extends State<AdminAddAnnouncementScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _titleController;
  late TextEditingController _contentController;
  late String _priority;
  late DateTime _selectedDate;

  static const List<String> _priorityOptions = ['Tinggi', 'Sedang', 'Biasa'];

  String _normalizePriority(String? input) {
    if (input == null) return 'Biasa';
    final lower = input.toLowerCase().trim();
    if (lower == 'tinggi' || lower == 'high' || lower == '1') return 'Tinggi';
    if (lower == 'sedang' || lower == 'medium' || lower == '2') return 'Sedang';
    if (lower == 'biasa' || lower == 'low' || lower == '3') return 'Biasa';
    return 'Biasa';
  }

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController(text: widget.announcement?.title ?? '');
    _contentController = TextEditingController(text: widget.announcement?.content ?? '');
    _priority = _normalizePriority(widget.announcement?.priority);
    
    if (widget.announcement?.date != null && widget.announcement!.date.isNotEmpty) {
      try {
        _selectedDate = DateTime.parse(widget.announcement!.date);
      } catch (_) {
        _selectedDate = DateTime.now();
      }
    } else {
      _selectedDate = DateTime.now();
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    final service = Provider.of<AnnouncementService>(context, listen: false);
    final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);

    final item = Announcement(
      id: widget.announcement?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleController.text.trim(),
      content: _contentController.text.trim(),
      date: dateStr,
      priority: _priority,
    );

    bool success;
    if (widget.announcement == null) {
      success = await service.addAnnouncement(item);
    } else {
      success = await service.updateAnnouncement(item);
    }

    if (mounted) {
      if (success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🎉 Pengumuman berhasil disimpan!'),
            backgroundColor: Colors.green,
          ),
        );
        Navigator.pop(context, true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(service.errorMessage ?? 'Gagal menyimpan pengumuman'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AnnouncementService>(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.announcement == null ? 'Tambah Pengumuman' : 'Edit Pengumuman'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informasi Pengumuman',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _titleController,
                decoration: InputDecoration(
                  labelText: 'Judul Pengumuman *',
                  prefixIcon: const Icon(Icons.title_rounded),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Judul pengumuman harus diisi' : null,
              ),
              const SizedBox(height: 16),

              TextFormField(
                controller: _contentController,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: 'Isi Pengumuman *',
                  prefixIcon: const Icon(Icons.article_rounded),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                validator: (v) => v == null || v.trim().isEmpty ? 'Isi pengumuman harus diisi' : null,
              ),
              const SizedBox(height: 16),

              DropdownButtonFormField<String>(
                initialValue: _priority,
                decoration: InputDecoration(
                  labelText: 'Prioritas *',
                  prefixIcon: const Icon(Icons.flag_rounded),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
                items: _priorityOptions
                    .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                    .toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _priority = val);
                },
              ),
              const SizedBox(height: 16),

              InkWell(
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2030),
                  );
                  if (date != null) setState(() => _selectedDate = date);
                },
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Tanggal: ${DateFormat('yyyy-MM-dd').format(_selectedDate)}'),
                      const Icon(Icons.calendar_today_rounded, color: Color(0xFF0D47A1)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 32),

              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton(
                  onPressed: service.isLoading ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D47A1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: service.isLoading
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Text('Simpan Pengumuman', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}




