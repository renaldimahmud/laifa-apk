import 'package:flutter/material.dart';

import '../services/chat_service.dart';
import '../theme/feed_palette.dart';
import 'user_avatar.dart';

/// Membuka lembar "pilih beberapa orang".
///
/// Mengembalikan himpunan User ID yang dipilih, atau **null** bila lembar
/// ditutup tanpa menekan tombol pilih — jadi pemanggil bisa membedakan
/// "batal" dari "tidak memilih siapa pun".
Future<Set<String>?> showMemberMultiSelect({
  required BuildContext context,
  required String myNpm,
  String title = 'Pilih Anggota',
  String confirmLabel = 'Tambahkan',
  Set<String> initiallySelected = const {},
  Set<String> excluded = const {},
}) {
  return showModalBottomSheet<Set<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => feedScoped(
      context,
      _MemberMultiSelectSheet(
        myNpm: myNpm,
        title: title,
        confirmLabel: confirmLabel,
        initiallySelected: initiallySelected,
        excluded: excluded,
      ),
    ),
  );
}

class _MemberMultiSelectSheet extends StatefulWidget {
  const _MemberMultiSelectSheet({
    required this.myNpm,
    required this.title,
    required this.confirmLabel,
    required this.initiallySelected,
    required this.excluded,
  });

  final String myNpm;
  final String title;
  final String confirmLabel;
  final Set<String> initiallySelected;
  final Set<String> excluded;

  @override
  State<_MemberMultiSelectSheet> createState() => _MemberMultiSelectSheetState();
}

class _MemberMultiSelectSheetState extends State<_MemberMultiSelectSheet> {
  late final Set<String> _selected;
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  late Future<List<Map<String, dynamic>>> _contactsFuture;

  @override
  void initState() {
    super.initState();
    _selected = {...widget.initiallySelected};
    _contactsFuture = ChatService.getRegisteredContacts(widget.myNpm);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Tinggi sengaja dipatok 85% layar: daftar anggota bisa panjang, dan
    // lembar yang ikut memendek saat papan tombol muncul membuat daftarnya
    // melompat-lompat saat mencari.
    return FractionallySizedBox(
      heightFactor: 0.85,
      child: Container(
        decoration: BoxDecoration(
          color: FeedPalette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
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
                      widget.title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.textPrimary,
                      ),
                    ),
                  ),
                  Text(
                    '${_selected.length} dipilih',
                    style: TextStyle(fontSize: 12.5, color: FeedPalette.textSecondary),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _searchCtrl,
                style: TextStyle(color: FeedPalette.textPrimary, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Cari nama atau User ID...',
                  hintStyle: TextStyle(color: FeedPalette.textMuted, fontSize: 13),
                  prefixIcon: Icon(Icons.search_rounded, size: 20, color: FeedPalette.textMuted),
                  isDense: true,
                  filled: true,
                  fillColor: FeedPalette.canvas,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: FeedPalette.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: FeedPalette.border),
                  ),
                ),
                onChanged: (value) => setState(() => _query = value.trim().toLowerCase()),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _contactsFuture,
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final contacts = snapshot.data!.where((c) {
                    final npm = c['npm']?.toString().trim() ?? '';
                    if (npm.isEmpty) return false;
                    if (npm == widget.myNpm.trim()) return false;
                    if (widget.excluded.contains(npm)) return false;
                    if (_query.isEmpty) return true;
                    final name = (c['name'] ?? '').toString().toLowerCase();
                    return name.contains(_query) || npm.toLowerCase().contains(_query);
                  }).toList();

                  if (contacts.isEmpty) {
                    return Center(
                      child: Text(
                        _query.isEmpty
                            ? 'Belum ada kontak terdaftar.'
                            : 'Tidak ada kontak yang cocok.',
                        style: TextStyle(color: FeedPalette.textMuted, fontSize: 13),
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount: contacts.length,
                    itemBuilder: (context, i) => _buildRow(contacts[i]),
                  );
                },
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
                    // Boleh menekan dengan pilihan kosong: di layar "Tambah
                    // Anggota" itu berarti tidak ada yang ditambahkan.
                    onPressed: () => Navigator.pop(context, _selected),
                    child: Text(
                      widget.confirmLabel,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(Map<String, dynamic> contact) {
    final npm = contact['npm'].toString().trim();
    final name = (contact['name'] ?? npm).toString();
    final role = contact['role']?.toString();
    final isSelected = _selected.contains(npm);

    return ListTile(
      onTap: () {
        setState(() {
          if (isSelected) {
            _selected.remove(npm);
          } else {
            _selected.add(npm);
          }
        });
      },
      leading: UserAvatar(npm: npm, name: name, radius: 20),
      title: Row(
        children: [
          Flexible(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: FeedPalette.textPrimary,
              ),
            ),
          ),
          if (ChatService.isVerifiedUser(role, npm)) ...[
            const SizedBox(width: 4),
            Icon(Icons.verified, size: 14, color: FeedPalette.accent),
          ],
        ],
      ),
      subtitle: Text(
        'User ID: $npm',
        style: TextStyle(fontSize: 12, color: FeedPalette.textSecondary),
      ),
      trailing: Checkbox(
        value: isSelected,
        activeColor: FeedPalette.accentSolid,
        onChanged: (_) {
          setState(() {
            if (isSelected) {
              _selected.remove(npm);
            } else {
              _selected.add(npm);
            }
          });
        },
      ),
    );
  }
}
