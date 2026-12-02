import '../widgets/secure_avatar_dialog.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import 'dart:async';
import 'dart:convert';
import '../widgets/net_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';
import 'package:visibility_detector/visibility_detector.dart';
import '../services/chat_service.dart';
import '../services/chat_live_service.dart';
import '../services/chat_group_service.dart';
import '../services/admin_moderation_service.dart';
import '../services/feed_seen_service.dart';
import '../services/storage_permission_service.dart';
import '../utils/feed_ranking.dart';
import '../utils/feed_visibility.dart';
import '../models/chat_group.dart';
import '../widgets/mention_composer.dart';
import '../widgets/dock_metrics.dart';
import '../widgets/mac_dock.dart';
import '../widgets/user_avatar.dart';
import '../widgets/group_avatar.dart';
import '../theme/feed_palette.dart';
import '../utils/chat_semester.dart';
import 'chat_room_screen.dart';
import 'create_group_sheet.dart';
import 'bumk_marketplace_screen.dart';

/// Daftar kanonik reaksi. Emoji hati di sini memakai SATU U+FE0F.
/// Jangan menambah varian kedua: bandingkan selalu lewat [canonicalReaction].
const List<String> kReactionEmojis = ['👍', '❤️', '🥰', '😆', '😮', '😢', '😡'];

/// Nama grup Forum Alumni.
///
/// Nilai ini ditulis apa adanya ke kolom teks `feed_posts."group"` dan
/// diperiksa trigger `enforce_forum_alumni_posters` di database
/// (lihat supabase/forum_alumni_and_group_chat.sql). Ejaannya harus sama
/// persis di kedua sisi — karena itu ia jadi satu konstanta, bukan literal
/// yang diulang di banyak tempat.
const String kForumAlumniGroup = 'Forum Alumni';

/// Pil kategori di dalam Forum Alumni.
///
/// Elemen pertama selalu 'Semua' dan TIDAK ikut ditawarkan saat membuat
/// postingan — sama seperti daftar kategori grup prodi di [_getSubCategories].
const List<String> kForumAlumniCategories = <String>[
  'Semua',
  'Berita LAIFA',
  'Silaturahmi',
  'Info Bisnis',
  'Lowongan Kerja',
];

/// Apakah [group] adalah Forum Alumni? Perbandingannya longgar (huruf kecil,
/// spasi tepi dibuang) supaya nilai dari server tak perlu ejaan yang rapi.
bool isForumAlumniGroup(String group) =>
    group.trim().toLowerCase() == kForumAlumniGroup.toLowerCase();

/// Daftar pil kategori untuk sebuah grup linimasa.
///
/// Elemen pertama selalu 'Semua'. Dipakai dua tempat: [_getAllowedPostCategories]
/// (kategori yang boleh dipilih saat menulis) dan pil penyaring di linimasa.
/// Ditaruh sebagai fungsi murni di luar kelas supaya bisa dikunci unit test.
List<String> subCategoriesFor(String group) {
  final g = group.trim().toLowerCase();
  // Diperiksa paling awal: nama grup alumni tidak mengandung s1/d3/kp/s2,
  // jadi sebenarnya aman di mana pun — ditaruh di atas supaya jelas bahwa
  // ia punya daftar pilnya sendiri, bukan bawaan 'Umum'.
  if (isForumAlumniGroup(g)) {
    return kForumAlumniCategories;
  }
  if (g.contains('s1') || g.contains('manajemen (s1)')) {
    return const [
      'Semua',
      'Akademik',
      'Kreatif',
      'Organisasi',
      'Event',
      'Prodi',
      'SDM',
      'Keuangan',
      'Pemasaran',
      'Senat',
      'BEM',
      'HMPS',
      'UKM'
    ];
  } else if (g.contains('d3') || g.contains('kp')) {
    return const [
      'Semua',
      'Akademik',
      'Kreatif',
      'Organisasi',
      'Event',
      'Prodi',
      'Senat',
      'BEM',
      'HMPS KP',
      'UKM'
    ];
  } else if (g.contains('s2')) {
    return const [
      'Semua',
      'Akademik',
      'Kreatif',
      'Tesis',
      'Publikasi',
      'Event',
      'Prodi'
    ];
  }
  return const ['Semua', 'Akademik', 'Organisasi', 'Event', 'Kreatif'];
}

/// Menyeragamkan nama grup menjadi satu kunci pembanding saat menyaring
/// linimasa per grup.
///
/// Forum Alumni HARUS dikenali lebih dulu, sebelum jatuh ke 'umum'. Tanpa
/// urutan itu 'Forum Alumni' dan 'Umum' menghasilkan kunci yang sama persis,
/// sehingga membuka Forum Alumni ikut menampilkan seluruh kiriman Umum — dan
/// sebaliknya. Ditaruh sebagai fungsi murni di luar kelas supaya bisa dikunci
/// unit test, sebab kesalahannya tidak terlihat sebagai galat, hanya sebagai
/// daftar kiriman yang salah.
String normalizeFeedGroup(String group) {
  final l = group.trim().toLowerCase();
  if (l.contains('alumni')) return 'alumni';
  if (l.contains('s1')) return 's1';
  if (l.contains('d3') || l.contains('kp')) return 'd3';
  if (l.contains('s2')) return 's2';
  return 'umum';
}

/// Menyeragamkan emoji reaksi yang tersimpan di server ke bentuk kanonik.
/// Data lama sempat ditulis dengan dua U+FE0F (`'❤️️'`) sehingga perbandingan
/// kesamaan dan pemetaan label/warna selalu gagal.
String canonicalReaction(String raw) {
  final base = raw.replaceAll('️', '');
  for (final emoji in kReactionEmojis) {
    if (emoji.replaceAll('️', '') == base) return emoji;
  }
  return raw;
}

String reactionLabel(String emoji) {
  switch (canonicalReaction(emoji)) {
    case '🥰':
      return 'Peduli';
    case '😆':
      return 'Haha';
    case '😮':
      return 'Wow';
    case '😢':
      return 'Sedih';
    case '😡':
      return 'Marah';
    case '👍':
    case '❤️':
    default:
      return 'Suka';
  }
}

/// Warna label reaksi. Warnanya versi terang dari palet lama: dulu dipakai di
/// atas kartu putih, sekarang di atas kartu gelap, dan merah 600 atau biru 600
/// tenggelam di latar gelap.
Color reactionColor(String emoji) {
  switch (canonicalReaction(emoji)) {
    case '❤️':
    case '🥰':
      return FeedPalette.reactionLove;
    case '😆':
    case '😮':
      return FeedPalette.reactionHaha;
    case '😢':
      return FeedPalette.reactionSad;
    case '😡':
      return FeedPalette.reactionAngry;
    default:
      return FeedPalette.reactionLike;
  }
}

class FeedScreen extends StatefulWidget {
  const FeedScreen({
    super.key,
    required this.currentUserName,
    required this.currentUserRole,
    required this.currentUserId,
    this.currentUserProdi = 'Umum',
    this.currentUserAksesPosting = '',
    this.currentUserIsAlumni = false,
    this.initialGroup,
    this.isGroupLocked,
  });

  final String currentUserName;
  final String currentUserRole;
  final String currentUserId;
  final String currentUserProdi;
  final String currentUserAksesPosting;

  /// Tanda alumni pemilik akun (kolom `members.alumni`).
  ///
  /// Hanya dipakai untuk menentukan boleh-tidaknya MENULIS di Forum Alumni.
  /// Membaca dan berkomentar di sana terbuka untuk semua.
  final bool currentUserIsAlumni;
  final String? initialGroup;
  final dynamic isGroupLocked;

  @override
  State<FeedScreen> createState() => FeedScreenState();
}

