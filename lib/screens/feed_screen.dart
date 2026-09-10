import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

class FeedScreen extends StatefulWidget {
  final String currentUserName;
  final String currentUserRole;
  final String currentUserId;

  const FeedScreen({
    super.key,
    this.currentUserName = 'Sivitas Akademika',
    this.currentUserRole = 'Mahasiswa',
    this.currentUserId = 'guest',
  });

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final ImagePicker _picker = ImagePicker();

  final String _gasUploadUrl =
      'https://script.google.com/macros/s/AKfycbzL_PGYhR-6Eoau_rM7_ZHV2ejYlz6SZjnRwUCoWcOrFElYxPdHuHnU9Uyjkzt3kF4/exec';

  String _selectedCategory = 'Semua';

  final List<String> _categories = const [
    'Semua',
    'Ekonomi & Bisnis',
    'Manajemen',
    'Akuntansi',
    'Riset & Skripsi',
    'Info Kampus',
  ];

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
    final cleanId = authorId.trim();
    if (cleanId.length == 4 && int.tryParse(cleanId) != null) {
      return 'Dosen';
    }
    if (role.toLowerCase().contains('dosen')) {
      return 'Dosen';
    }
    if (role.toLowerCase().contains('admin')) {
      return 'Admin';
    }
    return 'Mahasiswa';
  }

  String _formatTimeAgo(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime postTime;
    if (createdAt is Timestamp) {
      postTime = createdAt.toDate();
    } else if (createdAt is DateTime) {
      postTime = createdAt;
    } else {
      return 'Baru saja';
    }

    final diff = DateTime.now().difference(postTime);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    if (diff.inDays < 7) return '${diff.inDays} hr';
    return '${postTime.day.toString().padLeft(2, '0')}/${postTime.month.toString().padLeft(2, '0')}/${postTime.year}';
  }

  Future<String?> _uploadImageToDrive(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);
      final fileName = 'feed_${DateTime.now().millisecondsSinceEpoch}_${widget.currentUserId}.jpg';

      final client = http.Client();
      try {
        final request = http.Request('POST', Uri.parse(_gasUploadUrl))
          ..followRedirects = false
          ..headers['Content-Type'] = 'application/json'
          ..body = jsonEncode({
            'base64': base64Image,
            'fileName': fileName,
          });

        final response = await client.send(request);
        String responseBody = '';

        if (response.statusCode == 302 || response.statusCode == 301) {
          final redirectUrl = response.headers['location'];
          if (redirectUrl != null) {
            final redirectedRes = await client.get(Uri.parse(redirectUrl));
            responseBody = redirectedRes.body;
          }
        } else {
          responseBody = await response.stream.bytesToString();
        }

        if (responseBody.isEmpty) {
          throw Exception('Respons server kosong');
        }

        final result = jsonDecode(responseBody);
        if (result['status'] == 'success') {
          return result['url'] as String?;
        } else {
          throw Exception(result['message'] ?? 'Gagal memproses gambar');
        }
      } finally {
        client.close();
      }
    } catch (e) {
      debugPrint('Error upload: $e');
      rethrow;
    }
  }

  void _openCreatePostModal() {
    final contentController = TextEditingController();
    String category = _categories[1];
    File? selectedImage;
    bool isUploading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Future<void> pickImage(ImageSource source) async {
            try {
              final picked = await _picker.pickImage(
                source: source,
                imageQuality: 70,
                maxWidth: 1080,
              );
              if (picked != null) {
                setModalState(() {
                  selectedImage = File(picked.path);
                });
              }
            } catch (e) {
              if (ctx.mounted) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  SnackBar(content: Text('Gagal memilih gambar: $e')),
                );
              }
            }
          }

          return Padding(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 16,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Buat Postingan',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Color(0xFF050505)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, color: Color(0xFF65676B)),
                        onPressed: isUploading ? null : () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: const Color(0xFF1877F2),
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
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Color(0xFF050505)),
                            ),
                            const SizedBox(height: 2),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE4E6EB),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                widget.currentUserRole,
                                style: const TextStyle(fontSize: 11, color: Color(0xFF65676B), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    decoration: InputDecoration(
                      labelText: 'Kategori Topik',
                      labelStyle: const TextStyle(fontSize: 13, color: Color(0xFF65676B)),
                      filled: true,
                      fillColor: const Color(0xFFF0F2F5),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                    items: _categories
                        .where((c) => c != 'Semua')
                        .map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13))))
                        .toList(),
                    onChanged: isUploading ? null : (val) {
                      if (val != null) setModalState(() => category = val);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: contentController,
                    maxLines: 4,
                    enabled: !isUploading,
                    decoration: const InputDecoration(
                      hintText: 'Tulis diskusi atau tempel tautan YouTube / TikTok...',
                      hintStyle: TextStyle(fontSize: 14, color: Color(0xFF65676B)),
                      border: InputBorder.none,
                    ),
                  ),
                  if (selectedImage != null) ...[
                    const SizedBox(height: 8),
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.file(
                            selectedImage!,
                            width: double.infinity,
                            height: 200,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: InkWell(
                            onTap: isUploading ? null : () => setModalState(() => selectedImage = null),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, color: Colors.white, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      border: Border.all(color: const Color(0xFFCED0D4)),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Tambahkan ke postingan',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Color(0xFF050505)),
                        ),
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Pilih dari Galeri',
                              icon: const Icon(Icons.photo_library_rounded, color: Color(0xFF45BD62)),
                              onPressed: isUploading ? null : () => pickImage(ImageSource.gallery),
                            ),
                            IconButton(
                              tooltip: 'Ambil dari Kamera',
                              icon: const Icon(Icons.camera_alt_rounded, color: Color(0xFF1877F2)),
                              onPressed: isUploading ? null : () => pickImage(ImageSource.camera),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1877F2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                      onPressed: isUploading
                          ? null
                          : () async {
                              final text = contentController.text.trim();
                              if (text.isEmpty && selectedImage == null) return;

                              setModalState(() => isUploading = true);

                              String? imageUrl;
                              try {
                                if (selectedImage != null) {
                                  imageUrl = await _uploadImageToDrive(selectedImage!);
                                }

                                await _firestore.collection('campus_feed').add({
                                  'author_name': widget.currentUserName,
                                  'author_role': widget.currentUserRole,
                                  'author_id': widget.currentUserId,
                                  'category': category,
                                  'content': text,
                                  'image_url': imageUrl,
                                  'likes_count': 0,
                                  'liked_by': <String>[],
                                  'comments_count': 0,
                                  'created_at': FieldValue.serverTimestamp(),
                                });

                                if (ctx.mounted) Navigator.pop(ctx);
                              } catch (e) {
                                setModalState(() => isUploading = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Gagal mengirim postingan: $e')),
                                  );
                                }
                              }
                            },
                      child: isUploading
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Mengunggah gambar...',
                                  style: TextStyle(color: Colors.white, fontSize: 13),
                                ),
                              ],
                            )
                          : const Text(
                              'Posting',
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
    final postRef = _firestore.collection('campus_feed').doc(postId);
    final hasLiked = likedBy.contains(widget.currentUserId);

    if (hasLiked) {
      await postRef.update({
        'likes_count': FieldValue.increment(-1),
        'liked_by': FieldValue.arrayRemove([widget.currentUserId]),
      });
    } else {
      await postRef.update({
        'likes_count': FieldValue.increment(1),
        'liked_by': FieldValue.arrayUnion([widget.currentUserId]),
      });
    }
  }

  void _confirmDeletePost(String postId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Postingan', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: const Text('Apakah Anda yakin ingin menghapus postingan ini dari beranda?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () async {
              Navigator.pop(ctx);
              await _firestore.collection('campus_feed').doc(postId).delete();
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _openCommentsModal(String postId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => FullCommentSheet(
        postId: postId,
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

  @override
  Widget build(BuildContext context) {
    Query query = _firestore.collection('campus_feed').orderBy('created_at', descending: true);
    if (_selectedCategory != 'Semua') {
      query = query.where('category', isEqualTo: _selectedCategory);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openCreatePostModal,
        backgroundColor: const Color(0xFF1877F2),
        elevation: 4,
        highlightElevation: 8,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        icon: const Icon(Icons.edit, color: Colors.white, size: 20),
        label: const Text(
          'Posting',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
        ),
      ),
      // BACKGROUND GRADASI HIJAU GELAP KEHITAMAN MODERN (Kontras tegas pembatas antar postingan)
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFE2E7ED), // Abu-abu terang bersih
              Color(0xFFE8EDF2),
              Color(0xFFEDF1F5),
            ],
            stops: [0.0, 0.45, 1.0],
          ),
        ),
        child: CustomScrollView(
          slivers: [
            // Header Input "Apa yang Anda pikirkan" ala FB
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 10, 12, 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: const Color(0xFF1877F2),
                      child: Text(
                        widget.currentUserName.isNotEmpty ? widget.currentUserName[0].toUpperCase() : 'U',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: _openCreatePostModal,
                        borderRadius: BorderRadius.circular(24),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF0F2F5),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Text(
                            'Apa yang Anda pikirkan?',
                            style: TextStyle(color: Color(0xFF65676B), fontSize: 14),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    InkWell(
                      onTap: _openCreatePostModal,
                      borderRadius: BorderRadius.circular(8),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.photo_library_rounded, color: Color(0xFF45BD62), size: 22),
                            SizedBox(height: 2),
                            Text(
                              'Foto',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF65676B)),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Tab Kategori Topik (Format Horizontal Pills Rapi Tanpa Terpotong)
            SliverToBoxAdapter(
              child: Container(
                height: 38,
                margin: const EdgeInsets.only(bottom: 10),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) {
                    final cat = _categories[idx];
                    final isSelected = cat == _selectedCategory;
                    return InkWell(
                      onTap: () => setState(() => _selectedCategory = cat),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isSelected ? const Color(0xFF1877F2) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isSelected ? const Color(0xFF1877F2) : const Color(0xFFCED0D4),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.04),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Text(
                          cat,
                          style: TextStyle(
                            color: isSelected ? Colors.white : const Color(0xFF050505),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Daftar Kiriman Feed Linimasa
            StreamBuilder<QuerySnapshot>(
              stream: query.snapshots(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator(color: Color(0xFF1877F2))),
                  );
                }

                final docs = snapshot.data?.docs ?? [];
                if (docs.isEmpty) {
                  return const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.feed_outlined, size: 64, color: Color(0xFF8A8D91)),
                          SizedBox(height: 10),
                          Text(
                            'Belum ada kiriman di linimasa ini',
                            style: TextStyle(color: Color(0xFF65676B), fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final data = docs[index].data() as Map<String, dynamic>;
                      final postId = docs[index].id;
                      final author = data['author_name'] ?? 'Anonim';
                      final rawRole = (data['author_role'] ?? 'Mahasiswa').toString();
                    final authorId = data['author_id'] ?? '';
                    final role = _resolveRole(rawRole, authorId);
                      final category = data['category'] ?? 'Umum';
                      final content = data['content'] ?? '';
                      final imageUrl = data['image_url'] as String?;
                      final ytId = extractYoutubeId(content);
                      final tiktokUrl = extractTiktokUrl(content);

                      final likes = (data['likes_count'] ?? 0) as int;
                      final commentsCount = (data['comments_count'] ?? 0) as int;
                      final likedBy = (data['liked_by'] as List<dynamic>?) ?? [];
                      final isLiked = likedBy.contains(widget.currentUserId);
                      final timeAgo = _formatTimeAgo(data['created_at']);
                      final bool canDelete = widget.currentUserId == authorId ||
                          widget.currentUserRole.toLowerCase().contains('admin');

                      // KARTU POSTINGAN DENGAN BATAS TEGAS & ELEVASI NYATA
                      return Container(
                        margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 1.2),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF1E293B).withValues(alpha: 0.08),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: const Color(0xFF1877F2),
                                  child: Text(
                                    author.isNotEmpty ? author[0].toUpperCase() : 'U',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        author,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                          color: Color(0xFF050505),
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Wrap(
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        spacing: 4,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: role == 'Dosen'
                                                  ? const Color(0xFFE8F5E9)
                                                  : const Color(0xFFE7F3FF),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              role,
                                              style: TextStyle(
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: role == 'Dosen'
                                                    ? const Color(0xFF2E7D32)
                                                    : const Color(0xFF1877F2),
                                              ),
                                            ),
                                          ),
                                          const Text('•', style: TextStyle(fontSize: 10, color: Color(0xFF8A8D91))),
                                          Text(
                                            timeAgo,
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF65676B)),
                                          ),
                                          const Text('•', style: TextStyle(fontSize: 10, color: Color(0xFF8A8D91))),
                                          Text(
                                            category,
                                            style: const TextStyle(fontSize: 11, color: Color(0xFF65676B), fontWeight: FontWeight.w500),
                                          ),
                                          const Icon(Icons.public, size: 11, color: Color(0xFF8A8D91)),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (canDelete)
                                  PopupMenuButton<String>(
                                    icon: const Icon(Icons.more_horiz, size: 20, color: Color(0xFF65676B)),
                                    onSelected: (val) {
                                      if (val == 'delete') _confirmDeletePost(postId);
                                    },
                                    itemBuilder: (context) => const [
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Row(
                                          children: [
                                            Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                                            SizedBox(width: 8),
                                            Text('Hapus', style: TextStyle(color: Colors.redAccent, fontSize: 13)),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                              ],
                            ),

                            // Teks Postingan & Judul Video Cerdas
                            const SizedBox(height: 10),
                            if (ytId != null)
                              SmartVideoTitleDisplay(
                                content: content,
                                videoId: ytId,
                                fontSize: 14,
                              )
                            else if (tiktokUrl != null)
                              SmartTiktokTitleDisplay(
                                content: content,
                                tiktokUrl: tiktokUrl,
                                fontSize: 14,
                              )
                            else
                              Text(content, style: const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF050505))),

                            // 1. Kartu Video YouTube
                            if (ytId != null) ...[
                              const SizedBox(height: 10),
                              InkWell(
                                onTap: () => _openDedicatedVideoPage(data, postId, ytId),
                                borderRadius: BorderRadius.circular(10),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: Colors.black,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: AspectRatio(
                                    aspectRatio: 16 / 9,
                                    child: Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        Image.network(
                                          'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Container(color: Colors.black87),
                                        ),
                                        Container(color: Colors.black.withValues(alpha: 0.25)),
                                        Center(
                                          child: Container(
                                            padding: const EdgeInsets.all(14),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFCC0000),
                                              shape: BoxShape.circle,
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black.withValues(alpha: 0.45),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 3),
                                                ),
                                              ],
                                            ),
                                            child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                                          ),
                                        ),
                                        Positioned(
                                          left: 10,
                                          bottom: 10,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: Colors.black.withValues(alpha: 0.75),
                                              borderRadius: BorderRadius.circular(16),
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(Icons.play_circle_fill, color: Colors.red, size: 14),
                                                SizedBox(width: 5),
                                                Text(
                                                  'Tonton di YouTube',
                                                  style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],

                            // 2. Kartu Video TikTok
                            if (tiktokUrl != null && ytId == null) ...[
                              const SizedBox(height: 10),
                              TiktokFeedPreviewCard(
                                tiktokUrl: tiktokUrl,
                                onTap: () => _openTiktokPage(data, postId, tiktokUrl),
                              ),
                            ],

                            if (imageUrl != null && imageUrl.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  imageUrl,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, progress) {
                                    if (progress == null) return child;
                                    return Container(
                                      height: 200,
                                      color: const Color(0xFFF0F2F5),
                                      child: const Center(child: CircularProgressIndicator()),
                                    );
                                  },
                                  errorBuilder: (context, error, stackTrace) {
                                    return Container(
                                      height: 140,
                                      color: const Color(0xFFF0F2F5),
                                      child: const Center(
                                        child: Icon(Icons.broken_image_rounded, color: Colors.grey, size: 40),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            if (likes > 0 || commentsCount > 0) ...[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  if (likes > 0)
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(3),
                                          decoration: const BoxDecoration(
                                            color: Color(0xFF1877F2),
                                            shape: BoxShape.circle,
                                          ),
                                          child: const Icon(Icons.thumb_up_alt_rounded, size: 10, color: Colors.white),
                                        ),
                                        const SizedBox(width: 4),
                                        Text('$likes', style: const TextStyle(fontSize: 12, color: Color(0xFF65676B))),
                                      ],
                                    )
                                  else
                                    const SizedBox.shrink(),
                                  if (commentsCount > 0)
                                    Text(
                                      '$commentsCount Komentar',
                                      style: const TextStyle(fontSize: 12, color: Color(0xFF65676B)),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                            ],
                            const Divider(height: 1, color: Color(0xFFCED0D4)),
                            Row(
                              children: [
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _toggleLike(postId, likedBy),
                                    borderRadius: BorderRadius.circular(6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(
                                            isLiked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_outlined,
                                            size: 18,
                                            color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            'Suka',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: isLiked ? FontWeight.bold : FontWeight.w600,
                                              color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: InkWell(
                                    onTap: () => _openCommentsModal(postId),
                                    borderRadius: BorderRadius.circular(6),
                                    child: const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 8),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF65676B)),
                                          SizedBox(width: 6),
                                          Text(
                                            'Komentar',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF65676B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                    childCount: docs.length,
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// KOMPONEN KOMENTAR LENGKAP FB UNTUK POSTINGAN TEKS / GAMBAR DI BERANDA
class FullCommentSheet extends StatefulWidget {
  final String postId;
  final String currentUserId;
  final String currentUserName;
  final String currentUserRole;

  const FullCommentSheet({
    super.key,
    required this.postId,
    required this.currentUserId,
    required this.currentUserName,
    required this.currentUserRole,
  });

  @override
  State<FullCommentSheet> createState() => _FullCommentSheetState();
}

class _FullCommentSheetState extends State<FullCommentSheet> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  String? _replyingToAuthor;

  @override
  void dispose() {
    _commentCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  String _formatCommentTime(dynamic createdAt) {
    if (createdAt == null) return 'Baru saja';
    DateTime dt;
    if (createdAt is Timestamp) {
      dt = createdAt.toDate();
    } else if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      return 'Baru saja';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _triggerReply(String authorName) {
    setState(() => _replyingToAuthor = authorName);
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _focusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final cRef = _firestore.collection('campus_feed').doc(widget.postId).collection('comments').doc(commentId);
    final snap = await cRef.get();
    if (!snap.exists) return;

    final data = snap.data() ?? {};
    final reactions = Map<String, dynamic>.from(data['user_reactions'] ?? {});

    if (reactions[widget.currentUserId] == reactionEmoji) {
      reactions.remove(widget.currentUserId);
    } else {
      reactions[widget.currentUserId] = reactionEmoji;
    }

    await cRef.update({'user_reactions': reactions, 'likes_count': reactions.length});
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
            fillColor: const Color(0xFFF0F2F5),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Batal', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1877F2), foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await _firestore.collection('campus_feed').doc(widget.postId).collection('comments').doc(commentId).update({'comment': newText});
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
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
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Tanggapi komentar ini', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
              const Divider(height: 1),
              if (isMyComment)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.edit, color: Colors.black87, size: 20)),
                  title: const Text('Edit komentar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.reply, color: Colors.black87, size: 20)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 20)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.delete, color: Colors.redAccent, size: 20)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 14)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                    await postRef.collection('comments').doc(commentId).delete();
                    await postRef.update({'comments_count': FieldValue.increment(-1)});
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
    return Padding(
      padding: EdgeInsets.only(
        left: 14,
        right: 14,
        top: 14,
        bottom: MediaQuery.of(context).viewInsets.bottom + 14,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Komentar', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                IconButton(
                  icon: const Icon(Icons.close, color: Color(0xFF65676B)),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: StreamBuilder<QuerySnapshot>(
                stream: _firestore
                    .collection('campus_feed')
                    .doc(widget.postId)
                    .collection('comments')
                    .orderBy('created_at', descending: false)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final comments = snapshot.data?.docs ?? [];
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
                      final cDoc = comments[idx];
                      final cData = cDoc.data() as Map<String, dynamic>;
                      final cId = cDoc.id;
                      final cAuthor = cData['author_name'] ?? 'Sivitas';
                      final cAuthorId = cData['author_id'] ?? '';
                      final cText = cData['comment'] ?? '';
                      final cTime = _formatCommentTime(cData['created_at']);

                      final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                      final userReaction = userReactions[widget.currentUserId] as String?;
                      final hasReacted = userReaction != null;
                      final totalReactions = userReactions.length;
                      final reactionEmojis = userReactions.values.toSet().toList();

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: const Color(0xFF1877F2),
                            child: Text(
                              cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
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
                                          color: const Color(0xFFF0F2F5),
                                          borderRadius: BorderRadius.circular(16),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                            const SizedBox(height: 3),
                                            Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF050505), height: 1.25)),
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
                                                  style: const TextStyle(fontSize: 10, color: Color(0xFF65676B), fontWeight: FontWeight.bold),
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
                                      Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF65676B))),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () {
                                          if (userReactions.containsKey(widget.currentUserId)) {
                                            _applyReaction(cId, userReactions[widget.currentUserId]);
                                          } else {
                                            _applyReaction(cId, '👍');
                                          }
                                        },
                                        onLongPress: () => _showFbCommentOptions(
                                          commentId: cId,
                                          authorName: cAuthor,
                                          authorId: cAuthorId,
                                          commentText: cText,
                                        ),
                                        child: Text(
                                          hasReacted ? 'Tergugah' : 'Suka',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: hasReacted ? const Color(0xFF1877F2) : const Color(0xFF65676B),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () => _triggerReply(cAuthor),
                                        child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF65676B))),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
            if (_replyingToAuthor != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                color: const Color(0xFFE7F3FF),
                child: Row(
                  children: [
                    Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF1877F2), fontWeight: FontWeight.w600)),
                    const Spacer(),
                    InkWell(
                      onTap: () {
                        setState(() {
                          _replyingToAuthor = null;
                          _commentCtrl.clear();
                        });
                      },
                      child: const Icon(Icons.close, size: 16, color: Color(0xFF1877F2)),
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
                        color: const Color(0xFFF0F2F5),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: TextField(
                        controller: _commentCtrl,
                        focusNode: _focusNode,
                        decoration: const InputDecoration(
                          hintText: 'Tulis komentar...',
                          hintStyle: TextStyle(fontSize: 13, color: Color(0xFF65676B)),
                          border: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.send_rounded, color: Color(0xFF1877F2)),
                    onPressed: () async {
                      final text = _commentCtrl.text.trim();
                      if (text.isEmpty) return;
                      _commentCtrl.clear();
                      setState(() => _replyingToAuthor = null);

                      final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                      await postRef.collection('comments').add({
                        'author_name': widget.currentUserName,
                        'author_role': widget.currentUserRole,
                        'author_id': widget.currentUserId,
                        'comment': text,
                        'user_reactions': <String, dynamic>{},
                        'likes_count': 0,
                        'created_at': FieldValue.serverTimestamp(),
                      });
                      await postRef.update({'comments_count': FieldValue.increment(1)});
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Judul Otomatis Video YouTube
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
          Text(textWithoutLink, style: TextStyle(fontSize: widget.fontSize, height: 1.35)),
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
                  color: const Color(0xFF050505),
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

/// Judul Otomatis Video TikTok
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
          Text(textWithoutLink, style: TextStyle(fontSize: widget.fontSize, height: 1.35)),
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
                      color: const Color(0xFF050505),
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

/// Kartu Preview Feed TikTok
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
      borderRadius: BorderRadius.circular(10),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(10),
        ),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_thumbnail != null)
                Image.network(
                  _thumbnail!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(color: Colors.black87),
                )
              else
                Container(
                  color: const Color(0xFF010101),
                  child: const Center(
                    child: Icon(Icons.music_note, color: Colors.white24, size: 60),
                  ),
                ),
              Container(color: Colors.black.withValues(alpha: 0.3)),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEE1D52),
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.45),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 38),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.8),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.music_note, color: Color(0xFF25F4EE), size: 14),
                      SizedBox(width: 5),
                      Text(
                        'Tonton di TikTok',
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Halaman Penuh Dedicated Player untuk TikTok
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
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  WebViewController? _webViewController;
  bool _isLoading = true;
  String? _replyingToAuthor;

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
    DateTime dt;
    if (createdAt is Timestamp) {
      dt = createdAt.toDate();
    } else if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      return 'Baru saja';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _triggerReply(String authorName) {
    setState(() => _replyingToAuthor = authorName);
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _commentFocusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final cRef = _firestore.collection('campus_feed').doc(widget.postId).collection('comments').doc(commentId);
    final snap = await cRef.get();
    if (!snap.exists) return;

    final data = snap.data() ?? {};
    final reactions = Map<String, dynamic>.from(data['user_reactions'] ?? {});

    if (reactions[widget.currentUserId] == reactionEmoji) {
      reactions.remove(widget.currentUserId);
    } else {
      reactions[widget.currentUserId] = reactionEmoji;
    }

    await cRef.update({'user_reactions': reactions, 'likes_count': reactions.length});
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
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
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Tanggapi komentar ini', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.reply, color: Colors.black87, size: 20)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 20)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.delete, color: Colors.redAccent, size: 20)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 14)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                    await postRef.collection('comments').doc(commentId).delete();
                    await postRef.update({'comments_count': FieldValue.increment(-1)});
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
    final author = widget.postData['author_name'] ?? 'Anonim';
    final content = widget.postData['content'] ?? '';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(author, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            color: Colors.black,
            height: 320,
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
            child: StreamBuilder<DocumentSnapshot>(
              stream: _firestore.collection('campus_feed').doc(widget.postId).snapshots(),
              builder: (context, postSnap) {
                final currentData = (postSnap.data?.data() as Map<String, dynamic>?) ?? widget.postData;
                final likes = (currentData['likes_count'] ?? 0) as int;
                final likedBy = (currentData['liked_by'] as List<dynamic>?) ?? [];
                final isLiked = likedBy.contains(widget.currentUserId);
                final commentsCount = (currentData['comments_count'] ?? 0) as int;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartTiktokTitleDisplay(content: content, tiktokUrl: widget.tiktokUrl, fontSize: 14),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => widget.onToggleLike(widget.postId, likedBy),
                                child: Row(
                                  children: [
                                    Icon(isLiked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_outlined, size: 18, color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B)),
                                    const SizedBox(width: 6),
                                    Text('$likes Suka', style: TextStyle(fontSize: 12, fontWeight: isLiked ? FontWeight.bold : FontWeight.w500, color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B))),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF65676B)),
                                  const SizedBox(width: 6),
                                  Text('$commentsCount Komentar', style: const TextStyle(fontSize: 12, color: Color(0xFF65676B))),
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
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _firestore.collection('campus_feed').doc(widget.postId).collection('comments').orderBy('created_at', descending: false).snapshots(),
                        builder: (context, commentSnap) {
                          final comments = commentSnap.data?.docs ?? [];
                          if (comments.isEmpty) {
                            return const Center(child: Text('Belum ada komentar untuk video ini.', style: TextStyle(color: Colors.grey, fontSize: 13)));
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            itemCount: comments.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final cDoc = comments[idx];
                              final cData = cDoc.data() as Map<String, dynamic>;
                              final cId = cDoc.id;
                              final cAuthor = cData['author_name'] ?? 'Sivitas';
                              final cAuthorId = cData['author_id'] ?? '';
                              final cText = cData['comment'] ?? '';
                              final cTime = _formatCommentTime(cData['created_at']);

                              final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                              final userReaction = userReactions[widget.currentUserId] as String?;
                              final hasReacted = userReaction != null;
                              final totalReactions = userReactions.length;
                              final reactionEmojis = userReactions.values.toSet().toList();

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: const Color(0xFF1877F2),
                                    child: Text(cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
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
                                                decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(16)),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                    const SizedBox(height: 3),
                                                    Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF050505), height: 1.25)),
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
                                                      if (totalReactions > 1) ...[const SizedBox(width: 3), Text('$totalReactions', style: const TextStyle(fontSize: 10, color: Color(0xFF65676B), fontWeight: FontWeight.bold))],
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
                                              Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF65676B))),
                                              const SizedBox(width: 14),
                                              InkWell(
                                                onTap: () {
                                                  if (userReactions.containsKey(widget.currentUserId)) {
                                                    _applyReaction(cId, userReactions[widget.currentUserId]);
                                                  } else {
                                                    _applyReaction(cId, '👍');
                                                  }
                                                },
                                                onLongPress: () => _showFbCommentOptions(commentId: cId, authorName: cAuthor, authorId: cAuthorId, commentText: cText),
                                                child: Text(
                                                  hasReacted ? 'Tergugah' : 'Suka',
                                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: hasReacted ? const Color(0xFF1877F2) : const Color(0xFF65676B)),
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              InkWell(
                                                onTap: () => _triggerReply(cAuthor),
                                                child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF65676B))),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (_replyingToAuthor != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        color: const Color(0xFFE7F3FF),
                        child: Row(
                          children: [
                            Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF1877F2), fontWeight: FontWeight.w600)),
                            const Spacer(),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _replyingToAuthor = null;
                                  _commentCtrl.clear();
                                });
                              },
                              child: const Icon(Icons.close, size: 16, color: Color(0xFF1877F2)),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: EdgeInsets.only(left: 12, right: 12, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 8),
                      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE4E6EB)))),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(24)),
                              child: TextField(
                                controller: _commentCtrl,
                                focusNode: _commentFocusNode,
                                decoration: const InputDecoration(hintText: 'Tulis komentar untuk video TikTok ini...', hintStyle: TextStyle(fontSize: 12, color: Color(0xFF65676B)), border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.send_rounded, color: Color(0xFF1877F2)),
                            onPressed: () async {
                              final text = _commentCtrl.text.trim();
                              if (text.isEmpty) return;
                              _commentCtrl.clear();
                              setState(() => _replyingToAuthor = null);

                              final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                              await postRef.collection('comments').add({
                                'author_name': widget.currentUserName,
                                'author_role': widget.currentUserRole,
                                'author_id': widget.currentUserId,
                                'comment': text,
                                'user_reactions': <String, dynamic>{},
                                'likes_count': 0,
                                'created_at': FieldValue.serverTimestamp(),
                              });
                              await postRef.update({'comments_count': FieldValue.increment(1)});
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

/// Halaman Penuh Dedicated Player untuk YouTube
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
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final TextEditingController _commentCtrl = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  late final YoutubePlayerController _controller;

  String? _replyingToAuthor;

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
        strictRelatedVideos: true,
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
    DateTime dt;
    if (createdAt is Timestamp) {
      dt = createdAt.toDate();
    } else if (createdAt is DateTime) {
      dt = createdAt;
    } else {
      return 'Baru saja';
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} mnt';
    if (diff.inHours < 24) return '${diff.inHours} jam';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  void _triggerReply(String authorName) {
    setState(() => _replyingToAuthor = authorName);
    _commentCtrl.text = '@$authorName ';
    _commentCtrl.selection = TextSelection.fromPosition(TextPosition(offset: _commentCtrl.text.length));
    _commentFocusNode.requestFocus();
  }

  Future<void> _applyReaction(String commentId, String reactionEmoji) async {
    final cRef = _firestore.collection('campus_feed').doc(widget.postId).collection('comments').doc(commentId);
    final snap = await cRef.get();
    if (!snap.exists) return;

    final data = snap.data() ?? {};
    final reactions = Map<String, dynamic>.from(data['user_reactions'] ?? {});

    if (reactions[widget.currentUserId] == reactionEmoji) {
      reactions.remove(widget.currentUserId);
    } else {
      reactions[widget.currentUserId] = reactionEmoji;
    }

    await cRef.update({'user_reactions': reactions, 'likes_count': reactions.length});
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
            fillColor: const Color(0xFFF0F2F5),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Batal', style: TextStyle(color: Colors.grey))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF1877F2), foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await _firestore.collection('campus_feed').doc(widget.postId).collection('comments').doc(commentId).update({'comment': newText});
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
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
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
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Text('Tanggapi komentar ini', style: TextStyle(color: Colors.grey, fontSize: 12)),
              ),
              const Divider(height: 1),
              if (isMyComment)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.edit, color: Colors.black87, size: 20)),
                  title: const Text('Edit komentar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.reply, color: Colors.black87, size: 20)),
                title: const Text('Balas', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName);
                },
              ),
              ListTile(
                leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.copy_rounded, color: Colors.black87, size: 20)),
                title: const Text('Salin', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: const CircleAvatar(backgroundColor: Color(0xFFF0F2F5), child: Icon(Icons.delete, color: Colors.redAccent, size: 20)),
                  title: const Text('Hapus komentar', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w600, fontSize: 14)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                    await postRef.collection('comments').doc(commentId).delete();
                    await postRef.update({'comments_count': FieldValue.increment(-1)});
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
    final author = widget.postData['author_name'] ?? 'Anonim';
    final content = widget.postData['content'] ?? '';

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(author, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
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
            child: StreamBuilder<DocumentSnapshot>(
              stream: _firestore.collection('campus_feed').doc(widget.postId).snapshots(),
              builder: (context, postSnap) {
                final currentData = (postSnap.data?.data() as Map<String, dynamic>?) ?? widget.postData;
                final likes = (currentData['likes_count'] ?? 0) as int;
                final likedBy = (currentData['liked_by'] as List<dynamic>?) ?? [];
                final isLiked = likedBy.contains(widget.currentUserId);
                final commentsCount = (currentData['comments_count'] ?? 0) as int;

                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SmartVideoTitleDisplay(content: content, videoId: widget.videoId, fontSize: 14),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              InkWell(
                                onTap: () => widget.onToggleLike(widget.postId, likedBy),
                                child: Row(
                                  children: [
                                    Icon(isLiked ? Icons.thumb_up_alt_rounded : Icons.thumb_up_outlined, size: 18, color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B)),
                                    const SizedBox(width: 6),
                                    Text('$likes Suka', style: TextStyle(fontSize: 12, fontWeight: isLiked ? FontWeight.bold : FontWeight.w500, color: isLiked ? const Color(0xFF1877F2) : const Color(0xFF65676B))),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 24),
                              Row(
                                children: [
                                  const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: Color(0xFF65676B)),
                                  const SizedBox(width: 6),
                                  Text('$commentsCount Komentar', style: const TextStyle(fontSize: 12, color: Color(0xFF65676B))),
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
                      child: StreamBuilder<QuerySnapshot>(
                        stream: _firestore.collection('campus_feed').doc(widget.postId).collection('comments').orderBy('created_at', descending: false).snapshots(),
                        builder: (context, commentSnap) {
                          final comments = commentSnap.data?.docs ?? [];
                          if (comments.isEmpty) {
                            return const Center(child: Text('Belum ada komentar untuk video ini.', style: TextStyle(color: Colors.grey, fontSize: 13)));
                          }
                          return ListView.separated(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            itemCount: comments.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 12),
                            itemBuilder: (context, idx) {
                              final cDoc = comments[idx];
                              final cData = cDoc.data() as Map<String, dynamic>;
                              final cId = cDoc.id;
                              final cAuthor = cData['author_name'] ?? 'Sivitas';
                              final cAuthorId = cData['author_id'] ?? '';
                              final cText = cData['comment'] ?? '';
                              final cTime = _formatCommentTime(cData['created_at']);

                              final userReactions = Map<String, dynamic>.from(cData['user_reactions'] ?? {});
                              final userReaction = userReactions[widget.currentUserId] as String?;
                              final hasReacted = userReaction != null;
                              final totalReactions = userReactions.length;
                              final reactionEmojis = userReactions.values.toSet().toList();

                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 16,
                                    backgroundColor: const Color(0xFF1877F2),
                                    child: Text(cAuthor.isNotEmpty ? cAuthor[0].toUpperCase() : 'U', style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold)),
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
                                                decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(16)),
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(cAuthor, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                                    const SizedBox(height: 3),
                                                    Text(cText, style: const TextStyle(fontSize: 13, color: Color(0xFF050505), height: 1.25)),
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
                                                      if (totalReactions > 1) ...[const SizedBox(width: 3), Text('$totalReactions', style: const TextStyle(fontSize: 10, color: Color(0xFF65676B), fontWeight: FontWeight.bold))],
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
                                              Text(cTime, style: const TextStyle(fontSize: 11, color: Color(0xFF65676B))),
                                              const SizedBox(width: 14),
                                              InkWell(
                                                onTap: () {
                                                  if (userReactions.containsKey(widget.currentUserId)) {
                                                    _applyReaction(cId, userReactions[widget.currentUserId]);
                                                  } else {
                                                    _applyReaction(cId, '👍');
                                                  }
                                                },
                                                onLongPress: () => _showFbCommentOptions(commentId: cId, authorName: cAuthor, authorId: cAuthorId, commentText: cText),
                                                child: Text(
                                                  hasReacted ? 'Tergugah' : 'Suka',
                                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: hasReacted ? const Color(0xFF1877F2) : const Color(0xFF65676B)),
                                                ),
                                              ),
                                              const SizedBox(width: 14),
                                              InkWell(
                                                onTap: () => _triggerReply(cAuthor),
                                                child: const Text('Balas', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF65676B))),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                    ),
                    if (_replyingToAuthor != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        color: const Color(0xFFE7F3FF),
                        child: Row(
                          children: [
                            Text('Membalas ke $_replyingToAuthor', style: const TextStyle(fontSize: 11, color: Color(0xFF1877F2), fontWeight: FontWeight.w600)),
                            const Spacer(),
                            InkWell(
                              onTap: () {
                                setState(() {
                                  _replyingToAuthor = null;
                                  _commentCtrl.clear();
                                });
                              },
                              child: const Icon(Icons.close, size: 16, color: Color(0xFF1877F2)),
                            ),
                          ],
                        ),
                      ),
                    Container(
                      padding: EdgeInsets.only(left: 12, right: 12, top: 6, bottom: MediaQuery.of(context).viewInsets.bottom + 8),
                      decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0xFFE4E6EB)))),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(color: const Color(0xFFF0F2F5), borderRadius: BorderRadius.circular(24)),
                              child: TextField(
                                controller: _commentCtrl,
                                focusNode: _commentFocusNode,
                                decoration: const InputDecoration(hintText: 'Tulis komentar untuk video ini...', hintStyle: TextStyle(fontSize: 12, color: Color(0xFF65676B)), border: InputBorder.none, contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 8)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            icon: const Icon(Icons.send_rounded, color: Color(0xFF1877F2)),
                            onPressed: () async {
                              final text = _commentCtrl.text.trim();
                              if (text.isEmpty) return;
                              _commentCtrl.clear();
                              setState(() => _replyingToAuthor = null);

                              final postRef = _firestore.collection('campus_feed').doc(widget.postId);
                              await postRef.collection('comments').add({
                                'author_name': widget.currentUserName,
                                'author_role': widget.currentUserRole,
                                'author_id': widget.currentUserId,
                                'comment': text,
                                'user_reactions': <String, dynamic>{},
                                'likes_count': 0,
                                'created_at': FieldValue.serverTimestamp(),
                              });
                              await postRef.update({'comments_count': FieldValue.increment(1)});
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







