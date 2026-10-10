import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/admin_service.dart';
import '../../models/member.dart';
import '../../models/borrowing.dart';

class AdminMembersScreen extends StatefulWidget {
  const AdminMembersScreen({super.key});

  @override
  State<AdminMembersScreen> createState() => _AdminMembersScreenState();
}

class _AdminMembersScreenState extends State<AdminMembersScreen> {
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminService>(context, listen: false).fetchMembers();
    });
  }

  @override
  Widget build(BuildContext context) {
    final adminService = Provider.of<AdminService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('👥 Anggota Perpustakaan'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              adminService.fetchMembers();
            },
          ),
        ],
      ),
      body: adminService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : adminService.errorMessage != null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.error_outline, size: 64, color: Colors.red),
                      const SizedBox(height: 16),
                      Text(adminService.errorMessage!, style: const TextStyle(color: Colors.red)),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => adminService.fetchMembers(),
                        child: const Text('Coba Lagi'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'Cari nama atau User ID...',
                          prefixIcon: const Icon(Icons.search),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                        onChanged: (value) {
                          setState(() {
                            _searchQuery = value.toLowerCase();
                          });
                        },
                      ),
                    ),
                    Expanded(
                      child: adminService.members.isEmpty
                          ? const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.people_outline, size: 64, color: Colors.grey),
                                  SizedBox(height: 16),
                                  Text(
                                    'Belum ada anggota terdaftar',
                                    style: TextStyle(color: Colors.grey),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: adminService.members.length,
                              itemBuilder: (context, index) {
                                final member = adminService.members[index];
                                if (_searchQuery.isNotEmpty &&
                                    !member.nama.toLowerCase().contains(_searchQuery) &&
                                    !member.npm.toLowerCase().contains(_searchQuery)) {
                                  return const SizedBox.shrink();
                                }
                                return _buildMemberCard(context, member);
                              },
                            ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildMemberCard(BuildContext context, Member member) {
    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFF0D47A1),
          child: Text(
            member.nama.isNotEmpty ? member.nama[0].toUpperCase() : '?',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),
        title: Text(
          member.nama,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('User ID: ${member.npm}', style: const TextStyle(fontWeight: FontWeight.w500)),
            Text('📚 ${member.totalBorrowings} buku dipinjam', style: const TextStyle(color: Colors.black54)),
            if (member.alumni) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.school_rounded, size: 14, color: Color(0xFF0EA5E9)),
                  const SizedBox(width: 4),
                  Text(
                    _alumniLabel(member),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0EA5E9),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.key_rounded, color: Colors.orange),
              tooltip: 'Reset Password',
              onPressed: () => _showResetPasswordDialog(context, member),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: Colors.grey),
          ],
        ),
        onTap: () => _showMemberDetailDialog(context, member),
      ),
    );
  }

  void _showResetPasswordDialog(BuildContext context, Member member) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.key_rounded, color: Colors.orange, size: 28),
            SizedBox(width: 10),
            Text('Reset Password?'),
          ],
        ),
        content: Text(
          'Apakah Anda yakin ingin mereset password untuk:\n\n'
          '👤 ${member.nama}\n'
          '🆔 NPM: ${member.npm}\n\n'
          'Password lama akan dihapus. Mahasiswa harus mendaftar ulang dengan password baru.',
          style: const TextStyle(fontSize: 14, height: 1.4),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              Navigator.pop(context); // Close dialog
              final adminService = Provider.of<AdminService>(context, listen: false);
              final success = await adminService.resetPassword(member.npm);
              if (context.mounted) {
                if (success) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('✅ Password untuk ${member.nama} berhasil direset! Mahasiswa dapat mendaftar ulang.'),
                      backgroundColor: Colors.green,
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(adminService.errorMessage ?? '❌ Gagal mereset password'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            child: const Text('Reset Password'),
          ),
        ],
      ),
    );
  }

  void _showMemberDetailDialog(BuildContext context, Member member) {
    final adminService = Provider.of<AdminService>(context, listen: false);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        minChildSize: 0.4,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.all(20),
          child: ListView(
            controller: scrollController,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Row(
                children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: const Color(0xFF0D47A1),
                    child: Text(
                      member.nama.isNotEmpty ? member.nama[0].toUpperCase() : '?',
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          member.nama,
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                        ),
                        Text('User ID: ${member.npm}', style: const TextStyle(color: Colors.grey)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.key_rounded, color: Colors.orange),
                    tooltip: 'Reset Password',
                    onPressed: () {
                      Navigator.pop(context);
                      _showResetPasswordDialog(context, member);
                    },
                  ),
                ],
              ),
              const Divider(height: 32),
              _AlumniSection(member: member),
              const Divider(height: 32),
              const Text(
                '📋 Catatan Peminjaman Aktual',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
              ),
              const SizedBox(height: 12),

              FutureBuilder<List<Borrowing>>(
                future: adminService.fetchMemberBorrowings(member.npm),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }

                  if (snapshot.hasError) {
                    return Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.red));
                  }

                  final borrowings = snapshot.data ?? [];

                  if (borrowings.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Text(
                          'Belum ada riwayat / catatan peminjaman.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    );
                  }

                  return Column(
                    children: borrowings.map((b) {
                      Color statusColor = b.status == 'active'
                          ? Colors.green
                          : (b.status == 'overdue' ? Colors.red : Colors.grey);

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        elevation: 1,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        child: ListTile(
                          title: Text(b.bookTitle, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                          subtitle: Text('Pinjam: ${b.borrowDate.toString().split(' ')[0]}\nBatas: ${b.dueDate.toString().split(' ')[0]}'),
                          isThreeLine: true,
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: statusColor),
                            ),
                            child: Text(
                              b.status.toUpperCase(),
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keterangan singkat penanda alumni untuk kartu anggota.
String _alumniLabel(Member member) {
  final parts = <String>[];
  final angkatan = member.angkatan?.trim() ?? '';
  final lulus = member.tahunLulus?.trim() ?? '';
  if (angkatan.isNotEmpty) parts.add('Angkatan $angkatan');
  if (lulus.isNotEmpty) parts.add('Lulus $lulus');
  return parts.isEmpty ? 'Alumni STIELM' : 'Alumni • ${parts.join(' • ')}';
}

/// Bagian "Status Alumni" di dalam lembar detail anggota.
///
/// Punya keadaan sendiri supaya perubahan yang belum disimpan tidak ikut
/// membangun ulang seluruh lembar detail (yang di dalamnya ada kueri
/// peminjaman lewat FutureBuilder).
class _AlumniSection extends StatefulWidget {
  const _AlumniSection({required this.member});

  final Member member;

  @override
  State<_AlumniSection> createState() => _AlumniSectionState();
}

class _AlumniSectionState extends State<_AlumniSection> {
  late bool _alumni;
  late final TextEditingController _angkatanCtrl;
  late final TextEditingController _tahunLulusCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _alumni = widget.member.alumni;
    _angkatanCtrl = TextEditingController(text: widget.member.angkatan ?? '');
    _tahunLulusCtrl = TextEditingController(text: widget.member.tahunLulus ?? '');
  }

  @override
  void dispose() {
    _angkatanCtrl.dispose();
    _tahunLulusCtrl.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _alumni != widget.member.alumni ||
      _angkatanCtrl.text.trim() != (widget.member.angkatan ?? '') ||
      _tahunLulusCtrl.text.trim() != (widget.member.tahunLulus ?? '');

  Future<void> _save() async {
    setState(() => _isSaving = true);
    final adminService = Provider.of<AdminService>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);

    final success = await adminService.updateMemberAlumni(
      npm: widget.member.npm,
      alumni: _alumni,
      angkatan: _angkatanCtrl.text,
      tahunLulus: _tahunLulusCtrl.text,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          success
              ? (_alumni
                  ? '✅ ${widget.member.nama} ditandai sebagai alumni.'
                  : '✅ Penanda alumni ${widget.member.nama} dicabut.')
              : (adminService.errorMessage ??
                  '❌ Gagal menyimpan. Sudahkah forum_alumni_and_group_chat.sql dijalankan?'),
        ),
        backgroundColor: success ? Colors.green : Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          '🎓 Status Alumni',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0D47A1),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Hanya alumni (dan Admin/Dosen/Staf) yang boleh membuat postingan di '
          'Forum Alumni. Mahasiswa lain tetap bisa membaca dan berkomentar.',
          style: TextStyle(fontSize: 12, color: Colors.black54, height: 1.35),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _alumni,
          activeThumbColor: const Color(0xFF0EA5E9),
          title: const Text(
            'Alumni STIELM',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          onChanged: _isSaving
              ? null
              : (value) => setState(() => _alumni = value),
        ),
        if (_alumni) ...[
          TextField(
            controller: _angkatanCtrl,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Angkatan (tahun masuk)',
              hintText: 'mis. 2015',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tahunLulusCtrl,
            enabled: !_isSaving,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Tahun lulus',
              hintText: 'mis. 2019',
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
            ),
            onPressed: (_isSaving || !_isDirty) ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.save_rounded, size: 18),
            label: Text(_isSaving ? 'Menyimpan...' : 'Simpan Status Alumni'),
          ),
        ),
      ],
    );
  }
}





