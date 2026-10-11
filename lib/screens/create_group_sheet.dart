import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/chat_group.dart';
import '../services/chat_group_service.dart';
import '../services/chat_service.dart';
import '../theme/feed_palette.dart';
import '../widgets/group_avatar.dart';
import '../widgets/member_multi_select_sheet.dart';
import '../widgets/user_avatar.dart';

/// Membuka lembar "Buat Grup Baru".
///
/// Mengembalikan grup yang baru dibuat, atau null bila dibatalkan/gagal.
/// Tampilannya memakai palet linimasa (FeedPalette) karena dibuka dari tab
/// Obrolan di dalam layar linimasa.
Future<ChatGroup?> showCreateGroupSheet({
  required BuildContext context,
  required String myNpm,
}) {
  return showModalBottomSheet<ChatGroup>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => feedScoped(
      context,
      _CreateGroupSheet(myNpm: myNpm),
    ),
  );
}

class _CreateGroupSheet extends StatefulWidget {
  const _CreateGroupSheet({required this.myNpm});

  final String myNpm;

  @override
  State<_CreateGroupSheet> createState() => _CreateGroupSheetState();
}

class _CreateGroupSheetState extends State<_CreateGroupSheet> {
  final TextEditingController _nameCtrl = TextEditingController();

  /// Isi foto grup, bukan `File`. `File` berasal dari `dart:io` yang tidak
  /// berfungsi di web, sehingga memasang foto grup dulu mati di PWA — dan
  /// pratinjaunya pun tidak bisa tampil.
  Uint8List? _photo;
  String _photoName = 'grup.jpg';

  final Set<String> _selected = <String>{};
  bool _isCreating = false;

  /// Nama kontak, untuk menampilkan chip anggota yang dipilih. Sumbernya sama
  /// dengan yang dipakai lembar pemilih anggota.
  Future<List<Map<String, dynamic>>>? _contactsFuture;

  @override
  void initState() {
    super.initState();
    _contactsFuture = ChatService.getRegisteredContacts(widget.myNpm);
    _nameCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 80,
    );
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photo = bytes;
      _photoName = picked.name;
    });
  }

  Future<void> _pickMembers() async {
    final picked = await showMemberMultiSelect(
      context: context,
      myNpm: widget.myNpm,
      title: 'Pilih Anggota Grup',
      confirmLabel: 'Pilih',
      initiallySelected: _selected,
    );
    if (picked == null) return;
    setState(() {
      _selected
        ..clear()
        ..addAll(picked);
    });
  }

  Future<void> _create() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    setState(() => _isCreating = true);
    final group = await ChatGroupService.createGroup(
      name: name,
      creatorNpm: widget.myNpm,
      memberNpms: _selected.toList(),
      photo: _photo,
      photoName: _photoName,
    );
    if (!mounted) return;
    setState(() => _isCreating = false);

    if (group != null) {
      Navigator.pop(context, group);
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Gagal membuat grup. Pastikan forum_alumni_and_group_chat.sql '
          'sudah dijalankan di Supabase.',
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canCreate = _nameCtrl.text.trim().isNotEmpty && !_isCreating;

    // Tinggi mengikuti isi, dengan batas 85% layar — BUKAN dipatok 85%.
    // Sebelumnya lembar ini selalu setinggi 85% layar, sehingga saat baru
    // dibuka (belum ada anggota dipilih) tersisa sekitar 40% ruang kosong di
    // tengah dan tampak belum selesai. Sekarang lembar itu memendek saat
    // isinya sedikit, dan memanjang sendiri begitu daftar anggotanya tumbuh.
    final maxHeight = MediaQuery.of(context).size.height * 0.85;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Container(
        decoration: BoxDecoration(
          color: FeedPalette.surface,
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
                color: FeedPalette.sheetHandle,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Buat Grup Baru',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.textPrimary,
                      ),
                    ),
                  ),
                  if (_isCreating)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
            Flexible(
              child: ListView(
                // shrinkWrap: daftar ini yang menentukan tinggi lembar saat
                // isinya pendek. Flexible di atasnya membatasi tingginya —
                // begitu daftarnya panjang, ia menggulir seperti biasa.
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      GestureDetector(
                        onTap: _isCreating ? null : _pickPhoto,
                        child: Stack(
                          alignment: Alignment.bottomRight,
                          children: [
                            _photo == null
                                ? GroupAvatar(
                                    name: _nameCtrl.text.trim().isEmpty ? 'G' : _nameCtrl.text.trim(),
                                    radius: 30,
                                  )
                                : ClipOval(
                                    child: Image.memory(
                                      _photo!,
                                      width: 60,
                                      height: 60,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                            Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Color(0xFF0D47A1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.photo_camera, size: 12, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: TextField(
                          controller: _nameCtrl,
                          enabled: !_isCreating,
                          maxLength: 60,
                          textCapitalization: TextCapitalization.words,
                          style: TextStyle(color: FeedPalette.textPrimary, fontSize: 15),
                          decoration: InputDecoration(
                            labelText: 'Nama grup',
                            labelStyle: TextStyle(color: FeedPalette.textSecondary),
                            hintText: 'mis. Alumni Manajemen 2015',
                            hintStyle: TextStyle(color: FeedPalette.textMuted, fontSize: 13),
                            counterText: '',
                            isDense: true,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Foto grup boleh dikosongkan — bisa dipasang nanti.',
                    style: TextStyle(fontSize: 12, color: FeedPalette.textMuted),
                  ),
                  const Divider(height: 28),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Anggota (${_selected.length})',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: FeedPalette.textPrimary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _isCreating ? null : _pickMembers,
                        icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                        label: Text(_selected.isEmpty ? 'Pilih anggota' : 'Ubah'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (_selected.isEmpty)
                    Text(
                      'Anda akan menjadi admin grup ini. Anggota lain bisa '
                      'ditambahkan sekarang atau nanti.',
                      style: TextStyle(fontSize: 12.5, color: FeedPalette.textSecondary, height: 1.4),
                    )
                  else
                    _buildSelectedMemberList(),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: FeedPalette.accentSolid,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: canCreate ? _create : null,
                    child: const Text('Buat Grup', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedMemberList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _contactsFuture,
      builder: (context, snapshot) {
        final byNpm = <String, Map<String, dynamic>>{
          for (final c in snapshot.data ?? const <Map<String, dynamic>>[])
            c['npm']?.toString().trim() ?? '': c,
        };

        final npms = _selected.toList()..sort();

        return Column(
          children: [
            for (final npm in npms)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: UserAvatar(
                  npm: npm,
                  name: byNpm[npm]?['name']?.toString() ?? npm,
                  radius: 18,
                ),
                title: Text(
                  byNpm[npm]?['name']?.toString() ?? npm,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: FeedPalette.textPrimary),
                ),
                subtitle: Text(
                  'User ID: $npm',
                  style: TextStyle(fontSize: 11.5, color: FeedPalette.textSecondary),
                ),
                trailing: IconButton(
                  icon: Icon(Icons.close_rounded, size: 18, color: FeedPalette.textMuted),
                  tooltip: 'Batalkan pilihan',
                  onPressed: _isCreating
                      ? null
                      : () => setState(() => _selected.remove(npm)),
                ),
              ),
          ],
        );
      },
    );
  }
}
