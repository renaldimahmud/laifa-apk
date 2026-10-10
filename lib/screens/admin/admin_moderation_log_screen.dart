import 'package:flutter/material.dart';

import '../../services/admin_moderation_service.dart';

/// Jejak audit tindakan moderasi admin.
///
/// Hanya bisa dibaca dan ditambah; tabelnya di database sengaja tidak memberi
/// hak ubah maupun hapus kepada klien, sehingga catatan lama tetap apa adanya.
class AdminModerationLogScreen extends StatefulWidget {
  const AdminModerationLogScreen({super.key});

  @override
  State<AdminModerationLogScreen> createState() =>
      _AdminModerationLogScreenState();
}

class _AdminModerationLogScreenState extends State<AdminModerationLogScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = AdminModerationService.fetchLog(limit: 150);
  }

  void _reload() {
    setState(() {
      _future = AdminModerationService.fetchLog(limit: 150);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Catatan Moderasi'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: _reload,
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final rows = snapshot.data!;
          if (rows.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history_rounded, size: 56, color: Colors.grey),
                    SizedBox(height: 12),
                    Text(
                      'Belum ada tindakan moderasi yang tercatat.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) => _buildRow(rows[i]),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> row) {
    final action = (row['action'] ?? '').toString();
    final label = AdminModerationService.actionLabel(action);
    final target = (row['target_label'] ?? '').toString().trim();
    final targetId = (row['target_id'] ?? '').toString().trim();
    final actor = (row['actor_name'] ?? row['actor_id'] ?? 'Admin').toString();
    final when = _formatTime(row['created_at']);

    // Tindakan yang menghilangkan konten diberi warna merah, yang memulihkan
    // atau menandai diberi biru — supaya baris merusak mudah dikenali sekilas.
    final isDestructive = action.startsWith('delete') || action == 'suspend_member';
    final color = isDestructive ? const Color(0xFFDC2626) : const Color(0xFF0D47A1);

    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(_iconFor(action), color: color, size: 20),
      ),
      title: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (target.isNotEmpty)
            Text(
              target,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, height: 1.3),
            ),
          if (target.isEmpty && targetId.isNotEmpty)
            Text(
              'ID: $targetId',
              style: const TextStyle(fontSize: 12, color: Colors.grey),
            ),
          const SizedBox(height: 3),
          Text(
            '$actor • $when',
            style: const TextStyle(fontSize: 11.5, color: Colors.grey),
          ),
        ],
      ),
      isThreeLine: target.isNotEmpty,
    );
  }

  static IconData _iconFor(String action) {
    if (action.startsWith('edit')) return Icons.edit_rounded;
    if (action.startsWith('delete')) return Icons.delete_rounded;
    if (action == 'pin_post') return Icons.push_pin_rounded;
    if (action == 'unpin_post') return Icons.push_pin_outlined;
    if (action == 'suspend_member') return Icons.block_rounded;
    if (action == 'unsuspend_member') return Icons.how_to_reg_rounded;
    return Icons.shield_outlined;
  }

  static String _formatTime(dynamic createdAt) {
    final t = DateTime.tryParse(createdAt?.toString() ?? '');
    if (t == null) return '-';
    final local = t.toLocal();
    final now = DateTime.now();
    final diff = now.difference(local);

    final hm = '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    final dmy = '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year}';

    if (diff.inMinutes < 1) return 'baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    final isToday = now.year == local.year &&
        now.month == local.month &&
        now.day == local.day;
    if (isToday) return 'hari ini $hm';
    return '$dmy $hm';
  }
}