class FeedScreenState extends State<FeedScreen>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  int get currentNavIndex => _currentNavIndex;

  bool resetToBerandaTab() {
    if (_currentNavIndex != 0) {
      setState(() {
        _currentNavIndex = 0;
      });
      return true;
    }
    return false;
  }

  @override
  bool get wantKeepAlive => true;

  int _currentNavIndex = 0;
  final Set<int> _visitedTabs = {
    0
  }; // Lazy loading tab agar server tidak terbebani saat buka awal

  bool _isPublishingPost = false;
  double _uploadProgress = 0.0;

  bool _isLoadingPosts = false;
  List<Map<String, dynamic>> _cachedFeedDocs =
      []; // Cache lokal agar tidak flicker/reload saat koneksi berkedip
  final Set<String> _reactionInFlight =
      {}; // Serialisasi tulis reaksi per-postingan

  // ── Linimasa bergiliran ────────────────────────────────────────────────
  //
  // Jejak "sudah dilihat" + urutan yang dihitung darinya. Aturan urutannya
  // tinggal di lib/utils/feed_ranking.dart supaya bisa dikunci unit test;
  // di sini hanya penyambungannya.
  static const int _ukuranHalamanFeed = 50;
  static const int _batasFeedDimuat = 120;

  FeedSeenService? _seenService;

  /// Urutan id kiriman yang sedang berlaku. null = perlu dihitung ulang.
  ///
  /// Sengaja dihitung sekali per pemuatan, bukan di setiap build: kalau tidak,
  /// satu ketukan "suka" — yang memicu setState — bisa menyusun ulang daftar
  /// dan membuat pemakai kehilangan tempatnya.
  Map<String, int>? _posisiUrutan;

  /// Satu pengawas kediaman per kiriman yang sedang terlihat.
  final Map<String, PengawasDwell> _dwell = <String, PengawasDwell>{};

  /// Callback VisibilityDetector per kiriman, DIPAKAI ULANG antar-build.
  ///
  /// Bukan optimisasi: `visibility_detector` memanggil `forget(key)` setiap
  /// kali callback-nya berubah, dan hasil "tidak terlihat" yang pertama bisa
  /// diabaikan. Dengan closure baru tiap build, timer lama dapat terus berjalan
  /// dan menandai kiriman yang sudah keluar layar.
  final Map<String, void Function(VisibilityInfo)> _callbackVisibilitas =
      <String, void Function(VisibilityInfo)>{};

  /// Ada permintaan muat yang datang saat pemuatan lain berjalan.
  bool _muatLagiSetelahSelesai = false;

  /// Penanda generasi: jawaban dari permintaan lama tidak boleh menimpa yang
  /// baru (mis. saat pengguna berganti di tengah pemuatan).
  int _generasiMuat = 0;

  /// null = belum dicoba; false = kolom `pinned` belum ada di database.
  bool? _adaKolomPinned;

  // Controller terpisah agar posisi scroll Beranda dan Shared tidak berbenturan
  final ScrollController _berandaScrollController = ScrollController();
  final ScrollController _sharedScrollController = ScrollController();

  final TextEditingController _searchPostCtrl = TextEditingController();
  bool _isSearchingPost = false;
  String _searchPostQuery = '';

  // Cache Future & Stream Chat agar stabil dan tidak reconnect terus menerus
  Future<List<Map<String, dynamic>>>? _contactsFuture;

  /// Grup obrolan yang diikuti pemilik akun.
  ///
  /// Disimpan sebagai daftar, bukan Future, supaya bisa dibaca langsung di
  /// dalam pembangun daftar obrolan tanpa dibungkus FutureBuilder lagi —
  /// pembungkus itu akan menjorokkan ratusan baris yang sudah ada, dan
  /// daftar grup tidak butuh keadaan "sedang memuat" tersendiri.
  List<ChatGroup> _groups = const [];

  /// Lencana dock: JUMLAH pesan belum dibaca (1:1 + seluruh grup).
  ///
  /// Dulu stream ini mengalirkan daftar pesan dan panjangnya dipakai sebagai
  /// angka. Kini pesan grup tidak lagi punya satu penerima, sehingga jumlahnya
  /// tidak bisa dihitung dari daftar itu — ChatListLive yang menghitungnya,
  /// termasuk `last_read_at` tiap grup.
  Stream<int>? _navChatStream;

  Stream<List<Map<String, dynamic>>>? _tabChatStream;

  // Pencarian nama kontak di tab Chat
  final TextEditingController _chatSearchCtrl = TextEditingController();
  String _chatSearchQuery = '';

  /// Tab yang sedang dibuka di daftar obrolan, disimpan sebagai KUNCI tab —
  /// bukan nomor urutnya.
  ///
  /// Nomor urut bergeser begitu ada tab baru muncul (mis. angkatan baru
  /// terdaftar), dan pilihan pemakainya akan ikut bergeser tanpa ia minta.
  /// Kuncinya tidak.
  String? _kunciTabObrolan;

  /// Penggulir baris pil tab, supaya pil yang sedang aktif bisa digeser masuk
  /// ke layar walau barisnya lebih lebar dari layar HP.
  final ScrollController _tabPilCtrl = ScrollController();

  /// Kunci per pil tab, dipakai menggulir pil yang baru dipilih ke tengah.
  final Map<String, GlobalKey> _kunciPilTab = <String, GlobalKey>{};

  // HANYA TAMBAH DI BELAKANG. _buildGrupTabView memakai indeks
  // (_mainGroups[0] ... _mainGroups[4]) untuk memasangkan tiap grup dengan
  // ikon dan warnanya, jadi mengurutkan ulang daftar ini akan menukar label
  // seluruh kartu grup.
  final List<String> _mainGroups = const [
    'Umum',
    'Manajemen (S1)',
    'KP (D3)',
    'Manajemen (S2)',
    kForumAlumniGroup,
  ];
  String _selectedGroup = 'Umum';
  String _selectedCategory = 'Semua';

  final GlobalKey<BumkMarketplaceScreenState> _bumkKey =
      GlobalKey<BumkMarketplaceScreenState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.initialGroup != null && widget.initialGroup!.isNotEmpty) {
      _selectedGroup = widget.initialGroup!;
    }
    // Jejak "sudah dilihat" dimuat LEBIH DULU, baru kiriman: kalau tidak,
    // pemuatan pertama memakai jejak kosong dan fiturnya diam-diam tidak
    // bekerja sampai pemakai menekan Segarkan.
    unawaited(_siapkanJejakDilihat());
    _initChatResources();
    _refreshAllAvatars();
  }

  @override
  void didUpdateWidget(covariant FeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentUserId.trim() != widget.currentUserId.trim()) {
      unawaited(_gantiPenggunaJejak());
      _gantiPenggunaChat();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      // Saat aplikasi ditinggalkan, hitungan kediaman dibatalkan (kirimannya
      // tidak sedang terlihat) dan jejak yang tertunda ditulis sekarang —
      // penundaan 2 detik tidak boleh menghilangkan tanda terakhir.
      _batalkanSemuaDwell();
      unawaited(_seenService?.flush() ?? Future<void>.value());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _batalkanSemuaDwell();
    unawaited(_seenService?.flush() ?? Future<void>.value());
    _berandaScrollController.dispose();
    _sharedScrollController.dispose();
    _searchPostCtrl.dispose();
    _chatSearchCtrl.dispose();
    _tabPilCtrl.dispose();
    super.dispose();
  }

  /// Menyegarkan isi linimasa — dipakai tombol Segarkan di beranda.
  ///
  /// Tombol itu dulu hanya memuat ulang daftar buku dan pengumuman. Di halaman
  /// linimasa — halaman yang sedang dilihat pemakainya — tidak ada satu pun
  /// yang berubah, jadi tombolnya terasa mati. Layar beranda memanggil ini
  /// lewat kuncinya, sebab linimasa ini anak widget di dalam IndexedStack:
  /// menekan tombol di induknya tidak membangun ulang dirinya.
  ///
  /// Ditunggu sampai selesai (bukan dilepas begitu saja) supaya pemanggilnya
  /// tahu kapan boleh berhenti menunjukkan tanda "sedang menyegarkan".
  Future<void> segarkanLinimasa() async {
    await _fetchPosts(isRefresh: true);
    // Foto profil ikut disegarkan: kiriman baru sering datang bersama foto
    // yang baru diganti pemiliknya, dan itu yang paling kelihatan basi.
    await ChatService.syncAllAvatars();
    if (mounted) setState(() {});
  }

  void _initChatResources() {
    // Role ikut dikirim: inilah satu-satunya tempat yang benar-benar tahu
    // peran pemilik akun, dan tanpa ini kolom `role` di chat_profiles kembali
    // terisi asal (lihat catatan di ChatService.syncUserProfile).
    ChatService.syncUserProfile(
      npm: widget.currentUserId,
      name: widget.currentUserName,
      role: widget.currentUserRole,
    );
    _contactsFuture = ChatService.getRegisteredContacts(widget.currentUserId);
    // Satu pipeline per pengguna: daftar dan lencana berbagi saluran realtime
    // dan cache yang sama.
    final live = ChatLiveService.daftar(widget.currentUserId);
    _tabChatStream = live.aliranDaftar;
    _navChatStream = live.aliranAngka;
    _loadGroups();
  }

  /// Memuat ulang daftar grup. Dipanggil di [initState] dan tiap kali daftar
  /// obrolan disegarkan (pulang dari ruang obrolan, selesai membuat grup).
  void _loadGroups() {
    ChatGroupService.getMyGroups(widget.currentUserId).then((groups) {
      if (!mounted) return;
      setState(() => _groups = groups);
    });
  }

  /// Segarkan peta avatar dari server, lalu rebuild agar foto terbaru
  /// (termasuk yang baru diganti user lain) langsung tampil.
  void _refreshAllAvatars() {
    ChatService.syncAllAvatars().then((_) {
      if (mounted) setState(() {});
    });
  }

  void _refreshContacts() {
    // JANGAN membuat stream chat baru di sini. ChatListLive memegang satu
    // saluran realtime + cache per pengguna; membuat ulang stream setiap kali
    // kembali dari ruang chat akan memulai ulang saluran dan membuang cache —
    // persis pemborosan yang sedang dihapus.
    setState(() {
      _contactsFuture = ChatService.getRegisteredContacts(widget.currentUserId);
    });
    _loadGroups();
    _refreshAllAvatars();
  }

  /// Pengguna berganti: aliran chat harus menunjuk pipeline pengguna baru.
  /// Tanpa ini, daftar dan lencana tetap memakai data pengguna sebelumnya.
  void _gantiPenggunaChat() {
    final live = ChatLiveService.daftar(widget.currentUserId);
    setState(() {
      _tabChatStream = live.aliranDaftar;
      _navChatStream = live.aliranAngka;
    });
  }

  /// Alur "Buat Grup Baru": buka lembarnya, lalu langsung masuk ke ruang grup
  /// yang baru dibuat supaya pengguna bisa mulai mengobrol.
  Future<void> _openCreateGroupSheet() async {
    final group = await showCreateGroupSheet(
      context: context,
      myNpm: widget.currentUserId,
    );
    if (!mounted || group == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatRoomScreen(
          myNpm: widget.currentUserId,
          myName: widget.currentUserName,
          groupRoomId: group.roomId,
          groupName: group.name,
          groupPhotoUrl: group.photoUrl,
          groupMemberCount: group.memberCount,
        ),
      ),
    );
    if (mounted) _refreshContacts();
  }

  /// Kapan pemilik akun terakhir membaca grup [roomId], atau null bila tidak
  /// diketahui (mis. daftarnya belum sempat dimuat) — null berarti "semua
  /// pesan orang lain dihitung belum dibaca", yang lebih baik daripada
  /// diam-diam menampilkan 0.
  DateTime? _lastReadAtFor(String roomId) {
    for (final g in _groups) {
      if (g.roomId == roomId) return g.lastReadAt;
    }
    return null;
  }

  String _formatChatTime(DateTime? dateTime) {
    if (dateTime == null) return '';
    final local = dateTime.toLocal();
    final now = DateTime.now();
    final diffDays = DateTime(now.year, now.month, now.day)
        .difference(DateTime(local.year, local.month, local.day))
        .inDays;

    if (diffDays == 0) {
      final hour = local.hour.toString().padLeft(2, '0');
      final minute = local.minute.toString().padLeft(2, '0');
      return '$hour:$minute';
    } else if (diffDays == 1) {
      return 'Kemarin';
    } else if (diffDays < 7) {
      const days = [
        'Senin',
        'Selasa',
        'Rabu',
        'Kamis',
        'Jumat',
        'Sabtu',
        'Minggu'
      ];
      return days[local.weekday - 1];
    } else {
      return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
    }
  }

  Future<void> _fetchPosts({bool isRefresh = false}) async {
    if (_isLoadingPosts) {
      // Jangan menelan permintaan. Dulu `return` di sini membuat kiriman yang
      // baru dibuat — dan rollback sematan yang gagal — tidak pernah muncul
      // sampai pemakai menekan Segarkan lagi.
      _muatLagiSetelahSelesai = true;
      return;
    }

    _isLoadingPosts = true;
    final generasi = ++_generasiMuat;

    // Spinner hanya muncul saat layar masih kosong; daftar yang sudah ada
    // dipertahankan selama penyegaran supaya tidak berkedip.
    if (mounted && (_cachedFeedDocs.isEmpty || isRefresh)) {
      setState(() {});
    }

    try {
      var semua = await _ambilHalaman(offset: 0, limit: _ukuranHalamanFeed);
      if (!mounted || generasi != _generasiMuat) return;

      // Halaman lebih dalam hanya bila kiriman yang belum dilihat sudah
      // menipis. Inilah yang memberi giliran kepada kiriman lama yang belum
      // pernah muncul di layar pemakainya.
      if (perluHalamanKedua(
        belumDilihat: hitungBelumDilihat(semua, _jejakDilihat),
        jumlahDimuat: semua.length,
        ukuranHalaman: _ukuranHalamanFeed,
      )) {
        try {
          final lebihDalam = await _ambilHalaman(
            offset: _ukuranHalamanFeed,
            limit: _batasFeedDimuat - _ukuranHalamanFeed,
          );
          if (!mounted || generasi != _generasiMuat) return;
          semua = _gabungTanpaDuplikat(semua, lebihDalam);
        } catch (e) {
          // Kegagalan halaman kedua TIDAK membuang halaman pertama: lebih baik
          // menampilkan 50 kiriman daripada layar kosong karena satu permintaan.
          debugPrint(
              'Halaman kedua linimasa gagal (halaman pertama tetap dipakai): $e');
        }
      }

      if (!mounted || generasi != _generasiMuat) return;
      setState(() {
        _cachedFeedDocs = semua.map(_normalisasiKiriman).toList();
        _tandaiUrutanBasi();
      });
    } catch (e) {
      debugPrint('Error fetch feed: $e');
    } finally {
      _isLoadingPosts = false;
      if (mounted) setState(() {});

      if (_muatLagiSetelahSelesai) {
        _muatLagiSetelahSelesai = false;
        if (mounted) unawaited(_fetchPosts(isRefresh: true));
      }
    }
  }

  /// Mengambil satu halaman kiriman, sematan admin lebih dulu lalu terbaru.
  ///
  /// `id` dipakai sebagai penentu urutan terakhir: tanpa itu, dua kiriman yang
  /// `created_at`-nya sama bisa muncul di dua halaman sekaligus — atau
  /// terlewat — saat halaman diambil lewat offset.
  Future<List<Map<String, dynamic>>> _ambilHalaman({
    required int offset,
    required int limit,
  }) async {
    final client = Supabase.instance.client;

    Future<List<Map<String, dynamic>>> tanpaSematan() async {
      final res = await client
          .from('feed_posts')
          .select()
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + limit - 1);
      return List<Map<String, dynamic>>.from(res);
    }

    if (_adaKolomPinned == false) return tanpaSematan();

    try {
      final res = await client
          .from('feed_posts')
          .select()
          .order('pinned', ascending: false)
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .range(offset, offset + limit - 1);
      _adaKolomPinned = true;
      return List<Map<String, dynamic>>.from(res);
    } on PostgrestException catch (e) {
      // 42703 = kolom tidak ada. Kolom `pinned` baru terpasang setelah
      // supabase/admin_moderation_suite.sql dijalankan, dan pemasangannya
      // manual. Galat LAIN (jaringan, hak akses) tidak boleh disamarkan
      // sebagai "berkas SQL belum dijalankan".
      final kolomHilang =
          e.code == '42703' || e.message.toLowerCase().contains('pinned');
      if (!kolomHilang) rethrow;
      debugPrint('Kolom `pinned` belum ada, memakai urutan lama: $e');
      _adaKolomPinned = false;
      return tanpaSematan();
    }
  }

  /// Menyeragamkan bentuk reaksi pada satu baris kiriman.
  static Map<String, dynamic> _normalisasiKiriman(dynamic post) {
    final data = Map<String, dynamic>.from(post as Map);
    final reactions = data['user_reactions'];
    if (reactions is Map) {
      data['user_reactions'] = {
        for (final entry in reactions.entries)
          entry.key.toString(): canonicalReaction(entry.value.toString()),
      };
    }
    return data;
  }

  /// Menggabungkan dua halaman tanpa baris kembar di batas halaman.
  static List<Map<String, dynamic>> _gabungTanpaDuplikat(
    List<Map<String, dynamic>> halaman1,
    List<Map<String, dynamic>> halaman2,
  ) {
    final hasil = List<Map<String, dynamic>>.from(halaman1);
    final id = <String>{
      for (final p in hasil)
        if (idKiriman(p).isNotEmpty) idKiriman(p),
    };
    for (final p in halaman2) {
      final kunci = idKiriman(p);
      if (kunci.isNotEmpty && !id.add(kunci)) continue;
      hasil.add(p);
    }
    return hasil;
  }

  // ── Jejak "sudah dilihat" dan urutan ───────────────────────────────────

  Map<String, DateTime> get _jejakDilihat =>
      _seenService?.jejak ?? const <String, DateTime>{};

  Future<void> _siapkanJejakDilihat() async {
    final layanan = FeedSeenService.untuk(widget.currentUserId);
    await layanan.muat();
    if (!mounted) return;
    setState(() {
      _seenService = layanan;
      _tandaiUrutanBasi();
    });
    await _fetchPosts();
  }

  /// Pengguna berganti (layar ini dipertahankan IndexedStack, jadi tidak
  /// dibuat ulang): tulis jejak lama lebih dulu, jangan sampai tanda terakhir
  /// pengguna sebelumnya ikut tertulis ke kunci pengguna baru.
  Future<void> _gantiPenggunaJejak() async {
    final lama = _seenService;
    unawaited(lama?.flush() ?? Future<void>.value());
    _batalkanSemuaDwell();

    final layanan = FeedSeenService.untuk(widget.currentUserId);
    await layanan.muat();
    if (!mounted) return;
    setState(() {
      _seenService = layanan;
      _tandaiUrutanBasi();
    });
  }

  /// Urutan perlu dihitung ulang.
  ///
  /// Dipanggil hanya saat data berubah, sematan berubah, atau pengguna
  /// berganti — TIDAK saat suka/komentar/terlihat, supaya daftar tidak
  /// melompat di bawah jari pemakainya.
  void _tandaiUrutanBasi() {
    _posisiUrutan = null;
    _batalkanSemuaDwell();
  }

  void _pastikanUrutan() {
    if (_posisiUrutan != null) return;
    final terurut = urutkanLinimasa(
      kiriman: _cachedFeedDocs,
      dilihat: _jejakDilihat,
      sekarang: DateTime.now(),
    );
    final posisi = <String, int>{};
    for (var i = 0; i < terurut.length; i++) {
      final id = idKiriman(terurut[i]);
      if (id.isNotEmpty) posisi[id] = i;
    }
    _posisiUrutan = posisi;
  }

  /// Membungkus kartu dengan pengawas "benar-benar terlihat".
  ///
  /// Hanya baris ber-id asli yang diawasi: id cadangan `index` berubah begitu
  /// urutan berubah, dan jejak yang tersimpan dengan id semacam itu akan
  /// menandai kiriman yang salah.
  Widget _bungkusPengawas(
    String postId,
    Map<String, dynamic> data,
    Widget kartu, {
    required bool hanyaTautan,
  }) {
    final layanan = _seenService;
    final idAsli = (data['id'] ?? '').toString().trim();
    if (layanan == null || idAsli.isEmpty) return kartu;

    final awasi = _callbackVisibilitas.putIfAbsent(
      idAsli,
      () => (info) => _perbaruiVisibilitas(idAsli, info),
    );
    return VisibilityDetector(
      // Kunci BERBEDA per tab: beranda dan tab tautan hidup di IndexedStack
      // yang sama, dan VisibilityDetector menuntut kunci yang unik.
      key: Key('vis_${hanyaTautan ? 'tautan' : 'beranda'}_$idAsli'),
      onVisibilityChanged: awasi,
      child: kartu,
    );
  }

  void _perbaruiVisibilitas(String postId, VisibilityInfo info) {
    final layanan = _seenService;
    if (!mounted || layanan == null) return;

    if (info.visibleFraction < 0.5) {
      _dwell.remove(postId)?.batal();
      return;
    }
    if (_dwell.containsKey(postId)) return;
    if (layanan.sudahDilihatBaru(postId))
      return; // sudah tercatat, tidak perlu timer

    final pengawas = PengawasDwell(
      jeda: const Duration(seconds: 1),
      onLihat: () {
        _dwell.remove(postId);
        // Sengaja TANPA setState: urutan tidak boleh bergerak saat menggulir.
        layanan.tandai(postId, DateTime.now());
      },
    );
    _dwell[postId] = pengawas;
    pengawas.perbarui(terlihat: true);
  }

  void _batalkanSemuaDwell() {
    for (final pengawas in _dwell.values) {
      pengawas.dispose();
    }
    _dwell.clear();
  }

  static String extractFirstName(String fullName) {
    if (fullName.trim().isEmpty) return 'Sivitas';
    String clean = fullName.split(',').first.trim();
    final prefixTitles = <String>{
      'dr',
      'dra',
      'drs',
      'drg',
      'drh',
      'prof',
      'ir',
      'h',
      'hj',
      'kh',
      'k.h',
      'k.h.',
      'ustadz',
      'ustadzah',
      'ust',
      'kyai',
      'raden',
      'tb',
      'r',
      'rd',
      'mr',
      'mrs',
      'ms'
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
    if (hour >= 4 && hour < 11) return 'Selamat pagi';
    if (hour >= 11 && hour < 15) return 'Selamat siang';
    if (hour >= 15 && hour < 18) return 'Selamat sore';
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
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24) return '${diff.inHours} jam lalu';
    if (diff.inDays < 7) return '${diff.inDays} hari lalu';
    final local = postTime.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  /// Kategori yang boleh DIPILIH mahasiswa/sivitas saat membuat postingan.
  ///
  /// 'Akademik' sengaja dicabut untuk mahasiswa di SEMUA grup: kategori itu
  /// hanya untuk Admin/Dosen/Staf. Mahasiswa memakai 'Kreatif' sebagai
  /// gantinya. Ini hanya membatasi pembuatan postingan — pill 'Akademik'
  /// tetap tampil di linimasa agar mahasiswa bisa membacanya.
  ///
  /// Forum Alumni tidak butuh perlakuan khusus di sini: keempat kategorinya
  /// ('Berita LAIFA', 'Silaturahmi', 'Info Bisnis', 'Lowongan Kerja') bukan
  /// 'Akademik' maupun 'Prodi', jadi semuanya lolos apa adanya. Yang membatasi
  /// alumni adalah [_canPostInForumAlumni], bukan daftar kategori ini.
  List<String> _getAllowedPostCategories(String group) {
    final allCats = subCategoriesFor(group).where((c) => c != 'Semua').toList();
    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    final isOfficial = role == 'Admin' || role == 'Dosen' || role == 'Staf';
    final customAccess = widget.currentUserAksesPosting.toLowerCase();

    return allCats.where((cat) {
      final lowerCat = cat.toLowerCase();
      if (lowerCat == 'akademik' && !isOfficial) return false;
      if (lowerCat == 'prodi') {
        if (isOfficial) return true;
        if (customAccess.contains('prodi') ||
            customAccess.contains('kaprodi') ||
            customAccess.contains('sekprodi')) {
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
    if (available.contains('Akademik')) return 'Akademik';
    // Mahasiswa tidak punya 'Akademik'; default-nya 'Kreatif'.
    if (available.contains('Kreatif')) return 'Kreatif';
    return available.isNotEmpty ? available.first : 'Umum';
  }

  bool _isGroupAccessible(String group) {
    if (widget.isGroupLocked != null) {
      try {
        if (widget.isGroupLocked is bool Function(String)) {
          if ((widget.isGroupLocked as bool Function(String))(group))
            return false;
        } else if (widget.isGroupLocked is Function) {
          final dynamic res = (widget.isGroupLocked as Function)(group);
          if (res == true) return false;
        } else if (widget.isGroupLocked is bool) {
          if (widget.isGroupLocked == true && group != 'Umum') return false;
        }
      } catch (_) {}
    }

    // Forum Alumni terbuka untuk DIBACA siapa pun. Hak menulis diperiksa
    // terpisah di _canPostInCurrentGroup — lihat catatan di sana.
    if (isForumAlumniGroup(group)) return true;

    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    if (role == 'Admin' || role == 'Dosen' || role == 'Staf') return true;
    if (group.toLowerCase() == 'umum') return true;

    final normUser = widget.currentUserProdi.toLowerCase();
    final normGroup = group.toLowerCase();

    if (normGroup.contains('s1') && normUser.contains('s1')) return true;
    if ((normGroup.contains('d3') || normGroup.contains('kp')) &&
        (normUser.contains('d3') || normUser.contains('kp'))) {
      return true;
    }
    if (normGroup.contains('s2') && normUser.contains('s2')) return true;

    return false;
  }

  /// Boleh membuat postingan di grup yang sedang dibuka?
  ///
  /// Sengaja dipisah dari [_isGroupAccessible]: Forum Alumni boleh dibaca
  /// semua orang, tetapi hanya alumni dan pengelola kampus yang boleh
  /// menulis. Kalau keduanya disatukan, membuka akses baca otomatis juga
  /// membuka akses tulis — persis yang tidak diinginkan.
  ///
  /// Aturan yang sama juga dijaga trigger `enforce_forum_alumni_posters` di
  /// database; yang di sini hanya agar tombolnya tidak menipu.
  bool get _canPostInCurrentGroup {
    if (isForumAlumniGroup(_selectedGroup)) return _canPostInForumAlumni;
    return _isGroupAccessible(_selectedGroup);
  }

  bool get _canPostInForumAlumni {
    if (widget.currentUserIsAlumni) return true;
    final role = _resolveRole(widget.currentUserRole, widget.currentUserId);
    return role == 'Admin' || role == 'Dosen' || role == 'Staf';
  }

  /// Mengunggah gambar kiriman dari ISI BERKAS, bukan `File`.
  ///
  /// `File` berasal dari `dart:io` yang tidak berfungsi di web. Dulu jalur ini
  /// memakainya, sehingga di PWA mengunggah gambar kiriman meledak saat
  /// dipakai. Byte bekerja sama di Android maupun web.
  Future<String?> _uploadImageToDrive(Uint8List bytes) async {
    try {
      final fileName =
          'feed_${DateTime.now().millisecondsSinceEpoch}_${widget.currentUserId}.jpg';
      final storagePath = 'feed/$fileName';
      await Supabase.instance.client.storage
          .from('campus-media')
          .uploadBinary(storagePath, bytes);
      return Supabase.instance.client.storage
          .from('campus-media')
          .getPublicUrl(storagePath);
    } catch (e) {
      debugPrint('Error upload ke Supabase: $e');
      rethrow;
    }
  }

  void _handleCreatePostTap({String initialCategory = 'Umum'}) {
    if (!_canPostInCurrentGroup) {
      // Forum Alumni punya alasan sendiri ditolaknya; pesan generik prodi akan
      // menyesatkan di sini.
      final message = isForumAlumniGroup(_selectedGroup)
          ? 'Forum Alumni hanya dapat diisi alumni, Admin, Dosen, atau Staf. '
              'Anda tetap bisa membaca dan berkomentar.'
          : 'Akses terbatas: Anda hanya dapat membuat postingan di grup prodi Anda atau Umum.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    _openCreatePostModal(initialCategory: initialCategory);
  }

  void _openCreatePostModal({String initialCategory = 'Umum'}) {
    final allowedCats = _getAllowedPostCategories(_selectedGroup);
    final effectiveRole =
        _resolveRole(widget.currentUserRole, widget.currentUserId);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // feedScoped: konteks di sini milik FeedScreenState, yang letaknya di
      // ATAS pembungkus tema di build(), jadi modal ini tidak mewarisinya.
      builder: (ctx) => feedScoped(
          ctx,
          _CreatePostSheet(
            userName: widget.currentUserName,
            userId: widget.currentUserId,
            roleLabel: effectiveRole,
            groupLabel: _selectedGroup,
            categories: allowedCats,
            initialCategory: initialCategory,
            onPublish: (text, images, category) =>
                _publishPost(text, images, category, effectiveRole),
          )),
    );
  }

  /// Unggah gambar lalu simpan postingan. Tetap di [FeedScreenState] karena
  /// sheet sudah ditutup (terdispose) saat proses ini berjalan.
  Future<void> _publishPost(
    String text,
    List<Uint8List> images,
    String category,
    String effectiveRole,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    // Sabuk pengaman terakhir: mahasiswa tidak boleh menulis ke 'Akademik'.
    // Bila kategori itu lolos (mis. sheet sudah terbuka sebelum aturan ini
    // berlaku), pindahkan ke 'Kreatif'.
    final safeCategory =
        (effectiveRole == 'Mahasiswa' && category.toLowerCase() == 'akademik')
            ? 'Kreatif'
            : category;
    setState(() {
      _isPublishingPost = true;
      _uploadProgress = 0.2;
    });
    try {
      final List<String> urls = [];
      for (int i = 0; i < images.length; i++) {
        final u = await _uploadImageToDrive(images[i]);
        if (u != null) urls.add(u);
        if (mounted) {
          setState(
              () => _uploadProgress = 0.2 + (0.7 * ((i + 1) / images.length)));
        }
      }
      final inserted = await Supabase.instance.client
          .from('feed_posts')
          .insert({
            'author_name': widget.currentUserName,
            'author_role': effectiveRole,
            'author_id': widget.currentUserId,
            'group': _selectedGroup,
            'category': safeCategory,
            'content': text,
            'image_url': urls.isNotEmpty ? urls.first : null,
            'image_urls': urls,
            'likes_count': 0,
            'liked_by': <String>[],
            'user_reactions': <String, dynamic>{},
            'comments_count': 0,
          })
          .select('id')
          .single();

      final newPostId = (inserted['id'] ?? '').toString();
      await _notifyMentionedUsers(text, newPostId);
      await _fetchPosts(isRefresh: true);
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
  }

  /// Kirim notifikasi ke civitas yang benar-benar di-tag `@` pada postingan.
  Future<void> _notifyMentionedUsers(String text, String postId) async {
    if (postId.isEmpty || !text.contains('@')) return;
    final mentioned = MentionAutocomplete.mentionedProfilesIn(text);
    if (mentioned.isEmpty) return;
    try {
      final notifs = <Map<String, dynamic>>[];
      for (final profile in mentioned) {
        final recipientId = (profile['npm'] ?? '').toString().trim();
        if (recipientId.isEmpty || recipientId == widget.currentUserId)
          continue;
        notifs.add({
          'recipient_id': recipientId,
          'sender_id': widget.currentUserId,
          'sender_name': widget.currentUserName,
          'type': 'mention',
          'post_id': postId,
          'comment': text,
          'is_read': false,
          'created_at': DateTime.now().toIso8601String(),
        });
      }
      if (notifs.isNotEmpty) {
        await Supabase.instance.client.from('notifications').insert(notifs);
      }
    } catch (e) {
      debugPrint('Error notifikasi mention postingan: $e');
    }
  }

  /// Jalur tulis tunggal untuk reaksi postingan.
  /// [emoji] `null` berarti hapus reaksi. Pembaruan tampilan dilakukan optimistis
  /// dari cache lokal, lalu disinkronkan ke server.
  Future<void> _setPostReaction(String postId, String? emoji) async {
    if (_reactionInFlight.contains(postId)) return;

    final idx =
        _cachedFeedDocs.indexWhere((p) => (p['id'] ?? '').toString() == postId);
    if (idx == -1) return;

    final current = Map<String, dynamic>.from(_cachedFeedDocs[idx]);
    final likedBy = List<dynamic>.from(current['liked_by'] ?? []);
    final reactions =
        Map<String, dynamic>.from(current['user_reactions'] ?? {});
    final me = widget.currentUserId;

    if (emoji == null) {
      reactions.remove(me);
      likedBy.remove(me);
    } else {
      reactions[me] = emoji;
      if (!likedBy.contains(me)) likedBy.add(me);
    }

    // Ganti map lama dengan salinan baru agar widget menerima referensi segar.
    final updated = Map<String, dynamic>.from(current);
    updated['user_reactions'] = reactions;
    updated['liked_by'] = likedBy;
    updated['likes_count'] = likedBy.length;
    setState(() => _cachedFeedDocs[idx] = updated);

    _reactionInFlight.add(postId);
    try {
      await Supabase.instance.client.from('feed_posts').update({
        'likes_count': likedBy.length,
        'liked_by': likedBy,
        'user_reactions': reactions,
      }).eq('id', int.tryParse(postId) ?? postId);
    } catch (e) {
      debugPrint('Error reaction: $e');
    } finally {
      _reactionInFlight.remove(postId);
    }
  }

  String? _myReactionOf(String postId) {
    final idx =
        _cachedFeedDocs.indexWhere((p) => (p['id'] ?? '').toString() == postId);
    if (idx == -1) return null;
    final reactions =
        Map<String, dynamic>.from(_cachedFeedDocs[idx]['user_reactions'] ?? {});
    final mine = reactions[widget.currentUserId];
    return mine == null ? null : canonicalReaction(mine.toString());
  }

  /// Ketuk tombol: 👍 bila belum bereaksi, batalkan bila sudah bereaksi.
  Future<void> _toggleLike(String postId, List<dynamic> likedBy) async {
    await _setPostReaction(postId, _myReactionOf(postId) == null ? '👍' : null);
  }

  /// Pilih dari pill emoji: ketuk emoji yang sama akan membatalkan reaksi.
  Future<void> _applyPostReaction(String postId, String emoji) async {
    final current = _myReactionOf(postId);
    await _setPostReaction(postId,
        current == canonicalReaction(emoji) ? null : canonicalReaction(emoji));
  }

  void _showEditPostDialog(String postId, String currentContent) {
    final editController = TextEditingController(text: currentContent);
    showDialog(
      context: context,
      builder: (ctx) => feedScoped(
          ctx,
          AlertDialog(
            title: const Text('Edit Kiriman',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            content: TextField(
              controller: editController,
              maxLines: 4,
              style: TextStyle(color: FeedPalette.textPrimary),
              decoration: const InputDecoration(border: OutlineInputBorder()),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal')),
              ElevatedButton(
                onPressed: () async {
                  final newText = editController.text.trim();
                  if (newText.isEmpty) return;
                  Navigator.pop(ctx);
                  await Supabase.instance.client
                      .from('feed_posts')
                      .update({'content': newText, 'is_edited': true}).eq(
                          'id', int.tryParse(postId) ?? postId);

                  // Perbarui salinan lokal supaya teks barunya langsung terlihat.
                  // Tanpa ini, kartu tetap menampilkan teks lama sampai linimasa
                  // ditarik segar — dan itu berlaku juga saat PEMILIK menyunting
                  // kirimannya sendiri, jadi ini sekaligus membetulkan kebasian
                  // yang sudah ada sebelumnya.
                  if (mounted) {
                    setState(() {
                      final i = _cachedFeedDocs.indexWhere(
                          (p) => (p['id'] ?? '').toString() == postId);
                      if (i >= 0) {
                        _cachedFeedDocs[i] = {
                          ..._cachedFeedDocs[i],
                          'content': newText,
                          'is_edited': true,
                        };
                      }
                    });
                  }

                  // Ditulis SETELAH perubahan berhasil, supaya catatan tidak
                  // mendahului kenyataan kalau ternyata gagal.
                  AdminModerationService.logFireAndForget(
                    action: 'edit_post',
                    targetType: 'post',
                    targetId: postId,
                    targetLabel: newText.length > 120
                        ? '${newText.substring(0, 120)}...'
                        : newText,
                  );
                },
                child: const Text('Simpan'),
              ),
            ],
          )),
    );
  }

  /// Menyematkan atau melepas sematan sebuah kiriman. Khusus admin.
  ///
  /// Cache lokal diperbarui lebih dulu supaya kirimannya langsung melompat ke
  /// puncak (atau kembali ke urutan waktu) tanpa menunggu muat ulang — tetapi
  /// urutan yang sebenarnya tetap ditentukan server lewat `_fetchPosts`, jadi
  /// sematan tetap benar setelah aplikasi dibuka ulang.
  Future<void> _togglePinPost(String postId, bool pin) async {
    final i =
        _cachedFeedDocs.indexWhere((p) => (p['id'] ?? '').toString() == postId);
    final label = i >= 0 ? _cachedFeedDocs[i]['content']?.toString() : null;

    if (i >= 0) {
      setState(() {
        _cachedFeedDocs[i] = {..._cachedFeedDocs[i], 'pinned': pin};
        _cachedFeedDocs.sort((a, b) {
          final ap = a['pinned'] == true ? 1 : 0;
          final bp = b['pinned'] == true ? 1 : 0;
          if (ap != bp) return bp - ap;
          return (b['created_at'] ?? '')
              .toString()
              .compareTo((a['created_at'] ?? '').toString());
        });
        // Sematan mengubah urutan tampil, jadi posisi yang tersimpan harus
        // dibuang — kalau tidak, kiriman yang baru disematkan tidak melompat
        // ke puncak sampai linimasa dimuat ulang.
        _tandaiUrutanBasi();
      });
    }

    try {
      await Supabase.instance.client
          .from('feed_posts')
          .update({'pinned': pin}).eq('id', int.tryParse(postId) ?? postId);

      AdminModerationService.logFireAndForget(
        action: pin ? 'pin_post' : 'unpin_post',
        targetType: 'post',
        targetId: postId,
        targetLabel: (label != null && label.length > 120)
            ? '${label.substring(0, 120)}...'
            : label,
      );
    } catch (e) {
      debugPrint('Gagal menyematkan kiriman: $e');
      if (mounted) {
        // Kembalikan tampilan ke keadaan sebenarnya, jangan biarkan cache
        // lokal menunjukkan sematan yang tidak pernah tersimpan.
        setState(() => _fetchPosts(isRefresh: true));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal menyematkan kiriman.')),
        );
      }
    }
  }

  void _confirmDeletePost(String postId) {
    // Isi dan penulis kiriman diambil SEBELUM barisnya dihapus.
    //
    // Sesudah terhapus, tidak ada lagi tempat mencarinya — dan tanpa ini
    // catatan moderasi hanya menyimpan NOMOR kiriman, sehingga tidak ada yang
    // bisa ditelusuri kalau penghapusan itu dipertanyakan kemudian. Baris lama
    // di catatan memang begitu: hanya "delete_post id=113" tanpa jejak apa pun
    // tentang apa yang hilang.
    final idx =
        _cachedFeedDocs.indexWhere((p) => (p['id'] ?? '').toString() == postId);
    final isiKiriman = idx >= 0
        ? (_cachedFeedDocs[idx]['content'] ?? '').toString().trim()
        : '';
    final penulisKiriman =
        idx >= 0 ? (_cachedFeedDocs[idx]['author_name'] ?? '').toString() : '';

    showDialog(
      context: context,
      builder: (ctx) => feedScoped(
          ctx,
          AlertDialog(
            title: const Text('Hapus Postingan?'),
            content: const Text('Postingan akan dihapus dari linimasa.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Batal')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626)),
                onPressed: () async {
                  Navigator.pop(ctx);
                  setState(() {
                    _cachedFeedDocs.removeWhere(
                        (p) => (p['id'] ?? '').toString() == postId);
                  });
                  await Supabase.instance.client
                      .from('feed_posts')
                      .delete()
                      .eq('id', int.tryParse(postId) ?? postId);

                  AdminModerationService.logFireAndForget(
                    action: 'delete_post',
                    targetType: 'post',
                    targetId: postId,
                    targetLabel: isiKiriman.isEmpty
                        ? 'oleh $penulisKiriman (kiriman tanpa teks)'
                        : 'oleh $penulisKiriman: ${isiKiriman.length > 140 ? '${isiKiriman.substring(0, 140)}...' : isiKiriman}',
                    detail: {'penulis': penulisKiriman},
                  );
                },
                child:
                    const Text('Hapus', style: TextStyle(color: Colors.white)),
              ),
            ],
          )),
    );
  }

  void _openCommentsModal(String postId,
      [String postAuthorId = '', String postAuthorName = '']) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // feedScoped — alasan yang sama dengan _openCreatePostModal.
      builder: (ctx) => feedScoped(
          ctx,
          FullCommentSheet(
            postId: postId,
            postAuthorId: postAuthorId,
            postAuthorName: postAuthorName,
            currentUserId: widget.currentUserId,
            currentUserName: widget.currentUserName,
            currentUserRole: widget.currentUserRole,
          )),
    );
  }

  void _openDedicatedVideoPage(
      Map<String, dynamic> data, String postId, String videoId) {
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

  void _openTiktokPage(
      Map<String, dynamic> data, String postId, String tiktokUrl) {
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

  void _openFullscreenImage(String imageUrl,
      [List<String>? allUrls, int initialIndex = 0]) {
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

  Widget _buildGreetingAndSearchHeader() {
    final firstName = extractFirstName(widget.currentUserName);
    final initial = widget.currentUserName.isNotEmpty
        ? widget.currentUserName[0].toUpperCase()
        : 'R';
    final myPhotoUrl =
        Provider.of<AuthService>(context, listen: false).currentPhotoUrl;

    return Container(
      color: FeedPalette.canvas,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: FeedPalette.accentSolid,
                backgroundImage: (myPhotoUrl != null && myPhotoUrl.isNotEmpty)
                    ? NetworkImage(myPhotoUrl)
                    : null,
                child: (myPhotoUrl == null || myPhotoUrl.isEmpty)
                    ? Text(initial,
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold))
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_getGreeting()}, $firstName',
                      style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: FeedPalette.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Semoga hari ini penuh hal baik ✨',
                      style: TextStyle(
                          fontSize: 11.5, color: FeedPalette.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(
                    _isSearchingPost ? Icons.close : Icons.search_rounded,
                    color: FeedPalette.textSecondary),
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
                icon: Icon(Icons.arrow_upward_rounded,
                    color: FeedPalette.textSecondary),
                tooltip: 'Ke Postingan Teratas',
                onPressed: () {
                  if (_berandaScrollController.hasClients) {
                    _berandaScrollController.animateTo(
                      0.0,
                      duration: const Duration(milliseconds: 350),
                      curve: Curves.easeOutCubic,
                    );
                  }
                },
              ),
            ],
          ),
          if (_isSearchingPost) ...[
            const SizedBox(height: 8),
            Container(
              height: 40,
              decoration: BoxDecoration(
                  color: FeedPalette.surfaceHigh,
                  borderRadius: BorderRadius.circular(20)),
              child: TextField(
                controller: _searchPostCtrl,
                autofocus: true,
                onChanged: (val) =>
                    setState(() => _searchPostQuery = val.trim().toLowerCase()),
                style:
                    TextStyle(color: FeedPalette.textPrimary, fontSize: 13.5),
                decoration: InputDecoration(
                  hintText: 'Cari kiriman di linimasa...',
                  hintStyle:
                      TextStyle(color: FeedPalette.textMuted, fontSize: 13.5),
                  prefixIcon: Icon(Icons.search,
                      size: 20, color: FeedPalette.textMuted),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCategoryPills() {
    final cats = subCategoriesFor(_selectedGroup);
    return Container(
      color: FeedPalette.canvas,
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
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
                  decoration: BoxDecoration(
                    color: isSel
                        ? FeedPalette.accentSolid
                        : FeedPalette.surfaceHigh,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                        color: isSel
                            ? FeedPalette.accentSolid
                            : FeedPalette.border),
                  ),
                  child: Text(
                    cat,
                    style: TextStyle(
                      color: isSel ? Colors.white : FeedPalette.textSecondary,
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
    if (_isLoadingPosts && _cachedFeedDocs.isEmpty) {
      return Center(
          child: CircularProgressIndicator(color: FeedPalette.accent));
    }

    final rawDocs = _cachedFeedDocs;
    var filteredDocs = rawDocs.where((data) {
      final content = (data['content'] ?? '').toString();
      final postGroup = (data['group'] ?? 'Umum').toString();
      final postCat = (data['category'] ?? 'Umum').toString();

      if (onlySharedLinks) {
        final yt = extractYoutubeId(content);
        final tt = extractTiktokUrl(content);
        final hasLink = content.contains('http://') ||
            content.contains('https://') ||
            content.contains('www.');
        if (yt == null && tt == null && !hasLink) return false;
      }

      if (_searchPostQuery.isNotEmpty) {
        final auth = (data['author_name'] ?? '').toString().toLowerCase();
        if (!content.toLowerCase().contains(_searchPostQuery) &&
            !auth.contains(_searchPostQuery)) {
          return false;
        }
      }

      if (!onlySharedLinks) {
        if (_selectedGroup != 'Umum' &&
            normalizeFeedGroup(postGroup) !=
                normalizeFeedGroup(_selectedGroup)) {
          return false;
        }
        if (_selectedCategory != 'Semua' &&
            postCat.toLowerCase() != _selectedCategory.toLowerCase()) {
          return false;
        }
      }
      return true;
    }).toList();

    // Urutan "bergiliran" hanya untuk linimasa. Tab tautan sengaja tetap
    // kronologis: ia arsip tautan, bukan linimasa yang diputar.
    if (!onlySharedLinks) {
      _pastikanUrutan();
      filteredDocs = urutkanMenurutPosisi(
        filteredDocs,
        _posisiUrutan ?? const <String, int>{},
      );
    }

    Widget body;
    if (filteredDocs.isEmpty) {
      body = ListView(
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        // Status kosong pun butuh ruang dock: isinya ditengahkan di viewport
        // yang kini memanjang sampai tepi bawah layar.
        padding: EdgeInsets.only(bottom: dockClearance(context)),
        children: [
          const SizedBox(height: 60),
          Center(
            child: Column(
              children: [
                Icon(
                    onlySharedLinks
                        ? Icons.link_off_rounded
                        : Icons.forum_outlined,
                    size: 54,
                    color: FeedPalette.textMuted),
                const SizedBox(height: 10),
                Text(
                  onlySharedLinks
                      ? 'Belum ada postingan yang membagikan tautan/video'
                      : 'Belum ada postingan di kategori ini',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: FeedPalette.textSecondary),
                ),
              ],
            ),
          ),
        ],
      );
    } else {
      body = ListView.builder(
        key: PageStorageKey<String>(
            onlySharedLinks ? 'feed_shared_list' : 'feed_beranda_list'),
        controller: onlySharedLinks
            ? _sharedScrollController
            : _berandaScrollController,
        physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics()),
        // ignore: deprecated_member_use
        cacheExtent: 2500,
        addAutomaticKeepAlives: true,
        addRepaintBoundaries: true,
        padding: EdgeInsets.only(top: 4, bottom: dockClearance(context)),
        itemCount: filteredDocs.length,
        itemBuilder: (context, index) {
          final data = filteredDocs[index];
          final postId = (data['id'] ?? index).toString();
          final kartu = FeedPostCard(
            key: ValueKey<String>('post_$postId'),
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
            onTogglePin: _togglePinPost,
            onOpenComments: (pId, pAuthId, pAuthName) =>
                _openCommentsModal(pId, pAuthId, pAuthName),
            onOpenFullscreenImage: _openFullscreenImage,
            onOpenYoutube: (pId, vId) =>
                _openDedicatedVideoPage(data, pId, vId),
            onOpenTiktok: (pId, tUrl) => _openTiktokPage(data, pId, tUrl),
          );
          return _bungkusPengawas(
            postId,
            data,
            kartu,
            hanyaTautan: onlySharedLinks,
          );
        },
      );
    }

    return RefreshIndicator(
      onRefresh: () => _fetchPosts(isRefresh: true),
      color: FeedPalette.accent,
      backgroundColor: FeedPalette.surfaceHigh,
      child: body,
    );
  }

  Widget _buildGrupTabView() {
    final groupsInfo = [
      {
        'title': _mainGroups[0],
        'desc': 'Ruang terbuka civitas LAIFA untuk semua prodi dan jenjang',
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
        'desc':
            'Keuangan & Perbankan, Praktikum Perbankan, Laporan KP, HMPS KP',
        'icon': Icons.account_balance_rounded,
        'color': const Color(0xFFF59E0B),
      },
      {
        'title': _mainGroups[3],
        'desc':
            'Program Pascasarjana Magister Manajemen, Tesis & Riset Publikasi',
        'icon': Icons.workspace_premium_rounded,
        'color': const Color(0xFF8B5CF6),
      },
      {
        'title': _mainGroups[4],
        'desc': 'Berita kampus, silaturahmi, info bisnis, dan lowongan kerja '
            '— terbuka untuk dibaca semua, ditulis oleh alumni',
        // Sengaja BUKAN ikon topi wisuda: kartu "Manajemen (S1)" tepat di
        // atasnya memakai ikon itu, dan dua kartu berikon nyaris sama membuat
        // keduanya sulit dibedakan sekilas.
        'icon': Icons.diversity_3_rounded,
        'color': const Color(0xFF0EA5E9),
      },
    ];

    return Container(
      color: FeedPalette.canvas,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            color: FeedPalette.canvas,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Partisi Ruang Beranda & Grup',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.textPrimary)),
                const SizedBox(height: 4),
                Text(
                    'Pilih partisi jenjang studi untuk memfilter linimasa dan subkategori.',
                    style: TextStyle(
                        fontSize: 12, color: FeedPalette.textSecondary)),
                const SizedBox(height: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                      color: FeedPalette.accentSoft,
                      borderRadius: BorderRadius.circular(10)),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline,
                          size: 16, color: FeedPalette.accent),
                      const SizedBox(width: 8),
                      Text('Grup aktif saat ini: $_selectedGroup',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: FeedPalette.accent)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 16, 16, dockClearance(context)),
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
                        SnackBar(
                            content: Text(
                                'Akses $title digembok. Khusus mahasiswa/dosen jenjang terkait.')),
                      );
                      return;
                    }
                    setState(() {
                      _selectedGroup = title;
                      _selectedCategory = 'Semua';
                      _currentNavIndex = 0;
                    });
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text('Linimasa difilter ke: $title'),
                          duration: const Duration(seconds: 1)),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: FeedPalette.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: isSelected
                              ? FeedPalette.accent
                              : FeedPalette.border,
                          width: isSelected ? 1.8 : 1),
                      boxShadow: FeedPalette.cardShadow,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: color.withValues(alpha: 0.20),
                          child: Icon(icon, color: color, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(title,
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14.5,
                                          color: FeedPalette.textPrimary)),
                                  const SizedBox(width: 6),
                                  if (!isAccessible)
                                    Icon(Icons.lock_rounded,
                                        size: 14, color: FeedPalette.textMuted)
                                  else if (isSelected)
                                    Icon(Icons.check_circle_rounded,
                                        size: 15, color: FeedPalette.accent),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Text(desc,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: FeedPalette.textSecondary,
                                      height: 1.3)),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded,
                            color: FeedPalette.textMuted),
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
    // Memakai Material (bukan Container berwarna) agar ListTile di dalamnya
    // punya Material terdekat untuk menggambar ripple-nya. Bila dibungkus
    // ColoredBox, Flutter melempar assertion dan ripple-nya tak terlihat.
    return Material(
      color: FeedPalette.canvas,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                Icon(Icons.chat_bubble_outline_rounded,
                    color: FeedPalette.accent),
                const SizedBox(width: 8),
                Text('Obrolan Civitas LAIFA',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.textPrimary)),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.group_add_rounded),
                  onPressed: _openCreateGroupSheet,
                  tooltip: 'Buat Grup Baru',
                ),
                IconButton(
                  icon: const Icon(Icons.sync_rounded),
                  onPressed: _refreshContacts,
                  tooltip: 'Sinkronkan',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: TextField(
              controller: _chatSearchCtrl,
              onChanged: (val) => setState(() => _chatSearchQuery = val),
              textInputAction: TextInputAction.search,
              style: TextStyle(color: FeedPalette.textPrimary, fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'Cari nama atau User ID...',
                hintStyle:
                    TextStyle(fontSize: 13.5, color: FeedPalette.textMuted),
                prefixIcon: Icon(Icons.search_rounded,
                    size: 20, color: FeedPalette.textMuted),
                suffixIcon: _chatSearchQuery.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Hapus pencarian',
                        onPressed: () {
                          _chatSearchCtrl.clear();
                          setState(() => _chatSearchQuery = '');
                        },
                      ),
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: FeedPalette.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide(color: FeedPalette.border),
                ),
                filled: true,
                fillColor: FeedPalette.surfaceHigh,
              ),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future:
                  _contactsFuture, // Cache stabil, tidak pernah re-fetch saat sekadar ganti tab
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return Center(
                      child:
                          CircularProgressIndicator(color: FeedPalette.accent));
                }
                final contacts = snapshot.data ?? [];
                // Grup ikut diperhitungkan: pengguna bisa saja belum punya
                // kontak apa pun tetapi sudah diundang ke sebuah grup, dan
                // daftar itu tetap harus tampil.
                if (contacts.isEmpty && _groups.isEmpty) {
                  return Center(
                    child: Text('Belum ada kontak civitas lain yang online.',
                        style: TextStyle(color: FeedPalette.textSecondary)),
                  );
                }

                return StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _tabChatStream,
                  // Isi awal dari cache: tab Chat dibuka SETELAH pipeline
                  // berjalan (dipicu lencana di dock), dan stream broadcast
                  // tidak memutar ulang emisi untuk pendengar yang telat.
                  initialData: ChatLiveService.daftar(widget.currentUserId)
                      .daftarSekarang,
                  builder: (context, msgSnap) {
                    final allMessages = msgSnap.data ?? [];
                    final unreadCounts = <String, int>{};
                    final lastMessageMap = <String, Map<String, dynamic>>{};
                    final groupLastMessageMap =
                        <String, Map<String, dynamic>>{};
                    final groupUnreadCounts = <String, int>{};
                    final myCleanNpm = widget.currentUserId.trim();

                    for (final m in allMessages) {
                      final sender = (m['sender_npm'] ?? '').toString().trim();
                      final receiver =
                          (m['receiver_npm'] ?? '').toString().trim();

                      // Pesan grup TIDAK punya penerima. Cabang ini WAJIB
                      // diperiksa lebih dulu: tanpa itu `otherNpm` di bawah
                      // akan bernilai PENGIRIMNYA, sehingga setiap pesan grup
                      // tampil sebagai percakapan pribadi dengan orang itu.
                      if (receiver.isEmpty) {
                        final roomId = (m['room_id'] ?? '').toString().trim();
                        if (roomId.isNotEmpty) {
                          groupLastMessageMap.putIfAbsent(roomId, () => m);

                          // Hanya dihitung bila daftar grup sudah termuat.
                          // Tanpa penjagaan ini, `lastReadAt` yang belum
                          // diketahui akan membuat SELURUH pesan grup
                          // dianggap belum dibaca dan lencana melonjak
                          // sekejap sebelum daftar grupnya tiba.
                          final readAt = _lastReadAtFor(roomId);
                          if (sender != myCleanNpm &&
                              readAt != null &&
                              ChatService.groupUnreadCount(
                                    [m],
                                    myNpm: myCleanNpm,
                                    lastReadAt: readAt,
                                  ) >
                                  0) {
                            groupUnreadCounts[roomId] =
                                (groupUnreadCounts[roomId] ?? 0) + 1;
                          }
                        }
                        continue;
                      }

                      final otherNpm =
                          (sender == myCleanNpm) ? receiver : sender;

                      if (otherNpm.isEmpty) continue;

                      if (!lastMessageMap.containsKey(otherNpm)) {
                        lastMessageMap[otherNpm] = m;
                      }

                      if (receiver == myCleanNpm && m['is_read'] == false) {
                        unreadCounts[otherNpm] =
                            (unreadCounts[otherNpm] ?? 0) + 1;
                      }
                    }

                    final sortedContacts =
                        List<Map<String, dynamic>>.from(contacts);
                    sortedContacts.sort((a, b) {
                      final npmA = (a['npm'] ?? '').toString().trim();
                      final npmB = (b['npm'] ?? '').toString().trim();

                      final msgA = lastMessageMap[npmA];
                      final msgB = lastMessageMap[npmB];

                      final timeA = msgA != null
                          ? DateTime.tryParse(msgA['created_at'] ?? '')
                          : null;
                      final timeB = msgB != null
                          ? DateTime.tryParse(msgB['created_at'] ?? '')
                          : null;

                      if (timeA != null && timeB != null) {
                        return timeB.compareTo(timeA);
                      } else if (timeA != null) {
                        return -1;
                      } else if (timeB != null) {
                        return 1;
                      } else {
                        final nameA = (a['name'] ?? '').toString();
                        final nameB = (b['name'] ?? '').toString();
                        return nameA
                            .toLowerCase()
                            .compareTo(nameB.toLowerCase());
                      }
                    });

                    // Saring sesuai kata kunci pencarian (nama / User ID / peran)
                    final query = _chatSearchQuery.trim().toLowerCase();
                    final visibleContacts = query.isEmpty
                        ? sortedContacts
                        : sortedContacts.where((c) {
                            final name =
                                (c['name'] ?? '').toString().toLowerCase();
                            final npm =
                                (c['npm'] ?? '').toString().toLowerCase();
                            final role =
                                (c['role'] ?? '').toString().toLowerCase();
                            return name.contains(query) ||
                                npm.contains(query) ||
                                role.contains(query);
                          }).toList();

                    final visibleGroups = query.isEmpty
                        ? _groups
                        : _groups
                            .where((g) => g.name.toLowerCase().contains(query))
                            .toList();

                    // Obrolan pribadi dan grup disatukan ke SATU daftar yang
                    // diurutkan waktu, seperti WhatsApp — bukan dua bagian
                    // terpisah yang masing-masing berurut sendiri.
                    final entries = <_ChatEntry>[];
                    for (final c in visibleContacts) {
                      final contactNpm = (c['npm'] ?? '').toString().trim();
                      final msg = lastMessageMap[contactNpm];
                      entries.add(_ChatEntry(
                        contact: c,
                        lastMessage: msg,
                        unread: unreadCounts[contactNpm] ?? 0,
                        lastTime: msg != null
                            ? DateTime.tryParse(msg['created_at'] ?? '')
                            : null,
                      ));
                    }
                    for (final g in visibleGroups) {
                      final msg = groupLastMessageMap[g.roomId];
                      entries.add(_ChatEntry(
                        group: g,
                        lastMessage: msg,
                        unread: groupUnreadCounts[g.roomId] ?? 0,
                        // Grup tanpa pesan tetap punya waktu: waktu dibuat.
                        lastTime: msg != null
                            ? DateTime.tryParse(msg['created_at'] ?? '')
                            : g.createdAt,
                      ));
                    }

                    entries.sort((a, b) {
                      final ta = a.lastTime;
                      final tb = b.lastTime;
                      if (ta != null && tb != null) return tb.compareTo(ta);
                      if (ta != null) return -1;
                      if (tb != null) return 1;
                      return a.title
                          .toLowerCase()
                          .compareTo(b.title.toLowerCase());
                    });

                    // ── Pengelompokan menjadi tab ────────────────────────
                    // Kontak dipecah ke tab per semester, dan di dalam satu
                    // tab semester dipisah lagi per program studi. Aturan
                    // pengelompokannya tinggal di lib/utils/chat_semester.dart
                    // supaya bisa dikunci unit test; di sini hanya penataan
                    // tab beserta barisnya.
                    //
                    // `entries` sudah berurut waktu, dan urutan itu tetap
                    // dipertahankan di dalam tiap kelompok — yang terakhir
                    // mengobrol tetap di paling atas.
                    final groupEntries = <_ChatEntry>[];

                    // Dihitung SEKALI untuk seluruh daftar, bukan per kontak:
                    // satu build harus memakai satu tanggal. Kalau tidak, dua
                    // orang bersebelahan bisa diklasifikasi berbeda saat build
                    // berjalan tepat melewati pergantian tahun ajaran.
                    final saat = DateTime.now();

                    final infoTab = <String, TabObrolan>{};
                    final isiTab = <String, List<_BarisKontak>>{};

                    // Keterangan kelas tiap kontak, dipakai tab "Terbaru".
                    final keteranganKontak = <String, String>{};

                    for (var i = 0; i < entries.length; i++) {
                      final e = entries[i];
                      // Grup tidak punya NIM maupun angkatan, jadi ia tidak
                      // ikut dikelompokkan; tabnya disusun sendiri di bawah.
                      if (e.isGroup) {
                        groupEntries.add(e);
                        continue;
                      }
                      final npm = (e.contact!['npm'] ?? '').toString().trim();
                      // Prodi dari cache `members` dipakai bila sudah ada;
                      // bila belum, kelompokKontak menebaknya dari kode di
                      // NIM sehingga kontak tidak pernah hilang dari daftar.
                      final kelompok = kelompokKontak(
                        npm: npm,
                        prodi: ChatService.getProdi(npm),
                        saat: saat,
                      );
                      infoTab[kelompok.tab.kunci] = kelompok.tab;
                      keteranganKontak[npm] = kelompok.keterangan;
                      (isiTab[kelompok.tab.kunci] ??= <_BarisKontak>[]).add(
                        _BarisKontak(
                          entri: e,
                          subJudul: kelompok.subJudul,
                          urutanSub: kelompok.urutanSub,
                          keterangan: kelompok.keterangan,
                          // Urutan waktu aslinya ikut dibawa: di dalam satu
                          // tab, prodi yang menentukan urutan kelompok dan
                          // waktu menjadi penentu kedua di dalamnya.
                          indeks: i,
                        ),
                      );
                    }

                    final daftarTab = <_TabObrolan>[];

                    // Tab "Terbaru" — daftar obrolan ala WhatsApp, dan
                    // sengaja paling kiri karena inilah yang paling sering
                    // dibuka. Isinya seluruh percakapan (grup maupun pribadi)
                    // yang SUDAH ada pesannya, berurut waktu; yang belum
                    // pernah mengobrol tidak ikut, sebab namanya bukan
                    // "Seluruh Kontak" dan orangnya tetap terjangkau lewat
                    // tab semester. Tiap baris membawa keterangan kelasnya,
                    // supaya di daftar campuran ini tetap jelas siapa dia.
                    final terbaru = entries
                        .where((e) => e.isGroup || e.lastMessage != null)
                        .map((e) => _ChatBaris.entri(
                              e,
                              keterangan: e.isGroup
                                  ? null
                                  : keteranganKontak[(e.contact!['npm'] ?? '')
                                      .toString()
                                      .trim()],
                            ))
                        .toList();
                    if (terbaru.isNotEmpty) {
                      daftarTab.add(_TabObrolan(
                        kunci: 'terbaru',
                        label: 'Terbaru',
                        keterangan: 'Seluruh obrolan, yang terakhir di atas',
                        urutan: -100,
                        baris: terbaru,
                      ));
                    }

                    // Tab Grup, tepat di kanan "Terbaru", dan hanya muncul
                    // bila pemilik akun memang tergabung di sebuah grup.
                    if (groupEntries.isNotEmpty) {
                      daftarTab.add(_TabObrolan(
                        kunci: 'grup',
                        label: 'Grup',
                        keterangan: 'Obrolan grup yang Anda ikuti',
                        urutan: 0,
                        baris: groupEntries.map(_ChatBaris.entri).toList(),
                      ));
                    }

                    final kunciKontak = isiTab.keys.toList()
                      ..sort((a, b) =>
                          infoTab[a]!.urutan.compareTo(infoTab[b]!.urutan));

                    for (final kunci in kunciKontak) {
                      final anggota = isiTab[kunci]!;
                      // Disortir di sini, BUKAN diandalkan pada urutan
                      // kedatangan: kalau tidak, prodi yang terakhir
                      // mengobrol akan melompat ke atas dan urutan S1-lalu-KP
                      // tidak lagi pasti.
                      anggota.sort((a, b) => a.urutanSub != b.urutanSub
                          ? a.urutanSub - b.urutanSub
                          : a.indeks - b.indeks);

                      // Sub-judul dibuat HANYA untuk tab yang memuat lebih dari
                      // satu program studi (tab semester). Tab S2, Alumni, dan
                      // Dosen & Staf isinya satu kelompok, jadi memecahnya
                      // hanya menambah baris tanpa keterangan baru.
                      final jumlahSub = <String, int>{};
                      for (final b in anggota) {
                        final sub = b.subJudul;
                        if (sub == null) continue;
                        jumlahSub[sub] = (jumlahSub[sub] ?? 0) + 1;
                      }

                      final baris = <_ChatBaris>[];
                      String? subTerakhir;
                      for (final b in anggota) {
                        final sub = b.subJudul;
                        if (sub != null && sub != subTerakhir) {
                          baris.add(_ChatBaris.judul(sub, jumlahSub[sub] ?? 0));
                          subTerakhir = sub;
                        }
                        baris.add(_ChatBaris.entri(b.entri,
                            keterangan: b.keterangan));
                      }

                      daftarTab.add(_TabObrolan(
                        kunci: kunci,
                        label: infoTab[kunci]!.label,
                        keterangan: infoTab[kunci]!.keterangan,
                        urutan: infoTab[kunci]!.urutan,
                        baris: baris,
                      ));
                    }

                    if (daftarTab.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                query.isEmpty
                                    ? Icons.forum_outlined
                                    : Icons.search_off_rounded,
                                size: 48,
                                color: FeedPalette.textMuted,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                query.isEmpty
                                    ? 'Belum ada obrolan.\nKetuk ikon di kanan atas untuk membuat grup.'
                                    : 'Tidak ada obrolan bernama "$_chatSearchQuery".',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: FeedPalette.textSecondary),
                              ),
                            ],
                          ),
                        ),
                      );
                    }

                    // Tab yang sedang dibuka: pilihan pemakai bila tabnya
                    // masih ada; kalau tidak — mis. seluruh isinya tersaring
                    // pencarian — tab pertama yang tersisa.
                    final tabAktif = daftarTab.firstWhere(
                      (t) => t.kunci == _kunciTabObrolan,
                      orElse: () => daftarTab.first,
                    );

                    return Column(
                      children: [
                        _buildBarisPilTab(daftarTab, tabAktif.kunci),
                        _buildKeteranganTab(tabAktif),
                        Divider(height: 1, color: FeedPalette.borderSoft),
                        Expanded(
                          // Geseran mendatar berpindah tab, sama seperti
                          // mengetuk pilnya. Daftar di dalamnya tetap
                          // menerima geseran tegak seperti biasa — kedua arah
                          // tidak rebutan.
                          child: GestureDetector(
                            onHorizontalDragEnd: (d) =>
                                _geserTabKeSamping(d, daftarTab),
                            child: ListView.separated(
                              // Kunci per tab: menggulir di satu tab tidak
                              // menggeser posisi gulir tab lain, dan posisinya
                              // tetap saat pemakai kembali ke tab itu.
                              key: PageStorageKey<String>(
                                  'obrolan-${tabAktif.kunci}'),
                              padding: EdgeInsets.only(
                                  bottom: dockClearance(context)),
                              itemCount: tabAktif.baris.length,
                              // Garis pemisah HANYA di antara dua baris
                              // obrolan. Di tepi sub-judul ia cuma menambah
                              // garis yang beradu dengan bidangnya sendiri.
                              separatorBuilder: (_, i) =>
                                  (tabAktif.baris[i].judul != null ||
                                          tabAktif.baris[i + 1].judul != null)
                                      ? const SizedBox.shrink()
                                      : const Divider(height: 1, indent: 72),
                              itemBuilder: (context, i) {
                                final baris = tabAktif.baris[i];
                                if (baris.judul != null) {
                                  return _buildSubJudulProdi(baris);
                                }

                                final entry = baris.entri!;
                                if (entry.isGroup)
                                  return _buildGroupChatTile(entry);

                                // Keterangan kelas digambar HANYA di tab
                                // "Terbaru" — di sana seluruh kelompok
                                // bercampur satu daftar, jadi "ini semester
                                // berapa" adalah pertanyaan yang wajar dan
                                // jawabannya tidak ada di pil mana pun. Di
                                // tab per semester, pilnya sudah menjawabnya.
                                final keteranganBaris =
                                    tabAktif.kunci == 'terbaru'
                                        ? (baris.keterangan ?? '')
                                        : '';

                                final c = entry.contact!;
                                final name = c['name'] ?? 'Civitas';
                                final userId =
                                    (c['npm'] ?? '-').toString().trim();
                                final unread = entry.unread;
                                final lastMsg = entry.lastMessage;

                                String subtitleText =
                                    'Ketuk untuk memulai obrolan';
                                IconData? prefixIcon;
                                DateTime? lastTime;

                                if (lastMsg != null) {
                                  lastTime = DateTime.tryParse(
                                      lastMsg['created_at'] ?? '');
                                  final isMe = (lastMsg['sender_npm'] ?? '')
                                          .toString()
                                          .trim() ==
                                      myCleanNpm;
                                  final isDeleted =
                                      lastMsg['is_deleted'] == true;
                                  final content = (lastMsg['content'] ?? '')
                                      .toString()
                                      .trim();
                                  final attachType =
                                      (lastMsg['attachment_type'] ?? '')
                                          .toString();

                                  if (isDeleted) {
                                    subtitleText = isMe
                                        ? 'Anda menghapus pesan ini'
                                        : 'Pesan telah dihapus';
                                  } else if (attachType == 'sticker') {
                                    // Diperiksa SEBELUM `content`, bukan sesudahnya:
                                    // pada pesan stiker `content` berisi kata "Stiker"
                                    // supaya aplikasi versi lama menampilkan sesuatu
                                    // yang masuk akal, jadi cabang `content` akan
                                    // menang dan ikonnya tidak pernah muncul.
                                    subtitleText =
                                        isMe ? 'Anda: Stiker' : 'Stiker';
                                    prefixIcon = Icons.emoji_emotions_outlined;
                                  } else if (attachType == 'location') {
                                    // SENGAJA tidak memakai `content`, yang pada pesan
                                    // lokasi berisi "lat,lng". Berbagi lokasi punya
                                    // tarik-otomatis 2 jam demi privasi, dan tarikan
                                    // itu hanya berlaku di dalam ruang obrolan —
                                    // koordinat yang terlanjur disalin ke daftar ini
                                    // akan bertahan di layar beranda, membatalkan
                                    // fitur itu tanpa satu pun galat muncul.
                                    subtitleText =
                                        isMe ? 'Anda: [Lokasi]' : '[Lokasi]';
                                    prefixIcon = Icons.location_on_rounded;
                                  } else if (attachType == 'produk') {
                                    // Isi kartu barang sudah berbunyi
                                    // "nama — harga", jadi cukup ditampilkan
                                    // apa adanya dengan ikon penandanya.
                                    subtitleText = content.isEmpty
                                        ? (isMe ? 'Anda: Barang' : 'Barang')
                                        : (isMe ? 'Anda: $content' : content);
                                    prefixIcon = Icons.sell_outlined;
                                  } else if (content.isNotEmpty) {
                                    subtitleText =
                                        isMe ? 'Anda: $content' : content;
                                  } else if (attachType.isNotEmpty) {
                                    final attachLabel = attachType == 'image'
                                        ? 'Foto'
                                        : (attachType == 'location'
                                            ? 'Lokasi'
                                            : 'Dokumen');
                                    subtitleText = isMe
                                        ? 'Anda: [$attachLabel]'
                                        : '[$attachLabel]';
                                    prefixIcon = attachType == 'image'
                                        ? Icons.camera_alt_rounded
                                        : (attachType == 'location'
                                            ? Icons.location_on_rounded
                                            : Icons.insert_drive_file_rounded);
                                  }
                                }

                                return ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 4),
                                  // Tiga baris (keterangan, nama, cuplikan
                                  // pesan) membuat foto profilnya sejajar
                                  // dengan baris pertama, bukan di tengah —
                                  // itu yang membuat keterangan di atas nama
                                  // terbaca sebagai bagian dari baris ini.
                                  isThreeLine: keteranganBaris.isNotEmpty,
                                  // Ketuk fotonya untuk melihat foto profilnya —
                                  // perlakuan yang sama dengan komentar, linimasa,
                                  // dan profil penjual BUMK.
                                  leading: UserAvatar(
                                    npm: userId,
                                    name: name.toString(),
                                    radius: 24,
                                    previewable: true,
                                    previewSubtitle: 'User ID: $userId',
                                  ),
                                  title: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (keteranganBaris.isNotEmpty)
                                        Text(
                                          keteranganBaris,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: FeedPalette.accent,
                                          ),
                                        ),
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Row(
                                              children: [
                                                Flexible(
                                                  child: Text(
                                                    name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontWeight: unread > 0
                                                          ? FontWeight.bold
                                                          : FontWeight.w600,
                                                      fontSize: 15,
                                                    ),
                                                  ),
                                                ),
                                                // Lencana centang biru untuk dosen dan
                                                // staf: penanda yang sama dengan yang
                                                // dipakai di linimasa dan kepala ruang
                                                // obrolan, supaya artinya konsisten.
                                                if (ChatService.isVerifiedUser(
                                                    c['role']?.toString(),
                                                    userId)) ...[
                                                  const SizedBox(width: 4),
                                                  Icon(Icons.verified,
                                                      size: 15,
                                                      color:
                                                          FeedPalette.accent),
                                                ],
                                              ],
                                            ),
                                          ),
                                          if (lastTime != null)
                                            Text(
                                              _formatChatTime(lastTime),
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: unread > 0
                                                    ? FeedPalette.accent
                                                    : FeedPalette.textMuted,
                                                fontWeight: unread > 0
                                                    ? FontWeight.bold
                                                    : FontWeight.normal,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  subtitle: Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Row(
                                      children: [
                                        if (prefixIcon != null) ...[
                                          Icon(prefixIcon,
                                              size: 14,
                                              color: FeedPalette.textMuted),
                                          const SizedBox(width: 4),
                                        ],
                                        Expanded(
                                          child: Text(
                                            subtitleText,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: unread > 0
                                                  ? FeedPalette.textPrimary
                                                  : FeedPalette.textSecondary,
                                              fontWeight: unread > 0
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                            ),
                                          ),
                                        ),
                                        if (unread > 0)
                                          Container(
                                            margin:
                                                const EdgeInsets.only(left: 8),
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF25D366),
                                              borderRadius:
                                                  BorderRadius.circular(10),
                                            ),
                                            child: Text(
                                              '$unread',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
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
                                    ).then((_) => _refreshContacts());
                                  },
                                );
                              },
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
        ],
      ),
    );
  }

  /// Baris pil tab di atas daftar obrolan: Grup, tiap semester, S2, Dosen &
  /// Staf, dan Alumni paling kanan.
  ///
  /// Digulir mendatar karena jumlahnya lebih lebar dari layar HP (delapan pil
  /// untuk akun dengan grup dan seluruh jenjang). Pil aktif digeser ke tengah
  /// setiap kali dipilih — termasuk saat dipilih lewat geseran daftarnya — agar
  /// penanda "Anda sedang di mana" tidak pernah tertinggal di luar layar.
  Widget _buildBarisPilTab(List<_TabObrolan> daftarTab, String kunciAktif) {
    return SizedBox(
      height: 58,
      child: ListView.separated(
        controller: _tabPilCtrl,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
        itemCount: daftarTab.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final t = daftarTab[i];
          return _buildPilTab(t, t.kunci == kunciAktif);
        },
      ),
    );
  }

  /// Satu pil tab. Pil aktif terisi gradasi biru LAIFA; yang tidak aktif
  /// berwarna satu tingkat di atas kanvas dengan tepi tipis — supaya yang
  /// sedang dibuka menonjol tanpa perlu garis tebal.
  Widget _buildPilTab(_TabObrolan tab, bool aktif) {
    // Gradasi terang tidak bisa dipakai di mode gelap: biru tuanya menyatu
    // dengan kanvas. Pasangan gelapnya karena itu dinaikkan secukupnya —
    // TIDAK lebih terang dari ini, sebab teks pil aktif berwarna putih dan
    // ujung gradasi yang terlalu terang menurunkannya ke bawah ambang 4.5:1.
    final gradien = FeedPalette.isDark
        ? const [Color(0xFF1B4FD1), Color(0xFF2F6FEA)]
        : const [Color(0xFF0D47A1), Color(0xFF1E63E9)];

    return GestureDetector(
      key: _kunciPilTab.putIfAbsent(tab.kunci, () => GlobalKey()),
      onTap: () => _pilihTabObrolan(tab.kunci),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: aktif
              ? LinearGradient(
                  colors: gradien,
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: aktif ? null : FeedPalette.surfaceHigh,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: aktif ? Colors.transparent : FeedPalette.border,
          ),
          boxShadow: aktif
              ? [
                  BoxShadow(
                    color: gradien.first.withValues(alpha: 0.32),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tab.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: aktif ? FontWeight.bold : FontWeight.w600,
                color: aktif ? Colors.white : FeedPalette.textSecondary,
              ),
            ),
            const SizedBox(width: 8),
            // Pada pil aktif angkanya ditaruh di pil PUTIH, bukan di putih
            // transparan: putih transparan di atas gradasi terang menyisakan
            // angka putih yang nyaris tak terbaca.
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: aktif ? Colors.white : FeedPalette.accentSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '${tab.jumlah}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.bold,
                  color: aktif ? gradien.first : FeedPalette.accent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Keterangan tab yang sedang dibuka, mis. "Angkatan 2025" atau kedua batas
  /// alumni. Ditaruh di bawah baris pil supaya isi pil tetap ringkas, tanpa
  /// menghilangkan keterangan yang dulu menempel di judul bagian.
  Widget _buildKeteranganTab(_TabObrolan tab) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Text(
        tab.keterangan,
        style: TextStyle(fontSize: 11.5, color: FeedPalette.textMuted),
      ),
    );
  }

  /// Sub-judul program studi di dalam satu tab semester.
  ///
  /// Batang aksen di kiri menggantikan ikon: tiap tab semester punya dua
  /// sub-judul (S1 dan KP) yang berdampingan, dan ikon besar di masing-masing
  /// membuatnya terbaca seperti bagian tersendiri, bukan satu tab yang dibagi
  /// dua.
  Widget _buildSubJudulProdi(_ChatBaris baris) {
    return Container(
      color: FeedPalette.surface,
      padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 15,
            decoration: BoxDecoration(
              color: FeedPalette.accent,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 9),
          Text(
            baris.judul!,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12.5,
              color: FeedPalette.textPrimary,
            ),
          ),
          const Spacer(),
          Text(
            '${baris.jumlah} orang',
            style: TextStyle(fontSize: 11, color: FeedPalette.textMuted),
          ),
        ],
      ),
    );
  }

  /// Pindah tab karena pilnya diketuk, lalu geser pil itu ke tengah layar.
  void _pilihTabObrolan(String kunci) {
    setState(() => _kunciTabObrolan = kunci);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final konteks = _kunciPilTab[kunci]?.currentContext;
      if (konteks == null || !mounted) return;
      Scrollable.ensureVisible(
        konteks,
        alignment: 0.5,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  /// Pindah tab karena daftarnya digeser mendatar.
  ///
  /// Ambang kecepatannya sengaja dipasang: geseran tegak yang sedikit miring
  /// tidak boleh ikut memindahkan tab, sebab daftar ini memang digulir tegak
  /// jauh lebih sering daripada digeser mendatar.
  void _geserTabKeSamping(DragEndDetails detail, List<_TabObrolan> daftarTab) {
    final kecepatan = detail.primaryVelocity ?? 0;
    if (kecepatan.abs() < 180) return;

    final sekarang = daftarTab.indexWhere((t) => t.kunci == _kunciTabObrolan);
    // -1 berarti belum ada pilihan tersimpan (tab pertama sedang tampil).
    final posisi = sekarang < 0 ? 0 : sekarang;
    // Geser ke kiri (kecepatan negatif) membuka tab di sebelah kanannya.
    final tujuan = kecepatan < 0 ? posisi + 1 : posisi - 1;
    if (tujuan < 0 || tujuan >= daftarTab.length) return;

    _pilihTabObrolan(daftarTab[tujuan].kunci);
  }

  /// Baris daftar obrolan untuk sebuah grup.
  ///
  /// Susunannya sengaja dibuat kembar dengan baris obrolan pribadi di atas —
  /// termasuk warna pil hijau dan ukuran avatar — supaya keduanya terbaca
  /// sebagai satu daftar, bukan dua jenis baris yang berbeda.
  Widget _buildGroupChatTile(_ChatEntry entry) {
    final group = entry.group!;
    final lastMsg = entry.lastMessage;
    final unread = entry.unread;

    String subtitleText = '${group.memberCount} anggota • ketuk untuk mulai';
    IconData? prefixIcon;

    if (lastMsg != null) {
      final isMe = (lastMsg['sender_npm'] ?? '').toString().trim() ==
          widget.currentUserId.trim();
      final isDeleted = lastMsg['is_deleted'] == true;
      final content = (lastMsg['content'] ?? '').toString().trim();
      final attachType = (lastMsg['attachment_type'] ?? '').toString();

      // Nama pengirim ditampilkan di depan isi pesan — sama seperti WhatsApp,
      // supaya jelas siapa yang terakhir bicara di grup.
      final senderLabel = isMe
          ? 'Anda'
          : FeedScreenState.extractFirstName(
              (lastMsg['sender_name'] ?? '').toString());

      if (isDeleted) {
        subtitleText = '$senderLabel menghapus pesan';
      } else if (attachType == 'sticker') {
        // Diperiksa sebelum `content` — alasannya sama dengan baris obrolan
        // pribadi di atas.
        subtitleText = '$senderLabel: Stiker';
        prefixIcon = Icons.emoji_emotions_outlined;
      } else if (attachType == 'location') {
        // Sama seperti di daftar obrolan pribadi: `content` pada pesan lokasi
        // berisi koordinat, jadi tidak boleh dipakai sebagai pratinjau.
        subtitleText = '$senderLabel: [Lokasi]';
        prefixIcon = Icons.location_on_rounded;
      } else if (attachType == 'produk') {
        // Sama seperti di daftar obrolan pribadi: isi kartu barang sudah
        // berbunyi "nama — harga".
        subtitleText =
            content.isEmpty ? '$senderLabel: Barang' : '$senderLabel: $content';
        prefixIcon = Icons.sell_outlined;
      } else if (content.isNotEmpty) {
        subtitleText = '$senderLabel: $content';
      } else if (attachType.isNotEmpty) {
        final attachLabel = attachType == 'image'
            ? 'Foto'
            : (attachType == 'location' ? 'Lokasi' : 'Dokumen');
        subtitleText = '$senderLabel: [$attachLabel]';
        prefixIcon = attachType == 'image'
            ? Icons.camera_alt_rounded
            : (attachType == 'location'
                ? Icons.location_on_rounded
                : Icons.insert_drive_file_rounded);
      }
    }

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      leading:
          GroupAvatar(name: group.name, photoUrl: group.photoUrl, radius: 24),
      title: Row(
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight:
                          unread > 0 ? FontWeight.bold : FontWeight.w600,
                      fontSize: 15,
                      color: FeedPalette.textPrimary,
                    ),
                  ),
                ),
                if (group.isAdmin) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: FeedPalette.accentSoft,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Admin',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: FeedPalette.accent,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (entry.lastTime != null)
            Text(
              _formatChatTime(entry.lastTime),
              style: TextStyle(
                fontSize: 11,
                color: unread > 0 ? FeedPalette.accent : FeedPalette.textMuted,
                fontWeight: unread > 0 ? FontWeight.bold : FontWeight.normal,
              ),
            ),
        ],
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(
          children: [
            if (prefixIcon != null) ...[
              Icon(prefixIcon, size: 14, color: FeedPalette.textMuted),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(
                subtitleText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  color: unread > 0
                      ? FeedPalette.textPrimary
                      : FeedPalette.textSecondary,
                  fontWeight: unread > 0 ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
            ),
            if (unread > 0)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  // Dibatasi: jumlah pesan yang diunduh dibatasi 200 per
                  // siklus polling, jadi angka di atas itu tidak akurat —
                  // lebih baik menampilkan "99+" daripada angka yang salah.
                  unread > 99 ? '99+' : '$unread',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChatRoomScreen(
              myNpm: widget.currentUserId,
              myName: widget.currentUserName,
              groupRoomId: group.roomId,
              groupName: group.name,
              groupPhotoUrl: group.photoUrl,
              groupMemberCount: group.memberCount,
            ),
          ),
        ).then((_) => _refreshContacts());
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    // Linimasa mengikuti mode terang/gelap aplikasi. `Theme.of` di sini
    // mendaftarkan ketergantungan pada tema aplikasi, jadi sakelar mode gelap
    // di Pengaturan Tampilan langsung membangun ulang layar ini.
    //
    // Wajib dipanggil SEBELUM Scaffold di bawah: warna kanvas, dock, dan
    // seluruh anaknya membaca getter FeedPalette saat dibangun.
    FeedPalette.applyBrightness(Theme.of(context).brightness);

    return PopScope(
      canPop: _currentNavIndex == 0,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) return;
        if (_currentNavIndex != 0) {
          setState(() {
            _currentNavIndex = 0;
          });
        }
      },
      child: Scaffold(
        backgroundColor: FeedPalette.canvas,
        // Isi tab dibiarkan memanjang ke bawah sampai tepi layar supaya lewat
        // di balik pil kaca dock dan blur-nya benar-benar bekerja. Konsekuensi
        // yang wajib diingat: tiap daftar di dalam tab harus memakai
        // dockClearance() sebagai padding bawah — lihat dock_metrics.dart.
        extendBody: true,
        body: Column(
          children: [
            if (_isPublishingPost)
              LinearProgressIndicator(
                  value: _uploadProgress,
                  color: const Color(0xFF10B981),
                  minHeight: 3),
            Expanded(
              child: IndexedStack(
                index: _currentNavIndex,
                children: [
                  // Tab 0: Beranda
                  feedScoped(
                      context,
                      Column(
                        children: [
                          _buildGreetingAndSearchHeader(),
                          _buildCategoryPills(),
                          Divider(height: 1, color: FeedPalette.borderSoft),
                          Expanded(
                              child: _buildBerandaBody(onlySharedLinks: false)),
                        ],
                      )),
                  // Tab 1: Chat (Hanya dibangun saat dikunjungi)
                  _visitedTabs.contains(1)
                      ? feedScoped(context, _buildChatTabView())
                      : const SizedBox.shrink(),
                  // Tab 2: Shared
                  _visitedTabs.contains(2)
                      ? feedScoped(
                          context,
                          Column(
                            children: [
                              Container(
                                color: FeedPalette.surface,
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                child: Row(
                                  children: [
                                    Icon(Icons.share_outlined,
                                        color: FeedPalette.accent),
                                    const SizedBox(width: 8),
                                    const Text(
                                        'Linimasa Tautan & Video Bersama',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14)),
                                  ],
                                ),
                              ),
                              const Divider(height: 1),
                              Expanded(
                                  child:
                                      _buildBerandaBody(onlySharedLinks: true)),
                            ],
                          ))
                      : const SizedBox.shrink(),
                  // Tab 3: Grup
                  _visitedTabs.contains(3)
                      ? feedScoped(context, _buildGrupTabView())
                      : const SizedBox.shrink(),
                  // Tab 4: BUMK
                  // Sengaja TIDAK dibungkus feedScoped: layar ini terang
                  // tersendiri, lihat catatan di theme/feed_palette.dart.
                  _visitedTabs.contains(4)
                      ? BumkMarketplaceScreen(
                          key: _bumkKey,
                          currentUserId: widget.currentUserId,
                          currentUserName: widget.currentUserName,
                          currentUserRole: widget.currentUserRole,
                        )
                      : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _buildMacDock(),
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            if (_currentNavIndex == 4) {
              _bumkKey.currentState?.showSellProductSheet();
            } else {
              _handleCreatePostTap(initialCategory: _effectiveInitialCategory);
            }
          },
          backgroundColor: FeedPalette.accentSolid,
          foregroundColor: Colors.white,
          elevation: 6,
          shape: const CircleBorder(),
          child: const Icon(Icons.add, size: 28),
        ),
      ),
    );
  }

  /// Dock ala macOS: pil kaca yang mengambang dengan margin, bukan bar
  /// bergradasi selebar layar. Isi tab lewat di baliknya (Scaffold memakai
  /// `extendBody`), jadi blur-nya benar-benar mengaburkan konten yang bergulir,
  /// bukan latar yang rata. Tepinya cukup digaris tipis putih — pola yang sama
  /// dengan dock asli.
  ///
  /// Empat hal ditambahkan karena tidak semua perangkat secerdas kursor
  /// macOS: nama tab yang tetap terbaca — tapi lewat tooltip, bukan huruf di
  /// bawah ikon, sebab baris label itulah yang dulu menahan ikonnya tetap
  /// kecil; titik penanda tab aktif ala "aplikasi sedang berjalan"; getaran
  /// halus saat berpindah tab; dan pembesaran ikon saat kursor menyorot, yang
  /// di web/PWA justru menghidupkan kembali perilaku asli dock macOS (lihat
  /// `_DockItem`).
  ///
  /// Karena dock mengambang di atas konten, setiap daftar di dalam tab wajib
  /// menyisakan `dockClearance(context)` di bawahnya. Ukuran, palet, dan aturan
  /// itu tinggal di widgets/dock_metrics.dart.
  Widget _buildMacDock() {
    // Bentuk kacanya ada di MacDockShell. Jangan menyisipkan pembungkus yang
    // mengisi ruang di antara shell dan isinya — slot bottomNavigationBar
    // setinggi layar penuh, dan itu pernah membuat pilnya tampil di tengah.
    return MacDockShell(
      child: Row(
        children: [
          Expanded(
            child: _DockItem(
              label: 'Beranda',
              icon: Icons.home_rounded,
              imagePath: 'assets/images/widget_bottom_bar/beranda.png',
              isSelected: _currentNavIndex == 0,
              onTap: () => _selectTab(0),
            ),
          ),
          Expanded(
            child: StreamBuilder<int>(
              stream: _navChatStream,
              // Nilai awal dari cache, alasan yang sama dengan daftar chat.
              initialData:
                  ChatLiveService.daftar(widget.currentUserId).angkaSekarang,
              builder: (context, snapshot) {
                // Angkanya kini datang sudah jadi dari ChatListLive: pesan grup
                // tidak punya satu penerima, jadi tidak bisa lagi dihitung
                // dari daftar pesan seperti sebelumnya.
                return _DockItem(
                  label: 'Chat',
                  icon: Icons.chat_bubble_outline_rounded,
                  activeIcon: Icons.chat_bubble_rounded,
                  imagePath: 'assets/images/widget_bottom_bar/chat.png',
                  badgeCount: snapshot.data ?? 0,
                  isSelected: _currentNavIndex == 1,
                  onTap: () => _selectTab(1),
                );
              },
            ),
          ),
          Expanded(
            child: _DockItem(
              label: 'Shared',
              icon: Icons.share_outlined,
              activeIcon: Icons.share_rounded,
              imagePath: 'assets/images/widget_bottom_bar/shared.png',
              isSelected: _currentNavIndex == 2,
              onTap: () => _selectTab(2),
            ),
          ),
          Expanded(
            child: _DockItem(
              label: 'Grup',
              icon: Icons.groups_outlined,
              activeIcon: Icons.groups_rounded,
              imagePath: 'assets/images/widget_bottom_bar/grup.png',
              isSelected: _currentNavIndex == 3,
              onTap: () => _selectTab(3),
            ),
          ),
          Expanded(
            child: _DockItem(
              label: 'BUMK',
              icon: Icons.storefront_outlined,
              activeIcon: Icons.storefront_rounded,
              imagePath: 'assets/images/widget_bottom_bar/bumk.png',
              isSelected: _currentNavIndex == 4,
              onTap: () => _selectTab(4),
            ),
          ),
        ],
      ),
    );
  }

  /// Pindah tab dari dock. Getaran hanya saat tab benar-benar berpindah;
  /// menekan tab yang sedang aktif tak perlu terasa.
  void _selectTab(int index) {
    final berpindah = _currentNavIndex != index;
    if (berpindah) HapticFeedback.selectionClick();
    if (berpindah) {
      // Kartu yang tadinya terlihat tidak sedang terlihat lagi: hitungan
      // kediamannya harus berhenti, dan jejak yang tertunda ditulis sekarang.
      _batalkanSemuaDwell();
      if (_currentNavIndex == 0) {
        unawaited(_seenService?.flush() ?? Future<void>.value());
      }
    }
    setState(() {
      _currentNavIndex = index;
      _visitedTabs.add(index);
    });
  }
}

