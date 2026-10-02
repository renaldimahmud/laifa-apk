import 'dart:convert';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import '../services/chat_service.dart';
import 'chat_room_screen.dart';
import 'bumk_marketplace_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.currentUserName,
    required this.currentUserRole,
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    this.currentUserAksesPosting = '',
    this.initialGroup,
    this.isGroupLocked,
  });

  final String currentUserName;
  final String currentUserRole;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserAksesPosting;
  final String? initialGroup;
  final dynamic isGroupLocked;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  int _currentNavIndex = 0;
  bool _isPublishingPost = false;
  double _uploadProgress = 0.0;
  final ImagePicker _picker = ImagePicker();

  Stream<List<Map<String, dynamic>>>? _feedStream;
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchPostCtrl = TextEditingController();
  bool _isSearchingPost = false;
  String _searchPostQuery = '';

  final List<String> _mainGroups = const [
    'Umum',
    'Manajemen (S1)',
    'KP (D3)',
    'Manajemen (S2)',
  ];
  String _selectedGroup = 'Umum';
  String _selectedCategory = 'Semua';

  final GlobalKey<BumkMarketplaceScreenState> _bumkKey = GlobalKey<BumkMarketplaceScreenState>();

  @override
  void initState() {
    super.initState();
    if (widget.initialGroup != null && widget.initialGroup!.isNotEmpty) {
      _selectedGroup = widget.initialGroup!;
    }
    _updateFeedStream();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _searchPostCtrl.dispose();
    super.dispose();
  }

  void _updateFeedStream() {
    _feedStream = Supabase.instance.client
        .from('feed_posts')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(60);
  }

  static String extractFirstName(String fullName) {
    if (fullName.trim().isEmpty) {
      return 'Sivitas';
    }
    String clean = fullName.split(',').first.trim();
    final prefixTitles = <String>{
      'dr', 'dra', 'drs', 'drg', 'drh', 'prof', 'ir', 'h', 'hj',
      'kh', 'k.h', 'k.h.', 'ustadz', 'ustadzah', 'ust', 'kyai', 'raden',
      'tb', 'r', 'rd', 'mr', 'mrs', 'ms'
    };
    final parts = clean.split(RegExp(r'\s+'));
    for (final part in parts) {
      final token = part.replaceAll(RegExp(r'[^a-zA-Z]'), '').toLowerCase();
      if (token.isNotEmpty && !prefixTitles.contains(token)) {
        return part.replaceAll(RegExp(r'[^a-zA-Z]'), '');
      }
    }
    return parts.isNotEmpty ? parts.first : 'Sivitas';
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour >= 4 && hour < 11) {
      return 'Selamat pagi';
    }
    if (hour >= 11 && hour < 15) {
      return 'Selamat siang';
    }
    if (hour >= 15 && hour < 18) {
      return 'Selamat sore';
    }
    return 'Selamat malam';
  }

  static String? extractYoutubeId(String text) {
    final regExp = RegExp(
      r'(?:https?:\/\/)?(?:www\.)?(?:youtube\.com\/(?:watch\?v=|shorts\/|embed\/)|youtu\.be\/)([a-zA-Z0-9_-]{11})',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(text);
    return match?.group(1);
  }

  static String? extractTiktokUrl(String text) {
    final regExp = RegExp(
      r'https?:\/\/(?:www\.|vt\.|vm\.)?tiktok\.com\/[^\s]+',
      caseSensitive: false,
    );
    final match = regExp.firstMatch(text);
    return match?.group(0);
  }

  String _resolveRole(String role, String authorId) {
    final cleanId = authorId.trim().replaceAll(RegExp(r'\D'), '');
    if (cleanId.length == 4 || cleanId.length >= 10) {
      return 'Dosen';
    }
    if (cleanId.length == 5) {
      return 'Staf';
    }
    if (cleanId.length == 7) {
      return 'Mahasiswa';
    }

    final lower = role.toLowerCase();
    if (lower.contains('dosen')) {
      return 'Dosen';
    }
    if (lower.contains('staf') || lower.contains('staff')) {
      return 'Staf';
    }
    if (lower.contains('admin')) {
      return 'Admin';
    }
    return 'Mahasiswa';
  }

  String _formatTimeAgo(dynamic createdAt) {
    if (createdAt == null) {
      return 'Baru saja';
    }
    DateTime? postTime;
    if (createdAt is DateTime) {
      postTime = createdAt;
    } else {
      postTime = DateTime.tryParse(createdAt.toString());
    }
    if (postTime == null) {
      return 'Baru saja';
    }

    final diff = DateTime.now().difference(postTime.toLocal());
    if (diff.inSeconds < 60) {
      return 'Baru saja';
    }
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes} jam lalu';
    }
    if (diff.inHours < 24) {
      return '${diff.inHours} jam lalu';
    }
    if (diff.inDays < 7) {
      return '${diff.inDays} hari lalu';
    }
    final local = postTime.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  List<String> _getSubCategories(String group) {
    final g = group.trim().toLowerCase();
    if (g.contains('s1') || g.contains('manajemen (s1)')) {
      return const ['Semua', 'Akademik', 'Organisasi', 'Event', 'Prodi', 'SDM', 'Keuangan', 'Pemasaran', 'Senat', 'BEM', 'HMPS', 'UKM'];
    } else if (g.contains('d3') || g.contains('kp')) {
      return const ['Semua', 'Akademik', 'Organisasi', 'Event', 'Prodi', 'Senat', 'BEM', 'HMPS KP', 'UKM'];
    } else if (g.contains('s2')) {
      return const ['Semua', 'Akademik', 'Tesis', 'Publikasi', 'Event', 'Prodi'];
    }
    return const ['Semua', 'Akademik', 'Organisasi', 'Event', 'Kreatif'];
  }

  List<String> _getAllowedPostCategories(String group) {
    final allCats = _getSubCategories(group).where((c) => c != 'Semua').toList();
    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    final isOfficial = role == 'Admin' || role == 'Dosen' || role == 'Staf';
    final customAccess = widget.currentUserAksesPosting.toLowerCase();

    return allCats.where((cat) {
      final lowerCat = cat.toLowerCase();
      if (lowerCat == 'prodi') {
        if (isOfficial) {
          return true;
        }
        if (customAccess.contains('prodi') || customAccess.contains('kaprodi') || customAccess.contains('sekprodi')) {
          return true;
        }
        return false;
      }
      return true;
    }).toList();
  }

  String get _effectiveInitialCategory {
    final available = _getAllowedPostCategories(_selectedGroup);
    if (_selectedCategory != 'Semua' && available.contains(_selectedCategory)) {
      return _selectedCategory;
    }
    if (available.contains('Akademik')) {
      return 'Akademik';
    }
    return available.isNotEmpty ? available.first : 'Umum';
  }

  bool _isGroupAccessible(String group) {
    if (widget.isGroupLocked != null) {
      try {
        if (widget.isGroupLocked is bool Function(String)) {
          if ((widget.isGroupLocked as bool Function(String))(group)) {
            return false;
          }
        } else if (widget.isGroupLocked is Function) {
          final dynamic res = (widget.isGroupLocked as Function)(group);
          if (res == true) {
            return false;
          }
        } else if (widget.isGroupLocked is bool) {
          if (widget.isGroupLocked == true && group != 'Umum') {
            return false;
          }
        }
      } catch (_) {}
    }

    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    if (role == 'Admin' || role == 'Dosen' || role == 'Staf') {
      return true;
    }
    if (group.toLowerCase() == 'umum') {
      return true;
    }

    final normUser = widget.currentUserProdi.toLowerCase();
    final normGroup = group.toLowerCase();

    if (normGroup.contains('s1') && normUser.contains('s1')) {
      return true;
    }
    if ((normGroup.contains('d3') || normGroup.contains('kp')) &&
        (normUser.contains('d3') || normUser.contains('kp'))) {
      return true;
    }
    if (normGroup.contains('s2') && normUser.contains('s2')) {
      return true;
    }

    return false;
  }

  bool get _canPostInCurrentGroup {
    return _isGroupAccessible(_selectedGroup);
  }

  Future<String?> _uploadImageToDrive(File imageFile) async {
    try {
      final fileName = 'feed_${DateTime.now().millisecondsSinceEpoch}_${widget.currentUserId}.jpg';
      final storagePath = 'feed/$fileName';
      await Supabase.instance.client.storage.from('campus-media').upload(storagePath, imageFile);
      return Supabase.instance.client.storage.from('campus-media').getPublicUrl(storagePath);
    } catch (e) {
      debugPrint('Error upload ke Supabase: $e');
      rethrow;
    }
  }

  void _handleCreatePostTap({String initialCategory = 'Umum'}) {
    if (!_canPostInCurrentGroup) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Akses terbatas: Anda hanya dapat membuat postingan di grup prodi Anda atau Umum.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    _openCreatePostModal(initialCategory: initialCategory);
  }

  void _openCreatePostModal({String initialCategory = 'Umum'}) {
    final contentController = TextEditingController();
    List<File> selectedImages = [];
    final allowedCats = _getAllowedPostCategories(_selectedGroup);
    String category = allowedCats.contains(initialCategory)
        ? initialCategory
        : (allowedCats.isNotEmpty ? allowedCats.first : 'Umum');
    final effectiveRole = _resolveRole(widget.currentUserRole, widget.currentUserId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> pickImage(ImageSource source) async {
            if (source == ImageSource.gallery) {
              final remaining = 5 - selectedImages.length;
              if (remaining <= 0) {
                return;
              }
              final pickedList = await _picker.pickMultiImage(imageQuality: 70, maxWidth: 1080);
              if (pickedList.isNotEmpty) {
                setModalState(() {
                  for (final p in pickedList.take(remaining)) {
                    selectedImages.add(File(p.path));
                  }
                });
              }
            } else {
              if (selectedImages.length >= 5) {
                return;
              }
              final picked = await _picker.pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 1080);
              if (picked != null) {
                setModalState(() {
                  selectedImages.add(File(picked.path));
                });
              }
            }
          }

          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.only(
              left: 20, right: 20, top: 14,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40, height: 4,
                      decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Buat Postingan Baru', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: const Color(0xFF0D47A1),
                        child: Text(
                          widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(widget.currentUserName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            Text('$effectiveRole • $_selectedGroup', style: const TextStyle(fontSize: 11.5, color: Color(0xFF1769FF))),
                          ],
                        ),
                      ),
                      DropdownButton<String>(
                        value: allowedCats.contains(category) ? category : (allowedCats.isNotEmpty ? allowedCats.first : 'Umum'),
                        underline: const SizedBox(),
                        items: allowedCats.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setModalState(() => category = val);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: contentController,
                    maxLines: 4,
                    decoration: InputDecoration(
                      hintText: 'Apa insight atau info yang ingin dibagikan?',
                      hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: Colors.grey.shade200)),
                    ),
                  ),
                  if (selectedImages.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 80,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: selectedImages.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) => Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.file(selectedImages[idx], width: 80, height: 80, fit: BoxFit.cover),
                            ),
                            Positioned(
                              top: 2, right: 2,
                              child: InkWell(
                                onTap: () => setModalState(() => selectedImages.removeAt(idx)),
                                child: Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                                  child: const Icon(Icons.close, color: Colors.white, size: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.photo_library_rounded, color: Color(0xFF10B981)),
                        onPressed: () => pickImage(ImageSource.gallery),
                      ),
                      IconButton(
                        icon: const Icon(Icons.camera_alt_rounded, color: Color(0xFF1769FF)),
                        onPressed: () => pickImage(ImageSource.camera),
                      ),
                      const Spacer(),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1769FF),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('Kirim'),
                        onPressed: () {
                          final text = contentController.text.trim();
                          final imgs = List<File>.from(selectedImages);
                          if (text.isEmpty && imgs.isEmpty) {
                            return;
                          }

                          final messenger = ScaffoldMessenger.of(context);
                          Navigator.pop(ctx);

                          setState(() {
                            _isPublishingPost = true;
                            _uploadProgress = 0.2;
                          });

                          () async {
                            try {
                              final List<String> urls = [];
                              for (int i = 0; i < imgs.length; i++) {
                                final u = await _uploadImageToDrive(imgs[i]);
                                if (u != null) {
                                  urls.add(u);
                                }
                                if (mounted) {
                                  setState(() {
                                    _uploadProgress = 0.2 + (0.7 * ((i + 1) / imgs.length));
                                  });
                                }
                              }
                              await Supabase.instance.client.from('feed_posts').insert({
                                'author_name': widget.currentUserName,
                                'author_role': effectiveRole,
                                'author_id': widget.currentUserId,
                                'group': _selectedGroup,
                                'category': category,
                                'content': text,
                                'image_url': urls.isNotEmpty ? urls.first : null,
                                'image_urls': urls,
                                'likes_count': 0,
                                'liked_by': <String>[],
                                'user_reactions': <String, dynamic>{},
                                'comments_count': 0,
                              });
                            } catch (e) {
                              if (mounted) {
                                messenger.showSnackBar(SnackBar(content: Text('Gagal kirim: $e')));
                              }
                            } finally {
                              if (mounted) {
                                setState(() {
                                  _isPublishingPost = false;
                                  _uploadProgress = 0.0;
                                });
                              }
                            }
                          }();
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _toggleLike(String postId, List<dynamic> likedBy) async {
    final client = Supabase.instance.client;
    final updatedLikedBy = List<dynamic>.from(likedBy);
    try {
      final res = await client.from('feed_posts').select('user_reactions').eq('id', int.tryParse(postId) ?? postId).maybeSingle();
      final userReactions = Map<String, dynamic>.from(res?['user_reactions'] ?? {});
      if (updatedLikedBy.contains(widget.currentUserId)) {
        updatedLikedBy.remove(widget.currentUserId);
        userReactions.remove(widget.currentUserId);
      } else {
        updatedLikedBy.add(widget.currentUserId);
        userReactions[widget.currentUserId] = '❤️';
      }
      await client.from('feed_posts').update({
        'likes_count': updatedLikedBy.length,
        'liked_by': updatedLikedBy,
        'user_reactions': userReactions,
      }).eq('id', int.tryParse(postId) ?? postId);
    } catch (e) {
      debugPrint('Error like: $e');
    }
  }

  Future<void> _applyPostReaction(String postId, String emoji) async {
    final client = Supabase.instance.client;
    try {
      final res = await client.from('feed_posts').select('liked_by, user_reactions').eq('id', int.tryParse(postId) ?? postId).maybeSingle();
      if (res == null) {
        return;
      }
      final likedBy = List<dynamic>.from(res['liked_by'] ?? []);
      final userReactions = Map<String, dynamic>.from(res['user_reactions'] ?? {});
      if (userReactions[widget.currentUserId] == emoji) {
        userReactions.remove(widget.currentUserId);
        likedBy.remove(widget.currentUserId);
      } else {
        if (!likedBy.contains(widget.currentUserId)) {
          likedBy.add(widget.currentUserId);
        }
        userReactions[widget.currentUserId] = emoji;
      }
      await client.from('feed_posts').update({
        'likes_count': likedBy.length,
        'liked_by': likedBy,
        'user_reactions': userReactions,
      }).eq('id', int.tryParse(postId) ?? postId);
    } catch (e) {
      debugPrint('Error reaction: $e');
    }
  }

  void _showEditPostDialog(String postId, String currentContent) {
    final editController = TextEditingController(text: currentContent);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Kiriman', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: editController,
          maxLines: 4,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            onPressed: () async {
              final newText = editController.text.trim();
              if (newText.isEmpty) {
                return;
              }
              Navigator.pop(ctx);
              await Supabase.instance.client.from('feed_posts').update({'content': newText, 'is_edited': true}).eq('id', int.tryParse(postId) ?? postId);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _confirmDeletePost(String postId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Postingan?'),
        content: const Text('Postingan akan dihapus dari linimasa.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await Supabase.instance.client.from('feed_posts').delete().eq('id', int.tryParse(postId) ?? postId);
            },
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _openCommentsModal(String postId, [String postAuthorId = '', String postAuthorName = '']) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => FullCommentSheet(
        postId: postId,
        postAuthorId: postAuthorId,
        postAuthorName: postAuthorName,
        currentUserId: widget.currentUserId,
        currentUserName: widget.currentUserName,
        currentUserRole: widget.currentUserRole,
      ),
    );
  }

  void _openDedicatedVideoPage(Map<String, dynamic> data, String postId, String videoId) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DedicatedVideoPage(
          postData: data,
          postId: postId,
          videoId: videoId,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          currentUserRole: widget.currentUserRole,
          onToggleLike: (pId, likedBy) => _toggleLike(pId, likedBy),
        ),
      ),
    );
  }

  void _openTiktokPage(Map<String, dynamic> data, String postId, String tiktokUrl) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DedicatedTiktokPage(
          postData: data,
          postId: postId,
          tiktokUrl: tiktokUrl,
          currentUserId: widget.currentUserId,
          currentUserName: widget.currentUserName,
          currentUserRole: widget.currentUserRole,
          onToggleLike: (pId, likedBy) => _toggleLike(pId, likedBy),
        ),
      ),
    );
  }

  void _openFullscreenImage(String imageUrl, [List<String>? allUrls, int initialIndex = 0]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullscreenImageViewer(
          imageUrl: imageUrl,
          imageUrls: allUrls,
          initialIndex: initialIndex,
        ),
      ),
    );
  }

  Widget _buildTopStoriesRow() {
    final stories = [
      {'name': 'Buat Cerita', 'initial': '+', 'isAdd': true, 'color': const Color(0xFF1769FF)},
      {'name': 'Cerita Anda', 'initial': widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'R', 'color': const Color(0xFF1769FF)},
      {'name': 'Andi Pratama', 'initial': 'A', 'color': const Color(0xFFFF5722)},
      {'name': 'Siti Aisyah', 'initial': 'S', 'color': const Color(0xFF009688)},
      {'name': 'Rizky Maulana', 'initial': 'R', 'color': const Color(0xFF9C27B0)},
      {'name': 'Dina Maharani', 'initial': 'D', 'color': const Color(0xFFE91E63)},
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Row(
          children: stories.map((s) {
            final isAdd = s['isAdd'] == true;
            final name = s['name'] as String;
            final initial = s['initial'] as String;
            final color = s['color'] as Color;

            return Padding(
              padding: const EdgeInsets.only(right: 12),
              child: InkWell(
                onTap: () {
                  if (isAdd) {
                    _handleCreatePostTap();
                  } else {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cerita dari $name')));
                  }
                },
                borderRadius: BorderRadius.circular(35),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 58, height: 58,
                      padding: const EdgeInsets.all(2.5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: color, width: 2.2),
                      ),
                      child: CircleAvatar(
                        backgroundColor: isAdd ? const Color(0xFFEFF6FF) : const Color(0xFF0D47A1),
                        child: isAdd
                            ? const Icon(Icons.add, color: Color(0xFF1769FF), size: 24)
                            : Text(initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 17)),
                      ),
                    ),
                    const SizedBox(height: 5),
                    SizedBox(
                      width: 68,
                      child: Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Color(0xFF334155)),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildGreetingAndSearchHeader() {
    final firstName = extractFirstName(widget.currentUserName);
    final initial = widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'R';

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: const Color(0xFF0D47A1),
                child: Text(initial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_getGreeting()}, $firstName',
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Semoga hari ini penuh hal baik ✨',
                      style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(_isSearchingPost ? Icons.close : Icons.search_rounded, color: const Color(0xFF334155)),
                onPressed: () {
                  setState(() {
                    _isSearchingPost = !_isSearchingPost;
                    if (!_isSearchingPost) {
                      _searchPostQuery = '';
                      _searchPostCtrl.clear();
                    }
                  });
                },
              ),
              IconButton(
                icon: const Icon(Icons.notifications_none_rounded, color: Color(0xFF334155)),
                onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tidak ada notifikasi baru')));
                },
              ),
            ],
          ),
          if (_isSearchingPost) ...[
            const SizedBox(height: 8),
            Container(
              height: 40,
              decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(20)),
              child: TextField(
                controller: _searchPostCtrl,
                autofocus: true,
                onChanged: (val) => setState(() => _searchPostQuery = val.trim().toLowerCase()),
                decoration: const InputDecoration(
                  hintText: 'Cari kiriman di linimasa...',
                  prefixIcon: Icon(Icons.search, size: 20, color: Colors.grey),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryPills() {
    final cats = _getSubCategories(_selectedGroup);
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: cats.map((cat) {
            final isSel = _selectedCategory == cat;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InkWell(
                onTap: () => setState(() => _selectedCategory = cat),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    color: isSel ? const Color(0xFF1769FF) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: isSel ? const Color(0xFF1769FF) : const Color(0xFFE2E8F0)),
                  ),
                  child: Text(
                    cat,
                    style: TextStyle(
                      color: isSel ? Colors.white : const Color(0xFF334155),
                      fontWeight: isSel ? FontWeight.bold : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildBerandaBody({bool onlySharedLinks = false}) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _feedStream ?? const Stream.empty(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator(color: Color(0xFF1769FF)));
        }

        final rawDocs = snapshot.data ?? [];
        final filteredDocs = rawDocs.where((data) {
          final content = (data['content'] ?? '').toString();
          final postGroup = (data['group'] ?? 'Umum').toString();
          final postCat = (data['category'] ?? 'Umum').toString();

          if (onlySharedLinks) {
            final yt = extractYoutubeId(content);
            final tt = extractTiktokUrl(content);
            final hasLink = content.contains('http://') || content.contains('https://') || content.contains('www.');
            if (yt == null && tt == null && !hasLink) {
              return false;
            }
          }

          if (_searchPostQuery.isNotEmpty) {
            final auth = (data['author_name'] ?? '').toString().toLowerCase();
            if (!content.toLowerCase().contains(_searchPostQuery) && !auth.contains(_searchPostQuery)) {
              return false;
            }
          }

          if (!onlySharedLinks) {
            String norm(String g) {
              final l = g.toLowerCase();
              if (l.contains('s1')) {
                return 's1';
              }
              if (l.contains('d3') || l.contains('kp')) {
                return 'd3';
              }
              if (l.contains('s2')) {
                return 's2';
              }
              return 'umum';
            }
            if (_selectedGroup != 'Umum' && norm(postGroup) != norm(_selectedGroup)) {
              return false;
            }
            if (_selectedCategory != 'Semua' && postCat.toLowerCase() != _selectedCategory.toLowerCase()) {
              return false;
            }
          }
          return true;
        }).toList();

        if (filteredDocs.isEmpty) {
          return ListView(
            children: [
              const SizedBox(height: 60),
              Center(
                child: Column(
                  children: [
                    Icon(onlySharedLinks ? Icons.link_off_rounded : Icons.forum_outlined, size: 54, color: Colors.grey.shade400),
                    const SizedBox(height: 10),
                    Text(
                      onlySharedLinks ? 'Belum ada postingan yang membagikan tautan/video' : 'Belum ada postingan di kategori ini',
                      style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            ],
          );
        }

        return ListView.builder(
          controller: _scrollController,
          padding: const EdgeInsets.only(top: 8, bottom: 90),
          itemCount: filteredDocs.length,
          itemBuilder: (context, index) {
            final data = filteredDocs[index];
            final postId = (data['id'] ?? index).toString();
            return FeedPostCard(
              key: ValueKey<String>(postId),
              postId: postId,
              data: data,
              currentUserId: widget.currentUserId,
              currentUserRole: widget.currentUserRole,
              currentUserName: widget.currentUserName,
              formatTimeAgo: _formatTimeAgo,
              resolveRole: _resolveRole,
              onToggleLike: _toggleLike,
              onApplyReaction: _applyPostReaction,
              onDeletePost: _confirmDeletePost,
              onEditPost: _showEditPostDialog,
              onOpenComments: (pId, pAuthId, pAuthName) => _openCommentsModal(pId, pAuthId, pAuthName),
              onOpenFullscreenImage: _openFullscreenImage,
              onOpenYoutube: (pId, vId) => _openDedicatedVideoPage(data, pId, vId),
              onOpenTiktok: (pId, tUrl) => _openTiktokPage(data, pId, tUrl),
            );
          },
        );
      },
    );
  }

  Widget _buildGrupTabView() {
    final groupsInfo = [
      {
        'title': _mainGroups[0],
        'desc': 'Ruang terbuka civitas STIELM untuk semua prodi dan jenjang',
        'icon': Icons.public_rounded,
        'color': const Color(0xFF10B981),
      },
      {
        'title': _mainGroups[1],
        'desc': 'Konsentrasi SDM, Keuangan, Pemasaran, Senat, BEM, HMPS',
        'icon': Icons.school_rounded,
        'color': const Color(0xFF1769FF),
      },
      {
        'title': _mainGroups[2],
        'desc': 'Keuangan & Perbankan, Praktikum Perbankan, Laporan KP, HMPS KP',
        'icon': Icons.account_balance_rounded,
        'color': const Color(0xFFF59E0B),
      },
      {
        'title': _mainGroups[3],
        'desc': 'Program Pascasarjana Magister Manajemen, Tesis & Riset Publikasi',
        'icon': Icons.workspace_premium_rounded,
        'color': const Color(0xFF8B5CF6),
      },
    ];

    return Container(
      color: const Color(0xFFF8FAFC),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: Colors.white,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Partisi Ruang Beranda & Grup', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const SizedBox(height: 4),
                const Text('Pilih partisi jenjang studi untuk memfilter linimasa dan subkategori.', style: TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 16, color: Color(0xFF1769FF)),
                      const SizedBox(width: 8),
                      Text('Grup aktif saat ini: $_selectedGroup', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF1769FF))),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: groupsInfo.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, idx) {
                final grp = groupsInfo[idx];
                final title = grp['title'] as String;
                final desc = grp['desc'] as String;
                final icon = grp['icon'] as IconData;
                final color = grp['color'] as Color;
                final isSelected = _selectedGroup == title;
                final isAccessible = _isGroupAccessible(title);

                return InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    if (!isAccessible) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Akses $title digembok. Khusus mahasiswa/dosen jenjang terkait.')),
                      );
                      return;
                    }
                    setState(() {
                      _selectedGroup = title;
                      _selectedCategory = 'Semua';
                      _currentNavIndex = 0;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Linimasa difilter ke: $title'), duration: const Duration(seconds: 1)),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isSelected ? const Color(0xFF1769FF) : const Color(0xFFE2E8F0), width: isSelected ? 1.8 : 1),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 6, offset: const Offset(0, 2)),
                      ],
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: color.withValues(alpha: 0.12),
                          child: Icon(icon, color: color, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5, color: Color(0xFF0F172A))),
                                  const SizedBox(width: 6),
                                  if (!isAccessible)
                                    const Icon(Icons.lock_rounded, size: 14, color: Colors.grey)
                                  else if (isSelected)
                                    const Icon(Icons.check_circle_rounded, size: 15, color: Color(0xFF1769FF)),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(desc, style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), height: 1.3)),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Colors.grey),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChatTabView() {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                const Icon(Icons.chat_bubble_outline_rounded, color: Color(0xFF0D47A1)),
                const SizedBox(width: 8),
                const Text('Obrolan Civitas STIELM', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.sync_rounded),
                  onPressed: () => setState(() {}),
                  tooltip: 'Sinkronkan',
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: () async {
                await ChatService.syncUserProfile(npm: widget.currentUserId, name: widget.currentUserName);
                return await ChatService.getRegisteredContacts(widget.currentUserId);
              }(),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)));
                }
                final contacts = snapshot.data ?? [];
                if (contacts.isEmpty) {
                  return const Center(
                    child: Text('Belum ada kontak civitas lain yang online.', style: TextStyle(color: Colors.grey)),
                  );
                }

                return StreamBuilder<List<Map<String, dynamic>>>(
                  stream: ChatService.getIncomingMessagesStream(widget.currentUserId),
                  builder: (context, msgSnap) {
                    final incoming = msgSnap.data ?? [];
                    final unreadCounts = <String, int>{};
                    for (final m in incoming) {
                      if (m['is_read'] == false) {
                        final s = (m['sender_npm'] ?? '').toString().trim();
                        unreadCounts[s] = (unreadCounts[s] ?? 0) + 1;
                      }
                    }

                    return ListView.separated(
                      itemCount: contacts.length,
                      separatorBuilder: (_, __) => const Divider(height: 1, indent: 68),
                      itemBuilder: (context, i) {
                        final c = contacts[i];
                        final name = c['name'] ?? 'Civitas';
                        final userId = c['npm'] ?? '-';
                        final role = c['role'] ?? 'Mahasiswa';
                        final unread = unreadCounts[userId.toString().trim()] ?? 0;

                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          leading: CircleAvatar(
                            backgroundColor: const Color(0xFF0D47A1),
                            child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                          ),
                          title: Text(name, style: TextStyle(fontWeight: unread > 0 ? FontWeight.bold : FontWeight.w600)),
                          subtitle: Text('ID: $userId • $role', style: const TextStyle(fontSize: 12)),
                          trailing: unread > 0
                              ? Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
                                  child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                                )
                              : const Icon(Icons.chevron_right, color: Colors.grey),
                          onTap: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatRoomScreen(
                                  myNpm: widget.currentUserId,
                                  myName: widget.currentUserName,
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: Column(
        children: [
          if (_isPublishingPost)
            LinearProgressIndicator(value: _uploadProgress, color: const Color(0xFF10B981), minHeight: 3),
          Expanded(
            child: IndexedStack(
              index: _currentNavIndex,
              children: [
                Column(
                  children: [
                    _buildGreetingAndSearchHeader(),
                    _buildTopStoriesRow(),
                    _buildCategoryPills(),
                    const Divider(height: 1, color: Color(0xFFE2E8F0)),
                    Expanded(child: _buildBerandaBody(onlySharedLinks: false)),
                  ],
                ),
                _buildChatTabView(),
                Column(
                  children: [
                    Container(
                      color: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      child: const Row(
                        children: [
                          Icon(Icons.share_outlined, color: Color(0xFF1769FF)),
                          SizedBox(width: 8),
                          Text('Linimasa Tautan & Video Bersama', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                        ],
                      ),
                    ),
                    const Divider(height: 1),
                    Expanded(child: _buildBerandaBody(onlySharedLinks: true)),
                  ],
                ),
                _buildGrupTabView(),
                BumkMarketplaceScreen(
                  key: _bumkKey,
                  currentUserId: widget.currentUserId,
                  currentUserName: widget.currentUserName,
                  currentUserRole: widget.currentUserRole,
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: const Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -2)),
          ],
        ),
        child: SafeArea(
          child: SizedBox(
            height: 58,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildBottomNavItem(0, Icons.home_rounded, 'Beranda'),
                _buildBottomNavItem(1, Icons.chat_bubble_outline_rounded, 'Chat'),
                _buildBottomNavItem(2, Icons.share_outlined, 'Shared'),
                _buildBottomNavItem(3, Icons.groups_outlined, 'Grup'),
                _buildBottomNavItem(4, Icons.storefront_outlined, 'BUMK'),
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          if (_currentNavIndex == 4) {
            _bumkKey.currentState?.showSellProductSheet();
          } else {
            _handleCreatePostTap(initialCategory: _effectiveInitialCategory);
          }
        },
        backgroundColor: const Color(0xFF1769FF),
        foregroundColor: Colors.white,
        elevation: 6,
        shape: const CircleBorder(),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  Widget _buildBottomNavItem(int index, IconData icon, String label) {
    final isSelected = _currentNavIndex == index;
    final color = isSelected ? const Color(0xFF1769FF) : const Color(0xFF64748B);

    return InkWell(
      onTap: () => setState(() => _currentNavIndex = index),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 2),
            Text(label, style: TextStyle(fontSize: 10.5, fontWeight: isSelected ? FontWeight.bold : FontWeight.w500, color: color)),
          ],
        ),
      ),
    );
  }
}

class FeedPostCard extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> data;
  final String currentUserId;
  final String currentUserRole;
  final String currentUserName;
  final String Function(dynamic) formatTimeAgo;
  final String Function(String, String) resolveRole;
  final Future<void> Function(String, List<dynamic>) onToggleLike;
  final Future<void> Function(String, String) onApplyReaction;
  final void Function(String) onDeletePost;
  final void Function(String, String)? onEditPost;
  final void Function(String, String, String) onOpenComments;
  final void Function(String, [List<String>?, int]) onOpenFullscreenImage;
  final void Function(String, String) onOpenYoutube;
  final void Function(String, String) onOpenTiktok;

  const FeedPostCard({
    super.key,
    required this.postId,
    required this.data,
    required this.currentUserId,
    required this.currentUserRole,
    required this.currentUserName,
    required this.formatTimeAgo,
    required this.resolveRole,
    required this.onToggleLike,
    required this.onApplyReaction,
    required this.onDeletePost,
    this.onEditPost,
    required this.onOpenComments,
    required this.onOpenFullscreenImage,
    required this.onOpenYoutube,
    required this.onOpenTiktok,
  });

  @override
  State<FeedPostCard> createState() => _FeedPostCardState();
}

class _FeedPostCardState extends State<FeedPostCard> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isSavingContent = false;

  void _showReactionPickerSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Tanggapi Postingan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final emoji in ['👍', '❤️️', '🥰', '😆', '😮', '😢', '😡'])
                    InkWell(
                      onTap: () {
                        Navigator.pop(bCtx);
                        widget.onApplyReaction(widget.postId, emoji);
                      },
                      child: Text(emoji, style: const TextStyle(fontSize: 28)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _savePostContentToDevice(String? imageUrl, String textContent) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSavingContent = true);
    try {
      Directory? targetDir;
      if (Platform.isAndroid) {
        final publicDownload = Directory('/storage/emulated/0/Download');
        if (publicDownload.existsSync()) {
          targetDir = publicDownload;
        }
      }
      targetDir ??= await getApplicationDocumentsDirectory();

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      if (imageUrl != null && imageUrl.isNotEmpty) {
        final res = await http.get(Uri.parse(imageUrl));
        if (res.statusCode == 200) {
          final file = File('${targetDir.path}/STIELM_$timestamp.jpg');
          await file.writeAsBytes(res.bodyBytes);
          if (mounted) {
            messenger.showSnackBar(SnackBar(content: Text('Gambar disimpan ke: ${file.path}')));
          }
        }
      } else {
        final file = File('${targetDir.path}/STIELM_$timestamp.txt');
        await file.writeAsString(textContent);
        if (mounted) {
          messenger.showSnackBar(SnackBar(content: Text('Teks disimpan ke: ${file.path}')));
        }
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text('Gagal menyimpan: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingContent = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final author = (widget.data['author_name'] ?? 'Anonim').toString();
    final authorId = (widget.data['author_id'] ?? '').toString();
    final category = (widget.data['category'] ?? 'Umum').toString();
    final content = (widget.data['content'] ?? '').toString();
    final imageUrl = widget.data['image_url'] as String?;
    final rawImageUrls = widget.data['image_urls'];
    final List<String> allImageUrls = rawImageUrls is List
        ? rawImageUrls.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : (imageUrl != null && imageUrl.isNotEmpty ? [imageUrl] : []);

    final ytId = _FeedScreenState.extractYoutubeId(content);
    final tiktokUrl = _FeedScreenState.extractTiktokUrl(content);

    final likes = (widget.data['likes_count'] ?? 0) as int;
    final commentsCount = (widget.data['comments_count'] ?? 0) as int;
    final likedBy = (widget.data['liked_by'] as List<dynamic>?) ?? [];
    final isLiked = likedBy.contains(widget.currentUserId);
    final timeAgo = widget.formatTimeAgo(widget.data['created_at']);
    final bool canDelete = widget.currentUserId == authorId || widget.currentUserRole.toLowerCase().contains('admin');

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 8, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 10, 8),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF0D47A1),
                  child: Text(author.isNotEmpty ? author[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              author,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.verified, color: Color(0xFF1769FF), size: 15),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('$timeAgo • $category', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                    ],
                  ),
                ),
                if (canDelete)
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_horiz_rounded, size: 20, color: Colors.grey.shade600),
                    onSelected: (val) {
                      if (val == 'edit') {
                        widget.onEditPost?.call(widget.postId, content);
                      }
                      if (val == 'delete') {
                        widget.onDeletePost(widget.postId);
                      }
                    },
                    itemBuilder: (ctx) => [
                      if (widget.currentUserId == authorId)
                        const PopupMenuItem(value: 'edit', child: Text('Edit Kiriman')),
                      const PopupMenuItem(value: 'delete', child: Text('Hapus Kiriman', style: TextStyle(color: Colors.red))),
                    ],
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: ytId != null
                ? SmartVideoTitleDisplay(content: content, videoId: ytId, fontSize: 14)
                : tiktokUrl != null
                    ? SmartTiktokTitleDisplay(content: content, tiktokUrl: tiktokUrl, fontSize: 14)
                    : Text(content, style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF1E293B))),
          ),
          if (allImageUrls.isNotEmpty) ...[
            const SizedBox(height: 10),
            PostImageCarousel(imageUrls: allImageUrls, onOpenFullscreen: widget.onOpenFullscreenImage),
          ],
          if (ytId != null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: InkWell(
                onTap: () => widget.onOpenYoutube(widget.postId, ytId),
                borderRadius: BorderRadius.circular(14),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: 'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                          fit: BoxFit.cover,
                        ),
                        Container(color: Colors.black26),
                        Center(
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: const BoxDecoration(color: Color(0xFFCC0000), shape: BoxShape.circle),
                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (tiktokUrl != null && ytId == null) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TiktokFeedPreviewCard(tiktokUrl: tiktokUrl, onTap: () => widget.onOpenTiktok(widget.postId, tiktokUrl)),
            ),
          ],
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                InkWell(
                  onTap: () => widget.onToggleLike(widget.postId, likedBy),
                  onLongPress: () => _showReactionPickerSheet(context),
                  child: Row(
                    children: [
                      Icon(isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 20, color: isLiked ? Colors.red : const Color(0xFF64748B)),
                      const SizedBox(width: 5),
                      Text('$likes', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: isLiked ? Colors.red : const Color(0xFF475569))),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                InkWell(
                  onTap: () => widget.onOpenComments(widget.postId, authorId, author),
                  child: Row(
                    children: [
                      const Icon(Icons.chat_bubble_outline_rounded, size: 19, color: Color(0xFF64748B)),
                      const SizedBox(width: 5),
                      Text('$commentsCount', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                    ],
                  ),
                ),
                const SizedBox(width: 20),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.share_outlined, size: 20, color: Color(0xFF64748B)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: content));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tautan kiriman disalin')));
                  },
                ),
                const Spacer(),
                _isSavingContent
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.bookmark_border_rounded, size: 22, color: Color(0xFF64748B)),
                        onPressed: () => _savePostContentToDevice(imageUrl, content),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PostImageCarousel extends StatefulWidget {
  final List<String> imageUrls;
  final void Function(String imageUrl, List<String>? allUrls, int index)? onOpenFullscreen;

  const PostImageCarousel({super.key, required this.imageUrls, this.onOpenFullscreen});

  @override
  State<PostImageCarousel> createState() => _PostImageCarouselState();
}

