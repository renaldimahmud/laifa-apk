import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/announcement_service.dart';
import '../models/announcement.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({super.key});

  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen> {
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
        title: const Text('Semua Pengumuman'),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
        actions: [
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
                      Icon(Icons.campaign_outlined, size: 80, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      const Text(
                        'Belum ada pengumuman saat ini',
                        style: TextStyle(fontSize: 16, color: Colors.grey, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: service.announcements.length,
                  itemBuilder: (context, index) {
                    final item = service.announcements[index];
                    return _buildAnnouncementCard(context, item);
                  },
                ),
    );
  }

  Widget _buildAnnouncementCard(BuildContext context, Announcement item) {
    Color badgeColor;
    String badgeText;

    final lowerPriority = item.priority.toLowerCase();
    if (lowerPriority == 'tinggi' || lowerPriority == 'high') {
      badgeColor = Colors.red.shade700;
      badgeText = '🔴 Tinggi';
    } else if (lowerPriority == 'sedang' || lowerPriority == 'medium') {
      badgeColor = Colors.orange.shade800;
      badgeText = '🟡 Sedang';
    } else {
      badgeColor = Colors.green.shade700;
      badgeText = '🟢 Biasa';
    }

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: badgeColor),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(color: badgeColor, fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  item.date,
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              item.title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
            const SizedBox(height: 8),
            Text(
              item.content,
              style: const TextStyle(fontSize: 13, color: Colors.black54, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}




