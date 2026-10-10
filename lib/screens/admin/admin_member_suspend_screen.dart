import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/admin_moderation_service.dart';

/// Menangguhkan (menonaktifkan) atau mengaktifkan kembali akun anggota.
///
/// Menangguhkan berarti mengubah `members.status` menjadi 'Nonaktif'. Login
/// sudah menolak status itu (lihat pemeriksaan status di `auth_service.dart`),
/// jadi anggota yang ditangguhkan benar-benar tidak bisa masuk — bukan sekadar
/// disembunyikan dari daftar.
class AdminMemberSuspendScreen extends StatefulWidget {
  const AdminMemberSuspendScreen({super.key});

  @override
  State<AdminMemberSuspendScreen> createState() =>
      _AdminMemberSuspendScreenState();
}

class _AdminMemberSuspendScreenState extends State<AdminMemberSuspendScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;
  Future<List<Map<String, dynamic>>>? _future;
  final Set<String> _inFlight = <String>{};

  @override
  void initState() {
    super.initState();
    _future = AdminModerationService.searchMembers('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    // Ditunda sebentar supaya tidak menembak satu kueri per ketikan.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() {
        _future = AdminModerationService.searchMembers(value);
      });
    });
  }

  static bool _isActive(Map<String, dynamic> m) {
    final s = (m['status'] ?? '').toString().trim().toLowerCase();
    return s != 'tidak aktif' && s != 'nonaktif';
  }

  Future<void> _toggle(Map<String, dynamic> member) async {
    final npm = (member['npm'] ?? '').toString().trim();
    final nama = (member['nama'] ?? npm).toString();
    if (npm.isEmpty) return;

    final currentlyActive = _isActive(member);
    final willDeactivate = currentlyActive;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(willDeactivate ? 'Nonaktifkan akun?' : 'Aktifkan akun kembali?'),
        content: Text(
          willDeactivate
              ? 'Akun $nama ($npm) tidak akan bisa masuk lagi ke aplikasi '
                  'sampai diaktifkan kembali.'
              : 'Akun $nama ($npm) akan bisa masuk lagi seperti semula.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor:
                  willDeactivate ? const Color(0xFFDC2626) : const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(willDeactivate ? 'Nonaktifkan' : 'Aktifkan'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _inFlight.add(npm));
    final ok = await AdminModerationService.setMemberActive(
      npm,
      active: !willDeactivate,
    );
    if (!mounted) return;
    setState(() => _inFlight.remove(npm));

    if (ok) {
      AdminModerationService.logFireAndForget(
        action: willDeactivate ? 'suspend_member' : 'unsuspend_member',
        targetType: 'member',
        targetId: npm,
        targetLabel: '$nama ($npm)',
      );
      setState(() {
        _future = AdminModerationService.searchMembers(_searchCtrl.text);
      });
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? (willDeactivate
                  ? '✅ $nama dinonaktifkan.'
                  : '✅ $nama diaktifkan kembali.')
              : 'Gagal mengubah status akun.',
        ),
        backgroundColor: ok ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tangguhkan Akun'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: _onQueryChanged,
              decoration: InputDecoration(
                hintText: 'Cari nama atau User ID...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final members = snapshot.data!;
                if (members.isEmpty) {
                  return const Center(
                    child: Text(
                      'Tidak ada anggota yang cocok.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: members.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) => _buildRow(members[i]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> member) {
    final npm = (member['npm'] ?? '').toString().trim();
    final nama = (member['nama'] ?? 'Tanpa Nama').toString();
    final role = (member['role'] ?? '').toString().trim();
    final prodi = (member['prodi'] ?? '').toString().trim();
    final active = _isActive(member);
    final busy = _inFlight.contains(npm);
    final color = active ? const Color(0xFF059669) : const Color(0xFFDC2626);

    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFF0D47A1),
        child: Text(
          nama.isNotEmpty ? nama[0].toUpperCase() : '?',
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
      ),
      title: Text(
        nama,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'User ID: $npm${role.isNotEmpty ? ' • $role' : ''}'
            '${prodi.isNotEmpty ? ' • $prodi' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5),
          ),
          const SizedBox(height: 3),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              active ? 'Aktif' : 'Nonaktif',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ],
      ),
      trailing: busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Switch(
              value: active,
              activeThumbColor: const Color(0xFF059669),
              onChanged: (_) => _toggle(member),
            ),
      isThreeLine: true,
    );
  }
}
