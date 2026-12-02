import 'dart:ui' show ImageFilter;
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter/services.dart';
import '../services/chat_service.dart';
import '../widgets/net_image.dart';
import 'login_screen.dart';
import 'my_notes_screen.dart';
import 'notifications_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'settings_screen.dart';
import 'feed_screen.dart';
import 'dosen_screen.dart';
import 'journal_screen.dart';
import 'book_location_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/notification_listener_service.dart';
import '../services/notification_router.dart';
import '../services/book_service.dart';
import '../services/auth_service.dart';
import '../services/settings_service.dart';
import '../services/announcement_service.dart';
import '../widgets/custom_dropdown.dart';
import '../widgets/background_slideshow.dart';
import '../widgets/contact_admin_dialog.dart';
import '../models/app_settings.dart';
import 'book_detail_screen.dart';
import 'scan_attendance_screen.dart';
import 'kemahasiswaan_screen.dart';
import 'ppkpt_hotline_screen.dart';
import 'softskill/softskill_screen.dart';
import '../utils/softskill_rules.dart';

import 'history_screen.dart';
import 'borrowing_screen.dart';
import 'reading_stats_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const MethodChannel _nativeChannel =
      MethodChannel('app.laifa/native');
  final GlobalKey<FeedScreenState> _feedScreenKey =
      GlobalKey<FeedScreenState>();
  DateTime? _lastBackPressTime;

  /// Sedang menyegarkan beranda dari tombol Segarkan.
  ///
  /// Dipakai dua tempat yang harus seirama: ikon tombolnya berubah jadi tanda
  /// putar selama menunggu, dan ketukan berikutnya diabaikan sampai selesai.
  bool _isRefreshing = false;

  Future<void> _minimizeApp() async {
    try {
      await _nativeChannel.invokeMethod('minimizeApp');
    } catch (e) {
      debugPrint('Minimize error: $e');
    }
  }

  int _selectedMenuIndex = 0;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  String _selectedCategory = 'Semua';
  String _selectedSort = 'Judul (A-Z)';
  bool _showFilterPanel = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<BookService>(context, listen: false).fetchBooks();
      Provider.of<AnnouncementService>(context, listen: false)
          .fetchAnnouncements();
      final auth = Provider.of<AuthService>(context, listen: false);
      NotificationListenerService.startListening(
        explicitUserId: auth.currentNpm,
        explicitUserName: auth.currentNama,
      );

      ChatService.syncAllAvatars().then((_) {
        if (mounted) setState(() {});
      });

      // Ketukan notifikasi yang membuka aplikasi dari keadaan mati ditahan
      // NotificationRouter sampai layar ini berdiri. Diteruskan di sini, BUKAN
      // dari splash: layar splash menimpa rute di atasnya saat ia berpindah,
      // sehingga ruang obrolan yang dibuka terlalu dini akan langsung hilang.
      NotificationRouter.prosesTertunda();
    });

    _searchFocusNode.addListener(() {
      if (_searchFocusNode.hasFocus && !_showFilterPanel) {
        setState(() => _showFilterPanel = true);
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  String _normalizeCoverUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return '';

    String? fileId;
    if (trimmed.contains('drive.google.com/file/d/')) {
      final match = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    } else if (trimmed.contains('id=')) {
      final match = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) fileId = match.group(1);
    }

    if (fileId != null && fileId.isNotEmpty) {
      return 'https://drive.google.com/thumbnail?id=$fileId&sz=w600';
    }
    return trimmed;
  }

  Future<void> _refreshAll(BookService bookService) async {
    // Penjaga ketukan ganda: menyegarkan berarti beberapa permintaan sekaligus,
    // dan menekan tombolnya dua kali beruntun tidak perlu menggandakannya.
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);

    try {
      bookService.fetchBooks();
      Provider.of<AnnouncementService>(context, listen: false)
          .fetchAnnouncements();
      final auth = Provider.of<AuthService>(context, listen: false);
      NotificationListenerService.startListening(
        explicitUserId: auth.currentNpm,
        explicitUserName: auth.currentNama,
      );

      await ChatService.syncAllAvatars();

      // Linimasa ikut disegarkan, dan inilah bagian yang dulu hilang: tombol
      // Segarkan hanya memuat ulang buku dan pengumuman, sedangkan kiriman di
      // halaman beranda — yang sedang dilihat pemakainya — tidak tersentuh
      // sama sekali, sehingga tombolnya terasa tidak berfungsi.
      //
      // Dipanggil lewat kunci karena linimasa adalah anak widget di dalam
      // IndexedStack: menekan tombol di layar ini tidak membangun ulang
      // dirinya.
      final linimasa = _feedScreenKey.currentState;
      if (linimasa != null) await linimasa.segarkanLinimasa();

      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }

    if (!mounted) return;
    // Diberitahukan, bukan didiamkan: tanpa ini tidak ada satu pun tanda yang
    // berubah di layar kalau ternyata tidak ada kiriman baru, dan pemakainya
    // kembali menekan tombolnya karena mengira gagal.
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Beranda disegarkan.'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  void _showNotificationDrawer(BuildContext context, AuthService authService) {
    final myId = (authService.currentNpm ?? '').trim();
    final myName = _getCleanNameWithoutDegree(authService.currentNama);
    final myRole = (authService.currentNpm ?? '').toLowerCase() == 'admin'
        ? 'Admin Perpus'
        : (authService.currentRole ?? 'Mahasiswa');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => Container(
        height: MediaQuery.of(context).size.height * 0.72,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 12, 10),
              child: Row(
                children: [
                  const Icon(Icons.notifications_active_rounded,
                      color: Color(0xFF0D47A1), size: 22),
                  const SizedBox(width: 8),
                  const Text(
                    'Pemberitahuan',
                    style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A)),
                  ),
                  const Spacer(),
                  if (myId.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        try {
                          await Supabase.instance.client
                              .from('notifications')
                              .update({'is_read': true})
                              .eq('recipient_id', myId)
                              .eq('is_read', false);
                        } catch (_) {}
                      },
                      child: const Text(
                        'Tandai Dibaca',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0D47A1)),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.black54, size: 20),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
            Expanded(
              child: myId.isEmpty
                  ? const Center(
                      child: Text(
                          'Silakan masuk untuk melihat notifikasi Anda.',
                          style: TextStyle(color: Colors.grey, fontSize: 13)),
                    )
                  : StreamBuilder<List<Map<String, dynamic>>>(
                      stream: ChatService.getNotificationsStream(myId),
                      builder: (context, snapshot) {
                        if (snapshot.connectionState ==
                                ConnectionState.waiting &&
                            !snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(
                                color: Color(0xFF0D47A1), strokeWidth: 2),
                          );
                        }

                        final docs = snapshot.data ?? [];
                        if (docs.isEmpty) {
                          return Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFF1F5F9),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                      Icons.notifications_off_outlined,
                                      size: 38,
                                      color: Colors.grey),
                                ),
                                const SizedBox(height: 10),
                                const Text(
                                  'Belum ada notifikasi baru',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: Color(0xFF334155)),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Komentar, sebutan, dan hasil review softskill '
                                  'akan muncul di sini',
                                  style: TextStyle(
                                      fontSize: 12, color: Colors.grey),
                                ),
                              ],
                            ),
                          );
                        }

                        return ListView.separated(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          itemCount: docs.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, idx) {
                            final data = docs[idx];
                            final notifId = data['id'];
                            final sender =
                                (data['sender_name'] ?? 'Seseorang').toString();
                            final comment = (data['comment'] ?? '').toString();
                            final postId = (data['post_id'] ?? '').toString();
                            final type = (data['type'] ?? 'comment').toString();
                            final isRead = data['is_read'] == true;
                            final createdAt = data['created_at'];

                            String timeStr = 'Baru saja';
                            if (createdAt != null) {
                              final dt = DateTime.tryParse(createdAt.toString())
                                  ?.toLocal();
                              if (dt != null) {
                                final diff = DateTime.now().difference(dt);
                                if (diff.inSeconds < 60) {
                                  timeStr = 'Baru saja';
                                } else if (diff.inMinutes < 60) {
                                  timeStr = '${diff.inMinutes} mnt lalu';
                                } else if (diff.inHours < 24) {
                                  timeStr = '${diff.inHours} jam lalu';
                                } else if (diff.inDays < 7) {
                                  timeStr = '${diff.inDays} hr lalu';
                                } else {
                                  timeStr = '${dt.day}/${dt.month}/${dt.year}';
                                }
                              }
                            }

                            final tipe = type.trim().toLowerCase();
                            final isSoftskill = tipe.startsWith('softskill');
                            final isComment = tipe == 'comment';

                            final judulSoftskill = tipe.contains('setuju')
                                ? '✅ $sender menyetujui softskill'
                                : tipe.contains('revisi')
                                    ? '📝 $sender meminta revisi softskill'
                                    : tipe.contains('tolak')
                                        ? '❌ $sender menolak softskill'
                                        : tipe.contains('ingat')
                                            ? '⏰ Pengingat softskill dari $sender'
                                            : '📋 Hasil review softskill';

                            return Container(
                              decoration: BoxDecoration(
                                color: isRead
                                    ? Colors.white
                                    : const Color(0xFFF0FDF4),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isRead
                                      ? const Color(0xFFE2E8F0)
                                      : const Color(0xFF86EFAC),
                                  width: isRead ? 1 : 1.2,
                                ),
                              ),
                              child: ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 2),
                                leading: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      radius: 17,
                                      backgroundColor: isSoftskill
                                          ? const Color(0xFFFFFBEB)
                                          : isComment
                                              ? const Color(0xFFEFF6FF)
                                              : const Color(0xFFECFDF5),
                                      child: Icon(
                                        isSoftskill
                                            ? Icons.workspace_premium_rounded
                                            : isComment
                                                ? Icons
                                                    .chat_bubble_outline_rounded
                                                : Icons.alternate_email_rounded,
                                        color: isSoftskill
                                            ? const Color(0xFFB45309)
                                            : isComment
                                                ? const Color(0xFF1D4ED8)
                                                : const Color(0xFF059669),
                                        size: 16,
                                      ),
                                    ),
                                    if (!isRead)
                                      Positioned(
                                        top: -2,
                                        right: -2,
                                        child: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: Colors.redAccent,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: Colors.white,
                                                width: 1.5),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                title: Text(
                                  isSoftskill
                                      ? judulSoftskill
                                      : isComment
                                          ? '$sender mengomentari postingan Anda'
                                          : '$sender menyebut Anda dalam komentar',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: isRead
                                        ? FontWeight.w600
                                        : FontWeight.w800,
                                    color: const Color(0xFF0F172A),
                                  ),
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (comment.isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        comment,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF475569)),
                                      ),
                                    ],
                                    const SizedBox(height: 3),
                                    Text(
                                      timeStr,
                                      style: TextStyle(
                                          fontSize: 10,
                                          color: Colors.grey.shade500),
                                    ),
                                  ],
                                ),
                                trailing: const Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: Colors.grey),
                                onTap: () {
                                  if (!isRead && notifId != null) {
                                    Supabase.instance.client
                                        .from('notifications')
                                        .update({'is_read': true})
                                        .eq('id', notifId)
                                        .catchError((_) {});
                                  }
                                  Navigator.pop(sheetCtx);
                                  if (isSoftskill) {
                                    // Memakai navigator akar: `context` milik
                                    // item ikut dibongkar bersama laci.
                                    NotificationRouter.navigatorKey.currentState
                                        ?.push(
                                      MaterialPageRoute(
                                        builder: (_) => const SoftskillScreen(),
                                      ),
                                    );
                                  } else if (postId.isNotEmpty) {
                                    showModalBottomSheet(
                                      context: context,
                                      isScrollControlled: true,
                                      backgroundColor: Colors.transparent,
                                      builder: (_) => FullCommentSheet(
                                        postId: postId,
                                        currentUserId: myId,
                                        currentUserName: myName,
                                        currentUserRole: myRole,
                                      ),
                                    );
                                  }
                                },
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<BookService>(context);
    final authService = Provider.of<AuthService>(context);
    final settingsService = Provider.of<SettingsService>(context);
    final announcementService = Provider.of<AnnouncementService>(context);
    final uiSettings = settingsService.appSettings;

    // Judul AppBar dinamis sesuai halaman aktif
    final String pageTitle =
        _selectedMenuIndex == 0 ? 'Beranda Linimasa' : 'Buku Kita';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) async {
        if (didPop) return;

        // A. Jika sedang di menu selain Beranda (misal Buku Kita / Katalog), kembali ke Beranda Linimasa
        if (_selectedMenuIndex != 0) {
          setState(() {
            _selectedMenuIndex = 0;
          });
          return;
        }

        // B. Jika sedang di tab selain Beranda di Linimasa (Chat / Shared / Grup / BUMK), kembali ke tab 0
        if (_feedScreenKey.currentState != null &&
            _feedScreenKey.currentState!.currentNavIndex != 0) {
          _feedScreenKey.currentState!.resetToBerandaTab();
          return;
        }

        // C. Jika sudah di Beranda Linimasa: Cek Double Back Press
        final now = DateTime.now();
        if (_lastBackPressTime == null ||
            now.difference(_lastBackPressTime!) > const Duration(seconds: 2)) {
          _lastBackPressTime = now;
          ScaffoldMessenger.of(context).clearSnackBars();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Row(
                children: [
                  Icon(Icons.info_outline, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Text(
                    'Tekan sekali lagi untuk keluar',
                    style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13),
                  ),
                ],
              ),
              backgroundColor: const Color(0xFF1E293B),
              behavior: SnackBarBehavior.floating,
              duration: const Duration(seconds: 2),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              margin: const EdgeInsets.only(bottom: 24, left: 24, right: 24),
            ),
          );
          return;
        }

        // D. Tekan kedua kali: minimize ke background (tetap hidup di RAM ala FB)
        await _minimizeApp();
      },
      child: Scaffold(
        // Layar di belakang laci digelapkan lebih tipis daripada bawaan Material
        // (hitam 54%). Panelnya kini kaca yang memantulkan halaman di belakangnya;
        // di bawah selimut sepekat itu pantulannya hilang dan panelnya kembali
        // terlihat seperti kertas putih biasa.
        drawerScrimColor: Colors.black.withValues(alpha: 0.30),
        appBar: AppBar(
          titleSpacing: 0,
          leading: Builder(
            builder: (context) => IconButton(
              icon: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.asset(
                  'assets/images/Ikon APK/latifah37.png',
                  height: 30,
                  width: 30,
                  fit: BoxFit.contain,
                  cacheWidth: 90,
                  cacheHeight: 90,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.school, color: Colors.white),
                ),
              ),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          title: Text(
            pageTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
              letterSpacing: -0.2,
            ),
          ),
          centerTitle: false,
          backgroundColor: Color(uiSettings.primaryColorValue),
          foregroundColor: Colors.white,
          actions: [
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: (authService.currentNpm != null &&
                      authService.currentNpm!.isNotEmpty)
                  ? ChatService.getNotificationsStream(authService.currentNpm!)
                  : const Stream.empty(),
              builder: (context, snapshot) {
                final unreadCount = snapshot.hasData
                    ? snapshot.data!.where((d) => d['is_read'] != true).length
                    : 0;

                return IconButton(
                  icon: Badge(
                    isLabelVisible: unreadCount > 0,
                    label: Text('$unreadCount',
                        style: const TextStyle(
                            fontSize: 10, fontWeight: FontWeight.bold)),
                    child: const Icon(Icons.notifications_outlined, size: 24),
                  ),
                  tooltip: 'Pemberitahuan',
                  onPressed: () =>
                      _showNotificationDrawer(context, authService),
                );
              },
            ),
            IconButton(
              icon: const Icon(Icons.support_agent_rounded, size: 24),
              tooltip: 'Hubungi Pak Perpus',
              onPressed: () {
                showDialog(
                  context: context,
                  builder: (_) => const ContactAdminDialog(),
                );
              },
            ),
            IconButton(
              // Selama menyegarkan, ikonnya berganti jadi tanda putar — inilah
              // umpan balik yang paling dekat dengan jarinya. Tombolnya
              // dimatikan sekalian supaya ketukan beruntun tidak menumpuk
              // permintaan.
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.refresh_rounded, size: 22),
              tooltip: 'Segarkan',
              onPressed: _isRefreshing ? null : () => _refreshAll(bookService),
            ),
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'display') {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (context) => const SettingsScreen()),
                  );
                } else if (value == 'about') {
                  _showAboutDialog(context);
                } else if (value == 'contact') {
                  showDialog(
                    context: context,
                    builder: (_) => const ContactAdminDialog(),
                  );
                } else if (value == 'logout') {
                  _showLogoutDialog(context, authService);
                }
              },
              itemBuilder: (BuildContext context) => [
                // Pintasan ke layar yang sama dengan menu "Pengaturan Tampilan"
                // di laci: mode terang/gelap dan bahasa antarmuka. Ikon sengaja
                // tanpa warna tetap supaya ikut tema aplikasi — di mode gelap
                // warna hitam transparan yang dulu dipakai jadi tak terbaca.
                const PopupMenuItem<String>(
                  value: 'display',
                  child: Row(
                    children: [
                      Icon(Icons.palette_outlined),
                      SizedBox(width: 8),
                      Text('Pengaturan Tampilan'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'about',
                  child: Row(
                    children: [
                      Icon(Icons.info_outline),
                      SizedBox(width: 8),
                      Text('Tentang Perpus'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'contact',
                  child: Row(
                    children: [
                      Icon(Icons.contact_support_outlined),
                      SizedBox(width: 8),
                      Text('Hubungi Pak Perpus'),
                    ],
                  ),
                ),
                const PopupMenuItem<String>(
                  value: 'logout',
                  child: Row(
                    children: [
                      Icon(Icons.logout, color: Colors.red),
                      SizedBox(width: 8),
                      Text('Keluar', style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        drawer: _buildDrawer(context),
        body: IndexedStack(
          index: _selectedMenuIndex == 0 ? 0 : 1,
          children: [
            FeedScreen(
              key: _feedScreenKey,
              currentUserName:
                  _getCleanNameWithoutDegree(authService.currentNama),
              currentUserId: authService.currentNpm ?? 'guest',
              currentUserRole:
                  (authService.currentNpm ?? '').toLowerCase() == 'admin'
                      ? 'Admin Perpus'
                      : (authService.currentRole ?? 'Mahasiswa'),
              currentUserProdi: authService.currentProdi ?? 'Umum',
              currentUserAksesPosting: authService.currentAksesPosting ?? '',
              currentUserIsAlumni: authService.currentIsAlumni,
            ),
            _buildBodyWithSettings(context, bookService, authService,
                announcementService, uiSettings),
          ],
        ),
      ),
    );
  }

  String _extractCoreName(String? fullName) {
    if (fullName == null || fullName.trim().isEmpty) return 'Civitas';
    String name = fullName.split(',').first.trim();
    final titlePattern = RegExp(
        r'^(dr\.|drs\.|dra\.|prof\.|ir\.|h\.|hj\.|kh\.|ust\.|r\.)\s*',
        caseSensitive: false);
    while (titlePattern.hasMatch(name)) {
      name = name.replaceFirst(titlePattern, '').trim();
    }
    return name.isNotEmpty ? name : fullName.split(',').first.trim();
  }

  String _getFirstName(String? fullName) {
    final core = _extractCoreName(fullName);
    return core.split(' ').first.trim();
  }

  String _getCleanNameWithoutDegree(String? fullName) {
    return _extractCoreName(fullName);
  }

  Widget _buildBodyWithSettings(
    BuildContext context,
    BookService bookService,
    AuthService authService,
    AnnouncementService announcementService,
    AppSettings uiSettings,
  ) {
    Widget content = bookService.isLoading
        ? const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                CircularProgressIndicator(color: Colors.white),
                SizedBox(height: 12),
                Text('Memuat koleksi buku...',
                    style: TextStyle(
                        color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildCompactGreeting(authService),
                const SizedBox(height: 8),
                if (uiSettings.showAnnouncements &&
                    announcementService.announcements.isNotEmpty) ...[
                  _buildDynamicAnnouncement(announcementService),
                  const SizedBox(height: 8),
                ],
                if (uiSettings.showSearchBar) ...[
                  _buildModernSearchBar(uiSettings),
                  const SizedBox(height: 8),
                ],
                AnimatedCrossFade(
                  firstChild: const SizedBox.shrink(),
                  secondChild: Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _buildFilterSection(bookService),
                  ),
                  crossFadeState: _showFilterPanel
                      ? CrossFadeState.showSecond
                      : CrossFadeState.showFirst,
                  duration: const Duration(milliseconds: 250),
                ),
                Expanded(
                  child: ShaderMask(
                    shaderCallback: (Rect bounds) {
                      return const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Colors.black,
                          Colors.black,
                        ],
                        stops: [0.0, 0.045, 1.0],
                      ).createShader(bounds);
                    },
                    blendMode: BlendMode.dstIn,
                    child: _buildBookListArea(context, bookService, uiSettings),
                  ),
                ),
              ],
            ),
          );

    if (uiSettings.showSlideshow) {
      return BackgroundSlideshow(
        imagePaths: const [
          'assets/images/halaman utama/a1.jpg',
          'assets/images/halaman utama/a2.jpg',
          'assets/images/halaman utama/a3.jpg',
        ],
        interval: const Duration(seconds: 5),
        child: content,
      );
    } else {
      return Container(
        decoration: BoxDecoration(
          gradient: uiSettings.useGradient
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(uiSettings.primaryColorValue).withValues(alpha: 0.85),
                    Colors.black.withValues(alpha: 0.9),
                  ],
                )
              : null,
          color: uiSettings.useGradient
              ? null
              : Color(uiSettings.primaryColorValue),
        ),
        child: content,
      );
    }
  }

  Widget _buildCompactGreeting(AuthService authService) {
    return Row(
      children: [
        Text(
          'Halo, ${_getFirstName(authService.currentNama)}!',
          style: const TextStyle(
            fontSize: 19,
            color: Colors.white,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.3,
            shadows: [
              Shadow(
                  color: Colors.black54, blurRadius: 6, offset: Offset(0, 1.5))
            ],
          ),
        ),
        const SizedBox(width: 6),
        const Text('👋', style: TextStyle(fontSize: 16)),
      ],
    );
  }

  Widget _buildDynamicAnnouncement(AnnouncementService announcementService) {
    final latest = announcementService.announcements.first;
    final String label =
        (latest.priority.isNotEmpty ? latest.priority : 'INFO').toUpperCase();
    final String title = latest.title.trim();
    final String content = latest.content.trim();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showAnnouncementDetailDialog(context, latest),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.94),
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                decoration: BoxDecoration(
                  color: label.contains('TINGGI') || label.contains('PENTING')
                      ? Colors.red.shade600
                      : const Color(0xFF0D47A1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  label.contains('TINGGI') ? 'PENTING' : label,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.bold),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title.isNotEmpty ? '$title: $content' : content,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 11,
                      color: Colors.black87,
                      fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded,
                  size: 16, color: Colors.grey.shade500),
            ],
          ),
        ),
      ),
    );
  }

  void _showAnnouncementDetailDialog(BuildContext context, dynamic item) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            const Icon(Icons.campaign_rounded, color: Color(0xFF0D47A1)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                item.title.isNotEmpty ? item.title : 'Pengumuman Perpustakaan',
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                item.content,
                style: const TextStyle(
                    fontSize: 13, height: 1.5, color: Colors.black87),
              ),
              const SizedBox(height: 12),
              if (item.date != null && item.date.isNotEmpty)
                Text(
                  'Tanggal: ${item.date}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0D47A1),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }

  Widget _buildModernSearchBar(AppSettings uiSettings) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(22),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              textAlignVertical: TextAlignVertical.center,
              decoration: InputDecoration(
                hintText: 'Cari judul, penulis, kategori...',
                hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
                prefixIcon: Icon(Icons.search_rounded,
                    size: 20, color: Color(uiSettings.primaryColorValue)),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear,
                            size: 16, color: Colors.grey),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {});
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                border: InputBorder.none,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Material(
          color: _showFilterPanel
              ? const Color(0xFF0D47A1)
              : Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(22),
          elevation: 2,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () {
              setState(() => _showFilterPanel = !_showFilterPanel);
            },
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color:
                    _showFilterPanel ? Colors.white : const Color(0xFF0D47A1),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterSection(BookService bookService) {
    final categories = [
      'Semua',
      ...bookService.books
          .map((b) => b.category.trim())
          .where((c) => c.isNotEmpty)
          .toSet()
    ];
    final sortOptions = [
      'Judul (A-Z)',
      'Judul (Z-A)',
      'Penulis',
      'Ketersediaan'
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: CustomDropdown(
              label: 'Kategori',
              value: _selectedCategory,
              items: categories,
              icon: Icons.category_rounded,
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() => _selectedCategory = newValue);
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: CustomDropdown(
              label: 'Urutan',
              value: _selectedSort,
              items: sortOptions,
              icon: Icons.sort_by_alpha_rounded,
              onChanged: (String? newValue) {
                if (newValue != null) {
                  setState(() => _selectedSort = newValue);
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBookListArea(
    BuildContext context,
    BookService bookService,
    AppSettings uiSettings,
  ) {
    final filteredBooks = _getFilteredBooks(bookService);

    if (filteredBooks.isEmpty) {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(18),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.08),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off_rounded,
                  color: Color(0xFF0D47A1), size: 38),
              const SizedBox(height: 8),
              const Text(
                'Buku Tidak Ditemukan',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 4),
              Text(
                bookService.books.isEmpty
                    ? 'Koleksi buku belum termuat dari server.'
                    : 'Tidak ada buku yang cocok dengan filter atau kata kunci saat ini.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11.5, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () {
                  setState(() {
                    _searchController.clear();
                    _selectedCategory = 'Semua';
                  });
                  bookService.fetchBooks();
                },
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('Muat Ulang Koleksi',
                    style:
                        TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (uiSettings.viewMode == 'grid') {
      return GridView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 10, 0, 20),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: uiSettings.gridColumns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 0.72,
        ),
        itemCount: filteredBooks.length,
        itemBuilder: (context, index) {
          return _buildBookCard(context, filteredBooks[index]);
        },
      );
    } else {
      return ListView.builder(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(0, 8, 0, 20),
        itemCount: filteredBooks.length,
        itemBuilder: (context, index) {
          return _buildBookListTile(context, filteredBooks[index]);
        },
      );
    }
  }

  List _getFilteredBooks(BookService bookService) {
    final query = _searchController.text.trim().toLowerCase();
    final cleanCategory = _selectedCategory.trim().toLowerCase();

    List books = bookService.books.where((book) {
      final title = book.title.toLowerCase();
      final author = book.author.toLowerCase();
      final category = book.category.trim().toLowerCase();

      final matchesQuery = query.isEmpty ||
          title.contains(query) ||
          author.contains(query) ||
          category.contains(query);

      final matchesCategory = cleanCategory == 'semua' ||
          category == cleanCategory ||
          category.contains(cleanCategory) ||
          cleanCategory.contains(category);

      return matchesQuery && matchesCategory;
    }).toList();

    switch (_selectedSort) {
      case 'Judul (A-Z)':
        books.sort((a, b) => a.title.compareTo(b.title));
        break;
      case 'Judul (Z-A)':
        books.sort((a, b) => b.title.compareTo(a.title));
        break;
      case 'Penulis':
        books.sort((a, b) => a.author.compareTo(b.author));
        break;
      case 'Ketersediaan':
        books.sort((a, b) => b.availableCopies.compareTo(a.availableCopies));
        break;
    }

    return books;
  }

  Widget _buildBookCard(BuildContext context, dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => BookDetailScreen(book: book),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 3,
                child: Hero(
                  tag: 'book-${book.id}',
                  child: Container(
                    width: double.infinity,
                    color: Colors.blue.shade50,
                    child: directCover.isNotEmpty
                        ? NetImage(
                            imageUrl: directCover,
                            width: double.infinity,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => const Center(
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Color(0xFF0D47A1)),
                              ),
                            ),
                            errorWidget: (_, __, ___) => Center(
                              child: Icon(Icons.broken_image_rounded,
                                  size: 32, color: Colors.blue.shade200),
                            ),
                          )
                        : Center(
                            child: Icon(Icons.book_outlined,
                                size: 36, color: Colors.blue.shade200),
                          ),
                  ),
                ),
              ),
              Expanded(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            book.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: Color(0xFF1A237E),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            book.author,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 9, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: book.availableCopies > 0
                                  ? Colors.green.shade50
                                  : Colors.red.shade50,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              book.availableCopies > 0 ? 'Tersedia' : 'Habis',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.bold,
                                color: book.availableCopies > 0
                                    ? Colors.green.shade700
                                    : Colors.red.shade700,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.arrow_forward_ios,
                            size: 9,
                            color: Colors.grey.shade400,
                          ),
                        ],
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

  Widget _buildBookListTile(BuildContext context, dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: Container(
          width: 48,
          height: 65,
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: directCover.isNotEmpty
                // NetImage, bukan Image.network: di PWA yang terakhir itu
                // bergantung pada elemen <img> milik mesin Flutter yang
                // dikosongkan begitu handle gambarnya dilepas, sehingga sampul
                // buku bisa tercetak hitam atau hilang saat beranda dibuka
                // ulang. Uraiannya di kepala lib/widgets/net_image.dart.
                ? NetImage(
                    imageUrl: directCover,
                    fit: BoxFit.cover,
                    // Sampulnya digambar 48x65; dekode seukuran itu saja sudah
                    // cukup. Tanpa batas ini, tiap sampul naik ke GPU seukuran
                    // berkas aslinya.
                    memCacheWidth: 144,
                    memCacheHeight: 195,
                    errorWidget: (_, __, ___) => const Icon(
                        Icons.broken_image_rounded,
                        color: Colors.grey),
                  )
                : const Icon(Icons.book, color: Colors.grey),
          ),
        ),
        title: Text(book.title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
        subtitle: Text('${book.author} • ${book.category}',
            style: const TextStyle(fontSize: 11)),
        trailing: Icon(Icons.chevron_right, color: Colors.grey.shade400),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => BookDetailScreen(book: book),
            ),
          );
        },
      ),
    );
  }

  Future<void> _pickDrawerPhoto(
      BuildContext context, AuthService authService) async {
    final picker = ImagePicker();
    // Kompresi native: ukuran maksimal 512x512 dan kualitas 70% (~50-80 KB)
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 70,
    );
    if (picked == null) return;

    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: Colors.white),
            ),
            SizedBox(width: 12),
            Text('Mengompresi & mengunggah foto profil...'),
          ],
        ),
        duration: Duration(seconds: 4),
      ),
    );

    // Byte, bukan `File` — `dart:io` tidak berfungsi di web.
    final success = await authService.uploadProfilePhoto(
      await picked.readAsBytes(),
      fileName: picked.name,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    if (success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Foto profil berhasil diperbarui!'),
          backgroundColor: Colors.green,
          duration: Duration(seconds: 2),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(authService.errorMessage ?? 'Gagal mengunggah foto'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Widget _buildDrawer(BuildContext context) {
    return SafeArea(top: false, bottom: true, child: _buildRawDrawer(context));
  }

  Widget _buildRawDrawer(BuildContext context) {
    final authService = Provider.of<AuthService>(context);
    final String currentNama =
        _getCleanNameWithoutDegree(authService.currentNama);
    final String currentNpm = authService.currentNpm ?? '-';
    final bookService = Provider.of<BookService>(context, listen: false);

    return Drawer(
      // 320, lebih lebar dari bawaan 304: ikon 48 px butuh ruang, dan label
      // terpanjang ("Katalog Koleksi Buku") tidak boleh terpotong.
      width: 320,
      // Panel kaca ala macOS, bukan lembar penuh yang menempel tepi layar:
      // sudut membulat di tepi kanan, latar memantulkan halaman di belakangnya,
      // dan bayangan lembut — `shape` sekaligus yang memotong isinya, jadi
      // header fotonya ikut melengkung tanpa perlu ClipRRect tambahan.
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(26)),
      ),
      elevation: 18,
      backgroundColor: Colors.transparent,
      child: BackdropFilter(
        // Inilah yang membuat panelnya terbaca sebagai kaca, bukan sekadar
        // panel putih: halaman linimasa di belakangnya kabur. Sigmanya lebih
        // kecil daripada dock karena panel ini dibuka sesekali, bukan menemani
        // gulir — dan di web CanvasKit blur itu bagian yang mahal.
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            // Putihnya sengaja tidak pekat-pekat amat: cukup untuk menahan
            // kontras teks, tapi masih menyisakan kaburnya halaman di
            // belakang. Di mode gelap gradiennya dibalik jadi slate tua —
            // panel putih menyala di tengah tema gelap terbaca sebagai lubang
            // bercahaya, bukan sebagai kaca.
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: _isDark
                  ? [
                      _drawerPanelTop,
                      const Color(0xE6151F2E),
                      const Color(0xDB0F172A),
                    ]
                  : [
                      _drawerPanelTop,
                      const Color(0xE6F0F4F9),
                      const Color(0xDBE8EEF5),
                    ],
            ),
            border: Border(
              right: BorderSide(
                // Garis tepi kaca: putih tipis di mode terang, putih lebih
                // tipis lagi di mode gelap — di sana ia jadi pantulan tepi.
                color:
                    _isDark ? const Color(0x1AFFFFFF) : const Color(0x33FFFFFF),
                width: 1,
              ),
            ),
          ),
          child: Column(
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/halaman utama/a1.jpg',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const SizedBox(),
                    ),
                  ),
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xF5063814),
                            Color(0xEB0D5322),
                            Color(0xF2083B87),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // Foto header dilarutkan ke warna panel di bawahnya. Tanpa
                  // ini batas foto dan panel terbaca sebagai garis datar yang
                  // memotong laci jadi dua bagian — bagian paling kasar dari
                  // seluruh panel. Sengaja ditaruh SEBELUM isi header, supaya
                  // yang tersapu cuma fotonya, bukan nama dan User ID.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 46,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            _drawerPanelTop.withValues(alpha: 0),
                            _drawerPanelTop,
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                        20, MediaQuery.of(context).padding.top + 16, 20, 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.9),
                                    width: 2.2),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.35),
                                    blurRadius: 10,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: GestureDetector(
                                onTap: () =>
                                    _pickDrawerPhoto(context, authService),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      radius: 28,
                                      backgroundColor: Colors.white,
                                      child: ClipOval(
                                        child: (authService.currentPhotoUrl !=
                                                    null &&
                                                authService.currentPhotoUrl!
                                                    .isNotEmpty)
                                            // NetImage, bukan Image.network —
                                            // alasannya sama dengan sampul buku
                                            // di atas: di PWA foto profil ini
                                            // bisa kosong tiap beranda dibuka
                                            // ulang.
                                            ? NetImage(
                                                imageUrl: authService
                                                    .currentPhotoUrl!,
                                                height: 56,
                                                width: 56,
                                                fit: BoxFit.cover,
                                                memCacheWidth: 168,
                                                memCacheHeight: 168,
                                                errorWidget: (_, __, ___) =>
                                                    Image.asset(
                                                  'assets/images/depan.png',
                                                  height: 40,
                                                  width: 40,
                                                  fit: BoxFit.contain,
                                                  cacheWidth: 120,
                                                  cacheHeight: 120,
                                                ),
                                              )
                                            : Image.asset(
                                                'assets/images/depan.png',
                                                height: 40,
                                                width: 40,
                                                fit: BoxFit.contain,
                                                cacheWidth: 120,
                                                cacheHeight: 120,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(
                                                  Icons.school_rounded,
                                                  size: 32,
                                                  color: Color(0xFF0D5322),
                                                ),
                                              ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: -2,
                                      right: -2,
                                      child: Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF0D47A1),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.camera_alt_rounded,
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 11, vertical: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0F172A)
                                    .withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.35),
                                    width: 1),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.15),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.verified_rounded,
                                      color: Color(0xFF29B6F6), size: 14),
                                  SizedBox(width: 5),
                                  Text(
                                    'SIVITAS AKADEMIKA',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.6,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          currentNama,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 21,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                            shadows: [
                              Shadow(
                                  color: Colors.black54,
                                  blurRadius: 6,
                                  offset: Offset(0, 2)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 9, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.32),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: Text(
                            'User ID: $currentNpm',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.95),
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 60),
                  physics: const BouncingScrollPhysics(),
                  children: [
                    _buildSectionHeader('Utama & Komunitas'),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/beranda_linimasa.png',
                      label: 'Beranda Linimasa',
                      isCurrent: _selectedMenuIndex == 0,
                      isHighlight: _selectedMenuIndex == 0,
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _selectedMenuIndex = 0);
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/dosen_stielm.png',
                      label: 'Dosen LAIFA',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const DosenScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/absensi_mandiri_perpus.png',
                      label: 'Absen Mandiri Perpus',
                      isHighlight: true,
                      iconColor: const Color(0xFF047857),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const ScanAttendanceScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/kemahasiswaan.png',
                      label: 'Kemahasiswaan',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const KemahasiswaanScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/ppkpt_hotline.png',
                      label: 'PPKPT Hotline',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const PpkptHotlineScreen()));
                      },
                    ),
                    _buildMetaDivider(),

                    _buildSectionHeader('Layanan Perpustakaan'),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/buku_kita.png',
                      label: 'Buku Kita',
                      isCurrent: _selectedMenuIndex == 1,
                      isHighlight: _selectedMenuIndex == 1,
                      onTap: () {
                        Navigator.pop(context);
                        setState(() {
                          _selectedMenuIndex = 1;
                          _selectedCategory = 'Semua';
                          _searchController.clear();
                        });
                        bookService.fetchBooks();
                      },
                    ),
                    // Menu "Katalog Koleksi Buku" dihapus atas permintaan
                    // pengelola — katalognya tidak dipakai lagi dari laci.
                    //
                    // Yang dihapus HANYA jalan masuk ini dan layarnya.
                    // Katalog yang sama TETAP tampil di tab Perpustakaan
                    // beranda beserta pencarian dan penyaringnya, dan menu
                    // "Data Buku & Lokasi Rak" di bawah ini sama sekali tidak
                    // tersentuh (ia membaca tabel `physical_books` di Supabase,
                    // bukan katalog GAS).
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/data_buku_&_lokasi_rak.png',
                      label: 'Data Buku & Lokasi Rak',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const BookLocationScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/layanan_jurnal_stielm.png',
                      label: 'Layanan Jurnal LAIFA',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const JournalScreen()));
                      },
                    ),

                    _buildMetaDivider(),

                    _buildSectionHeader('Aktivitas Anda'),
                    // Poin softskill adalah kewajiban mahasiswa. Dosen,
                    // admin, dan karyawan tidak melihat menu ini — mereka
                    // memverifikasi lewat Kemahasiswaan.
                    if (bolehMengisiSoftskill(
                      role: authService.currentRole,
                      prodi: authService.currentProdi,
                      alumni: authService.currentIsAlumni,
                    ))
                      _buildModernDrawerItem(
                        icon: Icons.workspace_premium_rounded,
                        label: 'Poin Softskill',
                        iconColor: const Color(0xFFB45309),
                        isHighlight: true,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const SoftskillScreen(),
                            ),
                          );
                        },
                      ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/peminjaman_saya.png',
                      label: 'Peminjaman Saya',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const BorrowingScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/riwayat_peminjaman.png',
                      label: 'Riwayat Peminjaman',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const HistoryScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/statistik_literasi.png',
                      label: 'Statistik Literasi',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const ReadingStatsScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/catatan_saya.png',
                      label: 'Catatan Saya',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const MyNotesScreen()));
                      },
                    ),

                    _buildMetaDivider(),

                    _buildSectionHeader('Bantuan & Informasi'),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/hubungi_pak_perpus.png',
                      label: 'Hubungi Pak Perpus',
                      iconColor: const Color(0xFF0D47A1),
                      onTap: () {
                        Navigator.pop(context);
                        showDialog(
                          context: context,
                          builder: (_) => const ContactAdminDialog(),
                        );
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/warta_&_notifikasi.png',
                      label: 'Warta & Notifikasi',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const NotificationsScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/pengaturan_tampilan.png',
                      label: 'Pengaturan Tampilan',
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const SettingsScreen()));
                      },
                    ),
                    _buildModernDrawerItem(
                      imagePath:
                          'assets/images/widget_ikon/tentang_&_hak_cipta.png',
                      label: 'Tentang & Hak Cipta',
                      onTap: () {
                        Navigator.pop(context);
                        _showAboutDialog(context);
                      },
                    ),

                    _buildMetaDivider(),

                    _buildSectionHeader('Login & Keamanan'),
                    _buildModernDrawerItem(
                      imagePath: 'assets/images/widget_ikon/keluar.png',
                      label: 'Keluar Akun',
                      isDestructive: true,
                      onTap: () {
                        Navigator.pop(context);
                        _showLogoutDialog(context, authService);
                      },
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Benar bila mode gelap sedang berlaku.
  ///
  /// Laci ini panel kaca yang warnanya literal, jadi ia tidak bisa menumpang
  /// `Theme.of` sepenuhnya — tapi juga tidak boleh dipatok terang: panel putih
  /// menyala di tengah tema gelap terbaca sebagai lubang bercahaya, persis yang
  /// dihindari di layar linimasa.
  bool get _isDark => Theme.of(context).brightness == Brightness.dark;

  /// Warna teks utama baris laci. Kontras di mode terang 17:1, di mode gelap
  /// 13:1 (diukur terhadap panelnya, bukan terhadap kanvas di belakangnya).
  Color get _drawerText =>
      _isDark ? const Color(0xFFF1F5F9) : const Color(0xFF0F172A);

  /// Judul kelompok dan keterangan. Di mode gelap 5,7:1 — karena itu abu ini
  /// tidak boleh digelapkan lagi.
  Color get _drawerTextMuted =>
      _isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

  /// Garis rambut pemisah kelompok.
  Color get _drawerDivider =>
      _isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1);

  /// Panah di ujung kanan baris.
  Color get _drawerChevron =>
      _isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8);

  /// Warna baris yang ditandai, mis. "Beranda Linimasa" dan "Absen Mandiri
  /// Perpus". Hijau tua aslinya tenggelam di panel gelap.
  Color get _drawerHighlight =>
      _isDark ? const Color(0xFF4ADE80) : const Color(0xFF0D5322);

  /// Warna baris merusak, mis. "Keluar Akun".
  Color get _drawerDanger =>
      _isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  /// Warna ripel dan sorotan kursor.
  Color get _drawerSplash => _isDark ? Colors.white : const Color(0xFF0D47A1);

  /// Warna puncak panel laci. Dipakai dua tempat yang harus sama persis:
  /// gradien panelnya sendiri, dan luruhan di dasar foto header.
  Color get _drawerPanelTop =>
      _isDark ? const Color(0xF01E293B) : const Color(0xF0F9FBFE);

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 20, 26, 8),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          // Lebih tua dari sebelumnya (0xFF64748B): abu seterang itu hanya
          // mencapai ~3,3:1 di atas panel kaca. Warnanya ikut mode karena
          // panelnya sendiri berubah terang/gelap.
          color: _drawerTextMuted,
          letterSpacing: 0.9,
        ),
      ),
    );
  }

  /// Pembatas antar kelompok menu.
  ///
  /// Dulu pita abu setinggi 7 px selebar panel. Di panel kaca pita seberat itu
  /// terbaca sebagai garis tebal, bukan pemisah; sekarang garis rambut dengan
  /// jarak lega — pola pemisah yang sama dengan daftar di macOS.
  Widget _buildMetaDivider() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 12, 26, 12),
      child: Container(
        height: 1,
        color: _drawerDivider.withValues(alpha: 0.75),
      ),
    );
  }

  /// Satu baris menu di laci.
  ///
  /// Bentuknya mengikuti baris di macOS: ikon squircle besar, sorotan kursor
  /// kotak membulat yang ditarik masuk dari tepi — bukan ripel persegi selebar
  /// laci seperti bawaan Material — dan satu panah kecil di ujung kanan.
  Widget _buildModernDrawerItem({
    IconData? icon,
    String? imagePath,
    required String label,
    required VoidCallback onTap,
    Color? iconColor,
    bool isHighlight = false,
    bool isDestructive = false,
    bool isCurrent = false,
  }) {
    final bool emphasized = isCurrent || isHighlight;

    final effectiveColor = isDestructive
        ? _drawerDanger
        : (iconColor ?? (emphasized ? _drawerHighlight : _drawerText));

    // Sisi ikon. Ikon laci adalah squircle yang sama dengan ikon di dock, dan
    // 56 px inilah ukuran yang membuat deretannya terbaca sebagai kumpulan
    // aplikasi — bukan daftar teks berikon kecil. Tetap di bawah 1/3 lebar
    // tepi-terkeci ponsel supaya namanya tidak terdesak.
    //
    // Naik dari 48 ke 56 bersamaan dengan menyusutnya padding tegak barisnya:
    // ikonnya membesar, tetapi jarak dari satu ikon ke ikon berikutnya tetap
    // seperti semula — deretannya jadi lebih padat tanpa jadi lebih panjang.
    const double side = 56;

    return Padding(
      // Sorotan ditarik masuk dari tepi laci; inilah yang membuat barisnya
      // terbaca sebagai pilihan, bukan tombol selebar panel.
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
      child: Material(
        // Halaman yang sedang dibuka diberi "well" tipis ala sidebar macOS —
        // penanda posisi, bukan cuma warna hurufnya. Latarnya WAJIB lewat
        // Material, bukan Container: ripel InkWell digambar di kanvas Material
        // terdekat, jadi latar berupa Container justru menutupi ripelnya.
        color: isCurrent
            ? _drawerSplash.withValues(alpha: 0.10)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          splashColor: _drawerSplash.withValues(alpha: 0.07),
          highlightColor: Colors.transparent,
          hoverColor: _drawerSplash.withValues(alpha: 0.05),
          child: Padding(
            // Tegaknya 8, bukan 12: itulah yang merapatkan deretan ikon ke
            // jarak semula setelah ikonnya sendiri naik ke 56 px.
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                SizedBox(
                  width: side,
                  height: side,
                  child: Center(
                    child: imagePath != null && imagePath.isNotEmpty
                        ? Image.asset(
                            imagePath,
                            width: side,
                            height: side,
                            fit: BoxFit.contain,
                            filterQuality: FilterQuality.high,
                            errorBuilder: (_, __, ___) => Icon(
                              icon ?? Icons.image_not_supported_rounded,
                              size: side - 4,
                              color: effectiveColor,
                            ),
                          )
                        : Icon(
                            icon ?? Icons.circle,
                            size: side - 4,
                            color: effectiveColor,
                          ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight:
                          emphasized ? FontWeight.w700 : FontWeight.w600,
                      color: effectiveColor,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: isDestructive
                      ? _drawerDanger.withValues(alpha: 0.5)
                      : _drawerChevron,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 440),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Header Biru Elegan
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF003882), Color(0xFF005AC2)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      Image.asset(
                        'assets/images/Ikon APK/latifah36.png',
                        width: 52,
                        height: 52,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.high,
                        errorBuilder: (_, __, ___) => const Icon(
                          Icons.school_rounded,
                          color: Colors.white,
                          size: 44,
                        ),
                      ),
                      Container(
                        width: 1.5,
                        height: 48,
                        margin: const EdgeInsets.symmetric(horizontal: 14),
                        color: Colors.white.withValues(alpha: 0.35),
                      ),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pusat Sumber Belajar &',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.2,
                              ),
                            ),
                            Text(
                              'Referensi Ilmiah',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.3,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'LAIFA',
                              style: TextStyle(
                                color: Color(0xFFBFDBFE),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // 2. Konten Kartu (Listing Vertikal Rapi ke Bawah)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Kartu 1: Tentang Aplikasi
                      _buildWhiteSectionCard(
                        icon: Icons.menu_book_rounded,
                        title: 'Tentang Aplikasi',
                        content: const Text(
                          'Sistem perpustakaan digital ini dirancang untuk mempermudah seluruh sivitas akademika LAIFA dalam menelusuri katalog buku, mengakses buku digital (e-book), mengelola peminjaman koleksi, serta memantau statistik literasi secara mandiri.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.5,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Kartu 2: Jam Operasional Layanan (Vertikal Full Width)
                      _buildWhiteSectionCard(
                        icon: Icons.access_time_rounded,
                        title: 'Jam Operasional Layanan',
                        content: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildScheduleRow(
                              icon: Icons.calendar_month_rounded,
                              label: 'Senin – Jumat',
                              time: '08:00 – 16:00 WIB',
                            ),
                            const SizedBox(height: 8),
                            _buildScheduleRow(
                              icon: Icons.calendar_today_rounded,
                              label: 'Sabtu',
                              time: '08:30 – 12:00 WIB',
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Kartu 3: Lokasi Gedung Perpustakaan (Vertikal Full Width)
                      _buildWhiteSectionCard(
                        icon: Icons.location_on_rounded,
                        title: 'Lokasi Gedung Perpustakaan',
                        content: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.pin_drop_rounded,
                                size: 16, color: Color(0xFF0284C7)),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Kampus LAIFA, Komplek Pondok Pesantren Suryalaya, Pagerageung, Kab. Tasikmalaya, Jawa Barat',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.45,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Kartu 4: Versi Aplikasi & Hak Cipta
                      _buildWhiteSectionCard(
                        icon: Icons.verified_outlined,
                        title: 'Versi Aplikasi & Hak Cipta',
                        content: FutureBuilder<PackageInfo>(
                          future: PackageInfo.fromPlatform(),
                          builder: (context, snapshot) {
                            final versionText = snapshot.hasData
                                ? 'v${snapshot.data!.version}'
                                : '...';
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Perpustakaan LAIFA $versionText',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0284C7),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                const Text(
                                  'Hak Cipta © 2026 UPT Perpustakaan LAIFA',
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: Color(0xFF64748B),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Kartu 5: Disetujui oleh Pimpinan STIE LM (Listing Vertikal 1 Nama per Baris)
                      _buildWhiteSectionCard(
                        icon: Icons.groups_rounded,
                        title: 'Disetujui oleh Pimpinan STIE LM',
                        content: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildLeaderRow(
                                'Dr. R. Hozin Abdul Fatah, S.E., M.P.'),
                            const SizedBox(height: 8),
                            _buildLeaderRow(
                                'Dr. Adi Robith Setiana, S.E., M.M.'),
                            const SizedBox(height: 8),
                            _buildLeaderRow(
                                'Ahmad Hidayat Nurul Akbar, SP., M.Agr'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Kartu 6: Created by & Perpustakaan STIE LM
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFE2E8F0).withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                              color: const Color(0xFFCBD5E1), width: 0.8),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: const BoxDecoration(
                                color: Color(0xFF0284C7),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.person,
                                  color: Colors.white, size: 18),
                            ),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Created by',
                                    style: TextStyle(
                                        fontSize: 9.5,
                                        color: Color(0xFF64748B)),
                                  ),
                                  Text(
                                    'Renaldi Mahmud',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              height: 26,
                              width: 1,
                              color: const Color(0xFF94A3B8),
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            const Icon(Icons.menu_book_rounded,
                                color: Color(0xFF0284C7), size: 22),
                            const SizedBox(width: 8),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Perpustakaan STIE LM',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    'Membaca • Belajar • Berkembang',
                                    style: TextStyle(
                                        fontSize: 9, color: Color(0xFF64748B)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      // Tombol Tutup Informasi
                      Center(
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF003882), Color(0xFF005AC2)],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF005AC2)
                                    .withValues(alpha: 0.35),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(24),
                              onTap: () => Navigator.pop(context),
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 24),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.close_rounded,
                                        color: Colors.white, size: 18),
                                    const SizedBox(width: 8),
                                    Container(
                                      height: 14,
                                      width: 1,
                                      color:
                                          Colors.white.withValues(alpha: 0.4),
                                    ),
                                    const SizedBox(width: 8),
                                    const Text(
                                      'Tutup Informasi',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildWhiteSectionCard({
    required IconData icon,
    required String title,
    required Widget content,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: const Color(0xFF0284C7), size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          content,
        ],
      ),
    );
  }

  static Widget _buildScheduleRow({
    required IconData icon,
    required String label,
    required String time,
  }) {
    return Row(
      children: [
        Icon(icon, size: 15, color: const Color(0xFF0284C7)),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1E293B),
          ),
        ),
        const Spacer(),
        Text(
          time,
          style: const TextStyle(
            fontSize: 11,
            color: Color(0xFF64748B),
          ),
        ),
      ],
    );
  }

  static Widget _buildLeaderRow(String name) {
    return Row(
      children: [
        const Icon(Icons.person, size: 16, color: Color(0xFF0284C7)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFF1E293B),
            ),
          ),
        ),
      ],
    );
  }

  void _showLogoutDialog(BuildContext context, [dynamic extra]) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Konfirmasi Keluar',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: const Text('Apakah Anda yakin ingin keluar dari akun ini?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await Provider.of<AuthService>(context, listen: false).logout();
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (context) => const LoginScreen()),
                  (route) => false,
                );
              }
            },
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
  }
}