/// Satu tab di dalam dock.
///
/// Dibuat widget sendiri, bukan method di _FeedScreenState, karena status
/// hover harus lokal. Kalau disimpan di State induk, setiap kursor masuk atau
/// keluar dock akan membangun ulang seluruh layar linimasa beserta kelima
/// tabnya — mahal, dan di web justru terasa karena kursor menyapu dock.
class _DockItem extends StatefulWidget {
  const _DockItem({
    required this.label,
    required this.icon,
    required this.isSelected,
    required this.onTap,
    this.activeIcon,
    this.imagePath,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData? activeIcon;
  final String? imagePath;
  final int badgeCount;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  State<_DockItem> createState() => _DockItemState();
}

class _DockItemState extends State<_DockItem> {
  /// Hanya pernah true di perangkat berkursor. Di layar sentuh tidak ada event
  /// hover, jadi nilainya tetap false dan tidak ada bedanya dengan sebelumnya.
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    // Nilai dari widget disalin ke variabel lokal lebih dulu: null-nya jadi
    // bisa dipromosikan analyzer, dan isi build di bawah tetap terbaca seperti
    // sebelumnya tanpa "widget." di mana-mana.
    final String label = widget.label;
    final IconData icon = widget.icon;
    final IconData? activeIcon = widget.activeIcon;
    final String? imagePath = widget.imagePath;
    final int badgeCount = widget.badgeCount;
    final bool isSelected = widget.isSelected;

    // Kursor yang menyorot membesarkan ikon — perilaku asli dock macOS, dan
    // satu-satunya bagian dock yang bisa lebih hidup di web/PWA daripada di
    // APK. Tab aktif tetap membesar walau tanpa kursor, sedikit lebih kecil.
    final double iconScale = _isHovered ? 1.20 : (isSelected ? 1.12 : 1.0);
    final bool isEmphasized = isSelected || _isHovered;

    // Nama tab tidak lagi dicetak sebagai huruf di bawah ikon. Yang bicara
    // adalah ikon squircle-nya sendiri, persis dock macOS — dan justru karena
    // baris label itu hilang, ikonnya bisa sebesar 52 px tanpa membuat pilnya
    // tumbuh tinggi. Jangan kembalikan labelnya sebagai teks.
    //
    // Namanya tidak hilang dari aplikasi: ia pindah ke tooltip, yang di
    // perangkat berkursor muncul saat kursor menyorot (seperti label dock
    // macOS) dan di layar sentuh saat ditekan lama. Semantik bawaan Tooltip
    // sekaligus membuat pembaca layar tetap membacakan nama tiap tab.
    return Tooltip(
      message: label,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 150),
      showDuration: const Duration(seconds: 2),
      child: InkWell(
        onTap: widget.onTap,
        mouseCursor: SystemMouseCursors.click,
        // onHover dipakai alih-alih membungkus MouseRegion: hasilnya sama, tapi
        // tidak menambah lapisan widget di atas area sentuh.
        onHover: (hovering) => setState(() => _isHovered = hovering),
        // Sorotan kursor disamakan dengan aksen dock, bukan abu-abu bawaan
        // Material, supaya tidak terlihat seperti tombol biasa.
        hoverColor: kDockAccent.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        splashColor: kDockAccent.withValues(alpha: 0.10),
        highlightColor: kDockAccent.withValues(alpha: 0.06),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            // Padding tetap sama di kedua keadaan: "well" tab aktif hanya
            // menambah lapisan dekorasi, jadi isi tab tidak bergeser.
            // Horizontal sengaja kecil: kolom 1/5 layar di ponsel 320 px hanya
            // menyisakan ~56 px dari padding ini, sedangkan ikonnya 52 px.
            padding: const EdgeInsets.symmetric(
              horizontal: 4,
              vertical: kDockItemPaddingVertical,
            ),
            decoration: BoxDecoration(
              // Well tipis di bawah tab aktif — sinyal kedua setelah ikon yang
              // membesar. Alpha-nya sengaja kecil supaya pil tetap terbaca
              // sebagai kaca, bukan tombol solid.
              color: isSelected
                  ? kDockAccent.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Tab bisa memakai gambar (imagePath) atau ikon Material.
                    // Gambar tampil apa adanya sebagai lencana berwarna; ikon
                    // Material diwarnai slate agar senada dengan pil terang.
                    // Karena gambar tak punya varian outline/isi, penanda tab
                    // aktif dipindah ke pembesaran ikon — setempo dengan well,
                    // sekaligus jadi umpan balik saat kursor menyorot.
                    AnimatedScale(
                      scale: iconScale,
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      child: imagePath != null
                          ? Image.asset(
                              imagePath,
                              width: kDockIconSize,
                              height: kDockIconSize,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.high,
                              errorBuilder: (_, __, ___) => Icon(
                                isSelected ? (activeIcon ?? icon) : icon,
                                color:
                                    isEmphasized ? kDockActive : kDockInactive,
                                // Ikon Material punya jarak sendiri di dalam
                                // glyph-nya, jadi dibuat lebih kecil supaya
                                // bobot optisnya setara gambar lencana.
                                size: kDockIconSize - 6,
                              ),
                            )
                          : Icon(
                              isSelected ? (activeIcon ?? icon) : icon,
                              color: isEmphasized ? kDockActive : kDockInactive,
                              size: kDockIconSize - 6,
                            ),
                    ),
                    if (badgeCount > 0)
                      Positioned(
                        top: -5,
                        right: -8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFEF4444),
                            shape: badgeCount < 10
                                ? BoxShape.circle
                                : BoxShape.rectangle,
                            borderRadius: badgeCount < 10
                                ? null
                                : BorderRadius.circular(10),
                            border: Border.all(color: Colors.white, width: 1.5),
                          ),
                          constraints:
                              const BoxConstraints(minWidth: 18, minHeight: 18),
                          alignment: Alignment.center,
                          child: Text(
                            badgeCount > 99 ? '99+' : '$badgeCount',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              height: 1.0,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: kDockItemGap),
                // Titik penanda tab aktif — peniru indikator "aplikasi sedang
                // berjalan" di dock macOS. Tingginya selalu 4 px dan yang
                // berubah hanya opacity, supaya ikon tidak naik-turun saat
                // berpindah tab.
                AnimatedOpacity(
                  opacity: isSelected ? 1 : 0,
                  duration: const Duration(milliseconds: 240),
                  child: Container(
                    width: kDockDotSize,
                    height: kDockDotSize,
                    decoration: BoxDecoration(
                      color: kDockAccent,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                            color: kDockAccent.withValues(alpha: 0.55),
                            blurRadius: 5),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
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

  /// Menyematkan / melepas sematan kiriman. Hanya dipanggil untuk admin.
  final void Function(String postId, bool pin)? onTogglePin;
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
    this.onTogglePin,
    required this.onOpenComments,
    required this.onOpenFullscreenImage,
    required this.onOpenYoutube,
    required this.onOpenTiktok,
  });

  @override
  State<FeedPostCard> createState() => _FeedPostCardState();
}

class _FeedPostCardState extends State<FeedPostCard>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  bool _isSavingContent = false;

  /// Penghubung posisi pill ke tombol reaksi. LayerLink tidak bergantung pada
  /// sistem koordinat mana pun, sehingga aman meski halaman dialog dibungkus
  /// SafeArea oleh showGeneralDialog.
  final LayerLink _reactionLink = LayerLink();

  /// Popup emoji melayang tepat di atas tombol reaksi, ala Meta.
  ///
  /// Memakai [showGeneralDialog], bukan OverlayEntry mentah: kartu ini hidup di
  /// dalam ListView dan bisa dibuang kapan saja oleh filter pencarian, refresh,
  /// atau penghapusan postingan — Navigator akan membersihkan route-nya sendiri,
  /// sehingga tidak ada pill yatim maupun setState setelah dispose.
  void _showReactionPicker(BuildContext context) {
    const pillHeight = 52.0;

    showGeneralDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: 'Tutup pilihan reaksi',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, __, ___) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, _, __) {
        return CompositedTransformFollower(
          link: _reactionLink,
          // Sembunyikan bila tombol sudah tidak ada (kartu dibuang saat pill terbuka).
          showWhenUnlinked: false,
          // Sudut kiri-bawah pill menempel pada sudut kiri-atas tombol, sehingga
          // pill memanjang ke kanan — tombol reaksi selalu berada di paling kiri.
          targetAnchor: Alignment.topLeft,
          followerAnchor: Alignment.bottomLeft,
          offset: const Offset(0, -8),
          // Halaman dialog menerima constraint ketat seukuran layar. Align
          // melonggarkannya agar Container di bawah ini tetap berukuran pill,
          // bukan dipaksa sebesar layar.
          child: Align(
            alignment: Alignment.bottomLeft,
            child: FadeTransition(
              opacity: anim,
              // Material, bukan Container: InkWell menuntut leluhur Material, dan
              // halaman showGeneralDialog tidak menyediakannya seperti bottom sheet.
              child: Material(
                color: FeedPalette.surfaceHigh,
                elevation: 8,
                borderRadius: BorderRadius.circular(30),
                clipBehavior: Clip.antiAlias,
                child: SizedBox(
                  // Lebar mengikuti isi (bukan dipatok) agar tidak overflow saat
                  // metrik font emoji sedikit berbeda antar perangkat.
                  height: pillHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < kReactionEmojis.length; i++)
                          ScaleTransition(
                            alignment: Alignment.bottomCenter,
                            scale: Tween<double>(begin: 0.2, end: 1).animate(
                              CurvedAnimation(
                                parent: anim,
                                curve: Interval(
                                  (i * 0.07).clamp(0.0, 0.6),
                                  (0.45 + i * 0.07).clamp(0.0, 1.0),
                                  curve: Curves.easeOutBack,
                                ),
                              ),
                            ),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                widget.onApplyReaction(
                                    widget.postId, kReactionEmojis[i]);
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 4),
                                child: Text(kReactionEmojis[i],
                                    style: const TextStyle(fontSize: 24)),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _savePostContentToDevice(
      String? imageUrl, String textContent) async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSavingContent = true);
    try {
      // Minta izin penyimpanan lengkap sebelum menulis ke folder publik.
      await StoragePermissionService.mintaIzin();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      if (imageUrl != null && imageUrl.isNotEmpty) {
        final res = await http.get(Uri.parse(imageUrl));
        if (res.statusCode == 200) {
          final file = await StoragePermissionService.simpanBerkas(
            res.bodyBytes,
            'LAIFA_$timestamp.jpg',
          );
          if (mounted) {
            messenger.showSnackBar(
              SnackBar(content: Text('Gambar disimpan ke: ${file.path}')),
            );
          }
        }
      } else {
        final file = await StoragePermissionService.simpanTeks(
          textContent,
          'LAIFA_$timestamp.txt',
        );
        if (mounted) {
          messenger.showSnackBar(
            SnackBar(content: Text('Teks disimpan ke: ${file.path}')),
          );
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
    final isAuthorMe = authorId == widget.currentUserId;
    final myPhoto =
        Provider.of<AuthService>(context, listen: false).currentPhotoUrl;
    final authorPhoto = isAuthorMe
        ? ((myPhoto != null && myPhoto.isNotEmpty)
            ? myPhoto
            : ChatService.getAvatar(authorId))
        : ChatService.getAvatar(authorId);
    final category = (widget.data['category'] ?? 'Umum').toString();
    final content = (widget.data['content'] ?? '').toString();
    final imageUrl = widget.data['image_url'] as String?;
    final rawImageUrls = widget.data['image_urls'];
    final List<String> allImageUrls = rawImageUrls is List
        ? rawImageUrls
            .map((e) => e.toString())
            .where((e) => e.isNotEmpty)
            .toList()
        : (imageUrl != null && imageUrl.isNotEmpty ? [imageUrl] : []);

    final ytId = FeedScreenState.extractYoutubeId(content);
    final tiktokUrl = FeedScreenState.extractTiktokUrl(content);

    final likes =
        int.tryParse(widget.data['likes_count']?.toString() ?? '0') ?? 0;
    final commentsCount =
        int.tryParse(widget.data['comments_count']?.toString() ?? '0') ?? 0;
    final likedBy = (widget.data['liked_by'] as List<dynamic>?) ?? [];
    final Map<String, dynamic> userReactions =
        Map<String, dynamic>.from(widget.data['user_reactions'] as Map? ?? {});
    final String? myReaction = userReactions[widget.currentUserId] == null
        ? null
        : canonicalReaction(userReactions[widget.currentUserId].toString());
    // Ringkasan ala Facebook: 2 emoji terbanyak + total orang yang bereaksi.
    final Map<String, int> reactionTally = {};
    for (final value in userReactions.values) {
      final key = canonicalReaction(value.toString());
      reactionTally[key] = (reactionTally[key] ?? 0) + 1;
    }
    final reactionTopEmojis = reactionTally.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final timeAgo = widget.formatTimeAgo(widget.data['created_at']);
    final bool isAdminViewer =
        widget.currentUserRole.toLowerCase().contains('admin');
    final bool canDelete = widget.currentUserId == authorId || isAdminViewer;

    // Kartu mengambang, bukan pita selebar layar: ditarik masuk dari tepi
    // (cardInset), bersudut bulat, dan berlatar selapis lebih terang daripada
    // kanvas. Inilah satu-satunya alasan kiriman terasa sebagai bidang
    // tersendiri di tema gelap — garis rambut saja tidak cukup, sebab latar
    // gelap tidak punya bayangan yang bisa memisahkan bidang.
    return Container(
      margin: const EdgeInsets.fromLTRB(
          FeedPalette.cardInset, 0, FeedPalette.cardInset, FeedPalette.cardGap),
      // Gambar kiriman menempel ke tepi kartu, jadi sudut bulatnya harus
      // dipotong di sini. Tanpa ini gambar menonjol keluar dari lengkungan.
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: FeedPalette.surface,
        borderRadius: BorderRadius.circular(FeedPalette.cardRadius),
        border: Border.all(color: FeedPalette.border, width: 0.8),
        boxShadow: FeedPalette.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Pita sematan. Ditaruh di dalam Column kartu (bukan di luar) supaya
          // sudut atasnya ikut terpotong oleh clipBehavior kartu.
          if (widget.data['pinned'] == true)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 7, 12, 7),
              color: FeedPalette.accentSoft,
              child: Row(
                children: [
                  Icon(Icons.push_pin_rounded,
                      size: 13, color: FeedPalette.accent),
                  const SizedBox(width: 6),
                  Text(
                    'Disematkan',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: FeedPalette.accent,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 8, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => SecureAvatarDialog.show(
                    context,
                    name: author,
                    photoUrl: authorPhoto,
                    subtitle: 'User ID: $authorId',
                  ),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: FeedPalette.accentSolid,
                    backgroundImage:
                        (authorPhoto != null && authorPhoto.isNotEmpty)
                            ? NetworkImage(authorPhoto)
                            : null,
                    child: (authorPhoto == null || authorPhoto.isEmpty)
                        ? Text(
                            author.isNotEmpty ? author[0].toUpperCase() : 'U',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold))
                        : null,
                  ),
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
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14,
                                  color: FeedPalette.textPrimary),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (ChatService.isVerifiedUser(
                              widget.data['author_role']?.toString(),
                              authorId)) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.verified,
                                color: FeedPalette.accent, size: 15),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text('$timeAgo • $category',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: FeedPalette.textSecondary)),
                    ],
                  ),
                ),
                if (canDelete)
                  PopupMenuButton<String>(
                    icon: Icon(Icons.more_horiz_rounded,
                        size: 20, color: FeedPalette.textSecondary),
                    onSelected: (val) {
                      if (val == 'edit') {
                        widget.onEditPost?.call(widget.postId, content);
                      }
                      if (val == 'delete') {
                        widget.onDeletePost(widget.postId);
                      }
                      if (val == 'pin') {
                        widget.onTogglePin?.call(
                            widget.postId, !(widget.data['pinned'] == true));
                      }
                    },
                    itemBuilder: (ctx) => [
                      // Penyuntingan dibuka untuk pemilik kiriman DAN admin —
                      // admin perlu bisa membetulkan atau menurunkan isi tanpa
                      // harus menghapusnya lebih dulu.
                      //
                      // Hanya bila kirimannya MEMANG punya teks. Kiriman yang
                      // isinya cuma gambar membuka kotak sunting yang kosong,
                      // dan teks kosong ditolak saat menyimpan — jadi menunya
                      // hanya menawarkan jalan buntu.
                      if ((widget.currentUserId == authorId || isAdminViewer) &&
                          content.trim().isNotEmpty)
                        const PopupMenuItem(
                            value: 'edit', child: Text('Edit Kiriman')),
                      if (isAdminViewer)
                        PopupMenuItem(
                          value: 'pin',
                          child: Text(
                            widget.data['pinned'] == true
                                ? 'Lepas Sematan'
                                : 'Sematkan ke Atas',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      PopupMenuItem(
                          value: 'delete',
                          child: Text('Hapus Kiriman',
                              style: TextStyle(color: FeedPalette.danger))),
                    ],
                  ),
              ],
            ),
          ),
          if (content.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 8),
              child: ytId != null
                  ? SmartVideoTitleDisplay(
                      content: content, videoId: ytId, fontSize: 14)
                  : tiktokUrl != null
                      ? SmartTiktokTitleDisplay(
                          content: content, tiktokUrl: tiktokUrl, fontSize: 14)
                      : MentionText(content,
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.4,
                              color: FeedPalette.textPrimary)),
            ),
          if (allImageUrls.isNotEmpty) ...[
            const SizedBox(height: 4),
            PostImageCarousel(
                imageUrls: allImageUrls,
                onOpenFullscreen: widget.onOpenFullscreenImage),
          ],
          if (ytId != null) ...[
            const SizedBox(height: 6),
            InkWell(
              onTap: () => widget.onOpenYoutube(widget.postId, ytId),
              child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetImage(
                      imageUrl:
                          'https://img.youtube.com/vi/$ytId/hqdefault.jpg',
                      fit: BoxFit.cover,
                      memCacheWidth: 720,
                    ),
                    Container(color: Colors.black26),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: const BoxDecoration(
                            color: Color(0xFFCC0000), shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow_rounded,
                            color: Colors.white, size: 40),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (tiktokUrl != null && ytId == null) ...[
            const SizedBox(height: 6),
            TiktokFeedPreviewCard(
                tiktokUrl: tiktokUrl,
                onTap: () => widget.onOpenTiktok(widget.postId, tiktokUrl)),
          ],
          // Garis rambut di atas baris aksi: memisahkan aksi dari isi kiriman
          // tanpa perlu menebalkan tepinya.
          Container(height: 1, color: FeedPalette.borderSoft),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              children: [
                CompositedTransformTarget(
                  link: _reactionLink,
                  child: InkWell(
                    onTap: () => widget.onToggleLike(widget.postId, likedBy),
                    onLongPress: () => _showReactionPicker(context),
                    child: Row(
                      children: [
                        if (myReaction != null)
                          Text(myReaction, style: const TextStyle(fontSize: 19))
                        else
                          Icon(Icons.favorite_border_rounded,
                              size: 22, color: FeedPalette.textSecondary),
                        const SizedBox(width: 6),
                        Text(
                          myReaction != null
                              ? reactionLabel(myReaction)
                              : 'Suka',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: myReaction != null
                                ? reactionColor(myReaction)
                                : FeedPalette.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (reactionTopEmojis.isNotEmpty || likes > 0) ...[
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: FeedPalette.surfaceHigh,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: FeedPalette.border, width: 0.8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (reactionTopEmojis.isNotEmpty) ...[
                          Text(
                            reactionTopEmojis
                                .take(2)
                                .map((e) => e.key)
                                .join(''),
                            style: const TextStyle(fontSize: 11),
                          ),
                          const SizedBox(width: 3),
                        ],
                        Text(
                          '$likes',
                          style: TextStyle(
                              fontSize: 10.5,
                              color: FeedPalette.textSecondary,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(width: 22),
                InkWell(
                  onTap: () =>
                      widget.onOpenComments(widget.postId, authorId, author),
                  child: Row(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded,
                          size: 21, color: FeedPalette.textSecondary),
                      const SizedBox(width: 6),
                      Text('$commentsCount',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: FeedPalette.textSecondary)),
                    ],
                  ),
                ),
                const SizedBox(width: 22),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  icon: Icon(Icons.share_outlined,
                      size: 21, color: FeedPalette.textSecondary),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: content));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Tautan kiriman disalin')));
                  },
                ),
                const Spacer(),
                _isSavingContent
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : IconButton(
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: Icon(Icons.bookmark_border_rounded,
                            size: 23, color: FeedPalette.textSecondary),
                        onPressed: () =>
                            _savePostContentToDevice(imageUrl, content),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Isi modal "Buat Postingan Baru".
///
/// Dipisah menjadi StatefulWidget (dulu StatefulBuilder) agar controller,
/// FocusNode, dan listener mention punya siklus dispose yang benar — dengan
/// StatefulBuilder semuanya bocor setiap kali sheet dibuka.
class _CreatePostSheet extends StatefulWidget {
  const _CreatePostSheet({
    required this.userName,
    required this.userId,
    required this.roleLabel,
    required this.groupLabel,
    required this.categories,
    required this.initialCategory,
    required this.onPublish,
  });

  final String userName;
  final String userId;
  final String roleLabel;
  final String groupLabel;
  final List<String> categories;
  final String initialCategory;
  final void Function(String text, List<Uint8List> images, String category)
      onPublish;

  @override
  State<_CreatePostSheet> createState() => _CreatePostSheetState();
}

class _CreatePostSheetState extends State<_CreatePostSheet> {
  static const int _maxImages = 5;

  final TextEditingController _ctrl = TextEditingController();
  final FocusNode _focus = FocusNode();
  final ImagePicker _picker = ImagePicker();
  final MentionAutocomplete _mentions = MentionAutocomplete();
  final List<Uint8List> _images = [];

  late String _category;
  bool _showSuggestions = false;

  @override
  void initState() {
    super.initState();
    _category = widget.categories.contains(widget.initialCategory)
        ? widget.initialCategory
        : (widget.categories.isNotEmpty ? widget.categories.first : 'Umum');
    _ctrl.addListener(_onTextChanged);
    _mentions.loadCivitas();
  }

  @override
  void dispose() {
    _ctrl.removeListener(_onTextChanged);
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onTextChanged() {
    _mentions.handleTextChanged(_ctrl);
    if (!mounted) return;
    final visible = _mentions.isVisible;
    if (visible != _showSuggestions) {
      setState(() => _showSuggestions = visible);
    } else if (visible) {
      setState(() {});
    }
  }

  void _selectMention(Map<String, dynamic> user) {
    if (_mentions.select(_ctrl, user)) {
      setState(() => _showSuggestions = false);
      _focus.requestFocus();
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    if (source == ImageSource.gallery) {
      final remaining = _maxImages - _images.length;
      if (remaining <= 0) return;
      final pickedList =
          await _picker.pickMultiImage(imageQuality: 70, maxWidth: 1080);
      if (pickedList.isNotEmpty) {
        // Dibaca sebagai BYTE, bukan dibungkus `File`: `File` dari `dart:io`
        // tidak berfungsi di web. Ini juga yang membuat pratinjaunya bisa
        // memakai Image.memory di kedua platform.
        final bytes = <Uint8List>[];
        for (final p in pickedList.take(remaining)) {
          bytes.add(await p.readAsBytes());
        }
        if (!mounted) return;
        setState(() => _images.addAll(bytes));
      }
    } else {
      if (_images.length >= _maxImages) return;
      final picked = await _picker.pickImage(
          source: ImageSource.camera, imageQuality: 70, maxWidth: 1080);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        if (!mounted) return;
        setState(() => _images.add(bytes));
      }
    }
  }

  void _submit() {
    final text = _ctrl.text.trim();
    final images = List<Uint8List>.from(_images);
    if (text.isEmpty && images.isEmpty) return;
    Navigator.pop(context);
    widget.onPublish(text, images, _category);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: FeedPalette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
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
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: FeedPalette.sheetHandle,
                    borderRadius: BorderRadius.circular(10)),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Buat Postingan Baru',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context)),
              ],
            ),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Row(
              children: [
                UserAvatar(
                    npm: widget.userId, name: widget.userName, radius: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.userName,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14)),
                      Text('${widget.roleLabel} • ${widget.groupLabel}',
                          style: TextStyle(
                              fontSize: 11.5, color: FeedPalette.accent)),
                    ],
                  ),
                ),
                DropdownButton<String>(
                  value: _category,
                  underline: const SizedBox(),
                  items: widget.categories
                      .map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c, style: const TextStyle(fontSize: 12))))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _category = val);
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_showSuggestions)
              MentionSuggestions(
                suggestions: _mentions.suggestions,
                onSelected: _selectMention,
              ),
            TextField(
              controller: _ctrl,
              focusNode: _focus,
              maxLines: 4,
              style: TextStyle(color: FeedPalette.textPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText:
                    'Apa insight atau info yang ingin dibagikan? Ketik @ untuk menandai orang.',
                hintStyle:
                    TextStyle(fontSize: 13.5, color: FeedPalette.textMuted),
                filled: true,
                fillColor: FeedPalette.surfaceHigh,
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: FeedPalette.border)),
              ),
            ),
            if (_images.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 80,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _images.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, idx) => Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.memory(_images[idx],
                            width: 80, height: 80, fit: BoxFit.cover),
                      ),
                      Positioned(
                        top: 2,
                        right: 2,
                        child: InkWell(
                          onTap: () => setState(() => _images.removeAt(idx)),
                          child: Container(
                            padding: const EdgeInsets.all(2),
                            decoration: const BoxDecoration(
                                color: Colors.black87, shape: BoxShape.circle),
                            child: const Icon(Icons.close,
                                color: Colors.white, size: 12),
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
                  icon: const Icon(Icons.photo_library_rounded,
                      color: Color(0xFF10B981)),
                  onPressed: () => _pickImage(ImageSource.gallery),
                ),
                IconButton(
                  icon:
                      Icon(Icons.camera_alt_rounded, color: FeedPalette.accent),
                  onPressed: () => _pickImage(ImageSource.camera),
                ),
                const Spacer(),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: FeedPalette.accentSolid,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: const Text('Kirim'),
                  onPressed: _submit,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PostImageCarousel extends StatelessWidget {
  final List<String> imageUrls;
  final void Function(String imageUrl, List<String>? allUrls, int index)?
      onOpenFullscreen;

  const PostImageCarousel(
      {super.key, required this.imageUrls, this.onOpenFullscreen});

  /// Lebar gutter antar sel. Diterapkan sebagai padding DI DALAM tiap sel agar
  /// kotak sel tetap persis persegi (SizedBox antar Expanded akan menggeser rasio).
  static const double _gap = 2;

  @override
  Widget build(BuildContext context) {
    final urls = imageUrls.where((e) => e.isNotEmpty).toList();
    if (urls.isEmpty) return const SizedBox.shrink();

    if (urls.length == 1) {
      return GestureDetector(
        onTap: () => onOpenFullscreen?.call(urls.first, urls, 0),
        child: Container(
          width: double.infinity,
          color: FeedPalette.surface,
          child: NetImage(
            imageUrl: urls.first,
            fit: BoxFit.fitWidth,
            width: double.infinity,
            memCacheWidth: 720,
            placeholder: (_, __) => const SizedBox(height: 280),
            errorWidget: (_, __, ___) => Container(
              height: 200,
              color: FeedPalette.surfaceHigh,
              child: Center(
                  child: Icon(Icons.broken_image_rounded,
                      color: FeedPalette.textMuted, size: 40)),
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        _buildGrid(urls),
        Positioned(
          top: 10,
          right: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.photo_library_rounded,
                    color: Colors.white, size: 12),
                const SizedBox(width: 4),
                Text(
                  '${urls.length}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Tata letak statis ala Facebook — semua foto tampil sekaligus, tanpa geser.
  Widget _buildGrid(List<String> urls) {
    switch (urls.length) {
      case 2:
        return AspectRatio(
          aspectRatio: 2 / 1,
          child: Row(
            children: [
              Expanded(child: _cell(urls, 0, right: _gap)),
              Expanded(child: _cell(urls, 1)),
            ],
          ),
        );
      case 3:
        return AspectRatio(
          aspectRatio: 3 / 2,
          child: Row(
            children: [
              Expanded(flex: 2, child: _cell(urls, 0, right: _gap)),
              Expanded(
                child: Column(
                  children: [
                    Expanded(child: _cell(urls, 1, bottom: _gap)),
                    Expanded(child: _cell(urls, 2)),
                  ],
                ),
              ),
            ],
          ),
        );
      case 4:
        return AspectRatio(
          aspectRatio: 1,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(urls, 0, right: _gap, bottom: _gap)),
                    Expanded(child: _cell(urls, 1, bottom: _gap)),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(urls, 2, right: _gap)),
                    Expanded(child: _cell(urls, 3)),
                  ],
                ),
              ),
            ],
          ),
        );
      default: // 5 atau lebih (batas unggah saat ini 5)
        final extra = urls.length - 5;
        return AspectRatio(
          aspectRatio: 1,
          child: Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(urls, 0, right: _gap, bottom: _gap)),
                    Expanded(child: _cell(urls, 1, bottom: _gap)),
                  ],
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Expanded(child: _cell(urls, 2, right: _gap)),
                    Expanded(child: _cell(urls, 3, right: _gap)),
                    Expanded(
                        child: _cell(urls, 4,
                            overflowCount: extra > 0 ? extra : 0)),
                  ],
                ),
              ),
            ],
          ),
        );
    }
  }

  Widget _cell(
    List<String> urls,
    int index, {
    double right = 0,
    double bottom = 0,
    int overflowCount = 0,
  }) {
    return Padding(
      padding: EdgeInsets.only(right: right, bottom: bottom),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onOpenFullscreen?.call(urls[index], urls, index),
        child: Stack(
          fit: StackFit.expand,
          children: [
            NetImage(
              imageUrl: urls[index],
              fit: BoxFit.cover,
              width: double.infinity,
              height: double.infinity,
              memCacheWidth: 360,
              placeholder: (_, __) => Container(color: FeedPalette.surfaceHigh),
              errorWidget: (_, __, ___) => Container(
                color: FeedPalette.surfaceHigh,
                child: Center(
                    child: Icon(Icons.broken_image_rounded,
                        color: FeedPalette.textMuted, size: 28)),
              ),
            ),
            if (overflowCount > 0)
              Container(
                color: Colors.black.withValues(alpha: 0.55),
                alignment: Alignment.center,
                child: Text(
                  '+$overflowCount',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.bold),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SmartVideoTitleDisplay extends StatefulWidget {
  final String content;
  final String? videoId;
  final double fontSize;
  const SmartVideoTitleDisplay(
      {super.key,
      required this.content,
      required this.videoId,
      this.fontSize = 14});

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

  @override
  void didUpdateWidget(covariant SmartVideoTitleDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoId != widget.videoId) {
      _fetchTitle();
    }
  }

  void _fetchTitle() async {
    if (widget.videoId == null) return;
    final vId = widget.videoId!;
    if (_titleCache.containsKey(vId)) {
      if (mounted) setState(() => _videoTitle = _titleCache[vId]);
      return;
    }
    try {
      final res = await http.get(Uri.parse(
          'https://www.youtube.com/oembed?url=https://www.youtube.com/watch?v=$vId&format=json'));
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
    final textWithoutLink =
        widget.content.replaceAll(RegExp(r'https?://\S+'), '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (textWithoutLink.isNotEmpty) ...[
          Text(textWithoutLink,
              style: TextStyle(
                  fontSize: widget.fontSize,
                  height: 1.4,
                  color: FeedPalette.textPrimary)),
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
                    color: FeedPalette.textPrimary,
                    height: 1.3),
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
  const SmartTiktokTitleDisplay(
      {super.key,
      required this.content,
      required this.tiktokUrl,
      this.fontSize = 14});

  @override
  State<SmartTiktokTitleDisplay> createState() =>
      _SmartTiktokTitleDisplayState();
}

class _SmartTiktokTitleDisplayState extends State<SmartTiktokTitleDisplay> {
  static final Map<String, String> _tiktokTitleCache = {};
  String? _title;

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  @override
  void didUpdateWidget(covariant SmartTiktokTitleDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tiktokUrl != widget.tiktokUrl) {
      _fetch();
    }
  }

  void _fetch() async {
    if (_tiktokTitleCache.containsKey(widget.tiktokUrl)) {
      if (mounted) setState(() => _title = _tiktokTitleCache[widget.tiktokUrl]);
      return;
    }
    try {
      final res = await http.get(Uri.parse(
          'https://www.tiktok.com/oembed?url=${Uri.encodeComponent(widget.tiktokUrl)}'));
      if (res.statusCode == 200) {
        final data = jsonDecode(res.body);
        final t = data['title'] as String?;
        if (t != null && t.isNotEmpty) {
          _tiktokTitleCache[widget.tiktokUrl] = t;
          if (mounted) setState(() => _title = t);
        }
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final textWithoutLink =
        widget.content.replaceAll(RegExp(r'https?://\S+'), '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (textWithoutLink.isNotEmpty) ...[
          Text(textWithoutLink,
              style: TextStyle(
                  fontSize: widget.fontSize,
                  height: 1.4,
                  color: FeedPalette.textPrimary)),
          const SizedBox(height: 6),
        ],
        Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 6),
              child: Icon(Icons.music_note,
                  color: FeedPalette.textSecondary, size: 16),
            ),
            Expanded(
              child: Text(_title ?? 'Video TikTok',
                  style: TextStyle(
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.bold,
                      color: FeedPalette.textPrimary,
                      height: 1.3)),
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
  const TiktokFeedPreviewCard(
      {super.key, required this.tiktokUrl, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: const BoxDecoration(color: Colors.black),
        clipBehavior: Clip.antiAlias,
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                  color: const Color(0xFF010101),
                  child: const Center(
                      child: Icon(Icons.music_note,
                          color: Colors.white24, size: 50))),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: const BoxDecoration(
                      color: Color(0xFFEE1D52), shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 36),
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
  const FullscreenImageViewer(
      {super.key, this.imageUrl, this.imageUrls, this.initialIndex = 0});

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
        title: _urls.length > 1
            ? Text('${_curr + 1} dari ${_urls.length}',
                style: const TextStyle(color: Colors.white))
            : null,
      ),
      body: PageView.builder(
        itemCount: _urls.length,
        onPageChanged: (i) => setState(() => _curr = i),
        itemBuilder: (ctx, i) => InteractiveViewer(
          child: Center(
            child: NetImage(
              imageUrl: _urls[i],
              fit: BoxFit.contain,
              memCacheWidth: 1080,
            ),
          ),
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
  String? _replyingToAuthor;

  List<Map<String, dynamic>> _allCivitas = [];
  List<Map<String, dynamic>> _mentionSuggestions = [];
  bool _showMentionSuggestions = false;
  int _mentionStartIndex = -1;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(_handleMentionDetection);
    _loadCivitasList();
  }

  Future<void> _loadCivitasList() async {
    try {
      final client = Supabase.instance.client;
      final res = await client
          .from('chat_profiles')
          .select('npm, name, role')
          .order('name', ascending: true)
          .limit(250);
      if (mounted) {
        final list = List<Map<String, dynamic>>.from(res);
        if (widget.postAuthorName.isNotEmpty &&
            !list.any((u) =>
                u['npm'] == widget.postAuthorId ||
                u['name'] == widget.postAuthorName)) {
          list.insert(0, {
            'npm': widget.postAuthorId,
            'name': widget.postAuthorName,
            'role': 'Pemilik Post',
          });
        }
        setState(() {
          _allCivitas = list;
        });
      }
    } catch (_) {}
  }

  void _handleMentionDetection() {
    final text = _ctrl.text;
    final cursor = _ctrl.selection.baseOffset;
    final textBeforeCursor =
        cursor >= 0 && cursor <= text.length ? text.substring(0, cursor) : text;

    final atIndex = textBeforeCursor.lastIndexOf('@');
    if (atIndex == -1) {
      if (_showMentionSuggestions) {
        setState(() {
          _showMentionSuggestions = false;
          _mentionSuggestions.clear();
        });
      }
      return;
    }

    // Hanya aktif jika @ berada di awal kalimat atau diawali spasi
    if (atIndex > 0 && !RegExp(r'\s').hasMatch(textBeforeCursor[atIndex - 1])) {
      if (_showMentionSuggestions) {
        setState(() {
          _showMentionSuggestions = false;
          _mentionSuggestions.clear();
        });
      }
      return;
    }

    final query = textBeforeCursor.substring(atIndex + 1);
    // Sembunyikan jika ada enter atau lebih dari 1 spasi (sudah selesai mention)
    if (query.contains('\n') ||
        query.split(' ').length > 2 ||
        query.length > 25) {
      if (_showMentionSuggestions) {
        setState(() {
          _showMentionSuggestions = false;
          _mentionSuggestions.clear();
        });
      }
      return;
    }

    final qClean = query.trim().toLowerCase();
    final matches = _allCivitas
        .where((u) {
          final name = (u['name'] ?? '').toString().toLowerCase();
          final npm = (u['npm'] ?? '').toString().toLowerCase();
          if (qClean.isEmpty) return true;
          return name.contains(qClean) || npm.contains(qClean);
        })
        .take(6)
        .toList();

    setState(() {
      _mentionStartIndex = atIndex;
      _mentionSuggestions = matches;
      _showMentionSuggestions = matches.isNotEmpty;
    });
  }

  void _selectMention(Map<String, dynamic> user) {
    final name = (user['name'] ?? '').toString().trim();
    if (name.isEmpty || _mentionStartIndex == -1) return;

    final text = _ctrl.text;
    final cursor = _ctrl.selection.baseOffset;
    final end = (cursor >= _mentionStartIndex && cursor <= text.length)
        ? cursor
        : text.length;

    final prefix = text.substring(0, _mentionStartIndex);
    final suffix = text.substring(end);
    final replacement = '@$name ';

    final newText = '$prefix$replacement$suffix';
    _ctrl.value = TextEditingValue(
      text: newText,
      selection:
          TextSelection.collapsed(offset: prefix.length + replacement.length),
    );

    setState(() {
      _showMentionSuggestions = false;
      _mentionSuggestions.clear();
      _mentionStartIndex = -1;
    });
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _ctrl.removeListener(_handleMentionDetection);
    _ctrl.dispose();
    _focus.dispose();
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

  void _triggerReply(String authorName) {
    setState(() {
      _replyingToAuthor = authorName;
    });
    _ctrl.text = '@$authorName ';
    _ctrl.selection =
        TextSelection.fromPosition(TextPosition(offset: _ctrl.text.length));
    _focus.requestFocus();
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

  void _showReactionPickerForComment(String commentId) {
    showModalBottomSheet(
      context: context,
      backgroundColor: FeedPalette.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Tanggapi Komentar',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: FeedPalette.textSecondary)),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  for (final emoji in kReactionEmojis)
                    InkWell(
                      onTap: () {
                        Navigator.pop(bCtx);
                        _applyReaction(commentId, emoji);
                      },
                      borderRadius: BorderRadius.circular(24),
                      child: Padding(
                        padding: const EdgeInsets.all(4.0),
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 28)),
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

  void _showEditCommentDialog(String commentId, String currentText) {
    final editCtrl = TextEditingController(text: currentText);
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Edit Komentar',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        content: TextField(
          controller: editCtrl,
          maxLines: 3,
          autofocus: true,
          style: TextStyle(color: FeedPalette.textPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: FeedPalette.surfaceHigh,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dCtx),
              child: Text('Batal',
                  style: TextStyle(color: FeedPalette.textSecondary))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
                backgroundColor: FeedPalette.accentSolid,
                foregroundColor: Colors.white),
            onPressed: () async {
              final newText = editCtrl.text.trim();
              if (newText.isEmpty) return;
              Navigator.pop(dCtx);
              await Supabase.instance.client
                  .from('feed_comments')
                  .update({'comment': newText}).eq(
                      'id', int.tryParse(commentId) ?? commentId);

              // Komentar TIDAK punya kolom penanda "sudah disunting" seperti
              // kiriman, jadi catatan moderasi inilah satu-satunya bukti bahwa
              // isinya pernah berubah. Jangan dilewat.
              AdminModerationService.logFireAndForget(
                action: 'edit_comment',
                targetType: 'comment',
                targetId: commentId,
                targetLabel: newText.length > 120
                    ? '${newText.substring(0, 120)}...'
                    : newText,
              );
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
    final bool isAdminViewer =
        widget.currentUserRole.toLowerCase().contains('admin');
    final bool canDelete = isMyComment || isAdminViewer;

    showModalBottomSheet(
      context: context,
      backgroundColor: FeedPalette.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (bCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final emoji in kReactionEmojis)
                      InkWell(
                        onTap: () {
                          Navigator.pop(bCtx);
                          _applyReaction(commentId, emoji);
                        },
                        borderRadius: BorderRadius.circular(24),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child:
                              Text(emoji, style: const TextStyle(fontSize: 28)),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              // Pemilik komentar DAN admin — admin perlu bisa membetulkan isi
              // tanpa harus menghapus komentarnya lebih dulu.
              if (isMyComment || isAdminViewer)
                ListTile(
                  leading: CircleAvatar(
                      backgroundColor: FeedPalette.surfaceHigh,
                      child: Icon(Icons.edit,
                          color: FeedPalette.textPrimary, size: 18)),
                  title: const Text('Edit komentar',
                      style: TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 13.5)),
                  onTap: () {
                    Navigator.pop(bCtx);
                    _showEditCommentDialog(commentId, commentText);
                  },
                ),
              ListTile(
                leading: CircleAvatar(
                    backgroundColor: FeedPalette.surfaceHigh,
                    child: Icon(Icons.reply,
                        color: FeedPalette.textPrimary, size: 18)),
                title: const Text('Balas',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  _triggerReply(authorName);
                },
              ),
              ListTile(
                leading: CircleAvatar(
                    backgroundColor: FeedPalette.surfaceHigh,
                    child: Icon(Icons.copy_rounded,
                        color: FeedPalette.textPrimary, size: 18)),
                title: const Text('Salin',
                    style:
                        TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                onTap: () {
                  Navigator.pop(bCtx);
                  Clipboard.setData(ClipboardData(text: commentText));
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                      content: Text('Komentar berhasil disalin')));
                },
              ),
              if (canDelete)
                ListTile(
                  leading: CircleAvatar(
                      backgroundColor: FeedPalette.dangerSoft,
                      child: Icon(Icons.delete,
                          color: FeedPalette.danger, size: 18)),
                  title: Text('Hapus komentar',
                      style: TextStyle(
                          color: FeedPalette.danger,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5)),
                  onTap: () async {
                    Navigator.pop(bCtx);
                    final client = Supabase.instance.client;
                    final cId = int.tryParse(commentId) ?? commentId;
                    final pId = int.tryParse(widget.postId) ?? widget.postId;

                    await client.from('feed_comments').delete().eq('id', cId);

                    AdminModerationService.logFireAndForget(
                      action: 'delete_comment',
                      targetType: 'comment',
                      targetId: commentId,
                      targetLabel: commentText.length > 120
                          ? '${commentText.substring(0, 120)}...'
                          : commentText,
                      detail: {'post_id': widget.postId},
                    );

                    final postRes = await client
                        .from('feed_posts')
                        .select('comments_count')
                        .eq('id', pId)
                        .maybeSingle();
                    final currentCount = int.tryParse(
                            postRes?['comments_count']?.toString() ?? '1') ??
                        1;
                    await client.from('feed_posts').update({
                      'comments_count': currentCount > 0 ? currentCount - 1 : 0
                    }).eq('id', pId);
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _openEmojiSheetForComment() {
    final List<String> allEmojis = [
      '😀',
      '😃',
      '😄',
      '😁',
      '😆',
      '😅',
      '😂',
      '🤣',
      '😊',
      '😇',
      '🙂',
      '🙃',
      '😉',
      '😌',
      '😍',
      '🥰',
      '😘',
      '😗',
      '😙',
      '😚',
      '😋',
      '😛',
      '😝',
      '😜',
      '🤪',
      '🤨',
      '🧐',
      '🤓',
      '😎',
      '🤩',
      '🥳',
      '😏',
      '😒',
      '😞',
      '😔',
      '😟',
      '😕',
      '🙁',
      '😣',
      '😖',
      '👍',
      '👎',
      '👏',
      '🙌',
      '👐',
      '🤲',
      '🤝',
      '🙏',
      '✌️',
      '🤞',
      '❤️',
      '🧡',
      '💛',
      '💚',
      '💙',
      '💜',
      '🖤',
      '🤍',
      '🤎',
      '💔',
      '🔥',
      '✨',
      '🌟',
      '⭐',
      '📚',
      '🎓',
      '📝',
      '📖',
      '💡',
      '🎉',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: FeedPalette.surface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Container(
          height: 280,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pilih Emotikon',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: FeedPalette.textPrimary),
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
                          _ctrl.text = _ctrl.text + emoji;
                          _ctrl.selection = TextSelection.fromPosition(
                            TextPosition(offset: _ctrl.text.length),
                          );
                        });
                        Navigator.pop(ctx);
                        _focus.requestFocus();
                      },
                      borderRadius: BorderRadius.circular(10),
                      child: Center(
                        child:
                            Text(emoji, style: const TextStyle(fontSize: 22)),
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

  @override
  Widget build(BuildContext context) {
    final postIdNum = int.tryParse(widget.postId) ?? widget.postId;

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: BoxDecoration(
        color: FeedPalette.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: FeedPalette.sheetHandle,
                  borderRadius: BorderRadius.circular(10)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Komentar & Diskusi',
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: FeedPalette.textPrimary)),
                IconButton(
                  icon: Icon(Icons.close_rounded,
                      color: FeedPalette.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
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
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return Center(
                      child:
                          CircularProgressIndicator(color: FeedPalette.accent));
                }
                final comments = snapshot.data ?? [];
                if (comments.isEmpty) {
                  return Center(
                    child: Text('Belum ada komentar. Tulis yang pertama!',
                        style: TextStyle(
                            color: FeedPalette.textSecondary, fontSize: 13)),
                  );
                }
                return ListView.separated(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  itemCount: comments.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, idx) {
                    final cData = comments[idx];
                    final cId = (cData['id'] ?? '').toString();
                    final cAuthor =
                        (cData['author_name'] ?? 'Sivitas').toString();
                    final cAuthorId = (cData['author_id'] ?? '').toString();
                    final cText = (cData['comment'] ?? '').toString();
                    final cTime = _formatCommentTime(cData['created_at']);

                    final userReactions = Map<String, dynamic>.from(
                        cData['user_reactions'] ?? {});
                    final rawUserReaction = userReactions[widget.currentUserId];
                    final userReaction = rawUserReaction == null
                        ? null
                        : canonicalReaction(rawUserReaction.toString());
                    final hasReacted = userReaction != null;
                    final totalReactions = userReactions.length;
                    final reactionEmojis = userReactions.values
                        .map((e) => canonicalReaction(e.toString()))
                        .toSet()
                        .toList();
                    final bool isReply = RegExp(r'^\s*@').hasMatch(cText);

                    return Padding(
                      padding: EdgeInsets.only(
                        left: isReply ? 40.0 : 0.0,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (isReply)
                            Container(
                              margin: const EdgeInsets.only(top: 8, right: 6),
                              child: Icon(
                                Icons.subdirectory_arrow_right_rounded,
                                size: 18,
                                color: FeedPalette.textMuted,
                              ),
                            ),
                          UserAvatar(
                            npm: cAuthorId,
                            name: cAuthor,
                            radius: isReply ? 14 : 17,
                            previewable: true,
                            previewSubtitle: 'User ID: $cAuthorId',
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
                                      borderRadius: BorderRadius.circular(18),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 10),
                                        decoration: BoxDecoration(
                                          color: FeedPalette.surfaceHigh,
                                          borderRadius:
                                              BorderRadius.circular(18),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              cAuthor,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12.5,
                                                color: FeedPalette.textPrimary,
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            MentionText(
                                              cText,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                color: FeedPalette.textPrimary,
                                                height: 1.35,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (totalReactions > 0)
                                      Positioned(
                                        right: 6,
                                        bottom: -10,
                                        child: InkWell(
                                          onTap: () =>
                                              _showReactionPickerForComment(
                                                  cId),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: FeedPalette.surfaceHigh,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                  color: FeedPalette.border,
                                                  width: 0.8),
                                              boxShadow:
                                                  FeedPalette.floatingShadow,
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                    reactionEmojis
                                                        .take(3)
                                                        .join(''),
                                                    style: const TextStyle(
                                                        fontSize: 11)),
                                                if (totalReactions > 1) ...[
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    '$totalReactions',
                                                    style: TextStyle(
                                                        fontSize: 10,
                                                        color: FeedPalette
                                                            .textSecondary,
                                                        fontWeight:
                                                            FontWeight.bold),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                Padding(
                                  padding:
                                      const EdgeInsets.only(left: 8, top: 6),
                                  child: Row(
                                    children: [
                                      Text(cTime,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: FeedPalette.textSecondary,
                                              fontWeight: FontWeight.w500)),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () {
                                          if (userReactions.containsKey(
                                              widget.currentUserId)) {
                                            _applyReaction(
                                                cId,
                                                userReactions[
                                                    widget.currentUserId]);
                                          } else {
                                            _applyReaction(cId, '👍');
                                          }
                                        },
                                        onLongPress: () =>
                                            _showReactionPickerForComment(cId),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2),
                                          child: Text(
                                            hasReacted
                                                ? '$userReaction ${reactionLabel(userReaction)}'
                                                : 'Suka',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: hasReacted
                                                  ? reactionColor(userReaction)
                                                  : FeedPalette.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      InkWell(
                                        onTap: () => _triggerReply(cAuthor),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                              vertical: 2),
                                          child: Text(
                                            'Balas',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.bold,
                                              color: FeedPalette.textSecondary,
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
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_showMentionSuggestions && _mentionSuggestions.isNotEmpty)
            Container(
              constraints: const BoxConstraints(maxHeight: 185),
              decoration: BoxDecoration(
                color: FeedPalette.surface,
                border: Border(
                  top: BorderSide(color: FeedPalette.border),
                  bottom: BorderSide(color: FeedPalette.border),
                ),
              ),
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: _mentionSuggestions.length,
                separatorBuilder: (_, __) =>
                    const Divider(height: 1, indent: 50),
                itemBuilder: (context, idx) {
                  final u = _mentionSuggestions[idx];
                  final name = (u['name'] ?? 'Civitas').toString();
                  final npm = (u['npm'] ?? '').toString();
                  final role = (u['role'] ?? 'Mahasiswa').toString();

                  return InkWell(
                    onTap: () => _selectMention(u),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      child: Row(
                        children: [
                          UserAvatar(
                            npm: npm,
                            name: name,
                            radius: 15,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: FeedPalette.textPrimary,
                                  ),
                                ),
                                if (npm.isNotEmpty)
                                  Text(
                                    '$npm • $role',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: FeedPalette.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.alternate_email_rounded,
                            size: 15,
                            color: FeedPalette.accent,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_replyingToAuthor != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: FeedPalette.accentSoft,
              child: Row(
                children: [
                  Icon(Icons.reply_rounded,
                      size: 16, color: FeedPalette.accent),
                  const SizedBox(width: 8),
                  Text(
                    'Membalas ke $_replyingToAuthor...',
                    style: TextStyle(
                        fontSize: 12,
                        color: FeedPalette.accent,
                        fontWeight: FontWeight.bold),
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () {
                      setState(() {
                        _replyingToAuthor = null;
                        _ctrl.clear();
                      });
                    },
                    child: Icon(Icons.close_rounded,
                        size: 18, color: FeedPalette.accent),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
            decoration: BoxDecoration(
              color: FeedPalette.surface,
              border: Border(top: BorderSide(color: FeedPalette.border)),
            ),
            child: Row(
              children: [
                UserAvatar(
                  npm: widget.currentUserId,
                  name: widget.currentUserName,
                  radius: 16,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: FeedPalette.surfaceHigh,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: FeedPalette.border),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            focusNode: _focus,
                            style: TextStyle(
                                fontSize: 13.5, color: FeedPalette.textPrimary),
                            decoration: InputDecoration(
                              hintText: _replyingToAuthor != null
                                  ? 'Tulis balasan...'
                                  : 'Tulis komentar...',
                              hintStyle: TextStyle(
                                  fontSize: 12.5, color: FeedPalette.textMuted),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14, vertical: 9),
                            ),
                          ),
                        ),
                        InkWell(
                          onTap: _openEmojiSheetForComment,
                          borderRadius: BorderRadius.circular(16),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(Icons.sentiment_satisfied_alt_rounded,
                                color: FeedPalette.textSecondary, size: 20),
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () async {
                    final text = _ctrl.text.trim();
                    final replyTarget = _replyingToAuthor;
                    if (text.isEmpty) return;
                    _ctrl.clear();
                    setState(() {
                      _replyingToAuthor = null;
                      _showMentionSuggestions = false;
                      _mentionSuggestions.clear();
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
                      final currentCount = int.tryParse(
                              postRes?['comments_count']?.toString() ?? '0') ??
                          0;
                      await client
                          .from('feed_posts')
                          .update({'comments_count': currentCount + 1}).eq(
                              'id', postIdNum);
                      // --- LOGIKA NOTIFIKASI ALA FACEBOOK (SESUAI SKEMA DATABASE LAIFA) ---
                      try {
                        String targetOwnerId = widget.postAuthorId.trim();
                        String targetOwnerName = widget.postAuthorName.trim();

                        if (targetOwnerId.isEmpty) {
                          final p = await client
                              .from('feed_posts')
                              .select('author_id, author_name')
                              .eq('id', postIdNum)
                              .maybeSingle();
                          if (p != null) {
                            targetOwnerId =
                                (p['author_id'] ?? '').toString().trim();
                            targetOwnerName =
                                (p['author_name'] ?? '').toString().trim();
                          }
                        }

                        final List<Map<String, dynamic>> notifs = [];
                        final Set<String> sentRecipients = {};

                        // 1. Notifikasi ke pemilik postingan (jika orang lain yang berkomentar)
                        if (targetOwnerId.isNotEmpty &&
                            targetOwnerId != widget.currentUserId) {
                          final bool isOwnerTagged = text.contains('@') &&
                              ((targetOwnerName.isNotEmpty &&
                                      text.toLowerCase().contains(
                                          '@${targetOwnerName.toLowerCase()}')) ||
                                  (replyTarget != null &&
                                      replyTarget.toLowerCase() ==
                                          targetOwnerName.toLowerCase()));

                          notifs.add({
                            'recipient_id': targetOwnerId,
                            'sender_id': widget.currentUserId,
                            'sender_name': widget.currentUserName,
                            'type': isOwnerTagged ? 'mention' : 'comment',
                            'post_id': widget.postId.toString(),
                            'comment': text,
                            'is_read': false,
                            'created_at': DateTime.now().toIso8601String(),
                          });
                          sentRecipients.add(targetOwnerId);
                        }

                        // 2. Deteksi mention @Nama atau reply ke orang lain
                        if (text.contains('@') ||
                            (replyTarget != null && replyTarget.isNotEmpty)) {
                          // Prioritas A: Cek riwayat komentar postingan ini
                          final commentsRes = await client
                              .from('feed_comments')
                              .select('author_id, author_name')
                              .eq('post_id', postIdNum)
                              .limit(50);

                          for (final c in (commentsRes as List)) {
                            final cId =
                                (c['author_id'] ?? '').toString().trim();
                            final cName =
                                (c['author_name'] ?? '').toString().trim();

                            if (cId.isNotEmpty &&
                                cId != widget.currentUserId &&
                                !sentRecipients.contains(cId)) {
                              bool isMentioned = false;
                              if (replyTarget != null &&
                                  replyTarget.toLowerCase() ==
                                      cName.toLowerCase()) {
                                isMentioned = true;
                              } else if (cName.isNotEmpty &&
                                  text
                                      .toLowerCase()
                                      .contains('@${cName.toLowerCase()}')) {
                                isMentioned = true;
                              }

                              if (isMentioned) {
                                notifs.add({
                                  'recipient_id': cId,
                                  'sender_id': widget.currentUserId,
                                  'sender_name': widget.currentUserName,
                                  'type': 'mention',
                                  'post_id': widget.postId.toString(),
                                  'comment': text,
                                  'is_read': false,
                                  'created_at':
                                      DateTime.now().toIso8601String(),
                                });
                                sentRecipients.add(cId);
                              }
                            }
                          }

                          // Prioritas B: Cek ke seluruh civitas kampus (chat_profiles)
                          if (text.contains('@')) {
                            try {
                              final profilesRes = await client
                                  .from('chat_profiles')
                                  .select('npm, name')
                                  .neq('npm', widget.currentUserId)
                                  .limit(100);

                              for (final prof in (profilesRes as List)) {
                                final pId =
                                    (prof['npm'] ?? '').toString().trim();
                                final pName =
                                    (prof['name'] ?? '').toString().trim();

                                if (pId.isNotEmpty &&
                                    pId != widget.currentUserId &&
                                    !sentRecipients.contains(pId) &&
                                    pName.isNotEmpty &&
                                    text
                                        .toLowerCase()
                                        .contains('@${pName.toLowerCase()}')) {
                                  notifs.add({
                                    'recipient_id': pId,
                                    'sender_id': widget.currentUserId,
                                    'sender_name': widget.currentUserName,
                                    'type': 'mention',
                                    'post_id': widget.postId.toString(),
                                    'comment': text,
                                    'is_read': false,
                                    'created_at':
                                        DateTime.now().toIso8601String(),
                                  });
                                  sentRecipients.add(pId);
                                }
                              }
                            } catch (_) {}
                          }
                        }

                        if (notifs.isNotEmpty) {
                          debugPrint(
                              '🚀 [NOTIFIKASI] Mengirim ${notifs.length} data: $notifs');
                          await client.from('notifications').insert(notifs);
                          debugPrint(
                              '🎉 [NOTIFIKASI BERHASIL DISIMPAN KE SUPABASE]');
                        }
                      } catch (err, stack) {
                        debugPrint('❌ [NOTIFIKASI GAGAL]: $err');
                        debugPrint('$stack');
                      }
                    } catch (e) {
                      debugPrint('Error insert comment: $e');
                    }
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: FeedPalette.accentSolid,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 16),
                  ),
                ),
              ],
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
    // feedScoped: halaman ini di-push, jadi ia tidak mewarisi tema linimasa.
    // Tanpa pembungkus ini latar Scaffold-nya putih (tema aplikasi) dan kolom
    // komentar di bawahnya tampak sebagai panel gelap di atas halaman putih.
    return feedScoped(
        context,
        Scaffold(
          appBar: AppBar(
            backgroundColor: const Color(0xFF0D47A1),
            foregroundColor: Colors.white,
            title: Text(widget.postData['author_name'] ?? 'Video YouTube'),
          ),
          body: Column(
            children: [
              AspectRatio(
                  aspectRatio: 16 / 9,
                  child: YoutubePlayer(controller: _controller)),
              Padding(
                padding: const EdgeInsets.all(14),
                child: SmartVideoTitleDisplay(
                    content: widget.postData['content'] ?? '',
                    videoId: widget.videoId),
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
        ));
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
    // feedScoped — alasan yang sama dengan DedicatedVideoPage.
    return feedScoped(
        context,
        Scaffold(
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('Video TikTok'),
          ),
          body: Column(
            children: [
              SizedBox(
                height: 300,
                child: _webViewController != null
                    ? WebViewWidget(controller: _webViewController!)
                    : const SizedBox(),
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
        ));
  }
}

/// Satu baris di daftar Obrolan — entah obrolan pribadi atau grup.
///
/// Dipakai supaya keduanya bisa diurutkan bersama dalam satu daftar (seperti
/// WhatsApp), bukan dipisah menjadi dua bagian yang masing-masing berurut
/// sendiri. Salah satu dari [contact] atau [group] selalu terisi.
class _ChatEntry {
  final ChatGroup? group;
  final Map<String, dynamic>? contact;
  final Map<String, dynamic>? lastMessage;
  final int unread;
  final DateTime? lastTime;

  const _ChatEntry({
    this.group,
    this.contact,
    this.lastMessage,
    this.unread = 0,
    this.lastTime,
  });

  bool get isGroup => group != null;

  /// Nama yang dipakai untuk mengurutkan saat dua baris sama-sama belum
  /// punya pesan.
  String get title =>
      (group?.name ?? contact?['name'] ?? contact?['npm'] ?? '').toString();
}

/// Satu tab di baris pil daftar Obrolan — mis. "Smt 3", "S2", atau "Alumni".
///
/// Isinya sudah berupa baris siap gambar: daftar kontaknya, dengan sub-judul
/// program studi diselipkan di antara kelompoknya. Penyusunan itu dilakukan
/// sekali di dalam build, bukan disimpan sebagai keadaan, supaya tidak ada
/// salinan yang bisa tertinggal basi saat daftarnya menyegar sendiri.
class _TabObrolan {
  final String kunci;
  final String label;
  final String keterangan;
  final int urutan;
  final List<_ChatBaris> baris;

  const _TabObrolan({
    required this.kunci,
    required this.label,
    required this.keterangan,
    required this.urutan,
    required this.baris,
  });

  /// Jumlah obrolan di tab ini — dipakai di dalam pilnya. Sub-judul tidak
  /// dihitung: yang dibaca pemakai adalah "ada berapa orang di sini".
  int get jumlah => baris.where((b) => b.entri != null).length;
}

/// Satu baris yang digambar di dalam sebuah tab: sub-judul program studi, atau
/// satu baris obrolan.
class _ChatBaris {
  /// Terisi HANYA pada baris sub-judul.
  final String? judul;

  /// Jumlah obrolan di bawah sub-judul ini. Hanya berarti pada baris sub-judul.
  final int jumlah;

  /// Terisi HANYA pada baris obrolan.
  final _ChatEntry? entri;

  /// Keterangan kelas orang ini, mis. 'Manajemen (S1) · Semester 3'.
  ///
  /// Diisi untuk SELURUH baris kontak, tetapi hanya digambar di tab "Terbaru"
  /// — di sana seluruh kelompok bercampur dalam satu daftar berurut waktu,
  /// sehingga nama saja tidak menerangkan apa-apa. Di tab per semester
  /// keterangan ini tidak perlu karena pilnya sudah mengatakannya.
  final String? keterangan;

  const _ChatBaris.judul(String this.judul, this.jumlah)
      : entri = null,
        keterangan = null;

  const _ChatBaris.entri(_ChatEntry this.entri, {this.keterangan})
      : judul = null,
        jumlah = 0;
}

/// Kontak yang sudah ditempatkan ke sebuah tab, SEBELUM sub-judulnya disusun.
///
/// Dipakai sebagai perantara penyortiran: di dalam satu tab, program studi
/// menentukan urutan kelompok dan waktu pesan menentukan urutan di dalamnya.
class _BarisKontak {
  final _ChatEntry entri;
  final String? subJudul;
  final int urutanSub;

  /// Keterangan kelasnya, diteruskan ke baris yang digambar (lihat
  /// [_ChatBaris.keterangan]).
  final String keterangan;

  /// Posisi kontak ini di daftar yang sudah berurut waktu. Dipakai sebagai
  /// penentu kedua saat menyortir, sebab pengurutan Dart tidak dijamin stabil.
  final int indeks;

  const _BarisKontak({
    required this.entri,
    required this.subJudul,
    required this.urutanSub,
    required this.keterangan,
    required this.indeks,
  });
}
