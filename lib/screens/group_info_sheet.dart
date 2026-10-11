
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/chat_group.dart';
import '../services/chat_group_service.dart';
import '../services/chat_service.dart';
import '../widgets/group_avatar.dart';
import '../widgets/member_multi_select_sheet.dart';
import '../widgets/user_avatar.dart';

/// Hasil yang dikembalikan [GroupInfoSheet] ke layar obrolan.
///
/// Dikembalikan sebagai satu paket supaya layar obrolan cukup memanggil
/// setState sekali, dan supaya nama grup di bilah atas ikut berubah seketika
/// setelah admin menggantinya.
class GroupInfoResult {
  final String name;
  final String? photoUrl;
  final int memberCount;

  /// true bila pemilik akun memilih keluar dari grup — layar obrolan harus
  /// ikut menutup diri.
  final bool leftGroup;

  const GroupInfoResult({
    required this.name,
    required this.memberCount,
    this.photoUrl,
    this.leftGroup = false,
  });
}

/// Lembar Info Grup: foto, nama, daftar anggota, dan seluruh aksi admin.
///
/// Dibuka dari dalam layar obrolan, jadi tampilannya sengaja mengikuti
/// `Theme.of(context)` — sama seperti layar obrolan itu sendiri — dan BUKAN
/// palet linimasa (FeedPalette).
class GroupInfoSheet extends StatefulWidget {
  const GroupInfoSheet({
    super.key,
    required this.groupId,
    required this.myNpm,
    required this.initialName,
    this.initialPhotoUrl,
    this.initialMemberCount = 0,
  });

  /// UUID grup — kunci tabel `chat_groups` dan `chat_group_members`. BUKAN
  /// kunci ruang obrolan 'group_<uuid>' yang dipakai untuk pesan.
  final String groupId;
  final String myNpm;
  final String initialName;
  final String? initialPhotoUrl;
  final int initialMemberCount;

  @override
  State<GroupInfoSheet> createState() => _GroupInfoSheetState();
}

class _GroupInfoSheetState extends State<GroupInfoSheet> {
  late String _name;
  String? _photoUrl;
  late int _memberCount;
  bool _isBusy = false;

  // Null = belum diketahui; sementara itu tombol aksi tidak ditampilkan dulu
  // daripada menampilkan tombol yang bisa memicu penolakan dari server.
  bool? _isAdmin;

  late Future<List<ChatGroupMember>> _membersFuture;

  @override
  void initState() {
    super.initState();
    _name = widget.initialName;
    _photoUrl = widget.initialPhotoUrl;
    _memberCount = widget.initialMemberCount;
    _membersFuture = _loadMembers();
  }

  Future<List<ChatGroupMember>> _loadMembers() async {
    final members = await ChatGroupService.getGroupMembers(widget.groupId);
    if (mounted) {
      final myRole = members
          .where((m) => m.npm.trim() == widget.myNpm.trim())
          .map((m) => m.role)
          .toList();
      setState(() {
        _isAdmin = myRole.isNotEmpty && myRole.first.toLowerCase() == 'admin';
        _memberCount = members.length;
      });
    }
    return members;
  }

  void _refresh() {
    setState(() => _membersFuture = _loadMembers());
  }

  void _pop([bool left = false]) {
    Navigator.pop(
      context,
      GroupInfoResult(
        name: _name,
        photoUrl: _photoUrl,
        memberCount: _memberCount,
        leftGroup: left,
      ),
    );
  }

