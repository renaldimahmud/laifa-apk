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

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.currentUserName,
    required this.currentUserRole,
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    this.currentUserAksesPosting = '',
  });

  final String currentUserName;
  final String currentUserRole;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserAksesPosting;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isPublishingPost = false;
  double _uploadProgress = 0.0;
  final ImagePicker _picker = ImagePicker();

  Stream<List<Map<String, dynamic>>>? _feedStream;
  final ScrollController _scrollController = ScrollController();
  final List<String> _mainGroups = const [
    'Umum',
    'Manajemen (S1)',
    'KP (D3)',
    'Manajemen (S2)',
  ];
  String _selectedGroup = 'Umum';
  String _selectedCategory = 'Semua';

  Widget _buildTopUploadingBanner() {
    return SizedBox(
      height: 3.0,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        tween: Tween<double>(begin: 0.0, end: _uploadProgress),
        builder: (context, value, _) {
          return Container(
            decoration: const BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: Color(0xCC00FF88),
                  blurRadius: 6,
                  spreadRadius: 0.5,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: LinearProgressIndicator(
              value: value.clamp(0.0, 1.0),
              backgroundColor: const Color(0x2200FF88),
              valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF00FF88)),
              minHeight: 3.0,
            ),
          );
        },
      ),
    );
  }

  List<String> _getSubCategories(String group) {
    final g = group.trim().toLowerCase();
    if (g.contains('s1') || g.contains('manajemen (s1)')) {
      return const ['Semua', 'Prodi', 'SDM', 'Keuangan', 'Pemasaran', 'Senat', 'BEM', 'HMPS', 'UKM'];
    } else if (g.contains('d3') || g.contains('kp')) {
      return const ['Semua', 'Prodi', 'Senat', 'BEM', 'HMPS KP', 'UKM'];
    } else if (g.contains('s2')) {
      return const ['Semua', 'Prodi', 'Akademik', 'Tesis', 'Publikasi'];
    } else if (g == 'umum') {
      return const ['Semua', 'Akademik', 'Organisasi', 'Event', 'Kreatif'];
    }
    return const ['Semua'];
  }

  List<String> _getPostCategories(String group) {
    return _getSubCategories(group).where((c) => c != 'Semua').toList();
  }

  String get _effectiveInitialCategory {
    final available = _getAllowedPostCategories(_selectedGroup);
    if (_selectedCategory != 'Semua' && available.contains(_selectedCategory)) {
      return _selectedCategory;
    }
    if (available.contains('Prodi')) {
      return 'Prodi';
    }
    return available.isNotEmpty ? available.first : 'Umum';
  }

  bool _isGroupAccessible(String group) {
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
    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    if (role == 'Admin' || role == 'Dosen' || role == 'Staf') {
      return true;
    }
    if (_selectedGroup == 'Umum') {
      return true;
    }

    final normUser = widget.currentUserProdi.toLowerCase();
    final normGroup = _selectedGroup.toLowerCase();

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

  List<String> _getAllowedPostCategories(String group) {
    final allCats = _getPostCategories(group);
    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    final isOfficial = role == 'Admin' || role == 'Dosen' || role == 'Staf';
    final customAccess = widget.currentUserAksesPosting.toLowerCase();

    return allCats.where((cat) {
      final lowerCat = cat.toLowerCase();
      if (lowerCat == 'prodi') {
        if (isOfficial) return true;
        if (customAccess.contains('prodi') || customAccess.contains('kaprodi') || customAccess.contains('sekprodi')) {
          return true;
        }
        return false;
      }
      return true;
    }).toList();
  }

  void _handleCreatePostTap({String initialCategory = 'Umum'}) {
    if (!_canPostInCurrentGroup) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Akses terbatas: Anda hanya dapat membuat postingan di grup Umum atau prodi Anda.',
          ),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    _openCreatePostModal(initialCategory: initialCategory);
  }

  void _updateFeedStream() {
    _feedStream = Supabase.instance.client
        .from('feed_posts')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(60);
  }

  @override
  void initState() {
    super.initState();
    _updateFeedStream();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static String _extractFirstName(String fullName) {
    if (fullName.trim().isEmpty) return 'Sivitas';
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
    if (hour >= 4 && hour < 11) return '☀️ Selamat pagi';
    if (hour >= 11 && hour < 15) return '🌤️ Selamat siang';
    if (hour >= 15 && hour < 18) return '🌅 Selamat sore';
    return '🌙 Selamat malam';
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
    if (cleanId.length == 4 || cleanId.length >= 10) return 'Dosen';
    if (cleanId.length == 5) return 'Staf';
    if (cleanId.length == 7) return 'Mahasiswa';

    final lower = role.toLowerCase();
    if (lower.contains('dosen')) return 'Dosen';
    if (lower.contains('staf') || lower.contains('staff')) return 'Staf';
    if (lower.contains('admin')) return 'Admin';
    return 'Mahasiswa';
  }

  String _formatTimeAgo(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? postTime;
    if (createdAt is DateTime) {
      postTime = createdAt;
    } else {
      postTime = DateTime.tryParse(createdAt.toString());
    }
    if (postTime == null) return 'Baru saja';

    final diff = DateTime.now().difference(postTime.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hr lalu';
    final local = postTime.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  Future<String?> _uploadImageToDrive(File imageFile) async {
    try {
      final fileName = 'feed_${DateTime.now().millisecondsSinceEpoch}_${widget.currentUserId}.jpg';
      final storagePath = 'feed/$fileName';

      await Supabase.instance.client.storage
          .from('campus-media')
          .upload(storagePath, imageFile);

      final publicUrl = Supabase.instance.client.storage
          .from('campus-media')
          .getPublicUrl(storagePath);

      return publicUrl;
    } catch (e) {
      debugPrint('Error upload ke Supabase Storage: $e');
      rethrow;
    }
  }

  void _openCreatePostModal({String initialCategory = 'Umum'}) {
    final contentController = TextEditingController();
    List<File> selectedImages = [];

    final allowedCats = _getAllowedPostCategories(_selectedGroup);
    String targetCat = initialCategory;
    if (targetCat == 'Semua' || !allowedCats.contains(targetCat)) {
      targetCat = allowedCats.contains('Prodi')
          ? 'Prodi'
          : (allowedCats.isNotEmpty ? allowedCats.first : 'Umum');
    }
    String category = targetCat;
    final effectiveRole = _resolveRole(widget.currentUserRole, widget.currentUserId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> pickImage(ImageSource source) async {
            try {
              if (source == ImageSource.gallery) {
                final remaining = 5 - selectedImages.length;
                if (remaining <= 0) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Maksimal 5 foto per postingan')),
                  );
                  return;
                }
                final pickedList = await _picker.pickMultiImage(imageQuality: 70, maxWidth: 1080, maxHeight: 1080);
                if (pickedList.isNotEmpty) {
                  setModalState(() {
                    for (final p in pickedList.take(remaining)) {
                      selectedImages.add(File(p.path));
                    }
                  });
                  if (pickedList.length > remaining && ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text('Hanya $remaining foto yang ditambahkan (maksimal 5 foto)')),
                    );
                  }
                }
              } else {
                if (selectedImages.length >= 5) {
                  ScaffoldMessenger.of(ctx).showSnackBar(
                    const SnackBar(content: Text('Maksimal 5 foto per postingan')),
                  );
                  return;
                }
                final picked = await _picker.pickImage(source: ImageSource.camera, imageQuality: 70, maxWidth: 1080, maxHeight: 1080);
                if (picked != null) {
                  setModalState(() {
                    selectedImages.add(File(picked.path));
                  });
                }
              }
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Gagal memilih gambar: $e')),
                );
              }
            }
          }

          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 14,
              bottom: MediaQuery.of(context).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Buat Postingan Baru',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: Colors.black54),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 1, color: Color(0xFFE2E8F0)),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFF1769FF),
                        child: Text(
                          widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'U',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.currentUserName,
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: Color(0xFF0F172A)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              effectiveRole,
                              style: const TextStyle(fontSize: 11.5, color: Color(0xFF1769FF), fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                      StatefulBuilder(
                        builder: (context, setDropState) {
                          final currentAllowed = _getAllowedPostCategories(_selectedGroup);
                          final selectedVal = currentAllowed.contains(category)
                              ? category
                              : (currentAllowed.isNotEmpty ? currentAllowed.first : 'Umum');
                          return DropdownButton<String>(
                            value: selectedVal,
                            underline: const SizedBox(),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF1769FF)),
                            items: currentAllowed
                                .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => category = val);
                              }
                            },
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: contentController,
                    maxLines: 5,
                    style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xFF0F172A)),
                    decoration: InputDecoration(
                      hintText: 'Apa Insight yang akan dibagikan?',
                      hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
                      filled: true,
                      fillColor: const Color(0xFFF8FAFC),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFF1769FF), width: 1.5),
                      ),
                      contentPadding: const EdgeInsets.all(16),
                    ),
                  ),
                  if (selectedImages.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Foto Terpilih (${selectedImages.length}/5):',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                        ),
                        TextButton(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(50, 24)),
                          onPressed: () => setModalState(() => selectedImages.clear()),
                          child: const Text('Hapus Semua', style: TextStyle(fontSize: 11.5, color: Colors.redAccent)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 104,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: selectedImages.length < 5 ? selectedImages.length + 1 : selectedImages.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          if (idx == selectedImages.length && selectedImages.length < 5) {
                            return InkWell(
                              onTap: () => pickImage(ImageSource.gallery),
                              borderRadius: BorderRadius.circular(12),
                              child: Container(
                                width: 96,
                                height: 100,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.add_photo_alternate_rounded, color: Color(0xFF1769FF), size: 26),
                                    SizedBox(height: 4),
                                    Text('Tambah', style: TextStyle(fontSize: 11, color: Color(0xFF1769FF), fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            );
                          }
                          final img = selectedImages[idx];
                          return Stack(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Image.file(
                                  img,
                                  width: 96,
                                  height: 100,
                                  fit: BoxFit.cover,
                                ),
                              ),
                              Positioned(
                                top: 4,
                                left: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: Colors.black.withValues(alpha: 0.65),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${idx + 1}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: InkWell(
                                  onTap: () => setModalState(() => selectedImages.removeAt(idx)),
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                                    child: const Icon(Icons.close, color: Colors.white, size: 12),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Sertakan Media',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: Color(0xFF334155)),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Dari Galeri',
                              icon: const Icon(Icons.photo_library_rounded, color: Color(0xFF19B88A), size: 22),
                              onPressed: () => pickImage(ImageSource.gallery),
                            ),
                            IconButton(
                              tooltip: 'Buka Kamera',
                              icon: const Icon(Icons.camera_alt_rounded, color: Color(0xFF1769FF), size: 22),
                              onPressed: () => pickImage(ImageSource.camera),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1769FF),
                        elevation: 0,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        final text = contentController.text.trim();
                        final imgs = List<File>.from(selectedImages);
                        if (text.isEmpty && imgs.isEmpty) return;

                        final messenger = ScaffoldMessenger.of(context);
                        Navigator.pop(ctx);

                        setState(() {
                          _isPublishingPost = true;
                          _uploadProgress = 0.15;
                        });

                        () async {
                          try {
                            final List<String> uploadedUrls = [];
                            if (imgs.isNotEmpty) {
                              for (int i = 0; i < imgs.length; i++) {
                                final u = await _uploadImageToDrive(imgs[i]);
                                if (u != null && u.isNotEmpty) {
                                  uploadedUrls.add(u);
                                }
                                if (mounted) {
                                  setState(() {
                                    _uploadProgress = 0.15 + (0.65 * ((i + 1) / imgs.length));
                                  });
                                }
                              }
                            } else {
                              if (mounted) setState(() => _uploadProgress = 0.70);
                            }
                            if (mounted) setState(() => _uploadProgress = 0.90);

                            await Supabase.instance.client.from('feed_posts').insert({
                              'author_name': widget.currentUserName,
                              'author_role': effectiveRole,
                              'author_id': widget.currentUserId,
                              'group': _selectedGroup,
                              'category': category,
                              'content': text,
                              'image_url': uploadedUrls.isNotEmpty ? uploadedUrls.first : null,
                              'image_urls': uploadedUrls,
                              'likes_count': 0,
                              'liked_by': <String>[],
                              'user_reactions': <String, dynamic>{},
                              'comments_count': 0,
                            });
                          } catch (e) {
                            if (mounted) {
                              messenger.showSnackBar(
                                SnackBar(
                                  content: Text('Gagal mengirim postingan: $e'),
                                  backgroundColor: Colors.redAccent,
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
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
                      icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                      label: const Text(
                        'Bagikan Postingan',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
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
      final res = await client
          .from('feed_posts')
          .select('user_reactions')
          .eq('id', int.tryParse(postId) ?? postId)
          .maybeSingle();
      final userReactions = Map<String, dynamic>.from(res?['user_reactions'] ?? {});

      if (updatedLikedBy.contains(widget.currentUserId)) {
        updatedLikedBy.remove(widget.currentUserId);
        userReactions.remove(widget.currentUserId);
      } else {
        updatedLikedBy.add(widget.currentUserId);
        userReactions[widget.currentUserId] = '👍';
      }

      await client.from('feed_posts').update({
        'likes_count': updatedLikedBy.length,
        'liked_by': updatedLikedBy,
        'user_reactions': userReactions,
      }).eq('id', int.tryParse(postId) ?? postId);
    } catch (e) {
      debugPrint('Error toggle like: $e');
    }
  }

  Future<void> _applyPostReaction(String postId, String emoji) async {
    final client = Supabase.instance.client;
    try {
      final res = await client
          .from('feed_posts')
          .select('liked_by, user_reactions')
          .eq('id', int.tryParse(postId) ?? postId)
          .maybeSingle();
      if (res == null) return;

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
      debugPrint('Error updating post reaction: $e');
    }
  }

  void _showEditPostDialog(String postId, String currentContent) {
    final editController = TextEditingController(text: currentContent);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Row(
          children: [
            Icon(Icons.edit_note_rounded, color: Color(0xFF0D47A1), size: 24),
            SizedBox(width: 8),
            Text('Edit Kiriman', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Perbarui isi kiriman Anda:',
              style: TextStyle(fontSize: 12.5, color: Colors.grey),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: editController,
              maxLines: 5,
              minLines: 2,
              decoration: InputDecoration(
                hintText: 'Tulis isi postingan...',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF0D47A1), width: 1.5),
                ),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              final newText = editController.text.trim();
              if (newText.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Isi postingan tidak boleh kosong!')),
                );
                return;
              }
              Navigator.pop(ctx);
              try {
                await Supabase.instance.client.from('feed_posts').update({
                  'content': newText,
                  'is_edited': true,
                  'updated_at': DateTime.now().toUtc().toIso8601String(),
                }).eq('id', int.tryParse(postId) ?? postId);

                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Kiriman berhasil diperbarui!'),
                      backgroundColor: Color(0xFF10B981),
                    ),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Gagal memperbarui kiriman: $e'),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                }
              }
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus Postingan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: const Text('Apakah Anda yakin ingin menghapus kiriman ini dari linimasa kampus?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await Supabase.instance.client
                  .from('feed_posts')
                  .delete()
                  .eq('id', int.tryParse(postId) ?? postId);
            },
            child: const Text('Hapus'),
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

  Widget _buildPillActionButton(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: const Color(0xFF334155)),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color(0xFF1E293B),
                letterSpacing: -0.2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final firstName = _extractFirstName(widget.currentUserName);

    return Scaffold(
      backgroundColor: const Color(0xFF071A33),
      body: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF071A33),
          image: DecorationImage(
            image: AssetImage('assets/images/beranda/background/bc.png'),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
          ),
        ),
        child: CustomScrollView(
          controller: _scrollController,
          key: const PageStorageKey<String>('campus_feed_permanent_scroll_key'),
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            if (_isPublishingPost)
              SliverToBoxAdapter(
                child: _buildTopUploadingBanner(),
              ),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF1769FF).withValues(alpha: 0.15),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    InkWell(
                      onTap: () => _openCreatePostModal(initialCategory: _effectiveInitialCategory),
                      borderRadius: BorderRadius.circular(16),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: const Color(0xFF071A33),
                            child: Text(
                              widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'U',
                              style: const TextStyle(color: Color(0xFFDFF8EF), fontWeight: FontWeight.w900, fontSize: 17),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_getGreeting()}, $firstName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Apa Insight yang akan dibagikan?',
                                  style: TextStyle(
                                    color: Color(0xFF64748B),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(height: 1, color: Color(0xFFF1F5F9)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _buildPillActionButton(Icons.add_rounded, 'Post', () => _openCreatePostModal(initialCategory: _effectiveInitialCategory)),
                        _buildPillActionButton(Icons.image_outlined, 'Foto', () => _openCreatePostModal(initialCategory: _effectiveInitialCategory)),
                        _buildPillActionButton(Icons.event_note_rounded, 'Event', () => _openCreatePostModal(initialCategory: 'Event')),
                        _buildPillActionButton(Icons.description_outlined, 'Dokumen', () => _openCreatePostModal(initialCategory: 'Akademik')),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 2, 18, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Untuk Kamu',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        letterSpacing: 0.2,
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: _mainGroups.map((grp) {
                          final isSelected = _selectedGroup == grp;
                          final isAccessible = _isGroupAccessible(grp);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              onTap: () {
                                if (!isAccessible) {
                                  ScaffoldMessenger.of(context).hideCurrentSnackBar();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Row(
                                        children: [
                                          const Icon(Icons.lock_rounded, color: Colors.amberAccent, size: 20),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              'Grup $grp digembok. Akses khusus civitas jenjang terkait.',
                                              style: const TextStyle(fontSize: 12),
                                            ),
                                          ),
                                        ],
                                      ),
                                      backgroundColor: const Color(0xFF0F2C59),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                  return;
                                }
                                setState(() {
                                  _selectedGroup = grp;
                                  _selectedCategory = 'Semua';
                                  _updateFeedStream();
                                });
                              },
                              borderRadius: BorderRadius.circular(20),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7.5),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFF19B88A)
                                      : (isAccessible ? const Color(0xFF0F2C59) : const Color(0xFF1E293B)),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFF19B88A)
                                        : (isAccessible ? Colors.white12 : Colors.white10),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      grp,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : (isAccessible ? const Color(0xFFCBD5E1) : Colors.white38),
                                        fontSize: 12,
                                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                      ),
                                    ),
                                    if (!isAccessible) ...[
                                      const SizedBox(width: 5),
                                      const Icon(
                                        Icons.lock_rounded,
                                        size: 13,
                                        color: Colors.white38,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: _getSubCategories(_selectedGroup).map((cat) {
                          final isSelected = _selectedCategory == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              onTap: () => setState(() => _selectedCategory = cat),
                              borderRadius: BorderRadius.circular(16),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                                decoration: BoxDecoration(
                                  color: isSelected ? const Color(0xFF1769FF) : const Color(0x1AFFFFFF),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected ? const Color(0xFF1769FF) : Colors.white12,
                                  ),
                                ),
                                child: Text(
                                  cat,
                                  style: TextStyle(
                                    color: isSelected ? Colors.white : Colors.white70,
                                    fontSize: 11,
                                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: _feedStream ?? const Stream.empty(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  return const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator(color: Color(0xFF1769FF))),
                  );
                }

                final rawDocs = snapshot.data ?? [];
                const sharedUniversalCategories = ['Senat', 'BEM', 'UKM'];

                final docs = rawDocs.where((data) {
                  final postGroup = (data['group'] ?? data['target_group'] ?? data['prodi'] ?? 'Umum').toString().trim();
                  final postCat = (data['category'] ?? 'Umum').toString().trim();

                  String normalize(String grp) {
                    final lower = grp.toLowerCase();
                    if (lower.contains('s1')) return 's1';
                    if (lower.contains('d3') || lower.contains('kp')) return 'd3';
                    if (lower.contains('s2')) return 's2';
                    return 'umum';
                  }

                  final normPost = normalize(postGroup);
                  final normSelected = normalize(_selectedGroup);

                  final isUniversal = sharedUniversalCategories.any(
                    (u) => u.toLowerCase() == postCat.toLowerCase(),
                  );

                  if (_selectedCategory != 'Semua') {
                    if (isUniversal && _selectedCategory.toLowerCase() == postCat.toLowerCase()) {
                      return true;
                    }
                    return (normPost == normSelected) && (postCat.toLowerCase() == _selectedCategory.toLowerCase());
                  }

                  if (normPost == normSelected) return true;
                  if ((normSelected == 's1' || normSelected == 'd3') && isUniversal) {
                    return true;
                  }

                  return false;
                }).toList();

                if (docs.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: const BoxDecoration(
                              color: Color(0xFF0F2C59),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.forum_outlined, size: 50, color: Color(0xFF38BDF8)),
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Belum Ada Diskusi di Kategori Ini',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Jadilah yang pertama membagikan insight!',
                            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final data = docs[index];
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
                    childCount: docs.length,
                    findChildIndexCallback: (Key key) {
                      final ValueKey<String> valueKey = key as ValueKey<String>;
                      final String id = valueKey.value;
                      final idx = docs.indexWhere((doc) => doc['id'].toString() == id);
                      return idx >= 0 ? idx : null;
                    },
                    addAutomaticKeepAlives: true,
                    addRepaintBoundaries: true,
                  ),
                );
              },
            ),
            SliverToBoxAdapter(
              child: SizedBox(height: MediaQuery.of(context).padding.bottom + 80),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _handleCreatePostTap(initialCategory: _effectiveInitialCategory),
        backgroundColor: const Color(0xFF1769FF),
        foregroundColor: Colors.white,
        elevation: 6,
        shape: const CircleBorder(),
        child: const Icon(Icons.edit_note_rounded, size: 28),
      ),
    );
  }
}

class FeedPostCard extends StatefulWidget {
  final String postId;
  final Map<String, dynamic> data;
  final String currentUserId;
  final String currentUserProdi;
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
    this.currentUserProdi = 'Umum',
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
  final TextEditingController _inlineCommentCtrl = TextEditingController();
  final FocusNode _inlineCommentFocus = FocusNode();
  bool _isSavingContent = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _inlineCommentCtrl.dispose();
    _inlineCommentFocus.dispose();
    super.dispose();
  }

  void _showReactionPickerSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Tanggapi Postingan',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF334155)),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final emoji in ['👍', '❤️', '🥰', '😆', '😮', '😢', '😡'])
                    InkWell(
                      onTap: () {
                        Navigator.pop(bCtx);
                        widget.onApplyReaction(widget.postId, emoji);
                      },
                      borderRadius: BorderRadius.circular(24),
                      child: Padding(
                        padding: const EdgeInsets.all(6.0),
                        child: Text(emoji, style: const TextStyle(fontSize: 28)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openEmojiSheetForComment() {
    final List<String> allEmojis = [
      '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇',
      '🙂', '🙃', '😉', '😌', '😍', '🥰', '😘', '😗', '😙', '😚',
      '😋', '😛', '😝', '😜', '🤪', '🤨', '🧐', '🤓', '😎', '🤩',
      '🥳', '😏', '😒', '😞', '😔', '😟', '😕', '🙁', '😣', '😖',
      '👍', '👎', '👏', '🙌', '👐', '🤲', '🤝', '🙏', '✌️', '🤞',
      '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔',
      '🔥', '✨', '🌟', '⭐', '📚', '🎓', '📝', '📖', '💡', '🎉',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          height: 280,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Pilih Emotikon Lengkap',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: GridView.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: allEmojis.length,
                  itemBuilder: (context, idx) {
                    final emoji = allEmojis[idx];
                    return InkWell(
                      onTap: () {
                        setState(() {
                          _inlineCommentCtrl.text = _inlineCommentCtrl.text + emoji;
                          _inlineCommentCtrl.selection = TextSelection.fromPosition(
                            TextPosition(offset: _inlineCommentCtrl.text.length),
                          );
                        });
                        Navigator.pop(ctx);
                        _inlineCommentFocus.requestFocus();
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Center(
                        child: Text(emoji, style: const TextStyle(fontSize: 22)),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _savePostContentToDevice(String? imageUrl, String textContent) async {
    setState(() => _isSavingContent = true);
    try {
      Directory? targetDir;
      if (Platform.isAndroid) {
        final publicDownload = Directory('/storage/emulated/0/Download');
        if (publicDownload.existsSync()) {
          targetDir = publicDownload;
        } else {
          targetDir = await getExternalStorageDirectory();
        }
      } else {
        targetDir = await getApplicationDocumentsDirectory();
      }
      targetDir ??= await getApplicationDocumentsDirectory();

      final timestamp = DateTime.now().millisecondsSinceEpoch;

      if (imageUrl != null && imageUrl.isNotEmpty) {
        final res = await http.get(Uri.parse(imageUrl)).timeout(const Duration(seconds: 25));
        if (res.statusCode == 200) {
          final fileName = 'STIELM_$timestamp.jpg';
          final file = File('${targetDir.path}/$fileName');
          await file.writeAsBytes(res.bodyBytes);

          if (mounted) {
            final folderInfo = targetDir.path.contains('Download') ? 'Folder Download' : file.path;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Foto berhasil disimpan ke: $folderInfo'),
                backgroundColor: const Color(0xFF19B88A),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            );
          }
        } else {
          throw Exception('Gagal mengunduh gambar');
        }
      } else {
        final fileName = 'STIELM_catatan_$timestamp.txt';
        final file = File('${targetDir.path}/$fileName');
        await file.writeAsString(textContent);

        if (mounted) {
          final folderInfo = targetDir.path.contains('Download') ? 'Folder Download' : file.path;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Catatan berhasil disimpan ke: $folderInfo'),
              backgroundColor: const Color(0xFF19B88A),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal menyimpan konten: $e'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingContent = false);
    }
  }

  Future<void> _submitInlineComment() async {
    final text = _inlineCommentCtrl.text.trim();
    if (text.isEmpty) return;
    _inlineCommentCtrl.clear();
    _inlineCommentFocus.unfocus();

    final client = Supabase.instance.client;
    final postIdNum = int.tryParse(widget.postId) ?? widget.postId;

    try {
      await client.from('feed_comments').insert({
        'post_id': postIdNum,
        'author_name': widget.currentUserName,
        'author_role': widget.currentUserRole,
        'author_id': widget.currentUserId,
        'comment': text,
        'user_reactions': <String, dynamic>{},
        'likes_count': 0,
      });

      final postRes = await client
          .from('feed_posts')
          .select('comments_count')
          .eq('id', postIdNum)
          .maybeSingle();
      final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '0') ?? 0;
      await client
          .from('feed_posts')
          .update({'comments_count': currentCount + 1})
          .eq('id', postIdNum);

      final postAuthorId = (widget.data['author_id'] ?? '').toString();
      final postAuthorName = (widget.data['author_name'] ?? '').toString();

      await FeedNotificationHelper.sendCommentNotification(
        postId: widget.postId,
        postAuthorId: postAuthorId,
        commentText: text,
        senderName: widget.currentUserName,
        senderId: widget.currentUserId,
      );

      await FeedNotificationHelper.sendMentionIfNeeded(
        postId: widget.postId,
        postAuthorName: postAuthorName,
        commentText: text,
        senderName: widget.currentUserName,
        senderId: widget.currentUserId,
      );
    } catch (e) {
      debugPrint('Error submit inline comment: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final author = (widget.data['author_name'] ?? 'Anonim').toString();
    final rawRole = (widget.data['author_role'] ?? 'Mahasiswa').toString();
    final authorId = (widget.data['author_id'] ?? '').toString();
    final category = (widget.data['category'] ?? 'Umum').toString();
    final role = widget.resolveRole(rawRole, authorId);
    final isDosen = role == 'Dosen';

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
    final userReactions = Map<String, dynamic>.from(widget.data['user_reactions'] ?? {});
    final currentUserReaction = userReactions[widget.currentUserId] as String?;

    final timeAgo = widget.formatTimeAgo(widget.data['created_at']);
    final bool canDelete = widget.currentUserId == authorId ||
        widget.currentUserRole.toLowerCase().contains('admin');

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: const Color(0xFF071A33),
                  child: Text(
                    author.isNotEmpty ? author[0].toUpperCase() : 'U',
                    style: const TextStyle(color: Color(0xFFDFF8EF), fontWeight: FontWeight.w900, fontSize: 15),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              author,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: Color(0xFF0F172A),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isDosen) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.verified_rounded, color: Color(0xFF1769FF), size: 15),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(timeAgo, style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                          const Text('  •  ', style: TextStyle(color: Colors.grey, fontSize: 10)),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDFF8EF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              category,
                              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Color(0xFF0F5132)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (canDelete)
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_horiz_rounded, size: 20, color: Colors.grey.shade600),
                    onSelected: (val) {
                      if (val == 'edit') {
                        widget.onEditPost?.call(widget.postId, content);
                      } else if (val == 'delete') {
                        widget.onDeletePost(widget.postId);
                      }
                    },
                    itemBuilder: (context) {
                      final postAuthorId = (widget.data['author_id'] ?? '').toString().trim();
                      final postAuthorName = (widget.data['author_name'] ?? '').toString().trim().toLowerCase();
                      final myId = widget.currentUserId.trim();
                      final myName = widget.currentUserName.trim().toLowerCase();

                      final bool isAuthor = (myId.isNotEmpty && myId == postAuthorId) ||
                          (myName.isNotEmpty && (myName == postAuthorName || postAuthorName.contains(myName) || myName.contains(postAuthorName))) ||
                          widget.currentUserRole.toLowerCase().contains('admin');

                      return [
                        if (isAuthor)
                          const PopupMenuItem(
                            value: 'edit',
                            child: Row(
                              children: [
                                Icon(Icons.edit_outlined, color: Color(0xFF1769FF), size: 18),
                                SizedBox(width: 8),
                                Text(
                                  'Edit Kiriman',
                                  style: TextStyle(color: Color(0xFF1769FF), fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                              SizedBox(width: 8),
                              Text(
                                'Hapus Kiriman',
                                style: TextStyle(color: Colors.redAccent, fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        ),
                      ];
                    },
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ytId != null
                ? SmartVideoTitleDisplay(content: content, videoId: ytId, fontSize: 14)
                : tiktokUrl != null
                    ? SmartTiktokTitleDisplay(content: content, tiktokUrl: tiktokUrl, fontSize: 14)
                    : Text(
                        content,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: Color(0xFF1E293B),
                        ),
                      ),
          ),
          if (allImageUrls.isNotEmpty) ...[
            const SizedBox(height: 12),
            PostImageCarousel(
              imageUrls: allImageUrls,
              onOpenFullscreen: (url, all, idx) => widget.onOpenFullscreenImage(url, all, idx),
            ),
          ],
          if (ytId != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: InkWell(
                onTap: () => widget.onOpenYoutube(widget.postId, ytId),
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(16)),
                  clipBehavior: Clip.antiAlias,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CachedNetworkImage(
                          imageUrl: 'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(color: Colors.black87),
                          errorWidget: (_, __, ___) => Container(color: Colors.black87),
                        ),
                        Container(color: Colors.black.withValues(alpha: 0.25)),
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
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TiktokFeedPreviewCard(
                tiktokUrl: tiktokUrl,
                onTap: () => widget.onOpenTiktok(widget.postId, tiktokUrl),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                InkWell(
                  onTap: () => widget.onToggleLike(widget.postId, likedBy),
                  onLongPress: () => _showReactionPickerSheet(context),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (currentUserReaction != null && currentUserReaction != '👍')
                          Text(currentUserReaction, style: const TextStyle(fontSize: 18))
                        else ...[
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF64748B),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.thumb_up_rounded, size: 11, color: Colors.white),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: Color(0xFFE11D48),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.favorite_rounded, size: 11, color: Colors.white),
                          ),
                        ],
                        const SizedBox(width: 8),
                        Text(
                          '$likes',
                          style: TextStyle(
                            fontSize: 13,
                            color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF475569),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  onTap: () => widget.onOpenComments(
                    widget.postId,
                    (widget.data['author_id'] ?? '').toString(),
                    (widget.data['author_name'] ?? '').toString(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Row(
                      children: [
                        const Icon(Icons.mode_comment_outlined, size: 17, color: Color(0xFF64748B)),
                        const SizedBox(width: 5),
                        Text('$commentsCount', style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: const Icon(Icons.share_outlined, size: 18, color: Color(0xFF64748B)),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: content));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Tautan kiriman disalin')),
                    );
                  },
                ),
                const SizedBox(width: 14),
                _isSavingContent
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1769FF)),
                      )
                    : IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        tooltip: 'Unduh & Simpan Konten',
                        icon: const Icon(Icons.bookmark_border_rounded, size: 20, color: Color(0xFF64748B)),
                        onPressed: () => _savePostContentToDevice(imageUrl, content),
                      ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 13,
                    backgroundColor: const Color(0xFF071A33),
                    child: Text(
                      widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'U',
                      style: const TextStyle(color: Color(0xFFDFF8EF), fontSize: 10.5, fontWeight: FontWeight.bold),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _inlineCommentCtrl,
                      focusNode: _inlineCommentFocus,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F172A)),
                      decoration: const InputDecoration(
                        hintText: 'Tulis komentar...',
                        hintStyle: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 8),
                      ),
                      onSubmitted: (_) => _submitInlineComment(),
                    ),
                  ),
                  InkWell(
                    onTap: _openEmojiSheetForComment,
                    borderRadius: BorderRadius.circular(16),
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Icons.sentiment_satisfied_alt_rounded, color: Color(0xFF64748B), size: 20),
                    ),
                  ),
                  const SizedBox(width: 2),
                  InkWell(
                    onTap: _submitInlineComment,
                    borderRadius: BorderRadius.circular(16),
                    child: const Padding(
                      padding: EdgeInsets.all(5),
                      child: Icon(Icons.send_rounded, color: Color(0xFF1769FF), size: 18),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PostImageCarousel extends StatefulWidget {
  final List<String> imageUrls;
  final void Function(String imageUrl, List<String> allUrls, int index)? onOpenFullscreen;

  const PostImageCarousel({
    super.key,
    required this.imageUrls,
    this.onOpenFullscreen,
  });

  @override
  State<PostImageCarousel> createState() => _PostImageCarouselState();
}

class _PostImageCarouselState extends State<PostImageCarousel> {
  int _currentIndex = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.imageUrls.isEmpty) return const SizedBox.shrink();

    if (widget.imageUrls.length == 1) {
      final url = widget.imageUrls.first;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: GestureDetector(
          onTap: () => widget.onOpenFullscreen?.call(url, widget.imageUrls, 0),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CachedNetworkImage(
              imageUrl: url,
              width: double.infinity,
              fit: BoxFit.cover,
              memCacheWidth: 800,
              maxWidthDiskCache: 1080,
              fadeInDuration: const Duration(milliseconds: 150),
              fadeOutDuration: Duration.zero,
              placeholder: (_, __) => Container(
                height: 230,
                color: const Color(0xFFE2E8F0),
              ),
              errorWidget: (_, __, ___) => Container(
                height: 140,
                color: const Color(0xFFE2E8F0),
                child: const Center(child: Icon(Icons.broken_image_rounded, color: Colors.grey, size: 40)),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                SizedBox(
                  height: 280,
                  width: double.infinity,
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: widget.imageUrls.length,
                    onPageChanged: (idx) => setState(() => _currentIndex = idx),
                    itemBuilder: (context, i) {
                      final url = widget.imageUrls[i];
                      return GestureDetector(
                        onTap: () => widget.onOpenFullscreen?.call(url, widget.imageUrls, i),
                        child: CachedNetworkImage(
              imageUrl: url,
              width: double.infinity,
              fit: BoxFit.cover,
              memCacheWidth: 800,
              maxWidthDiskCache: 1080,
              fadeInDuration: const Duration(milliseconds: 150),
              fadeOutDuration: Duration.zero,
              placeholder: (_, __) => Container(
                height: 230,
                color: const Color(0xFFE2E8F0),
              ),
                          errorWidget: (_, __, ___) => Container(
                            color: const Color(0xFFE2E8F0),
                            child: const Center(child: Icon(Icons.broken_image_rounded, color: Colors.grey, size: 40)),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_currentIndex + 1}/${widget.imageUrls.length}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(
            widget.imageUrls.length,
            (dotIdx) => AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: _currentIndex == dotIdx ? 18 : 6,
              height: 6,
              decoration: BoxDecoration(
                color: _currentIndex == dotIdx ? const Color(0xFF1769FF) : Colors.grey.shade300,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class FullscreenImageViewer extends StatefulWidget {
  final String? imageUrl;
  final List<String>? imageUrls;
  final int initialIndex;

  const FullscreenImageViewer({
    super.key,
    this.imageUrl,
    this.imageUrls,
    this.initialIndex = 0,
  });

  @override
  State<FullscreenImageViewer> createState() => _FullscreenImageViewerState();
}

class _FullscreenImageViewerState extends State<FullscreenImageViewer> {
  bool _isDownloading = false;
  late final List<String> _urls;
  late int _currentIndex;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _urls = widget.imageUrls != null && widget.imageUrls!.isNotEmpty
        ? widget.imageUrls!
        : (widget.imageUrl != null && widget.imageUrl!.isNotEmpty ? [widget.imageUrl!] : []);
    _currentIndex = widget.initialIndex.clamp(0, _urls.isEmpty ? 0 : _urls.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _downloadImageToDevice(BuildContext context) async {
    if (_urls.isEmpty) return;
    final currentUrl = _urls[_currentIndex];
    setState(() => _isDownloading = true);
    try {
      final response = await http.get(Uri.parse(currentUrl));
      if (response.statusCode == 200) {
        final bytes = response.bodyBytes;

        Directory? targetDir;
        final candidates = [
          Directory('/storage/emulated/0/Download'),
          Directory('/storage/emulated/0/Pictures'),
        ];
        for (final dir in candidates) {
          if (dir.existsSync()) {
            targetDir = dir;
            break;
          }
        }
        targetDir ??= Directory.systemTemp;

        final fileName = 'STIELM_${DateTime.now().millisecondsSinceEpoch}.jpg';
        final file = File('${targetDir.path}/$fileName');
        await file.writeAsBytes(bytes);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Foto berhasil disimpan ke galeri:\n$fileName'),
              backgroundColor: const Color(0xFF19B88A),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal menyimpan foto: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: _urls.length > 1
            ? Text(
                '${_currentIndex + 1} dari ${_urls.length}',
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
              )
            : null,
        actions: [
          IconButton(
            icon: _isDownloading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download_rounded, color: Colors.white),
            onPressed: _isDownloading ? null : () => _downloadImageToDevice(context),
          ),
        ],
      ),
      body: _urls.isEmpty
          ? const Center(child: Text('Foto tidak ditemukan', style: TextStyle(color: Colors.white70)))
          : PageView.builder(
              controller: _pageController,
              itemCount: _urls.length,
              onPageChanged: (i) => setState(() => _currentIndex = i),
              itemBuilder: (context, i) {
                return InteractiveViewer(
                  maxScale: 4.0,
                  child: Center(
                    child: CachedNetworkImage(
                      imageUrl: _urls[i],
                      fit: BoxFit.contain,
                      placeholder: (_, __) => const Center(child: CircularProgressIndicator(color: Colors.white)),
                      errorWidget: (_, __, ___) => const Icon(Icons.broken_image_rounded, color: Colors.white54, size: 60),
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class FullCommentSheet extends StatefulWidget {
  final String postId;
  final String postAuthorId;
  final String postAuthorName;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserName;
  final String currentUserRole;

  const FullCommentSheet({
    super.key,
    required this.postId,
    this.postAuthorId = '',
    this.postAuthorName = '',
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    required this.currentUserName,
    required this.currentUserRole,
  });

  @override
  State<FullCommentSheet> createState() => _FullCommentSheetState();
}

class _FullCommentSheetState extends State<FullCommentSheet> {
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _replyingToAuthor;
  String? _replyingToAuthorId;

  @override
  void dispose() {
    _commentCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _formatCommentTime(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? dt;
    if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      dt = DateTime.tryParse(createdAt.toString());
    }
    if (dt == null) return 'Baru saja';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    final local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  void _triggerReply(String authorName, [String authorId = '']) {
    setState(() {
      _replyingToAuthor = authorName;
      _replyingToAuthorId = authorId;
    });
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _focusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final client = Supabase.instance.client;
    final cId = int.tryParse(commentId) ?? commentId;
    try {
      final res = await client
          .from('feed_comments')
          .select('user_reactions')
          .eq('id', cId)
          .maybeSingle();
      if (res == null) return;

      final reactions = Map<String, dynamic>.from(res['user_reactions'] ?? {});
      if (reactions[widget.currentUserId] == reactionEmoji) {
        reactions.remove(widget.currentUserId);
      } else {
        reactions[widget.currentUserId] = reactionEmoji;
      }

      await client.from('feed_comments').update({
        'user_reactions': reactions,
        'likes_count': reactions.length,
      }).eq('id', cId);
    } catch (e) {
      debugPrint('Error apply comment reaction: $e');
    }
  }

  void _showEditCommentDialog(String commentId, String currentText) {
    final editCtrl = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Edit Komentar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: editCtrl,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF1F5F9),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Batal', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1769FF), foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await Supabase.instance.client
                  .from('feed_comments')
                  .update({'comment': newText})
                  .eq('id', int.tryParse(commentId) ?? commentId);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _showFbCommentOptions({
    required String commentId,
    required String authorName,
    required String authorId,
    required String commentText,
  }) {
    final bool isMyComment = widget.currentUserId == authorId;
    final bool canDelete = isMyComment || widget.currentUserRole.toLowerCase().contains('admin');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final emoji in ['👍', '❤️', '🥰', '😆', '😮', '😢', '😡'])
                      InkWell(
                        onTap: () {
                          Navigator.pop(bCtx);
                          _applyReaction(commentId, emoji);
                        },
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Text(emoji, style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (isMyComment)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.edit, color: Colors.black87, size: 18)),
                  title: const Text('Edit komentar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.reply, color: Colors.black87, size: 18)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName, authorId);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 18)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFFEE2E2), child: Icon(Icons.delete, color: Colors.redAccent, size: 18)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final client = Supabase.instance.client;
                    final cId = int.tryParse(commentId) ?? commentId;
                    final pId = int.tryParse(widget.postId) ?? widget.postId;

                    await client.from('feed_comments').delete().eq('id', cId);

                    final postRes = await client
                        .from('feed_posts')
                        .select('comments_count')
                        .eq('id', pId)
                        .maybeSingle();
                    final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '1') ?? 1;
                    await client
                        .from('feed_posts')
                        .update({'comments_count': currentCount > 0 ? currentCount - 1 : 0})
                        .eq('id', pId);
                  },
                ),
            ],
          ),
        ),
      ),
    );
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
        left: 16,
        right: 16,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 14,
      ),
      child: Column(
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Diskusi & Komentar', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: Color(0xFF0F172A))),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.black54),
                onPressed: () => Navigator.pop(context),
              ),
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
                if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator(color: Color(0xFF1769FF)));
                }
                final comments = snapshot.data ?? [];
                if (comments.isEmpty) {
                  return const Center(
                    child: Text('Belum ada komentar. Tulis yang pertama!', style: TextStyle(color: Colors.grey, fontSize: 13)),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  itemCount: comments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, idx) {
                    final cData = comments[idx];
                    final cId = (cData['id'] ?? '').toString();
                    final cAuthor = (cData['author_name'] ?? 'Sivitas').toString();
                    final cAuthorId = (cData['author_id'] ?? '').toString();
                    final cText = (cData['comment'] ?? '').toString();
                    final cTime = _formatCommentTime(cData['created_at']);

                    final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                    final userReaction = userReactions[widget.currentUserId] as String?;
                    final hasReacted = userReaction != null;
                    final totalReactions = userReactions.length;
                    final reactionEmojis = userReactions.values.toSet().toList();
                    final bool isReply = RegExp(r'^\s*@').hasMatch(cText);

                    return Padding(
                      padding: EdgeInsets.only(
                        left: isReply ? 44.0 : 0.0,
                        top: isReply ? 2.0 : 4.0,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isReply)
                            Container(
                              margin: const EdgeInsets.only(top: 8, right: 8),
                              child: const Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 20,
                                color: Color(0xFF1769FF),
                              ),
                            ),
                          CircleAvatar(
                            radius: isReply ? 13 : 16,
                            backgroundColor: isReply ? const Color(0xFF1E3A8A) : const Color(0xFF071A33),
                            child: Text(
                              cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U',
                              style: TextStyle(
                                color: const Color(0xFFDFF8EF),
                                fontSize: isReply ? 10.5 : 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    InkWell(
                                      onLongPress: () => _showFbCommentOptions(
                                        commentId: cId,
                                        authorName: cAuthor,
                                        authorId: cAuthorId,
                                        commentText: cText,
                                      ),
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFE2E8F0),
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                            const SizedBox(height: 3),
                                            Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.3)),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (totalReactions > 0)
                                      Positioned(
                                        right: 4,
                                        bottom: -8,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(12),
                                            boxShadow: [
                                              BoxShadow(
                                                color: Colors.black.withValues(alpha: 0.15),
                                                blurRadius: 4,
                                                offset: const Offset(0, 1),
                                              ),
                                            ],
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(reactionEmojis.take(3).join(''), style: const TextStyle(fontSize: 11)),
                                              if (totalReactions > 1) ...[
                                                const SizedBox(width: 3),
                                                Text(
                                                  '$totalReactions',
                                                  style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 6, top: 6),
                                  child: Row(
                                    children: [
                                      Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () {
                                          if (userReactions.containsKey(widget.currentUserId)) {
                                            _applyReaction(cId, userReactions[widget.currentUserId]);
                                          } else {
                                            _applyReaction(cId, '👍');
                                          }
                                        },
                                        child: Text(
                                          hasReacted ? 'Tergugah' : 'Suka',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: hasReacted ? const Color(0xFF1769FF) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () => _triggerReply(cAuthor, cAuthorId),
                                        child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_replyingToAuthor != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              color: const Color(0xFFE0F2FE),
              child: Row(
                children: [
                  Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF0369A1), fontWeight: FontWeight.bold)),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _replyingToAuthor = null;
                        _commentCtrl.clear();
                      });
                    },
                    child: const Icon(Icons.close, size: 16, color: Color(0xFF0369A1)),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _commentCtrl,
                      focusNode: _focusNode,
                      decoration: const InputDecoration(
                        hintText: 'Tulis komentar diskusi...',
                        hintStyle: TextStyle(fontSize: 13, color: Color(0xFF94A3B8)),
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.send_rounded, color: Color(0xFF1769FF)),
                  onPressed: () async {
                    final text = _commentCtrl.text.trim();
                    if (text.isEmpty) return;
                    final repliedTarget = _replyingToAuthor;
                    _commentCtrl.clear();
                    setState(() => _replyingToAuthor = null);

                    final client = Supabase.instance.client;
                    try {
                      await client.from('feed_comments').insert({
                        'post_id': postIdNum,
                        'author_name': widget.currentUserName,
                        'author_role': widget.currentUserRole,
                        'author_id': widget.currentUserId,
                        'comment': text,
                        'user_reactions': <String, dynamic>{},
                        'likes_count': 0,
                      });

                      final postRes = await client
                          .from('feed_posts')
                          .select('comments_count')
                          .eq('id', postIdNum)
                          .maybeSingle();
                      final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '0') ?? 0;
                      await client
                          .from('feed_posts')
                          .update({'comments_count': currentCount + 1})
                          .eq('id', postIdNum);

                      String targetAuthorId = widget.postAuthorId;
                      String targetAuthorName = widget.postAuthorName;
                      if (targetAuthorId.isEmpty) {
                        final pSnap = await client
                            .from('feed_posts')
                            .select('author_id, author_name')
                            .eq('id', postIdNum)
                            .maybeSingle();
                        if (pSnap != null) {
                          targetAuthorId = (pSnap['author_id'] ?? '').toString();
                          targetAuthorName = (pSnap['author_name'] ?? '').toString();
                        }
                      }

                      await FeedNotificationHelper.sendCommentNotification(
                        postId: widget.postId,
                        postAuthorId: targetAuthorId,
                        commentText: text,
                        senderName: widget.currentUserName,
                        senderId: widget.currentUserId,
                      );

                      final targetRepliedId = _replyingToAuthorId;
                      await FeedNotificationHelper.sendMentionIfNeeded(
                        postId: widget.postId,
                        postAuthorName: targetAuthorName,
                        taggedAuthorName: repliedTarget,
                        taggedAuthorId: targetRepliedId,
                        commentText: text,
                        senderName: widget.currentUserName,
                        senderId: widget.currentUserId,
                      );
                    } catch (e) {
                      debugPrint('Error submit comment: $e');
                    }
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SmartVideoTitleDisplay extends StatefulWidget {
  final String content;
  final String? videoId;
  final double fontSize;

  const SmartVideoTitleDisplay({
    super.key,
    required this.content,
    required this.videoId,
    this.fontSize = 14,
  });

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
    if (widget.videoId == null) return;
    final vId = widget.videoId!;
    if (_titleCache.containsKey(vId)) {
      if (mounted) setState(() => _videoTitle = _titleCache[vId]);
      return;
    }

    try {
      final res = await http.get(
        Uri.parse('https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$vId&format=json'),
      );
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final title = data['title'] as String?;
        if (title != null && title.isNotEmpty) {
          _titleCache[vId] = title;
          if (mounted) setState(() => _videoTitle = title);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final regExp = RegExp(
      r'https?:\/\/(?:www\.)?(?:youtube\.com\/(?:watch\?v=|shorts\/|embed\/)|youtu\.be\/)[a-zA-Z0-9_\-\?&=]+',
      caseSensitive: false,
    );
    final textWithoutLink = widget.content.replaceAll(regExp, '').trim();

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
                style: TextStyle(
                  fontSize: widget.fontSize,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0F172A),
                  height: 1.3,
                ),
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

  const SmartTiktokTitleDisplay({
    super.key,
    required this.content,
    required this.tiktokUrl,
    this.fontSize = 14,
  });

  @override
  State<SmartTiktokTitleDisplay> createState() => _SmartTiktokTitleDisplayState();
}

class _SmartTiktokTitleDisplayState extends State<SmartTiktokTitleDisplay> {
  static final Map<String, String> _tiktokCache = {};
  String? _title;
  String? _author;

  @override
  void initState() {
    super.initState();
    _fetchTiktokData();
  }

  void _fetchTiktokData() async {
    if (_tiktokCache.containsKey(widget.tiktokUrl)) {
      final parts = _tiktokCache[widget.tiktokUrl]!.split('|||');
      if (mounted) {
        setState(() {
          _title = parts[0];
          _author = parts.length > 1 ? parts[1] : '';
        });
      }
      return;
    }

    try {
      final endpoint = 'https://www.tiktok.com/oembed?url=${Uri.encodeComponent(widget.tiktokUrl)}';
      final res = await http.get(Uri.parse(endpoint));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final title = data['title'] as String? ?? 'Video TikTok';
        final author = data['author_name'] as String? ?? '';
        _tiktokCache[widget.tiktokUrl] = '$title|||$author';
        if (mounted) {
          setState(() {
            _title = title;
            _author = author;
          });
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final regExp = RegExp(r'https?:\/\/(?:www\.|vt\.|vm\.)?tiktok\.com\/[^\s]+', caseSensitive: false);
    final textWithoutLink = widget.content.replaceAll(regExp, '').trim();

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
            Container(
              padding: const EdgeInsets.all(2),
              margin: const EdgeInsets.only(top: 2, right: 6),
              decoration: const BoxDecoration(color: Colors.black, shape: BoxShape.circle),
              child: const Icon(Icons.music_note, color: Colors.white, size: 14),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _title ?? 'Memuat video TikTok...',
                    style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0F172A),
                      height: 1.3,
                    ),
                  ),
                  if (_author != null && _author!.isNotEmpty)
                    Text(
                      '@$_author di TikTok',
                      style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class TiktokFeedPreviewCard extends StatefulWidget {
  final String tiktokUrl;
  final VoidCallback onTap;

  const TiktokFeedPreviewCard({super.key, required this.tiktokUrl, required this.onTap});

  @override
  State<TiktokFeedPreviewCard> createState() => _TiktokFeedPreviewCardState();
}

class _TiktokFeedPreviewCardState extends State<TiktokFeedPreviewCard> {
  String? _thumbnail;

  @override
  void initState() {
    super.initState();
    _fetchThumbnail();
  }

  void _fetchThumbnail() async {
    try {
      final endpoint = 'https://www.tiktok.com/oembed?url=${Uri.encodeComponent(widget.tiktokUrl)}';
      final res = await http.get(Uri.parse(endpoint));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final thumb = data['thumbnail_url'] as String?;
        if (thumb != null && mounted) {
          setState(() => _thumbnail = thumb);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: widget.onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(14)),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_thumbnail != null)
                CachedNetworkImage(
                  imageUrl: _thumbnail!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(color: Colors.black87),
                  errorWidget: (_, __, ___) => Container(color: Colors.black87),
                )
              else
                Container(
                  color: const Color(0xFF010101),
                  child: const Center(child: Icon(Icons.music_note, color: Colors.white24, size: 60)),
                ),
              Container(color: Colors.black.withValues(alpha: 0.3)),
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

class DedicatedTiktokPage extends StatefulWidget {
  final Map<String, dynamic> postData;
  final String postId;
  final String tiktokUrl;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserName;
  final String currentUserRole;
  final Function(String, List<dynamic>) onToggleLike;

  const DedicatedTiktokPage({
    super.key,
    required this.postData,
    required this.postId,
    required this.tiktokUrl,
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    required this.currentUserName,
    required this.currentUserRole,
    required this.onToggleLike,
  });

  @override
  State<DedicatedTiktokPage> createState() => _DedicatedTiktokPageState();
}

class _DedicatedTiktokPageState extends State<DedicatedTiktokPage> {
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  WebViewController? _webViewController;
  bool _isLoading = true;
  String? _replyingToAuthor;
  String? _replyingToAuthorId;

  @override
  void initState() {
    super.initState();
    _initTiktokWebView();
  }

  void _initTiktokWebView() async {
    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black);

    String embedHtml = '';
    try {
      final endpoint = 'https://www.tiktok.com/oembed?url=${Uri.encodeComponent(widget.tiktokUrl)}';
      final res = await http.get(Uri.parse(endpoint));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        embedHtml = data['html'] ?? '';
      }
    } catch (_) {}

    final fullHtml = '''
      <!DOCTYPE html>
      <html>
        <head>
          <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
          <style>
            body { margin: 0; padding: 0; background-color: #000; display: flex; justify-content: center; align-items: center; min-height: 100vh; }
            blockquote { margin: 0 !important; }
          </style>
        </head>
        <body>
          $embedHtml
          <script async src="https://www.tiktok.com/embed.js"></script>
        </body>
      </html>
    ''';

    controller
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
          },
        ),
      )
      ..loadHtmlString(fullHtml);

    if (mounted) {
      setState(() {
        _webViewController = controller;
      });
    }
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  String _formatCommentTime(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? dt;
    if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      dt = DateTime.tryParse(createdAt.toString());
    }
    if (dt == null) return 'Baru saja';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    final local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  void _triggerReply(String authorName, [String authorId = '']) {
    setState(() {
      _replyingToAuthor = authorName;
      _replyingToAuthorId = authorId;
    });
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _commentFocusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final client = Supabase.instance.client;
    final cId = int.tryParse(commentId) ?? commentId;
    try {
      final res = await client.from('feed_comments').select('user_reactions').eq('id', cId).maybeSingle();
      if (res == null) return;

      final reactions = Map<String, dynamic>.from(res['user_reactions'] ?? {});
      if (reactions[widget.currentUserId] == reactionEmoji) {
        reactions.remove(widget.currentUserId);
      } else {
        reactions[widget.currentUserId] = reactionEmoji;
      }

      await client.from('feed_comments').update({
        'user_reactions': reactions,
        'likes_count': reactions.length,
      }).eq('id', cId);
    } catch (e) {
      debugPrint('Error apply tiktok comment reaction: $e');
    }
  }

  void _showEditCommentDialog(String commentId, String currentText) {
    final editCtrl = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Edit Komentar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: editCtrl,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF1F5F9),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Batal', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1769FF), foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await Supabase.instance.client
                  .from('feed_comments')
                  .update({'comment': newText})
                  .eq('id', int.tryParse(commentId) ?? commentId);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _showFbCommentOptions({
    required String commentId,
    required String authorName,
    required String authorId,
    required String commentText,
  }) {
    final bool isMyComment = widget.currentUserId == authorId;
    final bool canDelete = isMyComment || widget.currentUserRole.toLowerCase().contains('admin');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final emoji in ['👍', '❤️', '🥰', '😆', '😮', '😢', '😡'])
                      InkWell(
                        onTap: () {
                          Navigator.pop(bCtx);
                          _applyReaction(commentId, emoji);
                        },
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Text(emoji, style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (isMyComment)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.edit, color: Colors.black87, size: 18)),
                  title: const Text('Edit komentar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.reply, color: Colors.black87, size: 18)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName, authorId);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 18)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFFEE2E2), child: Icon(Icons.delete, color: Colors.redAccent, size: 18)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final client = Supabase.instance.client;
                    final cId = int.tryParse(commentId) ?? commentId;
                    final pId = int.tryParse(widget.postId) ?? widget.postId;

                    await client.from('feed_comments').delete().eq('id', cId);

                    final postRes = await client
                        .from('feed_posts')
                        .select('comments_count')
                        .eq('id', pId)
                        .maybeSingle();
                    final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '1') ?? 1;
                    await client
                        .from('feed_posts')
                        .update({'comments_count': currentCount > 0 ? currentCount - 1 : 0})
                        .eq('id', pId);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final author = (widget.postData['author_name'] ?? 'Anonim').toString();
    final authorId = (widget.postData['author_id'] ?? '').toString();
    final content = (widget.postData['content'] ?? '').toString();
    final postIdNum = int.tryParse(widget.postId) ?? widget.postId;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF071A33),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(author, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.black,
            height: 300,
            child: Stack(
              children: [
                if (_webViewController != null)
                  WebViewWidget(controller: _webViewController!)
                else
                  const Center(child: CircularProgressIndicator(color: Color(0xFFEE1D52))),
                if (_isLoading && _webViewController != null)
                  const Center(child: CircularProgressIndicator(color: Color(0xFFEE1D52))),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('feed_posts')
                  .stream(primaryKey: ['id'])
                  .eq('id', postIdNum),
              builder: (context, postSnap) {
                final currentData = (postSnap.data != null && postSnap.data!.isNotEmpty)
                    ? postSnap.data!.first
                    : widget.postData;
                final likes = (currentData['likes_count'] ?? 0) as int;
                final likedBy = (currentData['liked_by'] as List<dynamic>?) ?? [];
                final isLiked = likedBy.contains(widget.currentUserId);
                final commentsCount = (currentData['comments_count'] ?? 0) as int;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartTiktokTitleDisplay(content: content, tiktokUrl: widget.tiktokUrl, fontSize: 14),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => widget.onToggleLike(widget.postId, likedBy),
                                child: Row(
                                  children: [
                                    Icon(isLiked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined, size: 18, color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Text('$likes Suka', style: TextStyle(fontSize: 12, fontWeight: isLiked ? FontWeight.bold : FontWeight.w500, color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF64748B))),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF64748B)),
                                  const SizedBox(width: 6),
                                  Text('$commentsCount Komentar', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                        ],
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<List<Map<String, dynamic>>>(
                        stream: Supabase.instance.client
                            .from('feed_comments')
                            .stream(primaryKey: ['id'])
                            .eq('post_id', postIdNum)
                            .order('created_at', ascending: true),
                        builder: (context, commentSnap) {
                          final comments = commentSnap.data ?? [];
                          if (comments.isEmpty) {
                            return const Center(child: Text('Belum ada komentar untuk video ini.', style: TextStyle(color: Colors.grey, fontSize: 13)));
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            itemCount: comments.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final cData = comments[idx];
                              final cId = (cData['id'] ?? '').toString();
                              final cAuthor = (cData['author_name'] ?? 'Sivitas').toString();
                              final cAuthorId = (cData['author_id'] ?? '').toString();
                              final cText = (cData['comment'] ?? '').toString();
                              final cTime = _formatCommentTime(cData['created_at']);

                              final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                              final userReaction = userReactions[widget.currentUserId] as String?;
                              final hasReacted = userReaction != null;
                              final totalReactions = userReactions.length;
                              final reactionEmojis = userReactions.values.toSet().toList();
                              final bool isReply = cText.trim().startsWith('@');

                              return Container(
                                margin: EdgeInsets.only(left: isReply ? 34.0 : 0.0),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (isReply)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 6, right: 6),
                                        child: Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: Color(0xFF94A3B8)),
                                      ),
                                    CircleAvatar(
                                      radius: isReply ? 13 : 16,
                                      backgroundColor: const Color(0xFF071A33),
                                      child: Text(cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U', style: TextStyle(color: const Color(0xFFDFF8EF), fontSize: isReply ? 10.5 : 12, fontWeight: FontWeight.bold)),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              InkWell(
                                                onLongPress: () => _showFbCommentOptions(commentId: cId, authorName: cAuthor, authorId: cAuthorId, commentText: cText),
                                                borderRadius: BorderRadius.circular(16),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                                  decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(16)),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                                      const SizedBox(height: 3),
                                                      Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.3)),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (totalReactions > 0)
                                                Positioned(
                                                  right: 4,
                                                  bottom: -8,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 4, offset: const Offset(0, 1))]),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Text(reactionEmojis.take(3).join(''), style: const TextStyle(fontSize: 11)),
                                                        if (totalReactions > 1) ...[const SizedBox(width: 3), Text('$totalReactions', style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold))],
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.only(left: 6, top: 6),
                                            child: Row(
                                              children: [
                                                Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                                const SizedBox(width: 14),
                                                InkWell(
                                                  onTap: () {
                                                    if (userReactions.containsKey(widget.currentUserId)) {
                                                      _applyReaction(cId, userReactions[widget.currentUserId]);
                                                    } else {
                                                      _applyReaction(cId, '👍');
                                                    }
                                                  },
                                                  child: Text(
                                                    hasReacted ? 'Tergugah' : 'Suka',
                                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: hasReacted ? const Color(0xFF1769FF) : const Color(0xFF64748B)),
                                                  ),
                                                ),
                                                const SizedBox(width: 14),
                                                InkWell(
                                                  onTap: () => _triggerReply(cAuthor, cAuthorId),
                                                  child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (_replyingToAuthor != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        color: const Color(0xFFE0F2FE),
                        child: Row(
                          children: [
                            Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF0369A1), fontWeight: FontWeight.bold)),
                            const Spacer(),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _replyingToAuthor = null;
                                  _replyingToAuthorId = null;
                                  _commentCtrl.clear();
                                });
                              },
                              child: const Icon(Icons.close, size: 16, color: Color(0xFF0369A1)),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: EdgeInsets.only(left: 12, right: 12, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 8),
                      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(24)),
                              child: TextField(
                                controller: _commentCtrl,
                                focusNode: _commentFocusNode,
                                decoration: const InputDecoration(hintText: 'Tulis komentar untuk video TikTok ini...', hintStyle: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)), border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.send_rounded, color: Color(0xFF1769FF)),
                            onPressed: () async {
                              final text = _commentCtrl.text.trim();
                              if (text.isEmpty) return;
                              final replyAuthor = _replyingToAuthor;
                              final replyAuthorId = _replyingToAuthorId;
                              _commentCtrl.clear();
                              setState(() {
                                _replyingToAuthor = null;
                                _replyingToAuthorId = null;
                              });

                              final client = Supabase.instance.client;
                              try {
                                await client.from('feed_comments').insert({
                                  'post_id': postIdNum,
                                  'author_name': widget.currentUserName,
                                  'author_role': widget.currentUserRole,
                                  'author_id': widget.currentUserId,
                                  'comment': text,
                                  'user_reactions': <String, dynamic>{},
                                  'likes_count': 0,
                                });

                                final postRes = await client
                                    .from('feed_posts')
                                    .select('comments_count')
                                    .eq('id', postIdNum)
                                    .maybeSingle();
                                final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '0') ?? 0;
                                await client
                                    .from('feed_posts')
                                    .update({'comments_count': currentCount + 1})
                                    .eq('id', postIdNum);

                                await FeedNotificationHelper.sendCommentNotification(
                                  postId: widget.postId,
                                  postAuthorId: authorId,
                                  commentText: text,
                                  senderName: widget.currentUserName,
                                  senderId: widget.currentUserId,
                                );

                                await FeedNotificationHelper.sendMentionIfNeeded(
                                  postId: widget.postId,
                                  postAuthorName: author,
                                  taggedAuthorName: replyAuthor,
                                  taggedAuthorId: replyAuthorId,
                                  commentText: text,
                                  senderName: widget.currentUserName,
                                  senderId: widget.currentUserId,
                                );
                              } catch (e) {
                                debugPrint('Error submit tiktok comment: $e');
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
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
  final String currentUserProdi;
  final String currentUserName;
  final String currentUserRole;
  final Function(String, List<dynamic>) onToggleLike;

  const DedicatedVideoPage({
    super.key,
    required this.postData,
    required this.postId,
    required this.videoId,
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    required this.currentUserName,
    required this.currentUserRole,
    required this.onToggleLike,
  });

  @override
  State<DedicatedVideoPage> createState() => _DedicatedVideoPageState();
}

class _DedicatedVideoPageState extends State<DedicatedVideoPage> {
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  late final YoutubePlayerController _controller;

  String? _replyingToAuthor;
  String? _replyingToAuthorId;

  @override
  void initState() {
    super.initState();
    _controller = YoutubePlayerController.fromVideoId(
      videoId: widget.videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showControls: true,
        mute: false,
        showFullscreenButton: true,
        strictRelatedVideos: false,
        showVideoAnnotations: false,
        enableJavaScript: true,
      ),
    );
  }

  @override
  void dispose() {
    _controller.close();
    _commentCtrl.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  String _formatCommentTime(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime? dt;
    if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      dt = DateTime.tryParse(createdAt.toString());
    }
    if (dt == null) return 'Baru saja';
    final diff = DateTime.now().difference(dt.toLocal());
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    final local = dt.toLocal();
    return '${local.day}/${local.month}/${local.year}';
  }

  void _triggerReply(String authorName, [String authorId = '']) {
    setState(() {
      _replyingToAuthor = authorName;
      _replyingToAuthorId = authorId;
    });
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _commentFocusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final client = Supabase.instance.client;
    final cId = int.tryParse(commentId) ?? commentId;
    try {
      final res = await client.from('feed_comments').select('user_reactions').eq('id', cId).maybeSingle();
      if (res == null) return;

      final reactions = Map<String, dynamic>.from(res['user_reactions'] ?? {});
      if (reactions[widget.currentUserId] == reactionEmoji) {
        reactions.remove(widget.currentUserId);
      } else {
        reactions[widget.currentUserId] = reactionEmoji;
      }

      await client.from('feed_comments').update({
        'user_reactions': reactions,
        'likes_count': reactions.length,
      }).eq('id', cId);
    } catch (e) {
      debugPrint('Error apply video comment reaction: $e');
    }
  }

  void _showEditCommentDialog(String commentId, String currentText) {
    final editCtrl = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Edit Komentar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: editCtrl,
          maxLines: 3,
          autofocus: true,
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF1F5F9),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Batal', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1769FF), foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await Supabase.instance.client
                  .from('feed_comments')
                  .update({'comment': newText})
                  .eq('id', int.tryParse(commentId) ?? commentId);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _showFbCommentOptions({
    required String commentId,
    required String authorName,
    required String authorId,
    required String commentText,
  }) {
    final bool isMyComment = widget.currentUserId == authorId;
    final bool canDelete = isMyComment || widget.currentUserRole.toLowerCase().contains('admin');

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final emoji in ['👍', '❤️', '🥰', '😆', '😮', '😢', '😡'])
                      InkWell(
                        onTap: () {
                          Navigator.pop(bCtx);
                          _applyReaction(commentId, emoji);
                        },
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Text(emoji, style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (isMyComment)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.edit, color: Colors.black87, size: 18)),
                  title: const Text('Edit komentar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.reply, color: Colors.black87, size: 18)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName, authorId);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF1F5F9), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 18)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFFEE2E2), child: Icon(Icons.delete, color: Colors.redAccent, size: 18)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final client = Supabase.instance.client;
                    final cId = int.tryParse(commentId) ?? commentId;
                    final pId = int.tryParse(widget.postId) ?? widget.postId;

                    await client.from('feed_comments').delete().eq('id', cId);

                    final postRes = await client
                        .from('feed_posts')
                        .select('comments_count')
                        .eq('id', pId)
                        .maybeSingle();
                    final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '1') ?? 1;
                    await client
                        .from('feed_posts')
                        .update({'comments_count': currentCount > 0 ? currentCount - 1 : 0})
                        .eq('id', pId);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final author = (widget.postData['author_name'] ?? 'Anonim').toString();
    final authorId = (widget.postData['author_id'] ?? '').toString();
    final content = (widget.postData['content'] ?? '').toString();
    final postIdNum = int.tryParse(widget.postId) ?? widget.postId;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: const Color(0xFF071A33),
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(author, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.black,
            child: AspectRatio(
              aspectRatio: 16 / 9,
              child: YoutubePlayer(controller: _controller),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('feed_posts')
                  .stream(primaryKey: ['id'])
                  .eq('id', postIdNum),
              builder: (context, postSnap) {
                final currentData = (postSnap.data != null && postSnap.data!.isNotEmpty)
                    ? postSnap.data!.first
                    : widget.postData;
                final likes = (currentData['likes_count'] ?? 0) as int;
                final likedBy = (currentData['liked_by'] as List<dynamic>?) ?? [];
                final isLiked = likedBy.contains(widget.currentUserId);
                final commentsCount = (currentData['comments_count'] ?? 0) as int;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartVideoTitleDisplay(content: content, videoId: widget.videoId, fontSize: 14),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => widget.onToggleLike(widget.postId, likedBy),
                                child: Row(
                                  children: [
                                    Icon(isLiked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined, size: 18, color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF64748B)),
                                    const SizedBox(width: 6),
                                    Text('$likes Suka', style: TextStyle(fontSize: 12, fontWeight: isLiked ? FontWeight.bold : FontWeight.w500, color: isLiked ? const Color(0xFF1769FF) : const Color(0xFF64748B))),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF64748B)),
                                  const SizedBox(width: 6),
                                  Text('$commentsCount Komentar', style: const TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          const Divider(height: 1),
                        ],
                      ),
                    ),
                    Expanded(
                      child: StreamBuilder<List<Map<String, dynamic>>>(
                        stream: Supabase.instance.client
                            .from('feed_comments')
                            .stream(primaryKey: ['id'])
                            .eq('post_id', postIdNum)
                            .order('created_at', ascending: true),
                        builder: (context, commentSnap) {
                          final comments = commentSnap.data ?? [];
                          if (comments.isEmpty) {
                            return const Center(child: Text('Belum ada komentar untuk video ini.', style: TextStyle(color: Colors.grey, fontSize: 13)));
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            itemCount: comments.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final cData = comments[idx];
                              final cId = (cData['id'] ?? '').toString();
                              final cAuthor = (cData['author_name'] ?? 'Sivitas').toString();
                              final cAuthorId = (cData['author_id'] ?? '').toString();
                              final cText = (cData['comment'] ?? '').toString();
                              final cTime = _formatCommentTime(cData['created_at']);

                              final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                              final userReaction = userReactions[widget.currentUserId] as String?;
                              final hasReacted = userReaction != null;
                              final totalReactions = userReactions.length;
                              final reactionEmojis = userReactions.values.toSet().toList();
                              final bool isReply = cText.trim().startsWith('@');

                              return Container(
                                margin: EdgeInsets.only(left: isReply ? 34.0 : 0.0),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (isReply)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 6, right: 6),
                                        child: Icon(Icons.subdirectory_arrow_right_rounded, size: 18, color: Color(0xFF94A3B8)),
                                      ),
                                    CircleAvatar(
                                      radius: isReply ? 13 : 16,
                                      backgroundColor: const Color(0xFF071A33),
                                      child: Text(cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U', style: TextStyle(color: const Color(0xFFDFF8EF), fontSize: isReply ? 10.5 : 12, fontWeight: FontWeight.bold)),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Stack(
                                            clipBehavior: Clip.none,
                                            children: [
                                              InkWell(
                                                onLongPress: () => _showFbCommentOptions(commentId: cId, authorName: cAuthor, authorId: cAuthorId, commentText: cText),
                                                borderRadius: BorderRadius.circular(16),
                                                child: Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                                                  decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(16)),
                                                  child: Column(
                                                    crossAxisAlignment: CrossAxisAlignment.start,
                                                    children: [
                                                      Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Color(0xFF0F172A))),
                                                      const SizedBox(height: 3),
                                                      Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF334155), height: 1.3)),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              if (totalReactions > 0)
                                                Positioned(
                                                  right: 4,
                                                  bottom: -8,
                                                  child: Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.15), blurRadius: 4, offset: const Offset(0, 1))]),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        Text(reactionEmojis.take(3).join(''), style: const TextStyle(fontSize: 11)),
                                                        if (totalReactions > 1) ...[const SizedBox(width: 3), Text('$totalReactions', style: const TextStyle(fontSize: 10, color: Color(0xFF64748B), fontWeight: FontWeight.bold))],
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          Padding(
                                            padding: const EdgeInsets.only(left: 6, top: 6),
                                            child: Row(
                                              children: [
                                                Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                                                const SizedBox(width: 14),
                                                InkWell(
                                                  onTap: () {
                                                    if (userReactions.containsKey(widget.currentUserId)) {
                                                      _applyReaction(cId, userReactions[widget.currentUserId]);
                                                    } else {
                                                      _applyReaction(cId, '👍');
                                                    }
                                                  },
                                                  child: Text(
                                                    hasReacted ? 'Tergugah' : 'Suka',
                                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: hasReacted ? const Color(0xFF1769FF) : const Color(0xFF64748B)),
                                                  ),
                                                ),
                                                const SizedBox(width: 14),
                                                InkWell(
                                                  onTap: () => _triggerReply(cAuthor, cAuthorId),
                                                  child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF64748B))),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (_replyingToAuthor != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        color: const Color(0xFFE0F2FE),
                        child: Row(
                          children: [
                            Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF0369A1), fontWeight: FontWeight.bold)),
                            const Spacer(),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _replyingToAuthor = null;
                                  _replyingToAuthorId = null;
                                  _commentCtrl.clear();
                                });
                              },
                              child: const Icon(Icons.close, size: 16, color: Color(0xFF0369A1)),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: EdgeInsets.only(left: 12, right: 12, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 8),
                      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(color: const Color(0xFFE2E8F0), borderRadius: BorderRadius.circular(24)),
                              child: TextField(
                                controller: _commentCtrl,
                                focusNode: _commentFocusNode,
                                decoration: const InputDecoration(hintText: 'Tulis komentar untuk video YouTube ini...', hintStyle: TextStyle(fontSize: 12, color: Color(0xFF94A3B8)), border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.send_rounded, color: Color(0xFF1769FF)),
                            onPressed: () async {
                              final text = _commentCtrl.text.trim();
                              if (text.isEmpty) return;
                              final replyAuthor = _replyingToAuthor;
                              final replyAuthorId = _replyingToAuthorId;
                              _commentCtrl.clear();
                              setState(() {
                                _replyingToAuthor = null;
                                _replyingToAuthorId = null;
                              });

                              final client = Supabase.instance.client;
                              try {
                                await client.from('feed_comments').insert({
                                  'post_id': postIdNum,
                                  'author_name': widget.currentUserName,
                                  'author_role': widget.currentUserRole,
                                  'author_id': widget.currentUserId,
                                  'comment': text,
                                  'user_reactions': <String, dynamic>{},
                                  'likes_count': 0,
                                });

                                final postRes = await client
                                    .from('feed_posts')
                                    .select('comments_count')
                                    .eq('id', postIdNum)
                                    .maybeSingle();
                                final currentCount = int.tryParse(postRes?['comments_count']?.toString() ?? '0') ?? 0;
                                await client
                                    .from('feed_posts')
                                    .update({'comments_count': currentCount + 1})
                                    .eq('id', postIdNum);

                                await FeedNotificationHelper.sendCommentNotification(
                                  postId: widget.postId,
                                  postAuthorId: authorId,
                                  commentText: text,
                                  senderName: widget.currentUserName,
                                  senderId: widget.currentUserId,
                                );

                                await FeedNotificationHelper.sendMentionIfNeeded(
                                  postId: widget.postId,
                                  postAuthorName: author,
                                  taggedAuthorName: replyAuthor,
                                  taggedAuthorId: replyAuthorId,
                                  commentText: text,
                                  senderName: widget.currentUserName,
                                  senderId: widget.currentUserId,
                                );
                              } catch (e) {
                                debugPrint('Error submit video comment: $e');
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class FeedNotificationHelper {
  static Future<void> sendCommentNotification({
    required String postId,
    required String postAuthorId,
    required String commentText,
    required String senderName,
    required String senderId,
  }) async {
    try {
      final cleanAuthorId = postAuthorId.trim();
      final cleanSenderId = senderId.trim();

      if (cleanAuthorId.isEmpty || cleanAuthorId == cleanSenderId) return;

      await Supabase.instance.client.from('notifications').insert({
        'type': 'comment',
        'recipient_id': cleanAuthorId,
        'sender_name': senderName,
        'sender_id': cleanSenderId,
        'post_id': postId,
        'comment': commentText,
        'is_read': false,
      });
    } catch (e) {
      debugPrint('Error sending comment notification: $e');
    }
  }

  static Future<void> sendMentionIfNeeded({
    required String postId,
    String postAuthorName = '',
    String? taggedAuthorName,
    String? taggedAuthorId,
    required String commentText,
    required String senderName,
    required String senderId,
  }) async {
    try {
      final cleanSenderId = senderId.trim();
      final cleanAuthor = postAuthorName.trim().toLowerCase();

      if (taggedAuthorId != null && taggedAuthorId.trim().isNotEmpty) {
        final cleanTargetId = taggedAuthorId.trim();
        if (cleanTargetId != cleanSenderId) {
          await Supabase.instance.client.from('notifications').insert({
            'type': 'mention',
            'recipient_id': cleanTargetId,
            'recipient_name': taggedAuthorName ?? '',
            'sender_name': senderName,
            'sender_id': senderId,
            'post_id': postId,
            'comment': commentText,
            'is_read': false,
          });
          return;
        }
      }

      final List<String> targets = [];
      final regExp = RegExp(r'@([A-Za-z0-9_.\s]+?)(?=[,\n!?]|\s{2,}|$|\s[a-z0-9])', caseSensitive: false);
      for (final match in regExp.allMatches(commentText)) {
        final tag = match.group(1)?.trim();
        if (tag != null && tag.isNotEmpty && !targets.contains(tag)) {
          targets.add(tag);
        }
      }

      final cleanSender = senderName.trim().toLowerCase();

      for (final target in targets) {
        final cleanTarget = target.toLowerCase();
        if (cleanTarget == cleanSender) continue;
        if (cleanAuthor.isNotEmpty && (cleanTarget == cleanAuthor || cleanAuthor.contains(cleanTarget))) {
          continue;
        }

        await Supabase.instance.client.from('notifications').insert({
          'type': 'mention',
          'recipient_name': target,
          'recipient_id': '',
          'sender_name': senderName,
          'sender_id': senderId,
          'post_id': postId,
          'comment': commentText,
          'is_read': false,
        });
      }
    } catch (e) {
      debugPrint('Error sending mention notification: $e');
    }
  }
}


