import 'package:flutter/material.dart';
import 'feed_screen.dart';

class GroupPartitionScreen extends StatelessWidget {
  final String currentUserName;
  final String currentUserRole;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserAksesPosting;

  const GroupPartitionScreen({
    super.key,
    required this.currentUserName,
    required this.currentUserRole,
    required this.currentUserId,
    required this.currentUserProdi,
    required this.currentUserAksesPosting,
  });

  bool _isGroupAccessible(String group) {
    final lowerRole = currentUserRole.toLowerCase();
    if (lowerRole.contains('admin') || lowerRole.contains('dosen') || lowerRole.contains('staf')) return true;
    if (group.toLowerCase() == 'umum') return true;

    final normUser = currentUserProdi.toLowerCase();
    final normGroup = group.toLowerCase();

    if (normGroup.contains('s1') && normUser.contains('s1')) return true;
    if ((normGroup.contains('d3') || normGroup.contains('kp')) && (normUser.contains('d3') || normUser.contains('kp'))) return true;
    if (normGroup.contains('s2') && normUser.contains('s2')) return true;
    return false;
  }

  void _openGroupFeed(BuildContext context, String groupName, String subtitle, Color color) {
    if (!_isGroupAccessible(groupName)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Akses terbatas: Ruang $groupName khusus sivitas jenjang terkait.'),
          backgroundColor: const Color(0xFF0F2C59),
        ),
      );
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            backgroundColor: color,
            foregroundColor: Colors.white,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(groupName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: Colors.white70)),
              ],
            ),
          ),
          body: FeedScreen(
            currentUserName: currentUserName,
            currentUserRole: currentUserRole,
            currentUserId: currentUserId,
            currentUserProdi: currentUserProdi,
            currentUserAksesPosting: currentUserAksesPosting,
            initialGroup: groupName,
            isGroupLocked: true,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = [
      {
        'title': 'Manajemen (S1)',
        'subtitle': 'Program Sarjana Manajemen STIELM',
        'desc': 'Diskusi akademik, BEM, Senat, konsentrasi SDM, Keuangan, dan Pemasaran.',
        'color': const Color(0xFF0D47A1),
        'icon': Icons.school_rounded,
      },
      {
        'title': 'KP (D3)',
        'subtitle': 'Program Diploma Tiga Keuangan & Perbankan',
        'desc': 'Fokus keahlian operasional perbankan, magang, dan kegiatan HMPS KP.',
        'color': const Color(0xFF059669),
        'icon': Icons.account_balance_rounded,
      },
      {
        'title': 'Manajemen (S2)',
        'subtitle': 'Program Pascasarjana Magister Manajemen',
        'desc': 'Ruang diskusi riset tesis, publikasi ilmiah, dan seminar manajerial.',
        'color': const Color(0xFF7C3AED),
        'icon': Icons.auto_stories_rounded,
      },
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Ruang Diskusi & Grup Jenjang',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
          ),
          const SizedBox(height: 4),
          const Text(
            'Pilih partisi jenjang program studi untuk menyaring postingan serta warta terkait.',
            style: TextStyle(fontSize: 12.5, color: Colors.grey),
          ),
          const SizedBox(height: 16),
          for (final g in groups) ...[
            Builder(builder: (ctx) {
              final title = g['title'] as String;
              final subtitle = g['subtitle'] as String;
              final desc = g['desc'] as String;
              final color = g['color'] as Color;
              final icon = g['icon'] as IconData;
              final isAccessible = _isGroupAccessible(title);

              return Container(
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: Colors.grey.shade200),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 3)),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => _openGroupFeed(context, title, subtitle, color),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(icon, color: color, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      title,
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                    ),
                                    if (!isAccessible) ...[
                                      const SizedBox(width: 6),
                                      const Icon(Icons.lock_rounded, size: 14, color: Colors.amber),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(subtitle, style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w600)),
                                const SizedBox(height: 4),
                                Text(desc, style: const TextStyle(fontSize: 11, color: Colors.grey, height: 1.3)),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
          ],
        ],
      ),
    );
  }
}