class _PostImageCarouselState extends State<PostImageCarousel> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.imageUrls.isEmpty) {
      return const SizedBox.shrink();
    }
    if (widget.imageUrls.length == 1) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: GestureDetector(
            onTap: () => widget.onOpenFullscreen?.call(widget.imageUrls.first, widget.imageUrls, 0),
            child: CachedNetworkImage(
              imageUrl: widget.imageUrls.first,
              fit: BoxFit.cover,
              width: double.infinity,
              placeholder: (_, __) => Container(height: 200, color: Colors.grey.shade100),
            ),
          ),
        ),
      );
    }
    return Column(
      children: [
        SizedBox(
          height: 240,
          child: PageView.builder(
            itemCount: widget.imageUrls.length,
            onPageChanged: (i) => setState(() => _currentIndex = i),
            itemBuilder: (ctx, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: GestureDetector(
                  onTap: () => widget.onOpenFullscreen?.call(widget.imageUrls[i], widget.imageUrls, i),
                  child: CachedNetworkImage(imageUrl: widget.imageUrls[i], fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            widget.imageUrls.length,
            (idx) => Container(
              margin: const EdgeInsets.symmetric(horizontal: 2.5),
              width: _currentIndex == idx ? 16 : 6,
              height: 5,
              decoration: BoxDecoration(
                color: _currentIndex == idx ? const Color(0xFF1769FF) : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class SmartVideoTitleDisplay extends StatefulWidget {
  final String content;
  final String? videoId;
  final double fontSize;
  const SmartVideoTitleDisplay({super.key, required this.content, required this.videoId, this.fontSize = 14});

  @override
  State<SmartVideoTitleDisplay> createState() => _SmartVideoTitleDisplayState();
}

class _SmartVideoTitleDisplayState extends State<SmartVideoTitleDisplay> {
  static final Map<String, String> _titleCache = {};
  String? _videoTitle;

  @override
  void initState() {
    super.initState();
    _fetchTitle();
  }

  void _fetchTitle() async {
    if (widget.videoId == null) {
      return;
    }
    final vId = widget.videoId!;
    if (_titleCache.containsKey(vId)) {
      if (mounted) {
        setState(() => _videoTitle = _titleCache[vId]);
      }
      return;
    }
    try {
      final res = await http.get(Uri.parse('https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$vId&format=json'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final title = data['title'] as String?;
        if (title != null && title.isNotEmpty) {
          _titleCache[vId] = title;
          if (mounted) {
            setState(() => _videoTitle = title);
          }
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final textWithoutLink = widget.content.replaceAll(RegExp(r'https?:\/\/[^\s]+'), '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (textWithoutLink.isNotEmpty) ...[
          Text(textWithoutLink, style: TextStyle(fontSize: widget.fontSize, height: 1.4, color: const Color(0xFF1E293B))),
          const SizedBox(height: 6),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2, right: 6),
              child: Icon(Icons.play_circle_fill, color: Colors.red, size: 18),
            ),
            Expanded(
              child: Text(
                _videoTitle ?? 'Memuat judul video...',
                style: TextStyle(fontSize: widget.fontSize, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A), height: 1.3),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class SmartTiktokTitleDisplay extends StatefulWidget {
  final String content;
  final String tiktokUrl;
  final double fontSize;
  const SmartTiktokTitleDisplay({super.key, required this.content, required this.tiktokUrl, this.fontSize = 14});

  @override
  State<SmartTiktokTitleDisplay> createState() => _SmartTiktokTitleDisplayState();
}

class _SmartTiktokTitleDisplayState extends State<SmartTiktokTitleDisplay> {
  String? _title;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  void _fetch() async {
    try {
      final res = await http.get(Uri.parse('https://www.tiktok.com/oembed?url=${Uri.encodeComponent(widget.tiktokUrl)}'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        if (mounted) {
          setState(() => _title = data['title'] as String?);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final textWithoutLink = widget.content.replaceAll(RegExp(r'https?:\/\/[^\s]+'), '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (textWithoutLink.isNotEmpty) ...[
          Text(textWithoutLink, style: TextStyle(fontSize: widget.fontSize, height: 1.4, color: const Color(0xFF1E293B))),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2, right: 6),
              child: Icon(Icons.music_note, color: Colors.black, size: 16),
            ),
            Expanded(
              child: Text(_title ?? 'Video TikTok', style: TextStyle(fontSize: widget.fontSize, fontWeight: FontWeight.bold, color: const Color(0xFF0F172A), height: 1.3)),
            ),
          ],
        ),
      ],
    );
  }
}

class TiktokFeedPreviewCard extends StatelessWidget {
  final String tiktokUrl;
  final VoidCallback onTap;
  const TiktokFeedPreviewCard({super.key, required this.tiktokUrl, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(color: const Color(0xFF010101), child: const Center(child: Icon(Icons.music_note, color: Colors.white24, size: 50))),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(color: Color(0xFFEE1D52), shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 36),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FullscreenImageViewer extends StatefulWidget {
  final String? imageUrl;
  final List<String>? imageUrls;
  final int initialIndex;
  const FullscreenImageViewer({super.key, this.imageUrl, this.imageUrls, this.initialIndex = 0});

  @override
  State<FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<FullscreenImageViewer> {
  late final List<String> _urls;
  late int _curr;

  @override
  void initState() {
    super.initState();
    _urls = widget.imageUrls != null && widget.imageUrls!.isNotEmpty
        ? widget.imageUrls!
        : (widget.imageUrl != null ? [widget.imageUrl!] : []);
    _curr = widget.initialIndex.clamp(0, _urls.isEmpty ? 0 : _urls.length - 1);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: _urls.length > 1 ? Text('${_curr + 1} dari ${_urls.length}', style: const TextStyle(color: Colors.white)) : null,
      ),
      body: PageView.builder(
        itemCount: _urls.length,
        onPageChanged: (i) => setState(() => _curr = i),
        itemBuilder: (ctx, i) => InteractiveViewer(
          child: Center(child: CachedNetworkImage(imageUrl: _urls[i], fit: BoxFit.contain)),
        ),
      ),
    );
  }
}

class FullCommentSheet extends StatefulWidget {
  final String postId;
  final String postAuthorId;
  final String postAuthorName;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;
  const FullCommentSheet({
    super.key,
    required this.postId,
    this.postAuthorId = '',
    this.postAuthorName = '',
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
  });

  @override
  State<FullCommentSheet> createState() => _FullCommentSheetState();
}

class _FullCommentSheetState extends State<FullCommentSheet> {
  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final postIdNum = int.tryParse(widget.postId) ?? widget.postId;

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 16, right: 16, top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 12,
      ),
      child: Column(
        children: [
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10))),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Komentar & Diskusi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
              IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
            ],
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('feed_comments')
                  .stream(primaryKey: ['id'])
                  .eq('post_id', postIdNum)
                  .order('created_at', ascending: true),
              builder: (context, snapshot) {
                final comments = snapshot.data ?? [];
                if (comments.isEmpty) {
                  return const Center(child: Text('Belum ada komentar. Tulis yang pertama!'));
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: comments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final c = comments[i];
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: const Color(0xFF0D47A1),
                          child: Text((c['author_name'] ?? 'U')[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 11)),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(14)),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(c['author_name'] ?? 'Sivitas', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                const SizedBox(height: 2),
                                Text(c['comment'] ?? '', style: const TextStyle(fontSize: 13)),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  decoration: InputDecoration(
                    hintText: 'Tulis komentar...',
                    filled: true,
                    fillColor: const Color(0xFFF1F5F9),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send_rounded, color: Color(0xFF1769FF)),
                onPressed: () async {
                  final text = _ctrl.text.trim();
                  if (text.isEmpty) {
                    return;
                  }
                  _ctrl.clear();
                  await Supabase.instance.client.from('feed_comments').insert({
                    'post_id': postIdNum,
                    'author_name': widget.currentUserName,
                    'author_role': widget.currentUserRole,
                    'author_id': widget.currentUserId,
                    'comment': text,
                  });
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class DedicatedVideoPage extends StatefulWidget {
  final Map<String, dynamic> postData;
  final String postId;
  final String videoId;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;
  final Function(String, List<dynamic>) onToggleLike;

  const DedicatedVideoPage({
    super.key,
    required this.postData,
    required this.postId,
    required this.videoId,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
    required this.onToggleLike,
  });

  @override
  State<DedicatedVideoPage> createState() => _DedicatedVideoPageState();
}

class _DedicatedVideoPageState extends State<DedicatedVideoPage> {
  late final YoutubePlayerController _controller;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(showControls: true, mute: false),
    );
  }

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        title: Text(widget.postData['author_name'] ?? 'Video YouTube'),
      ),
      body: Column(
        children: [
          AspectRatio(aspectRatio: 16 / 9, child: YoutubePlayer(controller: _controller)),
          Padding(
            padding: const EdgeInsets.all(14),
            child: SmartVideoTitleDisplay(content: widget.postData['content'] ?? '', videoId: widget.videoId),
          ),
          const Divider(),
          Expanded(
            child: FullCommentSheet(
              postId: widget.postId,
              currentUserId: widget.currentUserId,
              currentUserName: widget.currentUserName,
              currentUserRole: widget.currentUserRole,
            ),
          ),
        ],
      ),
    );
  }
}

class DedicatedTiktokPage extends StatefulWidget {
  final Map<String, dynamic> postData;
  final String postId;
  final String tiktokUrl;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;
  final Function(String, List<dynamic>) onToggleLike;

  const DedicatedTiktokPage({
    super.key,
    required this.postData,
    required this.postId,
    required this.tiktokUrl,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
    required this.onToggleLike,
  });

  @override
  State<DedicatedTiktokPage> createState() => _DedicatedTiktokPageState();
}

class _DedicatedTiktokPageState extends State<DedicatedTiktokPage> {
  WebViewController? _webViewController;

  @override
  void initState() {
    super.initState();
    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..loadRequest(Uri.parse(widget.tiktokUrl));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Video TikTok'),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 300,
            child: _webViewController != null ? WebViewWidget(controller: _webViewController!) : const SizedBox(),
          ),
          const Divider(),
          Expanded(
            child: FullCommentSheet(
              postId: widget.postId,
              currentUserId: widget.currentUserId,
              currentUserName: widget.currentUserName,
              currentUserRole: widget.currentUserRole,
            ),
          ),
        ],
      ),
    );
  }
}