import 'package:flutter/material.dart';

import '../feed_screen.dart';
import 'admin_member_suspend_screen.dart';
import 'admin_moderation_log_screen.dart';

/// Pusat moderasi admin.
///
/// Menyatukan tindakan atas konten PUBLIK: menyunting/menghapus kiriman dan
/// komentar, menyematkan kiriman, menangguhkan akun, dan meninjau catatan
/// moderasi.
///
/// Sengaja TIDAK ada jalan ke obrolan di sini — baik grup maupun pribadi.
/// Sesuai keputusan pengelola, admin tidak masuk ke percakapan; privasi
/// obrolan tetap utuh.
class AdminModerationHomeScreen extends StatelessWidget {
  const AdminModerationHomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Moderasi Sosial'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFDBEAFE)),
            ),
            child: const Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline, size: 18, color: Color(0xFF0D47A1)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Moderasi berlaku pada konten publik: kiriman dan komentar di '
                    'linimasa. Obrolan grup maupun percakapan pribadi TIDAK dapat '
                    'diakses dari sini — privasi percakapan tetap terjaga.',
                    style: TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF1E3A8A)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _tile(
            context,
            icon: Icons.forum_outlined,
            title: 'Linimasa',
            subtitle: 'Sunting, semat, dan hapus kiriman & komentar',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FeedScreen(
                  currentUserName: 'Admin Perpustakaan',
                  currentUserRole: 'Admin',
                  currentUserId: 'admin_master',
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            icon: Icons.block_rounded,
            title: 'Tangguhkan Akun',
            subtitle: 'Nonaktifkan anggota yang melanggar',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AdminMemberSuspendScreen(),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _tile(
            context,
            icon: Icons.history_rounded,
            title: 'Catatan Moderasi',
            subtitle: 'Jejak siapa melakukan apa dan kapan',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const AdminModerationLogScreen(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: const Color(0xFF0D47A1), size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8)),
            ],
          ),
        ),
      ),
    );
  }
}
