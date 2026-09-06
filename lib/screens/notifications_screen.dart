import 'package:flutter/material.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifikasi'),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildNotifyItem(
            'Selamat Datang!',
            'Terima kasih telah bergabung di aplikasi Perpus STIELM.',
            'Hari ini',
            Icons.celebration,
            Colors.orange,
          ),
          _buildNotifyItem(
            'Tips Membaca',
            'Gunakan fitur PDF Reader kami untuk membaca di mana saja.',
            'Kemarin',
            Icons.lightbulb,
            Colors.yellow.shade800,
          ),
          _buildNotifyItem(
            'Update Aplikasi',
            'Versi 1.0.0 telah dirilis dengan fitur Scan QR.',
            '2 hari yang lalu',
            Icons.system_update,
            const Color(0xFF2E7D32),
          ),
        ],
      ),
    );
  }

  Widget _buildNotifyItem(String title, String desc, String time, IconData icon, Color color) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(15),
        side: BorderSide(color: Colors.grey.shade100),
      ),
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.1),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(desc, style: const TextStyle(fontSize: 12)),
        trailing: Text(time, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ),
    );
  }
}




