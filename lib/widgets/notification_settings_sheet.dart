import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/local_notification_service.dart';

class NotificationSettingsSheet extends StatefulWidget {
  const NotificationSettingsSheet({super.key});

  @override
  State<NotificationSettingsSheet> createState() =>
      _NotificationSettingsSheetState();
}

class _NotificationSettingsSheetState extends State<NotificationSettingsSheet> {
  bool _notifBuku = false;
  bool _notifFeed = true;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _notifBuku =
          prefs.getBool(LocalNotificationService.prefKeyBookNotif) ?? false;
      _notifFeed =
          prefs.getBool(LocalNotificationService.prefKeyFeedNotif) ?? true;
      _isLoading = false;
    });
  }

  Future<void> _toggleSetting(String key, bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        height: 180,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1877F2).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.notifications_active_outlined,
                  color: Color(0xFF1877F2),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pengaturan Notifikasi',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'Atur pemberitahuan melayang di layar perangkat',
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.menu_book_outlined, color: Colors.teal),
            title: const Text(
              'Buku Baru',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: const Text(
              'Pemberitahuan saat katalog baru ditambahkan',
              style: TextStyle(fontSize: 12),
            ),
            value: _notifBuku,
            activeThumbColor: const Color(0xFF1877F2),
            onChanged: (val) {
              setState(() => _notifBuku = val);
              _toggleSetting(LocalNotificationService.prefKeyBookNotif, val);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const Icon(Icons.forum_outlined, color: Colors.indigo),
            title: const Text(
              'Postingan & Feed Kampus',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
            ),
            subtitle: const Text(
              'Pemberitahuan saat ada kiriman baru di beranda',
              style: TextStyle(fontSize: 12),
            ),
            value: _notifFeed,
            activeThumbColor: const Color(0xFF1877F2),
            onChanged: (val) {
              setState(() => _notifFeed = val);
              _toggleSetting(LocalNotificationService.prefKeyFeedNotif, val);
            },
          ),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
