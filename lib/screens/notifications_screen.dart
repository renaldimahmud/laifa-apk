import '../widgets/net_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/book_service.dart';
import '../services/update_service.dart';
import 'book_detail_screen.dart';
import 'feed_screen.dart';
import 'softskill/softskill_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  static const String githubReleasesUrl =
      'https://github.com/renaldimahmud/laifa-apk/releases';

  String _normalizeCoverUrl(String? url) {
    if (url == null) return '';
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';

    String? fileId;
    if (trimmed.contains('drive.google.com/file/d/')) {
      final match = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    } else if (trimmed.contains('id=')) {
      final match = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    }

    if (fileId != null && fileId.isNotEmpty) {
      return 'https://drive.google.com/thumbnail?id=$fileId&sz=w600';
    }
    return trimmed;
  }

  String _formatTimeAgo(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? dt;
    if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      dt = DateTime.tryParse(createdAt.toString());
    }
    if (dt == null) return 'Baru saja';

    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hr lalu';
    final local = dt.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  Future<void> _launchGitHubReleases(BuildContext context) async {
    final uri = Uri.parse(githubReleasesUrl);
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Tautan GitHub Releases belum dapat dibuka.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<BookService>(context);
    final authService = Provider.of<AuthService>(context);
    final newArrivals = bookService.books.reversed.take(5).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        title: const Text(
          'Warta & Notifikasi',
          style: TextStyle(
              fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 0.2),
        ),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          _buildGitHubReleaseCard(context),
          const SizedBox(height: 24),
          _buildSectionHeader(
              'KOLEKSI BUKU TERBARU', Icons.auto_stories_rounded),
          const SizedBox(height: 10),
          if (newArrivals.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Center(
                child: Text(
                  'Belum ada buku baru yang ditambahkan.',
                  style: TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 13,
                      fontWeight: FontWeight.w500),
                ),
              ),
            )
          else
            SizedBox(
              height: 215,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: newArrivals.length,
                separatorBuilder: (context, index) => const SizedBox(width: 14),
                itemBuilder: (context, index) {
                  final book = newArrivals[index];
                  return _buildNewArrivalCard(context, book);
                },
              ),
            ),
          const SizedBox(height: 28),
          _buildSectionHeader(
            'INTERAKSI & HASIL REVIEW SAYA',
            Icons.alternate_email_rounded,
          ),
          const SizedBox(height: 10),
          FutureBuilder<SharedPreferences>(
            future: SharedPreferences.getInstance(),
            builder: (context, prefSnap) {
              final myId = (authService.currentNpm ??
                      prefSnap.data?.getString('user_id') ??
                      prefSnap.data?.getString('npm') ??
                      '')
                  .trim();
              final rawName = (authService.currentNama ??
                      prefSnap.data?.getString('user_name') ??
                      prefSnap.data?.getString('nama') ??
                      'Sivitas')
                  .trim();
              final myName = rawName.isNotEmpty ? rawName : 'Sivitas';
              final myRole = (authService.currentRole ??
                      prefSnap.data?.getString('user_role') ??
                      'Mahasiswa')
                  .trim();

              if (myId.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: const Center(
                    child: Text(
                      'Silakan masuk dengan akun perpustakaan untuk melihat notifikasi Anda.',
                      style:
                          TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                    ),
                  ),
                );
              }

              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: Supabase.instance.client
                    .from('notifications')
                    .stream(primaryKey: ['id'])
                    .eq('recipient_id', myId)
                    .order('created_at', ascending: false),
                builder: (context, notifSnap) {
                  if (notifSnap.connectionState == ConnectionState.waiting &&
                      !notifSnap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                          child: CircularProgressIndicator(
                              color: Color(0xFF0D47A1), strokeWidth: 2)),
                    );
                  }

                  final docs = notifSnap.data ?? [];

                  if (docs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Center(
                        child: Text(
                          'Belum ada interaksi, sebutan, atau hasil review '
                          'softskill untuk Anda.',
                          style: TextStyle(
                              color: Color(0xFF64748B),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: docs.take(15).map((data) {
                      final notifId = data['id'];
                      final sender =
                          (data['sender_name'] ?? 'Seseorang').toString();
                      final comment = (data['comment'] ?? '').toString();
                      final postId = (data['post_id'] ?? '').toString();
                      final type = (data['type'] ?? 'comment').toString();
                      final isRead = data['is_read'] == true;
                      final timeStr = _formatTimeAgo(data['created_at']);

                      final isSoftskill = _adalahSoftskill(type);
                      final isComment = type == 'comment';
                      final titleText = isSoftskill
                          ? _judulSoftskill(type, sender)
                          : isComment
                              ? '$sender mengomentari postingan Anda'
                              : '$sender menyebut Anda dalam komentar';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color:
                              isRead ? Colors.white : const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isRead
                                ? const Color(0xFFE2E8F0)
                                : const Color(0xFF86EFAC),
                            width: isRead ? 1 : 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black
                                  .withValues(alpha: isRead ? 0.02 : 0.04),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 4),
                          onTap: () async {
                            if (!isRead && notifId != null) {
                              try {
                                await Supabase.instance.client
                                    .from('notifications')
                                    .update({'is_read': true}).eq(
                                        'id', notifId);
                              } catch (_) {}
                            }

                            if (isSoftskill) {
                              if (!context.mounted) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const SoftskillScreen(),
                                ),
                              );
                              return;
                            }

                            if (postId.isNotEmpty && context.mounted) {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => FullCommentSheet(
                                  postId: postId,
                                  currentUserId: myId,
                                  currentUserName: myName,
                                  currentUserRole: myRole,
                                ),
                              );
                            }
                          },
                          leading: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                backgroundColor: isSoftskill
                                    ? const Color(0xFFFFFBEB)
                                    : isComment
                                        ? const Color(0xFFEFF6FF)
                                        : const Color(0xFFECFDF5),
                                child: Icon(
                                  isSoftskill
                                      ? Icons.workspace_premium_rounded
                                      : isComment
                                          ? Icons.chat_bubble_outline_rounded
                                          : Icons.alternate_email_rounded,
                                  color: isSoftskill
                                      ? const Color(0xFFB45309)
                                      : isComment
                                          ? const Color(0xFF1D4ED8)
                                          : const Color(0xFF059669),
                                  size: 20,
                                ),
                              ),
                              if (!isRead)
                                Positioned(
                                  top: -2,
                                  right: -2,
                                  child: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: Colors.redAccent,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                          color: Colors.white, width: 1.5),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  titleText,
                                  style: TextStyle(
                                    fontWeight: isRead
                                        ? FontWeight.w600
                                        : FontWeight.w800,
                                    fontSize: 13,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              if (!isRead)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFDCFCE7),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Baru',
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF15803D),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  comment,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF475569),
                                      height: 1.3),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  timeStr,
                                  style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey.shade500,
                                      fontWeight: FontWeight.w500),
                                ),
                              ],
                            ),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded,
                              color: Color(0xFF94A3B8), size: 18),
                        ),
                      );
                    }).toList(),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 24),
          _buildSectionHeader(
              'PEMBERITAHUAN RESMI', Icons.notifications_active_rounded),
          const SizedBox(height: 10),
          _buildNotificationTile(
            icon: Icons.qr_code_scanner_rounded,
            iconColor: const Color(0xFF0D47A1),
            iconBg: const Color(0xFFE0F2FE),
            title: 'Presensi Digital Mahasiswa Aktif',
            desc:
                'Scan QR presensi pengunjung secara mandiri saat berkunjung ke ruang perpustakaan kampus.',
            time: 'Informasi Resmi',
          ),
          const SizedBox(height: 10),
          _buildNotificationTile(
            icon: Icons.translate_rounded,
            iconColor: const Color(0xFF16A34A),
            iconBg: const Color(0xFFDCFCE7),
            title: 'Fitur LAIFA Translator',
            desc:
                'Fitur terjemahan instan langsung di pembaca e-book untuk menerjemahkan istilah referensi perkuliahan.',
            time: 'Fitur Unggulan',
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildGitHubReleaseCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.code_rounded,
                      color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Rilis Pembaruan Aplikasi',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'Distribusi Resmi via GitHub Releases',
                        style: TextStyle(color: Colors.white70, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Cek Versi',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: const Text(
                'Notifikasi versi baru muncul otomatis saat aplikasi dibuka. Ketuk notifikasinya untuk langsung membuka halaman unduhan, atau periksa sekarang.',
                style: TextStyle(
                    color: Colors.white70, fontSize: 11.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => UpdateService.checkManually(context),
                icon: const Icon(Icons.system_update_rounded, size: 16),
                label: const Text(
                  'Periksa Pembaruan',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0F172A),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => _launchGitHubReleases(context),
              icon: const Icon(Icons.open_in_new_rounded,
                  size: 15, color: Colors.white70),
              label: const Text(
                'Buka halaman rilis GitHub',
                style: TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNewArrivalCard(BuildContext context, dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);
    final hasCover = directCover.isNotEmpty;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) => BookDetailScreen(book: book)),
          );
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          width: 136,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFE2E8F0)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  height: 115,
                  width: double.infinity,
                  color: const Color(0xFFE2E8F0),
                  child: hasCover
                      ? NetImage(
                          imageUrl: directCover,
                          fit: BoxFit.cover,
                          placeholder: (_, __) =>
                              _buildFallbackCover(book.title),
                          errorWidget: (_, __, ___) =>
                              _buildFallbackCover(book.title),
                        )
                      : _buildFallbackCover(book.title),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                book.title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF0F172A),
                  height: 1.2,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const Spacer(),
              Text(
                book.author.toString().trim().isNotEmpty
                    ? book.author
                    : 'Penulis',
                style: TextStyle(
                  fontSize: 10.5,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackCover(String title) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF1E293B), Color(0xFF0F172A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.book_rounded, color: Color(0xFF38BDF8), size: 24),
          const SizedBox(height: 4),
          Text(
            title.isNotEmpty
                ? (title.length > 12 ? '${title.substring(0, 12)}..' : title)
                : 'Buku Baru',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white70,
                fontSize: 8,
                fontWeight: FontWeight.bold),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 16, color: const Color(0xFF0D47A1)),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF475569),
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 0.6,
          ),
        ),
      ],
    );
  }

  Widget _buildNotificationTile({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String desc,
    required String time,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    Text(
                      time,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  desc,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Tipe notifikasi hasil review softskill: `softskill_disetujui`,
/// `softskill_revisi`, atau `softskill_ditolak`.
bool _adalahSoftskill(String tipe) =>
    tipe.trim().toLowerCase().startsWith('softskill');

String _judulSoftskill(String tipe, String sender) {
  final t = tipe.toLowerCase();
  if (t.contains('setuju')) return '✅ $sender menyetujui pengajuan softskill';
  if (t.contains('revisi')) return '📝 $sender meminta revisi softskill';
  if (t.contains('tolak')) return '❌ $sender menolak pengajuan softskill';
  if (t.contains('ingat')) return '⏰ Pengingat softskill dari $sender';
  return '📋 Hasil review softskill dari $sender';
}
