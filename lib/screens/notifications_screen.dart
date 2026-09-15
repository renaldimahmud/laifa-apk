import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'feed_screen.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/book_service.dart';
import 'book_detail_screen.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  // Tautan rilis resmi GitHub Releases
  static const String githubReleasesUrl = 'https://github.com/renaldimahmud/perpus-stielm-apk/releases/latest/download/app-release.apk';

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
    final newArrivals = bookService.books.reversed.take(5).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        title: const Text(
          'Warta & Notifikasi',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, letterSpacing: 0.2),
        ),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        children: [
          // Kartu Rilis Manual GitHub
          _buildGitHubReleaseCard(context),

          const SizedBox(height: 24),

          _buildSectionHeader('KOLEKSI BUKU TERBARU', Icons.auto_stories_rounded),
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
                  style: TextStyle(color: Color(0xFF64748B), fontSize: 13, fontWeight: FontWeight.w500),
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

                    _buildSectionHeader('INTERAKSI & MENTION SAYA', Icons.alternate_email_rounded),
          const SizedBox(height: 10),
          FutureBuilder<SharedPreferences>(
            future: SharedPreferences.getInstance(),
            builder: (context, prefSnap) {
              if (!prefSnap.hasData) return const SizedBox.shrink();
              final myName = (prefSnap.data!.getString('user_name') ??
                              prefSnap.data!.getString('nama') ??
                              prefSnap.data!.getString('name') ?? '').trim().toLowerCase();

              return StreamBuilder<QuerySnapshot>(
                stream: FirebaseFirestore.instance
                    .collection('notifications')
                    .where('type', whereIn: ['mention', 'comment'])
                    .orderBy('created_at', descending: true)
                    .limit(10)
                    .snapshots(),
                builder: (context, notifSnap) {
                  if (!notifSnap.hasData || notifSnap.data!.docs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Center(
                        child: Text(
                          'Belum ada yang menandai Anda dalam diskusi.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                        ),
                      ),
                    );
                  }

                  final myId = prefSnap.data!.getString('user_id') ?? '';
                  final myNotifs = notifSnap.data!.docs.where((doc) {
                    final type = (doc['type'] ?? '').toString();
                    if (type == 'comment') {
                      final rId = (doc['recipient_id'] ?? '').toString();
                      return myId.isNotEmpty && rId == myId;
                    }
                    final rName = (doc['recipient_name'] ?? '').toString().toLowerCase();
                    return myName.isNotEmpty && rName.contains(myName);
                  }).toList();

                  if (myNotifs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Center(
                        child: Text(
                          'Belum ada interaksi mention untuk Anda.',
                          style: TextStyle(color: Color(0xFF64748B), fontSize: 12.5),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: myNotifs.map((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final sender = (data['sender_name'] ?? 'Seseorang').toString();
                      final comment = data['comment'] ?? '';
                      final postId = data['post_id'] ?? '';

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: ListTile(
                          onTap: () {
                            if (postId.toString().isNotEmpty) {
                              showModalBottomSheet(
                                context: context,
                                isScrollControlled: true,
                                backgroundColor: Colors.transparent,
                                builder: (_) => FullCommentSheet(
                                  postId: postId,
                                  currentUserId: prefSnap.data!.getString('user_id') ?? 'guest',
                                  currentUserName: prefSnap.data!.getString('user_name') ?? 'Sivitas',
                                  currentUserRole: prefSnap.data!.getString('user_role') ?? 'Mahasiswa',
                                ),
                              );
                            }
                          },
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFF19B88A),
                            child: Icon(Icons.alternate_email_rounded, color: Colors.white, size: 20),
                          ),
                          title: Text(
                            (data['type'] == 'comment')
                                ? '$sender mengomentari postingan Anda'
                                : '$sender menyebut Anda dalam komentar',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                          ),
                          subtitle: Text(
                            comment,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded, color: Color(0xFF19B88A)),
                        ),
                      );
                    }).toList(),
                  );
                },
              );
            },
          ),
          const SizedBox(height: 24),
          _buildSectionHeader('PEMBERITAHUAN RESMI', Icons.notifications_active_rounded),
          const SizedBox(height: 10),

          _buildNotificationTile(
            icon: Icons.qr_code_scanner_rounded,
            iconColor: const Color(0xFF0D47A1),
            iconBg: const Color(0xFFE0F2FE),
            title: 'Presensi Digital Mahasiswa Aktif',
            desc: 'Scan QR presensi pengunjung secara mandiri saat berkunjung ke ruang perpustakaan kampus.',
            time: 'Informasi Resmi',
          ),
          const SizedBox(height: 10),
          _buildNotificationTile(
            icon: Icons.translate_rounded,
            iconColor: const Color(0xFF16A34A),
            iconBg: const Color(0xFFDCFCE7),
            title: 'Fitur STIELM Translator',
            desc: 'Fitur terjemahan instan langsung di pembaca e-book untuk menerjemahkan istilah referensi perkuliahan.',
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
                  child: const Icon(Icons.code_rounded, color: Colors.white, size: 22),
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
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFF22C55E),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Manual Update',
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
                'Jika ada pembaruan fitur atau perbaikan sistem, file APK rilis versi terbaru akan dibagikan dan dapat diunduh langsung melalui repositori GitHub resmi STIELM.',
                style: TextStyle(color: Colors.white70, fontSize: 11.5, height: 1.4),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () => _launchGitHubReleases(context),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text(
                  'Lihat Rilis di GitHub',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: const Color(0xFF0F172A),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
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
            MaterialPageRoute(builder: (context) => BookDetailScreen(book: book)),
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
                      ? CachedNetworkImage(
                          imageUrl: directCover,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => _buildFallbackCover(book.title),
                          errorWidget: (_, __, ___) => _buildFallbackCover(book.title),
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
                book.author.toString().trim().isNotEmpty ? book.author : 'Penulis',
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
            title.isNotEmpty ? (title.length > 12 ? '${title.substring(0, 12)}..' : title) : 'Buku Baru',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 8, fontWeight: FontWeight.bold),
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