  Future<void> _changeName() async {
    final controller = TextEditingController(text: _name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Ganti Nama Grup'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(hintText: 'Nama grup baru...'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Simpan'),
          ),
        ],
      ),
    );

    final clean = newName?.trim() ?? '';
    if (clean.isEmpty || clean == _name) return;

    setState(() => _isBusy = true);
    final ok = await ChatGroupService.updateGroupName(widget.groupId, clean);
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (ok) _name = clean;
    });

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengganti nama grup.')),
      );
    }
  }

  Future<void> _changePhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;

    setState(() => _isBusy = true);
    // Byte, bukan `File` — `dart:io` tidak berfungsi di web.
    final url = await ChatGroupService.updateGroupPhoto(
      widget.groupId,
      await picked.readAsBytes(),
      fileName: picked.name,
    );
    if (!mounted) return;
    setState(() {
      _isBusy = false;
      if (url != null) _photoUrl = url;
    });

    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengunggah foto grup.')),
      );
    }
  }

  Future<void> _addMembers() async {
    final current = await _membersFuture;
    if (!mounted) return;

    final picked = await showMemberMultiSelect(
      context: context,
      myNpm: widget.myNpm,
      title: 'Tambah Anggota',
      confirmLabel: 'Tambahkan',
      excluded: current.map((m) => m.npm.trim()).toSet(),
    );
    if (picked == null || picked.isEmpty) return;

    setState(() => _isBusy = true);
    final ok = await ChatGroupService.addGroupMembers(widget.groupId, picked.toList());
    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      _refresh();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal menambah anggota.')),
      );
    }
  }

  Future<void> _removeMember(ChatGroupMember member) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluarkan anggota?'),
        content: Text('${member.displayName} akan dikeluarkan dari "$_name".'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluarkan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final ok = await ChatGroupService.removeGroupMember(widget.groupId, member.npm);
    if (!mounted) return;
    if (ok) {
      _refresh();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengeluarkan anggota.')),
      );
    }
  }

  Future<void> _toggleAdmin(ChatGroupMember member) async {
    final makeAdmin = !member.isAdmin;
    final ok = await ChatGroupService.setGroupAdmin(widget.groupId, member.npm, makeAdmin);
    if (!mounted) return;
    if (ok) {
      _refresh();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal mengubah peran anggota.')),
      );
    }
  }

  Future<void> _leaveGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari grup?'),
        content: Text(
          'Anda akan keluar dari "$_name". Untuk ikut lagi, Anda perlu '
          'dimasukkan ulang oleh admin grup.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final ok = await ChatGroupService.leaveGroup(widget.groupId, widget.myNpm);
    if (!mounted) return;
    if (ok) {
      _pop(true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal keluar dari grup.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin = _isAdmin == true;

    // Tinggi mengikuti isi dengan batas 85% layar — alasan yang sama seperti
    // pada lembar Buat Grup: tinggi yang dipatok menyisakan ruang kosong besar
    // di bawah tombol terakhir dan membuatnya tampak belum selesai.
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: theme.dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (_isBusy) const LinearProgressIndicator(minHeight: 3),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Center(
                    child: GestureDetector(
                      // Hanya admin yang boleh mengganti foto; anggota lain
                      // yang menekan tidak melakukan apa-apa.
                      onTap: isAdmin && !_isBusy ? _changePhoto : null,
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          GroupAvatar(name: _name, photoUrl: _photoUrl, radius: 44),
                          if (isAdmin)
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Color(0xFF0D47A1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.photo_camera, size: 15, color: Colors.white),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Center(
                    child: Text(
                      _name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Center(
                    child: Text(
                      '$_memberCount anggota',
                      style: TextStyle(fontSize: 12.5, color: theme.hintColor),
                    ),
                  ),
                  if (isAdmin) ...[
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _isBusy ? null : _changeName,
                          icon: const Icon(Icons.edit_rounded, size: 16),
                          label: const Text('Ganti Nama'),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          onPressed: _isBusy ? null : _addMembers,
                          icon: const Icon(Icons.person_add_alt_1_rounded, size: 16),
                          label: const Text('Tambah Anggota'),
                        ),
                      ],
                    ),
                  ],
                  const Divider(height: 32),
                  Text(
                    'ANGGOTA GRUP',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.6,
                      color: theme.hintColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FutureBuilder<List<ChatGroupMember>>(
                    future: _membersFuture,
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(20),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }

                      final members = snapshot.data!;
                      if (members.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          child: Text(
                            'Belum ada anggota yang terbaca.',
                            style: TextStyle(fontSize: 13, color: theme.hintColor),
                          ),
                        );
                      }

                      return Column(
                        children: [
                          for (final member in members) _buildMemberRow(member, isAdmin),
                        ],
                      );
                    },
                  ),
                  const Divider(height: 32),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      onPressed: _isBusy ? null : _leaveGroup,
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: const Text('Keluar dari Grup'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMemberRow(ChatGroupMember member, bool isAdmin) {
    final theme = Theme.of(context);
    final isMe = member.npm.trim() == widget.myNpm.trim();

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: UserAvatar(npm: member.npm, name: member.displayName, radius: 20),
      title: Row(
        children: [
          Flexible(
            child: Text(
              member.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
            ),
          ),
          if (isMe) ...[
            const SizedBox(width: 6),
            Text('(Anda)', style: TextStyle(fontSize: 12, color: theme.hintColor)),
          ],
          if (ChatService.isVerifiedUser(member.userRole, member.npm)) ...[
            const SizedBox(width: 4),
            const Icon(Icons.verified, size: 14, color: Color(0xFF0D47A1)),
          ],
        ],
      ),
      subtitle: Text(
        member.isAdmin ? 'Admin grup' : 'Anggota',
        style: TextStyle(
          fontSize: 12,
          color: member.isAdmin ? const Color(0xFF0D47A1) : theme.hintColor,
          fontWeight: member.isAdmin ? FontWeight.w600 : FontWeight.normal,
        ),
      ),
      // Admin tidak bisa mengeluarkan dirinya dari sini — untuk itu ada
      // tombol "Keluar dari Grup", supaya tidak ada admin yang terhapus
      // tanpa sadar saat sedang mengatur anggota lain.
      trailing: isAdmin && !isMe
          ? PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, size: 18),
              onSelected: (value) {
                if (value == 'remove') _removeMember(member);
                if (value == 'toggle_admin') _toggleAdmin(member);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'toggle_admin',
                  child: Text(member.isAdmin ? 'Jadikan anggota biasa' : 'Jadikan admin grup'),
                ),
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('Keluarkan dari grup', style: TextStyle(color: Colors.red)),
                ),
              ],
            )
          : null,
    );
  }
}
