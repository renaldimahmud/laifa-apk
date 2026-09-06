import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/announcement_service.dart';
import 'admin_add_announcement.dart';
import 'admin_edit_announcement.dart';

class AdminAnnouncementsScreen extends StatefulWidget {
  const AdminAnnouncementsScreen({super.key});

  @override
  State<AdminAnnouncementsScreen> createState() => _AdminAnnouncementsScreenState();
}

class _AdminAnnouncementsScreenState extends State<AdminAnnouncementsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AnnouncementService>(context, listen: false).fetchAnnouncements();
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AnnouncementService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kelola Pengumuman'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () async {
              final res = await Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const AdminAddAnnouncementScreen()),
              );
              if (res == true) service.fetchAnnouncements();
            },
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => service.fetchAnnouncements(),
          ),
        ],
      ),
      body: service.isLoading
          ? const Center(child: CircularProgressIndicator())
          : service.announcements.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.campaign_outlined, size: 64, color: Colors.grey),
                      const SizedBox(height: 16),
                      const Text('Belum ada pengumuman.', style: TextStyle(color: Colors.grey)),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () async {
                          final res = await Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const AdminAddAnnouncementScreen()),
                          );
                          if (res == true) service.fetchAnnouncements();
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Tambah Pengumuman'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF0D47A1),
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: service.announcements.length,
                  itemBuilder: (context, index) {
                    final item = service.announcements[index];
                    return Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      margin: const EdgeInsets.only(bottom: 12),
                      child: ListTile(
                        title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                        subtitle: Text('${item.date} • Prioritas: ${item.priority}\n${item.content}', maxLines: 2, overflow: TextOverflow.ellipsis),
                        isThreeLine: true,
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: const Icon(Icons.edit, color: Colors.blue),
                              tooltip: 'Edit Pengumuman',
                              onPressed: () async {
                                final res = await Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (context) => AdminEditAnnouncementScreen(announcement: item)),
                                );
                                if (res == true) service.fetchAnnouncements();
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete, color: Colors.red),
                              tooltip: 'Hapus Pengumuman',
                              onPressed: () => _showDeleteConfirm(context, item.id),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }

  void _showDeleteConfirm(BuildContext context, String id) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus Pengumuman?'),
        content: const Text('Pengumuman akan dihapus permanen dari sistem.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Batal')),
          TextButton(
            onPressed: () async {
              final service = Provider.of<AnnouncementService>(context, listen: false);
              final success = await service.deleteAnnouncement(id);
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(success ? 'Pengumuman berhasil dihapus' : 'Gagal menghapus pengumuman'),
                    backgroundColor: success ? Colors.green : Colors.red,
                  ),
                );
              }
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}





