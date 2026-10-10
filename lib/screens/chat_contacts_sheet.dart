import 'package:flutter/material.dart';
import '../services/chat_service.dart';
import '../widgets/user_avatar.dart';
import 'chat_room_screen.dart';

class ChatContactsSheet extends StatefulWidget {
  final String myNpm;
  final String myName;
  

  const ChatContactsSheet({
    super.key,
    required this.myNpm,
    required this.myName,
    
  });

  @override
  State<ChatContactsSheet> createState() => _ChatContactsSheetState();
}

class _ChatContactsSheetState extends State<ChatContactsSheet> {
  final TextEditingController _searchController = TextEditingController();
  List<Map<String, dynamic>> _contacts = [];
  List<Map<String, dynamic>> _filtered = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadContacts();
    _searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    setState(() => _isLoading = true);
    await ChatService.syncUserProfile(npm: widget.myNpm, name: widget.myName);
    // Segarkan peta avatar agar foto terbaru user lain ikut terbaca
    await ChatService.syncAllAvatars();
    final data = await ChatService.getRegisteredContacts(widget.myNpm);
    if (mounted) {
      setState(() {
        _contacts = data;
        _filtered = data;
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    final q = _searchController.text.toLowerCase().trim();
    setState(() {
      if (q.isEmpty) {
        _filtered = List.from(_contacts);
      } else {
        _filtered = _contacts.where((c) {
          final name = (c['name'] ?? '').toString().toLowerCase();
          final npm = (c['npm'] ?? '').toString().toLowerCase();
          return name.contains(q) || npm.contains(q);
        }).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 10, bottom: 6),
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey[300],
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.chat_bubble_outline, color: Color(0xFF0D47A1)),
                const SizedBox(width: 8),
                const Text(
                  'Obrolan Civitas',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _loadContacts,
                  tooltip: 'Segarkan',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Cari nama atau User ID...',
                prefixIcon: const Icon(Icons.search),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(25),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                filled: true,
                fillColor: Colors.grey[100],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filtered.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.people_outline, size: 48, color: Colors.grey),
                              const SizedBox(height: 8),
                              const Text(
                                'Belum ada kontak lain yang online.',
                                style: TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Profil Anda (${widget.myName}) sudah otomatis terdaftar!',
                                style: const TextStyle(fontSize: 12, color: Colors.grey),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      )
                    : StreamBuilder<List<Map<String, dynamic>>>(
                        stream: ChatService.getIncomingMessagesStream(widget.myNpm),
                        builder: (context, snapshot) {
                          final incoming = snapshot.data ?? [];
                          final unreadCounts = <String, int>{};
                          for (final m in incoming) {
                            if (m['is_read'] == false) {
                              final s = (m['sender_npm'] ?? '').toString().trim();
                              unreadCounts[s] = (unreadCounts[s] ?? 0) + 1;
                            }
                          }

                          return ListView.separated(
                            itemCount: _filtered.length,
                            separatorBuilder: (_, __) => const Divider(height: 1),
                            itemBuilder: (context, i) {
                              final c = _filtered[i];
                              final name = c['name'] ?? 'Civitas';
                              final userId = c['npm'] ?? '-';
                              final role = c['role'] ?? 'Mahasiswa';
                              final unread = unreadCounts[userId.toString().trim()] ?? 0;

                              return ListTile(
                                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                                leading: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    UserAvatar(
                                      npm: userId.toString(),
                                      name: name.toString(),
                                      radius: 20,
                                      previewable: true,
                                      previewSubtitle: 'User ID: $userId',
                                    ),
                                    if (unread > 0)
                                      Positioned(
                                        right: -2,
                                        bottom: -2,
                                        child: Container(
                                          width: 12,
                                          height: 12,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFEF4444),
                                            shape: BoxShape.circle,
                                            border: Border.all(color: Colors.white, width: 2),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600,
                                          color: const Color(0xFF0F2C59),
                                        ),
                                      ),
                                    ),
                                    // Lencana centang biru untuk dosen dan staf.
                                    // Warna literal biru terang, bukan
                                    // FeedPalette: lembar ini memang memakai
                                    // warnanya sendiri, bukan palet linimasa.
                                    if (ChatService.isVerifiedUser(
                                        role.toString(), userId.toString())) ...[
                                      const SizedBox(width: 4),
                                      const Icon(Icons.verified,
                                          size: 15, color: Color(0xFF1769FF)),
                                    ],
                                  ],
                                ),
                                subtitle: Text('User ID: $userId • $role'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (unread > 0) ...[
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEF4444),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          unread > 99 ? '99+' : '$unread',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            height: 1.0,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                    ],
                                    const Icon(Icons.chevron_right, color: Colors.grey),
                                  ],
                                ),
                                onTap: () {
                                  Navigator.pop(context);
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => ChatRoomScreen(
                                        myNpm: widget.myNpm,
                                        myName: widget.myName,
                                        targetNpm: userId,
                                        targetName: name,
                                        
                                      ),
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
