import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/settings_service.dart';
import '../../models/app_settings.dart';

class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  late AppSettings _settings;

  final Map<String, String> _componentLabels = {
    'announcements': 'Banner Pengumuman 📢',
    'slideshow': 'Slideshow Gambar 🖼️',
    'search': 'Kolom Pencarian 🔍',
    'filter': 'Filter Kategori & Urutan 🏷️',
    'book_list': 'Daftar Katalog Buku 📚',
  };

  @override
  void initState() {
    super.initState();
    final settingsService = Provider.of<SettingsService>(context, listen: false);
    _settings = AppSettings.fromJson(settingsService.appSettings.toJson());
  }

  void _save() {
    Provider.of<SettingsService>(context, listen: false).updateAppSettings(_settings);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎉 Pengaturan tampilan anggota berhasil disimpan!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pengaturan Tampilan Anggota'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.save_rounded),
            onPressed: _save,
            tooltip: 'Simpan Pengaturan',
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildSectionHeader('🎨 Gaya & Latar Belakang'),
            SwitchListTile(
              title: const Text('Gunakan Background Gradient'),
              subtitle: const Text('Aktifkan latar gradasi warna STIELM'),
              value: _settings.useGradient,
              onChanged: (val) => setState(() => _settings.useGradient = val),
            ),
            const Divider(),

            _buildSectionHeader('🎛️ Komponen Tampilan (On / Off)'),
            SwitchListTile(
              title: const Text('Pengumuman'),
              value: _settings.showAnnouncements,
              onChanged: (val) => setState(() => _settings.showAnnouncements = val),
            ),
            SwitchListTile(
              title: const Text('Slideshow Gambar'),
              value: _settings.showSlideshow,
              onChanged: (val) => setState(() => _settings.showSlideshow = val),
            ),
            SwitchListTile(
              title: const Text('Search Bar'),
              value: _settings.showSearchBar,
              onChanged: (val) => setState(() => _settings.showSearchBar = val),
            ),
            SwitchListTile(
              title: const Text('Filter Kategori & Sort'),
              value: _settings.showCategoryFilter,
              onChanged: (val) => setState(() => _settings.showCategoryFilter = val),
            ),
            const Divider(),

            _buildSectionHeader('📱 Tampilan Katalog Buku'),
            ListTile(
              title: const Text('Mode Tampilan Buku'),
              trailing: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'grid', label: Text('Grid')),
                  ButtonSegment(value: 'list', label: Text('List')),
                ],
                selected: {_settings.viewMode},
                onSelectionChanged: (set) => setState(() => _settings.viewMode = set.first),
              ),
            ),
            if (_settings.viewMode == 'grid')
              ListTile(
                title: const Text('Jumlah Kolom Grid'),
                subtitle: Text('${_settings.gridColumns} Kolom'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [1, 2, 3, 4].map((cols) {
                    final isSelected = _settings.gridColumns == cols;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: ChoiceChip(
                        label: Text('$cols'),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) setState(() => _settings.gridColumns = cols);
                        },
                      ),
                    );
                  }).toList(),
                ),
              ),
            const Divider(),

            _buildSectionHeader('🔀 Urutan Tampilan Komponen (Drag & Drop)'),
            const Text(
              'Geser komponen di bawah untuk mengubah urutan tampilannya di Halaman Beranda Anggota:',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
            const SizedBox(height: 12),

            Container(
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(12),
              ),
              child: ReorderableListView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                onReorderItem: (oldIndex, newIndex) {
                  setState(() {
                    if (newIndex > oldIndex) newIndex -= 1;
                    final item = _settings.componentOrder.removeAt(oldIndex);
                    _settings.componentOrder.insert(newIndex, item);
                  });
                },
                children: _settings.componentOrder.map((key) {
                  return ListTile(
                    key: ValueKey(key),
                    leading: const Icon(Icons.drag_handle_rounded, color: Color(0xFF0D47A1)),
                    title: Text(_componentLabels[key] ?? key, style: const TextStyle(fontWeight: FontWeight.w600)),
                    trailing: const Icon(Icons.unfold_more_rounded, color: Colors.grey),
                  );
                }).toList(),
              ),
            ),

            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Simpan Perubahan Tampilan', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        title,
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
      ),
    );
  }
}




