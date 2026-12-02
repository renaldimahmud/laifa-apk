import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/chat_group.dart';
import '../models/chat_poll.dart';
import '../services/bumk_produk_service.dart';
import '../services/chat_service.dart';
import '../services/chat_live_service.dart';
import '../services/chat_group_service.dart';
import '../services/chat_poll_service.dart';
import '../services/storage_permission_service.dart';
import '../utils/chat_reply.dart';
import '../utils/poll_tally.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_poll_card.dart';
import '../widgets/chat_sticker_bubble.dart';
import '../widgets/chat_quote.dart';
import '../widgets/group_avatar.dart';
import '../widgets/net_image.dart';
import '../widgets/secure_avatar_dialog.dart';
import '../widgets/swipe_to_reply.dart';
// Impor melingkar dengan layar marketplace (`bumk_marketplace_screen.dart`
// mengimpor berkas ini untuk membuka ruang obrolan), dan memang disengaja:
// kartu barang membuka layar rincian iklan yang sama persis, bukan salinannya.
// Dart mengizinkan impor melingkar antarkelas layar seperti ini.
import 'bumk_marketplace_screen.dart'
    show BumkProductDetailScreen, kBumkKategori, kBumkKondisi, kBumkLokasi;
import 'chat_attach_sheet.dart';
import 'create_poll_sheet.dart';
import 'group_info_sheet.dart';
import 'sticker_picker_sheet.dart';

/// Layar satu percakapan — dipakai untuk obrolan pribadi MAUPUN grup.
///
/// Mode grup dinyalakan dengan mengisi [groupRoomId]; saat itu [targetNpm] dan
/// [targetName] tidak dipakai sama sekali. Sengaja tidak dibuat layar kedua:
/// gelembung pesan, lampiran gambar/berkas/lokasi, edit, tarik pesan,
/// multi-pilih, dan bilah inputnya identik untuk kedua mode, jadi menyalinnya
/// hanya akan menghasilkan dua salinan yang menyimpang saat diperbaiki.
class ChatRoomScreen extends StatefulWidget {
  final String myNpm;
  final String myName;

  /// Lawan bicara obrolan 1:1. Kosong di mode grup.
  final String targetNpm;
  final String targetName;
  final String? targetAvatar;
  final String? targetRole;

  /// Diisi HANYA untuk obrolan grup. Nilainya adalah room_id grup
  /// (`group_<hex>`) yang sekaligus kunci tabel `chat_groups`.
  final String? groupRoomId;
  final String? groupName;
  final String? groupPhotoUrl;
  final int groupMemberCount;

  /// Pesan yang sudah terisi di kotak ketik begitu ruang ini dibuka.
  ///
  /// Dipakai marketplace: pembeli yang menekan "Kirim pesan ke penjual"
  /// mendapati pertanyaannya beserta identitas barangnya sudah tertulis —
  /// tinggal dikirim, atau disunting dulu. Tanpa ini penjual hanya menerima
  /// "Halo" tanpa tahu barang mana yang dimaksud, padahal satu penjual bisa
  /// memasang beberapa iklan sekaligus.
  ///
  /// Sengaja TIDAK dikirim otomatis: yang terkirim harus tetap pesan yang
  /// dilihat dan disetujui pengirimnya.
  final String? draftPesan;

  /// Id iklan BUMK yang dikirimkan sebagai kartu barang saat ruang ini dibuka.
  ///
  /// Diisi marketplace saat pembeli menekan "Kirim pesan ke penjual": kartunya
  /// terkirim sekali di awal, sehingga penjual tahu barang mana yang dimaksud
  /// sejak pesan pertama. Lihat _kirimKartuProduk.
  final String? bagikanProdukId;

  const ChatRoomScreen({
    super.key,
    required this.myNpm,
    required this.myName,
    this.targetNpm = '',
    this.targetName = '',
    this.targetAvatar,
    this.targetRole,
    this.groupRoomId,
    this.groupName,
    this.groupPhotoUrl,
    this.groupMemberCount = 0,
    this.draftPesan,
    this.bagikanProdukId,
  }) : assert(
          groupRoomId != null || targetNpm != '',
          'ChatRoomScreen butuh targetNpm (obrolan 1:1) atau groupRoomId (grup).',
        );

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  /// Supaya menekan "Balas" langsung membawa kursor ke kotak ketik — tanpa ini
  /// pengguna harus menekan kotaknya sendiri dulu, dan di web balasan jadi
  /// terasa tidak bereaksi.
  final FocusNode _inputFocus = FocusNode();
  late final String _roomId;
  bool _isUploading = false;
  bool _isGettingLocation = false;
  bool _isLocationLocked = false;

  /// Penjaga agar kartu barang hanya dikirim SEKALI.
  ///
  /// Pengiriman itu menulis ke database, dan `initState` bisa berjalan lebih
  /// dari sekali untuk layar yang sama kalau rutenya dibangun ulang — tanpa
  /// penjaga ini, penjual bisa menerima kartu yang sama dua kali.
  bool _kartuProdukTerkirim = false;

  /// Cache + realtime ruang ini.
  ///
  /// Stream dibuat SEKALI di [initState]. Dulu ia dibuat di dalam `build`,
  /// sehingga setiap `setState` — termasuk timer survei tiap 3 detik — membuang
  /// stream lama dan memulai pemuatan 100 pesan dari awal; itulah yang membuat
  /// obrolan terasa "reload terus".
  late final ChatRoomLive _ruangLive;
  late final Stream<List<ChatMessage>> _aliranPesan;
  StreamSubscription<List<ChatMessage>>? _langgananPesan;

  /// Penjaga agar penandaan "sudah dibaca" tidak dikirim berkali-kali.
  bool _menandaiTerbaca = false;
  DateTime? _terakhirTandaiGrup;
  String? _idPesanTerakhir;

  // Kontrol auto-scroll & pencarian pesan
  bool _hasInitialScrolled = false;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Map<String, ChatMessage> _selectedMessages = <String, ChatMessage>{};

  /// Pesan yang sedang dibalas. Non-null berarti panel kutipan tampil di atas
  /// kotak ketik dan pesan berikutnya akan membawa kutipannya.
  ChatMessage? _replyTarget;

  /// Id pesan yang sedang berkedip setelah kutipannya diketuk. Hanya penanda
  /// tampilan, dibersihkan sendiri setelah ±1,5 detik.
  String? _highlightedMessageId;

  /// Kunci per pesan, dipakai untuk menggulir ke pesan asal saat kutipan
  /// diketuk. Hanya pesan yang sedang terbangun (terlihat di layar) yang punya
  /// konteks — lihat [_lompatKePesan].
  final Map<String, GlobalKey> _messageKeys = <String, GlobalKey>{};

  /// Daftar pesan yang terakhir digambar, diperbarui di dalam build TANPA
  /// setState. Dipakai callback yang berada di luar build — ketukan pada
  /// kutipan perlu tahu pesan asalnya masih termuat atau tidak.
  List<ChatMessage> _pesanTampil = const <ChatMessage>[];

  /// Daftar yang sama, TANPA saringan pencarian.
  ///
  /// Dipakai untuk memeriksa keadaan sebuah pesan apa adanya. Saat pencarian
  /// aktif, [_pesanTampil] hanya memuat pesan yang cocok dengan kata kuncinya —
  /// dan pesan yang ditarik tidak akan cocok, sehingga pemeriksaan lewat daftar
  /// itu menyimpulkan "pesannya tidak ada" lalu menampilkan kembali isi kutipan
  /// yang seharusnya sudah dinyatakan hilang.
  List<ChatMessage> _pesanSemua = const <ChatMessage>[];

  GlobalKey _kunciPesan(String id) =>
      _messageKeys.putIfAbsent(id, () => GlobalKey());

  /// Salinan TERBARU sebuah pesan dari daftar yang sedang dimuat.
  ///
  /// Objek [ChatMessage] yang dipegang sejak sebuah tombol ditekan tidak pernah
  /// ikut tersegarkan oleh stream: setiap dua detik datang objek-objek BARU.
  /// Jadi menanyakan "apakah pesan ini sudah ditarik?" kepada objek lama
  /// menjawab keadaan saat itu, bukan keadaan sekarang.
  ChatMessage? _pesanTerkini(String id) {
    if (id.isEmpty) return null;
    for (final m in _pesanSemua) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Lokasi yang tarik-otomatisnya sudah diminta, supaya tidak diminta lagi.
  ///
  /// Penarikannya dua permintaan tulis ke server (barisnya, lalu kutipan yang
  /// mengutipnya), dan sapuan ini berjalan dari dalam `build` — yang dibangun
  /// ulang setiap kali daftar pesan menyegar sendiri, setiap ketukan di kolom
  /// pencarian, dan setiap perubahan keadaan survei. Tanpa penjaga ini, satu
  /// lokasi yang kedaluwarsa bisa menembak puluhan permintaan tulis per menit
  /// selama pembaruan pertamanya belum juga mendarat.
  final Set<String> _lokasiSudahDimintaTarik = <String>{};

  /// Menarik lokasi yang sudah melewati batas 2 jam.
  ///
  /// JUJUR SOAL BATASNYA: sapuan ini berjalan di sisi klien, dari daftar pesan
  /// yang sedang dimuat. Dua akibatnya, dan keduanya disebut apa adanya:
  ///   * ia hanya berjalan selama ada orang yang membuka ruang obrolannya —
  ///     lokasi yang dibagikan lalu ruangnya tidak pernah dibuka lagi tidak
  ///     pernah ditarik dari database;
  ///   * ia hanya melihat [ChatService.kBatasPesanPerRuang] pesan terakhir,
  ///     jadi lokasi yang lebih tua dari itu tidak terjangkau.
  /// Yang benar-benar menegakkan janji "hilang dalam 2 jam" adalah tampilan,
  /// yang menyembunyikan lokasi kedaluwarsa walau barisnya masih ada. Sapuan
  /// ini yang membuat barisnya ikut hilang — dan kutipan yang mengutipnya ikut
  /// bersih, sebab ia lewat [ChatService.unsendMessage].
  Future<void> _sapuLokasiKedaluwarsa(List<ChatMessage> msgs) async {
    final now = DateTime.now().toUtc();
    for (final m in msgs) {
      if (m.isDeleted || m.attachmentType != 'location') continue;
      if (!kedaluwarsaLokasi(
        createdAt: m.createdAt,
        now: now,
        attachmentType: m.attachmentType,
      )) {
        continue;
      }
      // Ditambahkan SEBELUM await: itulah yang menahan permintaan kembar,
      // sebab seluruh perulangan ini berjalan sebelum await pertama selesai.
      if (!_lokasiSudahDimintaTarik.add(m.id)) continue;

      try {
        await ChatService.unsendMessage(
          messageId: m.id,
          reason:
              'Berbagi lokasi telah kedaluwarsa (otomatis ditarik demi privasi)',
        );
        _ruangLive.segarkanSekarang();
      } catch (e) {
        // Dikeluarkan lagi supaya putaran berikutnya mencoba sekali lagi —
        // lokasi yang gagal ditarik tidak boleh dibiarkan tampak sebagai
        // lokasi yang sudah aman.
        _lokasiSudahDimintaTarik.remove(m.id);
        debugPrint('Tarik lokasi kedaluwarsa dilewati: $e');
      }
    }
  }

  /// Mode grup: room_id datang dari pemanggil, bukan dihitung dari dua NPM.
  bool get _isGroup =>
      widget.groupRoomId != null && widget.groupRoomId!.isNotEmpty;

  /// Judul grup disimpan sebagai keadaan, bukan dibaca langsung dari widget,
  /// karena admin bisa mengganti namanya lewat lembar Info Grup tanpa menutup
  /// layar ini.
  /// UUID grup — kunci tabel `chat_groups` dan `chat_group_members`.
  ///
  /// Berbeda dari `_roomId` yang berbentuk 'group_<uuid>' dan dipakai untuk
  /// pesan. Info grup, keluar grup, dan penandaan sudah-dibaca memakai yang
  /// ini; mengirim/membaca pesan memakai `_roomId`.
  String _groupId = '';

  late String _groupName;
  String? _groupPhotoUrl;
  late int _groupMemberCount;

  /// Peran pemilik akun ini di grup. Null berarti belum diketahui, dan selama
  /// belum diketahui tombol admin — termasuk "Buat Survei" — disembunyikan.
  /// Menampilkannya lebih dulu lalu ditolak server hanya membuat bingung.
  bool? _isGroupAdmin;

  /// Keadaan survei grup: daftar surveinya, seluruh suaranya, dan jumlah
  /// anggota. Disimpan di layar, bukan di dalam StreamBuilder, karena
  /// pengisian dan penyematan diperbarui lebih dulu di layar ini lalu
  /// dikembalikan bila server menolak.
  PollState _pollState = const PollState();

  /// Pemicu penyegaran lembar survei yang sedang terbuka.
  ///
  /// Lembar itu hidup di rute terpisah, jadi `setState` di sini tidak
  /// membangunnya ulang. Nilainya sendiri tidak berarti apa-apa — yang
  /// dibaca adalah [_pollState] terbaru setiap kali angka ini berubah.
  final ValueNotifier<int> _pollRevisi = ValueNotifier<int>(0);

  /// Menyegarkan survei tiap 3 detik. Dibatalkan di dispose — tanpa itu,
  /// setiap ruang grup yang pernah dibuka akan terus menembak server.
  Timer? _pollTimer;
  bool _pollSedangMemuat = false;

  @override
  void initState() {
    super.initState();

    // Kunci ruang grup selalu berawalan 'group_'. Diperiksa di sini, bukan di
    // konstruktor, sebab `startsWith` bukan nilai konstanta dan konstruktornya
    // `const` (lihat assert di sana). Salah memberi kunci ruang 1:1 akan
    // menghasilkan "grup" tak terlihat yang pesannya menimpa obrolan pribadi.
    assert(
      !_isGroup || ChatGroupService.isGroupRoom(widget.groupRoomId!),
      'groupRoomId harus kunci ruang grup (berawalan group_), bukan kunci ruang 1:1.',
    );

    _groupName = widget.groupName ?? 'Grup';
    _groupPhotoUrl = widget.groupPhotoUrl;
    _groupMemberCount = widget.groupMemberCount;

    if (_isGroup) {
      _roomId = widget.groupRoomId!;
      // Kunci ruang obrolan 'group_<uuid>' vs UUID grup: lihat catatan di
      // deklarasi _groupId. Keduanya dibutuhkan di layar ini.
      _groupId = groupIdFromChatRoomId(_roomId) ?? '';
      // Status baca grup disimpan per anggota (last_read_at), bukan pada
      // kolom `is_read` pesan.
      ChatService.markGroupRead(groupId: _groupId, myNpm: widget.myNpm);
      _muatPeranGrup();
      _muatSurvei();
      _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        // Timer hidup sampai dispose, tetapi tidak perlu menembak server saat
        // aplikasi di latar.
        if (WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed) {
          _muatSurvei();
        }
      });
    } else {
      _roomId = ChatService.getRoomId(widget.myNpm, widget.targetNpm);
      ChatService.markMessagesAsRead(roomId: _roomId, myNpm: widget.myNpm);
      // Ambil foto lawan bicara terbaru (paksa lewati cache agar tidak basi)
      ChatService.fetchAvatar(widget.targetNpm, force: true).then((_) {
        if (mounted) setState(() {});
      });
    }

    _ruangLive = ChatLiveService.ruang(_roomId);
    _aliranPesan = _ruangLive.aliran;
    // Pendengar kedua untuk efek samping (tandai terbaca, muat survei, gulir
    // otomatis). StreamBuilder tetap memakai aliran yang sama.
    _langgananPesan = _aliranPesan.listen(_saatPesanBerubah);

    // Draf dari pemanggil dipasang sebelum kotak ketiknya digambar, dan
    // kursornya ditaruh di ujung supaya tinggal menekan kirim. Keyboard
    // dimunculkan setelah frame pertama: fokus yang diminta sebelum kotak
    // ketiknya ada di layar tidak menghasilkan apa-apa.
    final draf = (widget.draftPesan ?? '').trim();
    if (draf.isNotEmpty) {
      _msgController.text = draf;
      _msgController.selection =
          TextSelection.collapsed(offset: _msgController.text.length);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _inputFocus.requestFocus();
      });
    }

    // Kartu barang dari marketplace dikirim di sini, bukan dititipkan ke
    // pesan pertama: penjual harus sudah melihat barang mana yang ditanyakan
    // sebelum membaca pertanyaannya.
    final idProduk = (widget.bagikanProdukId ?? '').trim();
    if (!_isGroup && idProduk.isNotEmpty) {
      _kirimKartuProduk(idProduk);
    }
  }

  void _scrollToBottom() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  /// Sebab kegagalan yang bisa dibaca manusia, dipotong agar tidak memenuhi
  /// layar.
  ///
  /// `PostgrestException.toString()` berbentuk
  /// "PostgrestException(message: <sebab>, code: <kode>, details: ..., ...)".
  /// Yang berguna hanya bagian <sebab>; sisanya hanya derau bagi pengguna.
  static String _shortReason(Object error) {
    var text = error.toString();
    final marker = text.indexOf('message: ');
    if (marker >= 0) text = text.substring(marker + 'message: '.length);
    final code = text.indexOf(', code:');
    if (code >= 0) text = text.substring(0, code);
    final close = text.indexOf(')');
    if (close >= 0) text = text.substring(0, close);
    text = text.trim();
    if (text.isEmpty) return 'Coba lagi sebentar lagi.';
    return text.length > 140 ? '${text.substring(0, 140)}...' : text;
  }

  /// Mengirim kartu barang BUMK ke ruang ini — sekali, saat ruangnya dibuka
  /// dari sebuah iklan.
  ///
  /// Sengaja TIDAK menunggu ditekan lagi oleh pembelinya: menekan "Kirim pesan
  /// ke penjual" di marketplace sudah menyatakan maksud itu, dan penjual yang
  /// menerima obrolan tanpa keterangan barang harus bertanya balik "maksudnya
  /// yang mana?". Yang tetap menunggu giliran pengirimnya adalah teks
  /// pertanyaannya — itu yang tertulis di kotak ketik dan belum terkirim.
  Future<void> _kirimKartuProduk(String productId) async {
    if (_kartuProdukTerkirim) return;
    _kartuProdukTerkirim = true;

    try {
      final ringkasan = await BumkProdukService.fetchRingkasan(productId);
      if (ringkasan == null) {
        // Iklannya tidak terbaca (sudah dihapus, atau jaringannya bermasalah).
        // Kartunya dilewati diam-diam: pertanyaan pembelinya tetap bisa
        // dikirim, dan menuduh "iklan sudah tidak ada" di sini belum tentu
        // benar.
        debugPrint('Kartu barang dilewati: iklan $productId tidak terbaca.');
        _kartuProdukTerkirim = false;
        return;
      }

      final pesanTerkirim = await ChatService.sendProductMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        receiverNpm: widget.targetNpm,
        receiverName: widget.targetName,
        produk: ringkasan,
      );
      _catatPesanTerkirim(pesanTerkirim);
      _scrollToBottom();
    } catch (e) {
      if (!mounted) return;
      debugPrint('Gagal mengirim kartu barang: $e');
      final sebab = _shortReason(e);
      // Sama seperti kutipan balasan: kolom yang belum ada adalah sebab yang
      // paling gampang ditelusuri sendiri, jadi ditambahkan penunjuk
      // berkasnya. Galat asli dari server tetap ditampilkan di atasnya.
      final petunjuk = sebab.contains('product_id')
          ? '\n\nKartu barang butuh supabase/chat_product_share.sql dijalankan di Supabase.'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Kartu barang gagal terkirim.\n$sebab$petunjuk'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _handleSendText() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    _msgController.clear();

    // Kutipan dipegang sekarang dan mode balas LANGSUNG ditutup, bukan setelah
    // await. Kalau tidak, dua ketukan cepat pada tombol kirim akan mengirim dua
    // balasan yang sama-sama mengutip pesan yang sama.
    final targetBalas = _replyTarget;
    if (targetBalas != null) setState(() => _replyTarget = null);
    final kutipan = targetBalas == null ? null : _kutipanDari(targetBalas);

    try {
      final pesanTerkirim = await ChatService.sendTextMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris TANPA receiver itulah
        // yang menandainya sebagai pesan grup. Mengirim string kosong di sini
        // akan membuatnya terbaca sebagai obrolan pribadi tanpa lawan bicara.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        content: text,
        replyToId: kutipan?.id,
        replyToSender: kutipan?.sender,
        replyToPreview: kutipan?.preview,
        replyToType: kutipan?.type,
      );
      _catatPesanTerkirim(pesanTerkirim);
      _scrollToBottom();
    } catch (e) {
      // Di grup, pengiriman bisa ditolak server karena keanggotaan sudah
      // dicabut saat ruang ini masih terbuka. Tanpa penanganan ini teksnya
      // terlanjur hilang dari kotak ketik dan pengguna tidak tahu mengapa
      // pesannya tidak pernah muncul.
      debugPrint('Gagal mengirim pesan: $e');
      if (!mounted) return;
      // Kembalikan teksnya supaya tidak perlu diketik ulang.
      if (_msgController.text.trim().isEmpty) _msgController.text = text;
      // Kembalikan juga mode balasnya: menggeser ulang gelembung yang tadi
      // hanya karena pengiriman gagal itu menyebalkan.
      if (targetBalas != null && _replyTarget == null) {
        setState(() => _replyTarget = targetBalas);
      }
      // Sebabnya ditampilkan APA ADANYA, bukan ditebak. Menuduh "Anda mungkin
      // sudah tidak menjadi anggota grup" padahal masalahnya kolom database
      // yang belum dimigrasi menyesatkan siapa pun yang menelusurinya — dan
      // itu sempat terjadi.
      final sebab = _shortReason(e);
      // Kolom kutipan yang belum ada adalah sebab yang paling gampang
      // ditelusuri sendiri, jadi ditambahkan penunjuk berkasnya. Ini BUKAN
      // tebakan: yang dicocokkan adalah nama kolomnya sendiri, dan galat asli
      // dari server tetap ditampilkan di atasnya.
      final petunjuk = sebab.contains('reply_to_')
          ? '\n\nFitur balas butuh supabase/chat_reply.sql dijalankan di Supabase.'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pesan gagal terkirim.\n$sebab$petunjuk'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _pickAndSendImage() async {
    if (_isUploading || _isGettingLocation || _isLocationLocked) return;

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1024,
      maxHeight: 1024,
      imageQuality: 70,
    );
    // Batal memilih gambar bukan alasan membuang mode balas — pengguna hampir
    // pasti mengulanginya.
    if (picked == null) return;

    final targetBalas = _replyTarget;
    final kutipan = targetBalas == null ? null : _kutipanDari(targetBalas);

    setState(() => _isUploading = true);
    try {
      final pesanTerkirim = await ChatService.sendDriveFileMessage(
        // Dibaca sebagai byte, bukan dibungkus `File`: `dart:io` tidak
        // berfungsi di web, sehingga lampiran gambar dulu mati di PWA.
        bytes: await picked.readAsBytes(),
        fileName: picked.name,
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris tanpa receiver itulah
        // yang menandainya sebagai pesan grup.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        isImage: true,
        replyToId: kutipan?.id,
        replyToSender: kutipan?.sender,
        replyToPreview: kutipan?.preview,
        replyToType: kutipan?.type,
      );
      _catatPesanTerkirim(pesanTerkirim);
      // Baru dilepas setelah benar-benar terkirim; di blok catch sengaja
      // dibiarkan menyala supaya tinggal menekan kirim lagi.
      if (mounted && targetBalas != null) setState(() => _replyTarget = null);
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal upload gambar: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  /// Membuka lembar pemilih stiker, lalu mengirim yang diketuk.
  ///
  /// Ini jalur pengiriman paling ringan di layar ini: tidak ada berkas yang
  /// dibaca dari perangkat dan tidak ada unggahan. Stiker yang dipilih sudah
  /// lama ada di penyimpanan server — yang dikirim hanya tautannya.
  Future<void> _kirimStiker() async {
    if (_isUploading || _isGettingLocation || _isLocationLocked) return;

    final stiker = await showStickerPickerSheet(context: context);
    // Ditutup tanpa memilih: bukan alasan membuang mode balas, sama seperti
    // batal memilih gambar.
    if (stiker == null) return;
    if (!mounted) return;

    final targetBalas = _replyTarget;
    final kutipan = targetBalas == null ? null : _kutipanDari(targetBalas);

    try {
      final pesanTerkirim = await ChatService.sendStickerMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris tanpa receiver itulah
        // yang menandainya sebagai pesan grup.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        imageUrl: stiker.imageUrl,
        replyToId: kutipan?.id,
        replyToSender: kutipan?.sender,
        replyToPreview: kutipan?.preview,
        replyToType: kutipan?.type,
      );
      _catatPesanTerkirim(pesanTerkirim);
      // Baru dilepas setelah benar-benar terkirim — pola yang sama dengan
      // lampiran gambar. Di blok catch sengaja dibiarkan menyala supaya tinggal
      // menekan stikernya lagi.
      if (mounted && targetBalas != null) setState(() => _replyTarget = null);
      _scrollToBottom();
    } catch (e) {
      debugPrint('Gagal mengirim stiker: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stiker gagal terkirim.\n${_shortReason(e)}'),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 8),
        ),
      );
    }
  }

  Future<void> _handleShareLocation() async {
    if (_isLocationLocked || _isGettingLocation || _isUploading) return;
    _isLocationLocked = true;
    setState(() => _isGettingLocation = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Layanan GPS nonaktif. Silakan aktifkan GPS terlebih dahulu.')),
          );
        }
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Izin akses lokasi ditolak.')),
            );
          }
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan Aplikasi.')),
          );
        }
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );

      final targetBalas = _replyTarget;
      final kutipan = targetBalas == null ? null : _kutipanDari(targetBalas);

      final terkirim = await ChatService.sendLocationMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris tanpa receiver itulah
        // yang menandainya sebagai pesan grup.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        latitude: position.latitude,
        longitude: position.longitude,
        replyToId: kutipan?.id,
        replyToSender: kutipan?.sender,
        replyToPreview: kutipan?.preview,
        replyToType: kutipan?.type,
      );

      // `terkirim` null bila pengiriman ditelan pembatas 5 detik. Itu bukan
      // galat, tetapi juga bukan alasan membuang mode balas — pesan yang tidak
      // pernah terkirim tidak boleh ikut menghabiskan kutipannya.
      _catatPesanTerkirim(terkirim);
      if (terkirim != null && mounted && targetBalas != null) {
        setState(() => _replyTarget = null);
      }

      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal mengambil lokasi: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isGettingLocation = false);
      Future.delayed(const Duration(seconds: 5), () {
        _isLocationLocked = false;
        if (mounted) setState(() {});
      });
    }
  }

  /// HANYA untuk lampiran gambar. Stiker sengaja tidak bisa diketuk untuk
  /// diperbesar — lihat komentar di cabang stiker `_buildChatBubble`.
  void _openFullScreenImage(String imageUrl, String senderName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (ctx) => FullScreenImageViewer(
          imageUrl: imageUrl,
          title: 'Foto dari $senderName',
        ),
      ),
    );
  }

  /// Kutipan yang akan ikut terkirim untuk pesan berikutnya, atau null bila
  /// tidak sedang membalas — atau bila pesan asalnya ternyata sudah ditarik.
  ///
  /// Keadaan pesan asal dibaca ULANG dari daftar terbaru, bukan dari [asal]
  /// yang tertangkap saat tombol Balas ditekan. Ini bukan kehati-hatian
  /// berlebih: kutipan adalah SALINAN yang tersimpan permanen, sedangkan
  /// pembersihan kutipan hanya berjalan sekali — persis saat penarikannya
  /// terjadi. Orang yang menekan Balas lalu pesannya ditarik sebelum ia sempat
  /// mengirim masih memegang salinan lamanya; tanpa pembacaan ulang di sini,
  /// isi yang sudah ditarik ikut terawetkan selamanya di baris balasannya, dan
  /// penarikan itu kehilangan artinya tanpa satu pun galat muncul.
  ({String id, String sender, String preview, String type})? _kutipanDari(
      ChatMessage asal) {
    final terkini = _pesanTerkini(asal.id) ?? asal;

    // Ditarik berarti kutipannya tidak jadi dipasang sama sekali. Memasangnya
    // sebagai "Pesan ini telah ditarik" hanya menambah baris yang tidak
    // menerangkan apa pun, sedangkan isi pesannya tetap terkirim seperti biasa.
    if (terkini.isDeleted) {
      // Diberitahukan, bukan didiamkan: pengirimnya mengetik dengan kutipan
      // masih terpampang di layar, dan balasan yang tiba-tiba terkirim tanpa
      // kutipan akan terbaca seperti aplikasi yang mengabaikannya.
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Pesan yang dibalas sudah ditarik — '
                'balasan dikirim tanpa kutipan.'),
            duration: Duration(seconds: 3),
          ),
        );
      }
      return null;
    }

    final now = DateTime.now().toUtc();
    final kedaluwarsa = kedaluwarsaLokasi(
      createdAt: terkini.createdAt,
      now: now,
      attachmentType: terkini.attachmentType,
    );
    return (
      id: terkini.id,
      sender: labelPengirimKutipan(
        isMe: terkini.senderNpm == widget.myNpm,
        senderName: terkini.senderName,
      ),
      preview: pratinjauKutipan(
        attachmentType: terkini.attachmentType,
        content: terkini.content,
        isDeleted: terkini.isDeleted,
        isLocationExpired: kedaluwarsa,
      ),
      type: jenisKutipan(
        attachmentType: terkini.attachmentType,
        isDeleted: terkini.isDeleted,
        isLocationExpired: kedaluwarsa,
      ),
    );
  }

  // ── Survei ────────────────────────────────────────────────────────────────

  /// Menyegarkan peran pemilik akun ini di grup.
  ///
  /// Dibaca dari daftar anggotanya, bukan dari `widget.groupMemberCount` —
  /// jumlah anggota tidak menerangkan peran siapa pun.
  Future<void> _muatPeranGrup() async {
    if (_groupId.isEmpty) return;
    try {
      final anggota = await ChatGroupService.getGroupMembers(_groupId);
      if (!mounted) return;
      final saya = anggota.where((m) => m.npm.trim() == widget.myNpm.trim());
      setState(() {
        _isGroupAdmin = saya.isNotEmpty && saya.first.isAdmin;
      });
    } catch (e) {
      debugPrint('Peran grup tidak terbaca: $e');
    }
  }

  /// Satu putaran pembacaan keadaan survei.
  Future<void> _muatSurvei() async {
    if (_groupId.isEmpty || _pollSedangMemuat) return;
    _pollSedangMemuat = true;
    try {
      // Keadaan yang sedang tampil ikut dikirim: bagian yang gagal dibaca
      // dipertahankan apa adanya, bukan diganti kosong.
      final hasil = await ChatPollService.fetchPollState(_groupId,
          sebelumnya: _pollState);
      if (!mounted) return;
      _pasangSurvei(hasil);
    } finally {
      _pollSedangMemuat = false;
    }
  }

  /// Memasang keadaan survei yang baru, dan memberi tahu lembar tersemat.
  ///
  /// `setState` di layar ini TIDAK menyentuh isi lembar survei: lembar itu
  /// hidup di rute terpisah, sehingga kartunya akan tetap memperlihatkan
  /// keadaan saat ia dibuka. Tanpa [_pollRevisi], menekan opsi atau tombol
  /// Tutup/Sematkan di dalam lembar tampak tidak melakukan apa pun — padahal
  /// perubahannya sudah tersimpan di server.
  void _pasangSurvei(PollState baru) {
    // Timer survei berjalan tiap 8 detik; tanpa pembanding ini layar dibangun
    // ulang 7-8 kali semenit walau tidak ada suara yang berubah.
    if (_sidikSurvei(baru) == _sidikSurvei(_pollState)) return;
    setState(() => _pollState = baru);
    _pollRevisi.value++;
  }

  int _sidikSurvei(PollState s) => Object.hash(
        s.memberCount,
        Object.hashAll(
            s.polls.map((p) => Object.hash(p.id, p.closedAt, p.pinned))),
        Object.hashAll(s.votes.values.expand((vs) => vs).map((v) => Object.hash(
            v.pollId, v.voterNpm, v.optionIndex, v.answerText, v.updatedAt))),
      );

  // ── Efek samping dari aliran pesan ──────────────────────────────────────

  /// Dipanggil setiap kali daftar pesan berubah, di luar build.
  void _saatPesanBerubah(List<ChatMessage> msgs) {
    if (!mounted) return;

    _tandaiTerbacaBilaPerlu(msgs);

    // Kartu survei yang pesannya baru tiba bisa tampil sebagai balon teks
    // sampai timer survei berikutnya; minta datanya sekarang.
    if (_isGroup &&
        msgs.any((m) => m.isPoll && _pollState.pollById(m.pollId) == null)) {
      _muatSurvei();
    }

    final idTerakhir = msgs.isEmpty ? '' : msgs.last.id;
    final adaBaru = idTerakhir.isNotEmpty && idTerakhir != _idPesanTerakhir;
    _idPesanTerakhir = idTerakhir;
    if (adaBaru && _dekatDasar()) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom();
      });
    }
  }

  bool _dekatDasar() {
    if (!_scrollController.hasClients) return false;
    final posisi = _scrollController.position;
    return posisi.maxScrollExtent - posisi.pixels < 200;
  }

  /// Menandai pesan yang masuk terbaca — HANYA bila pesan itu benar-benar
  /// sedang dilihat.
  Future<void> _tandaiTerbacaBilaPerlu(List<ChatMessage> msgs) async {
    if (_menandaiTerbaca || msgs.isEmpty) return;

    // Aplikasi di latar atau ada lembar/dialog di atas ruang ini: pesannya
    // tidak terlihat, jadi tidak boleh dianggap terbaca.
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
      return;
    }
    final rute = ModalRoute.of(context);
    if (rute != null && !rute.isCurrent) return;

    if (_isGroup) {
      // Status baca grup ada di keanggotaan (last_read_at), bukan is_read.
      final terbaru = msgs.last.createdAt;
      if (_terakhirTandaiGrup != null &&
          !terbaru.isAfter(_terakhirTandaiGrup!)) {
        return;
      }
      final sampai = terbaru.add(const Duration(seconds: 1));
      final target = sampai.isAfter(DateTime.now()) ? sampai : DateTime.now();
      _menandaiTerbaca = true;
      _terakhirTandaiGrup = terbaru;
      try {
        await ChatService.markGroupRead(
          groupId: _groupId,
          myNpm: widget.myNpm,
          sampai: target,
        );
        ChatLiveService.daftar(widget.myNpm)
            .laporTerbaca(roomId: _roomId, lastReadAt: target);
      } finally {
        _menandaiTerbaca = false;
      }
      return;
    }

    if (!ChatService.adaPesanMasukBelumDibaca(msgs, widget.myNpm)) return;
    _menandaiTerbaca = true;
    try {
      await ChatService.markMessagesAsRead(
        roomId: _roomId,
        myNpm: widget.myNpm,
      );
      // Tandai cache lokal juga, supaya tidak terpicu berulang sebelum
      // perubahan barisnya datang kembali dari server.
      final belumDibaca = [
        for (final m in _ruangLive.pesan)
          if (m.receiverNpm.trim() == widget.myNpm.trim() && !m.isRead)
            m.copyWith(isRead: true),
      ];
      if (belumDibaca.isNotEmpty) {
        _ruangLive.terapkanPerubahan(ganti: belumDibaca);
      }
      ChatLiveService.daftar(widget.myNpm).laporTerbaca(roomId: _roomId);
    } finally {
      _menandaiTerbaca = false;
    }
  }

  /// Menampilkan pesan yang baru kita tulis tanpa menunggu realtime.
  void _catatPesanTerkirim(ChatMessage? pesan) {
    if (pesan != null) _ruangLive.sisipkan(pesan);
  }

  ChatPoll? _surveiUntukPesan(ChatMessage msg) =>
      _pollState.pollById(msg.pollId);

  bool _bolehMengelolaSurvei(ChatPoll poll) => bolehMengelolaSurvei(
        poll: poll,
        myNpm: widget.myNpm,
        isAdmin: _isGroupAdmin == true,
      );

  /// Menyimpan suara: mengganti keadaan di layar lebih dulu, lalu menulis ke
  /// server, dan mengembalikannya bila server menolak.
  ///
  /// Dibalik urutannya dari sekadar menunggu server, sebab daftar survei baru
  /// disegarkan tiap 3 detik — tanpa pembaruan di muka, orang yang baru menekan
  /// pilihannya akan melihat pilihannya belum berubah selama tiga detik.
  Future<void> _kirimSuara(
    ChatPoll poll, {
    int? optionIndex,
    String? answerText,
  }) async {
    if (poll.isClosed) return;

    final sebelum = _pollState;
    final daftar = List<ChatPollVote>.from(_pollState.votesFor(poll.id))
      ..removeWhere((v) => v.voterNpm.trim() == widget.myNpm.trim());

    final pilihanBaru = optionIndex ??
        suaraSaya(sebelum.votesFor(poll.id), widget.myNpm)?.optionIndex;
    final teksBaru = (answerText ?? '').trim().isEmpty
        ? suaraSaya(sebelum.votesFor(poll.id), widget.myNpm)?.answerText
        : answerText!.trim();

    daftar.add(ChatPollVote(
      pollId: poll.id,
      voterNpm: widget.myNpm,
      voterName: widget.myName,
      optionIndex: pilihanBaru,
      answerText: teksBaru,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    ));

    _pasangSurvei(PollState(
      polls: sebelum.polls,
      votes: {...sebelum.votes, poll.id: daftar},
      memberCount: sebelum.memberCount,
    ));

    try {
      await ChatPollService.castVote(
        pollId: poll.id,
        voterNpm: widget.myNpm,
        voterName: widget.myName,
        optionIndex: pilihanBaru,
        answerText: teksBaru,
      );
      _muatSurvei();
    } catch (e) {
      if (!mounted) return;
      _pasangSurvei(sebelum);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Suara gagal disimpan.\n${_shortReason(e)}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _tutupSurvei(ChatPoll poll) async {
    final konfirmasi = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tutup survei?'),
        content: const Text(
          'Setelah ditutup, tidak ada lagi yang bisa mengisi. Rekapannya tetap '
          'terbaca, tetapi survei tidak bisa dibuka kembali dari aplikasi.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
    if (konfirmasi != true || !mounted) return;

    final sebelum = _pollState;
    _pasangSurvei(PollState(
      polls: sebelum.polls
          .map(
              (p) => p.id == poll.id ? p.copyWith(closedAt: DateTime.now()) : p)
          .toList(),
      votes: sebelum.votes,
      memberCount: sebelum.memberCount,
    ));

    try {
      await ChatPollService.closePoll(poll.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Survei ditutup.'), duration: Duration(seconds: 2)),
        );
      }
      _muatSurvei();
    } catch (e) {
      if (!mounted) return;
      _pasangSurvei(sebelum);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal menutup survei.\n${_shortReason(e)}'),
            backgroundColor: Colors.red),
      );
    }
  }

  Future<void> _sematkanSurvei(ChatPoll poll) async {
    final semat = !poll.pinned;
    final sebelum = _pollState;

    // Satu grup hanya punya satu survei tersemat, jadi menyematkan yang ini
    // sekaligus melepas yang lain — di layar maupun di database.
    _pasangSurvei(PollState(
      polls: sebelum.polls
          .map((p) => p.id == poll.id
              ? p.copyWith(pinned: semat)
              : p.copyWith(pinned: false))
          .toList(),
      votes: sebelum.votes,
      memberCount: sebelum.memberCount,
    ));

    try {
      await ChatPollService.setPinned(
          groupId: _groupId, pollId: poll.id, pinned: semat);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(semat
                ? 'Survei disematkan di atas.'
                : 'Sematan survei dilepas.'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
      _muatSurvei();
    } catch (e) {
      if (!mounted) return;
      _pasangSurvei(sebelum);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text('Gagal menyematkan survei.\n${_shortReason(e)}'),
            backgroundColor: Colors.red),
      );
    }
  }

  /// Membuka lembar "Buat Survei".
  Future<void> _buatSurvei() async {
    if (_isGroupAdmin != true) return;
    final survei = await showCreatePollSheet(
      context: context,
      roomId: _roomId,
      groupId: _groupId,
      myNpm: widget.myNpm,
      myName: widget.myName,
    );
    if (survei == null || !mounted) return;
    // Pesan kartu survei dibuat di layanan terpisah dan tidak dikembalikan ke
    // layar ini, jadi ambil ulang cache ruang sekarang juga.
    _ruangLive.segarkanSekarang();
    _muatSurvei();
    _scrollToBottom();
  }

  /// Membuka kartu survei di dalam lembar tersendiri.
  ///
  /// Bilah tersemat sengaja membuka lembar, bukan menggulir ke pesannya.
  /// Menyematkan gunanya supaya survei bertahan berhari-hari — dan dalam sehari
  /// kartunya pasti sudah tergeser keluar dari 100 pesan yang dimuat, sehingga
  /// menggulir ke pesan akan gagal justru pada kasus utamanya.
  void _bukaLembarSurvei(ChatPoll poll) {
    final adaDiRiwayat =
        _pesanTampil.any((m) => m.id == (poll.messageId ?? ''));

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 12),
                // Kartu yang sama persis dengan yang di riwayat, sehingga
                // rekapan dan isiannya tidak pernah berbeda di dua tempat.
                //
                // Dibalut ValueListenableBuilder karena lembar ini hidup di
                // rute terpisah: tanpa itu kartunya membeku pada keadaan saat
                // dibuka, dan menekan opsi atau Tutup di sini tampak tidak
                // melakukan apa pun walau perubahannya sudah tersimpan.
                ValueListenableBuilder<int>(
                  valueListenable: _pollRevisi,
                  builder: (_, __, ___) {
                    // Dibaca ulang dari keadaan terbaru, bukan dari `poll`
                    // yang tertangkap saat bilah tersemat diketuk — kalau
                    // tidak, tanda "tersemat" dan "ditutup" ikut membeku.
                    final terkini = _pollState.pollById(poll.id) ?? poll;
                    final bolehKelola = _bolehMengelolaSurvei(terkini);
                    return SingleChildScrollView(
                      child: ChatPollCard(
                        // Kunci tetap memakai id, bukan revisi: kalau ikut
                        // berubah, kartunya dibangun ulang dari nol dan
                        // ketikan jawaban yang sedang berjalan ikut hilang.
                        key: ValueKey('sheet-${terkini.id}'),
                        poll: terkini,
                        votes: _pollState.votesFor(terkini.id),
                        myNpm: widget.myNpm,
                        memberCount: _pollState.memberCount,
                        bolehMengelola: bolehKelola,
                        onVote: ({int? optionIndex, String? answerText}) =>
                            _kirimSuara(
                          terkini,
                          optionIndex: optionIndex,
                          answerText: answerText,
                        ),
                        onClosePoll: () => _tutupSurvei(terkini),
                        onPin: () => _sematkanSurvei(terkini),
                      ),
                    );
                  },
                ),
                if (adaDiRiwayat)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _lompatKePesan(poll.messageId ?? '');
                    },
                    icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                    label: const Text('Lihat di riwayat obrolan'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Mulai membalas [msg]: panel kutipan muncul di atas kotak ketik.
  void _mulaiBalas(ChatMessage msg) {
    final now = DateTime.now().toUtc();
    // Pesan yang sudah ditarik tidak bisa dibalas — yang akan terlihat di
    // kutipan hanya keterangan "telah ditarik", dan itu tidak menerangkan apa
    // pun kepada pembacanya.
    if (msg.isDeleted ||
        kedaluwarsaLokasi(
            createdAt: msg.createdAt,
            now: now,
            attachmentType: msg.attachmentType)) {
      return;
    }
    setState(() {
      _replyTarget = msg;
      // Mode tandai dan mode balas tidak pernah dipakai bersamaan; menyisakan
      // yang lama hanya membuat layar bingung dibaca.
      _selectedMessages.clear();
    });
    _inputFocus.requestFocus();
  }

  void _batalBalas() {
    if (_replyTarget == null) return;
    setState(() => _replyTarget = null);
  }

  /// Menggulir ke pesan yang dikutip lalu mengedipkannya sekejap.
  ///
  /// Pesan asal bisa saja sudah tidak ada di riwayat yang dimuat (ruang obrolan
  /// hanya memuat 100 pesan terakhir), dan itu keterangan yang jujur — lebih
  /// baik daripada diam tanpa penjelasan.
  Future<void> _lompatKePesan(String idPesan) async {
    if (!mounted || idPesan.isEmpty) return;

    final daftar = _pesanTampil;
    final indeks = daftar.indexWhere((m) => m.id == idPesan);
    if (indeks < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Pesan asli tidak ada di riwayat yang sedang dimuat.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    final kunci = _messageKeys[idPesan];
    final konteks = kunci?.currentContext;
    if (konteks != null) {
      await Scrollable.ensureVisible(
        konteks,
        duration: const Duration(milliseconds: 300),
        alignment: 0.4,
        curve: Curves.easeOut,
      );
    } else {
      await _cariPesanDenganBagiDua(daftar, indeks);
    }

    if (!mounted) return;
    setState(() => _highlightedMessageId = idPesan);
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    setState(() => _highlightedMessageId = null);
  }

  /// Mencari posisi gulir sebuah pesan di dalam daftar yang hanya membangun
  /// baris yang terlihat di layar.
  ///
  /// `ListView.builder` tidak membangun baris di luar layar, jadi kunci pesan
  /// yang jauh belum punya konteks dan `Scrollable.ensureVisible` tidak bisa
  /// dipakai langsung. Menebak dari perbandingan indeks saja juga meleset:
  /// tinggi gelembung tidak seragam — gambar 190 px, lokasi lebih tinggi lagi,
  /// teks satu baris jauh lebih pendek.
  ///
  /// Karena itu tebakannya diperbaiki berulang: lompat ke satu titik, lihat
  /// pesan indeks berapa saja yang benar-benar terbangun, lalu persempit
  /// rentangnya seperti pencarian bagi dua. Dibatasi [maksPutaran] putaran
  /// supaya tidak pernah berputar tanpa henti.
  Future<void> _cariPesanDenganBagiDua(
      List<ChatMessage> daftar, int indeksTarget) async {
    final posisi =
        _scrollController.hasClients ? _scrollController.position : null;
    if (posisi == null) return;

    const maksPutaran = 8;
    double batasBawah = 0;
    double batasAtas = 1;

    // Tebakan awal: perbandingan indeks. Untuk percakapan yang isinya seragam
    // (kebanyakan teks pendek) tebakan ini sering langsung tepat.
    double fraksi =
        daftar.length <= 1 ? 0.0 : indeksTarget / (daftar.length - 1);

    for (var putaran = 0; putaran < maksPutaran; putaran++) {
      final maks = _scrollController.position.maxScrollExtent;
      if (maks <= 0) return;
      _scrollController.jumpTo((fraksi * maks).clamp(0.0, maks));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;

      final kunci = _messageKeys[daftar[indeksTarget].id];
      final konteks = kunci?.currentContext;
      // Penjagaannya pada konteksnya sendiri, bukan pada State: setelah
      // `endOfFrame` di atas, barisnya bisa saja sudah dibuang dari pohon
      // widget walaupun layar ini masih hidup.
      if (konteks != null && konteks.mounted) {
        await Scrollable.ensureVisible(
          konteks,
          duration: const Duration(milliseconds: 250),
          alignment: 0.4,
          curve: Curves.easeOut,
        );
        return;
      }

      // Pesan mana saja yang terbangun setelah lompatan tadi.
      int terbangunTerkecil = -1;
      int terbangunTerbesar = -1;
      for (var i = 0; i < daftar.length; i++) {
        if (_messageKeys[daftar[i].id]?.currentContext != null) {
          if (terbangunTerkecil < 0) terbangunTerkecil = i;
          terbangunTerbesar = i;
        }
      }
      if (terbangunTerkecil < 0) return;

      if (indeksTarget < terbangunTerkecil) {
        // Sudah terlalu jauh ke bawah.
        batasAtas = fraksi;
      } else if (indeksTarget > terbangunTerbesar) {
        // Belum cukup jauh.
        batasBawah = fraksi;
      } else {
        return;
      }
      if ((batasAtas - batasBawah).abs() < 0.01) return;
      fraksi = (batasBawah + batasAtas) / 2;
    }
  }

  void _showMessageOptions(ChatMessage msg, bool isMe) {
    if (msg.isDeleted) return;

    final isLocation = msg.attachmentType == 'location';
    // Pesan survei TIDAK boleh disunting: menyunting `content` akan membuat
    // pertanyaan di pesan berbeda dari pertanyaan di baris surveinya, dan
    // kartunya akan menampilkan pertanyaan yang berbeda dari yang dibaca di
    // daftar obrolan.
    final isPoll = msg.isPoll;
    final canModify = isMe && msg.canModify && !isPoll;
    // Lokasi terkini selalu bisa di-unsend kapan saja demi privasi
    final canUnsend = isMe && (msg.canModify || isLocation);
    final survei = isPoll ? _surveiUntukPesan(msg) : null;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: SafeArea(
            child: Wrap(
              children: [
                ListTile(
                  leading: const Icon(Icons.reply, color: Color(0xFF0D47A1)),
                  title: const Text('Balas'),
                  subtitle: const Text('Kutip pesan ini di balasan Anda'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _mulaiBalas(msg);
                  },
                ),
                // Stiker dikecualikan bersama gambar: `content`-nya hanya
                // berisi kata "Stiker" yang diisi agar aplikasi versi lama
                // menampilkan sesuatu yang masuk akal. Menyalinnya tidak ada
                // gunanya.
                if (msg.content != null &&
                    msg.attachmentType != 'image' &&
                    msg.attachmentType != 'sticker')
                  ListTile(
                    leading: const Icon(Icons.copy),
                    title:
                        Text(isLocation ? 'Salin Koordinat GPS' : 'Salin Teks'),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.content ?? ''));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text('Teks disalin'),
                            duration: Duration(seconds: 1)),
                      );
                    },
                  ),
                // Stiker dikecualikan seperti gambar. Tanpa ini, orang bisa
                // menyunting kata "Stiker" di baliknya sementara gambarnya
                // tetap — pesan yang tampak berubah padahal tidak.
                if (canModify &&
                    msg.attachmentType != 'image' &&
                    msg.attachmentType != 'sticker' &&
                    !isLocation)
                  ListTile(
                    leading: const Icon(Icons.edit, color: Colors.blue),
                    title: const Text('Edit Pesan'),
                    subtitle:
                        const Text('Tersedia hingga 10 menit sejak dikirim'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showEditDialog(msg);
                    },
                  ),
                if (survei != null && _bolehMengelolaSurvei(survei))
                  ListTile(
                    leading:
                        const Icon(Icons.push_pin, color: Color(0xFF0D47A1)),
                    title: Text(survei.pinned
                        ? 'Lepas Sematan Survei'
                        : 'Sematkan Survei ke Atas'),
                    subtitle: const Text(
                        'Pertanyaannya bertahan di bilah atas ruang obrolan'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _sematkanSurvei(survei);
                    },
                  ),
                if (survei != null &&
                    !survei.isClosed &&
                    _bolehMengelolaSurvei(survei))
                  ListTile(
                    leading: const Icon(Icons.lock_outline, color: Colors.red),
                    title: const Text(
                      'Tutup Survei',
                      style: TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    subtitle: const Text(
                        'Rekapannya tetap terbaca, tetapi tidak bisa diisi lagi'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _tutupSurvei(survei);
                    },
                  ),
                if (canUnsend)
                  ListTile(
                    leading:
                        const Icon(Icons.delete_outline, color: Colors.red),
                    title: Text(
                      isLocation
                          ? 'Tarik Lokasi Sekarang (Unsend Kapan Saja)'
                          : 'Tarik Pesan (Unsend)',
                      style: const TextStyle(
                          color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      isLocation
                          ? 'Hapus koordinat lokasi demi privasi untuk semua orang'
                          : (isPoll
                              ? 'Menarik pesan ini sekaligus menutup surveinya'
                              : 'Hapus pesan untuk semua orang'),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _confirmUnsend(msg);
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showEditDialog(ChatMessage msg) {
    final editController = TextEditingController(text: msg.content);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Pesan'),
        content: TextField(
          controller: editController,
          maxLines: null,
          decoration: const InputDecoration(hintText: 'Tulis pesan baru...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              final newTxt = editController.text.trim();
              if (newTxt.isNotEmpty && newTxt != msg.content) {
                await ChatService.editMessage(
                    messageId: msg.id, newContent: newTxt);
                // Sunting tidak mengubah created_at, jadi tidak bisa diturunkan
                // dari pengambilan tambahan; segarkan cache ruang.
                _ruangLive.segarkanSekarang();
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Simpan'),
          ),
        ],
      ),
    );
  }

  void _confirmUnsend(ChatMessage msg) {
    final isLocation = msg.attachmentType == 'location';
    final isPoll = msg.isPoll;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isLocation
              ? 'Tarik Lokasi Terkini?'
              : (isPoll ? 'Tarik Pesan Survei?' : 'Tarik Pesan?'),
        ),
        content: Text(
          isLocation
              ? 'Lokasi GPS Anda akan langsung dihapus dan ditarik dari obrolan untuk semua orang demi menjaga privasi.'
              : (isPoll
                  ? 'Pesan ini akan ditarik untuk semua orang, dan surveinya ikut ditutup — '
                      'tidak ada lagi yang bisa mengisi. Rekapannya tetap terbaca.'
                  : 'Pesan ini akan ditarik untuk semua orang dalam obrolan.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              final kutipanBersih = await ChatService.unsendMessage(
                messageId: msg.id,
                reason: isLocation
                    ? 'Lokasi telah ditarik oleh pengirim'
                    : 'Pesan ini telah ditarik',
              );
              _ruangLive.segarkanSekarang();
              // Ditariknya pesan juga menutup surveinya: kartunya sudah tidak
              // bisa dipakai mengisi, jadi membiarkannya tetap terbuka hanya
              // menyisakan bilah tersemat yang buntu.
              if (isPoll) {
                await ChatPollService.closePollsForMessages([msg.id]);
                _muatSurvei();
              }
              // Pesannya sudah hilang, tetapi kalau kutipannya gagal
              // dibersihkan, isinya masih terbaca di balasan orang lain. Itu
              // disebutkan, bukan dibiarkan tampak seperti penarikan yang
              // berhasil sepenuhnya.
              if (!kutipanBersih && mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Pesan ditarik, tetapi kutipan pada balasan '
                        'lain gagal dibersihkan. Coba tarik ulang sebentar lagi.'),
                    backgroundColor: Colors.orange,
                    duration: Duration(seconds: 5),
                  ),
                );
              }
            },
            child: const Text('Tarik Pesan',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _langgananPesan?.cancel();
    _msgController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
    _inputFocus.dispose();
    _pollTimer?.cancel();
    super.dispose();
  }

  void _toggleSelectMessage(ChatMessage msg) {
    // Di grup, hanya pesan sendiri yang boleh ditandai untuk dihapus.
    // ChatService.deleteMultipleMessages menghapus berdasarkan id saja, tanpa
    // memeriksa pemiliknya — penjagaan inilah satu-satunya yang menghalangi
    // anggota menghapus pesan anggota lain.
    if (_isGroup && msg.senderNpm != widget.myNpm) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content:
              Text('Hanya pesan Anda sendiri yang dapat ditandai di grup.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }
    setState(() {
      if (_selectedMessages.containsKey(msg.id)) {
        _selectedMessages.remove(msg.id);
      } else {
        _selectedMessages[msg.id] = msg;
      }
    });
  }

  Future<void> _confirmDeleteSelectedMessages() async {
    final count = _selectedMessages.length;
    if (count == 0) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus pesan?'),
        content: Text('Hapus $count pesan yang ditandai?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      final idsToDelete = _selectedMessages.keys.toList();
      setState(() => _selectedMessages.clear());
      await ChatService.deleteMultipleMessages(idsToDelete);
      _ruangLive.segarkanSekarang();
      // Pesan survei yang dihapus massal ikut menutup surveinya. Barisnya
      // benar-benar hilang dari database, jadi tidak ada lagi kartu yang bisa
      // dipakai mengisi — survei yang masih terbuka hanya akan menyisakan
      // bilah tersemat yang tidak bisa dibuka dari mana pun.
      await ChatPollService.closePollsForMessages(idsToDelete);
      _muatSurvei();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('$count pesan berhasil dihapus'),
              duration: const Duration(seconds: 2)),
        );
      }
    }
  }

  Future<void> _showClearChatDialog() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bersihkan pesan?'),
        content: const Text(
            'Semua pesan dalam obrolan ini akan dihapus. Tindakan ini tidak dapat dibatalkan.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child:
                const Text('Bersihkan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ChatService.clearRoomMessages(_roomId);
      _ruangLive.segarkanSekarang();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Riwayat obrolan telah dibersihkan'),
              duration: Duration(seconds: 2)),
        );
      }
    }
  }

  /// Judul bilah atas: foto lawan bicara, nama, dan centang verifikasi.
  ///
  /// Ketuk fotonya untuk membuka pop-up [SecureAvatarDialog] — perlakuan yang
  /// sama dengan avatar di linimasa: layar dikunci (FLAG_SECURE) selama
  /// pop-up terbuka sehingga tidak bisa ditangkap layar.
  Widget _buildRoomTitle() {
    if (_isGroup) return _buildGroupRoomTitle();

    final avatar =
        ChatService.getAvatar(widget.targetNpm) ?? widget.targetAvatar;
    final hasPhoto = avatar != null && avatar.isNotEmpty;

    return Row(
      children: [
        GestureDetector(
          onTap: () => SecureAvatarDialog.show(
            context,
            name: widget.targetName,
            photoUrl: avatar,
            subtitle: 'User ID: ${widget.targetNpm}',
          ),
          child: CircleAvatar(
            radius: 18,
            backgroundColor: Colors.white24,
            backgroundImage: hasPhoto ? NetworkImage(avatar) : null,
            child: hasPhoto
                ? null
                : Text(
                    widget.targetName.isNotEmpty
                        ? widget.targetName[0].toUpperCase()
                        : '?',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.bold),
                  ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      widget.targetName,
                      style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ChatService.isVerifiedUser(
                      widget.targetRole, widget.targetNpm)) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.verified,
                        color: Colors.lightBlueAccent, size: 15),
                  ],
                ],
              ),
              if (widget.targetRole != null && widget.targetRole!.isNotEmpty)
                Text(
                  widget.targetRole!,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Judul bilah atas untuk obrolan grup: foto grup, nama, jumlah anggota.
  /// Ketuk mana pun untuk membuka lembar Info Grup.
  Widget _buildGroupRoomTitle() {
    return Row(
      children: [
        GestureDetector(
          onTap: _showGroupInfo,
          child: GroupAvatar(
            name: _groupName,
            photoUrl: _groupPhotoUrl,
            radius: 18,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _showGroupInfo,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _groupName,
                  style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  // Sengaja pendek. Sebelumnya diakhiri "• ketuk untuk info
                  // grup" dan selalu terpotong "...": judul grup plus keterangan
                  // sepanjang itu tidak muat di lebar bilah atas. Info grup
                  // tetap terjangkau lewat menu ⋮.
                  '$_groupMemberCount anggota',
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Membuka lembar Info Grup, lalu menerapkan perubahannya ke judul layar ini.
  /// Lembar itu menutup diri dan mengembalikan hasilnya; layar ini TIDAK ikut
  /// tertutup kecuali anggotanya memilih keluar dari grup.
  Future<void> _showGroupInfo() async {
    final result = await showModalBottomSheet<GroupInfoResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GroupInfoSheet(
        groupId: _groupId,
        myNpm: widget.myNpm,
        initialName: _groupName,
        initialPhotoUrl: _groupPhotoUrl,
        initialMemberCount: _groupMemberCount,
      ),
    );

    if (!mounted || result == null) return;

    if (result.leftGroup) {
      Navigator.pop(context);
      return;
    }

    setState(() {
      _groupName = result.name;
      _groupPhotoUrl = result.photoUrl;
      _groupMemberCount = result.memberCount;
    });
  }

  Future<void> _confirmLeaveGroup() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari grup?'),
        content: Text(
          'Anda akan keluar dari "$_groupName". Untuk ikut lagi, Anda perlu '
          'dimasukkan ulang oleh admin grup.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final ok = await ChatGroupService.leaveGroup(_groupId, widget.myNpm);
    if (!mounted) return;

    if (ok) {
      Navigator.pop(context);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gagal keluar dari grup. Coba lagi.')),
      );
    }
  }

  PreferredSizeWidget _buildSelectionAppBar() {
    return AppBar(
      backgroundColor: const Color(0xFF0A3A82),
      leading: IconButton(
        icon: const Icon(Icons.close_rounded, color: Colors.white),
        tooltip: 'Batal',
        onPressed: () => setState(() => _selectedMessages.clear()),
      ),
      title: Text(
        '${_selectedMessages.length}',
        style: const TextStyle(
            color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      actions: [
        if (_selectedMessages.length == 1) ...[
          IconButton(
            icon: const Icon(Icons.reply_rounded, color: Colors.white),
            tooltip: 'Balas',
            onPressed: () {
              final singleMsg = _selectedMessages.values.first;
              setState(() => _selectedMessages.clear());
              _mulaiBalas(singleMsg);
            },
          ),
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: Colors.white),
            tooltip: 'Salin Teks',
            onPressed: () {
              final singleMsg = _selectedMessages.values.first;
              if (singleMsg.content != null) {
                Clipboard.setData(ClipboardData(text: singleMsg.content!));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Teks disalin'),
                      duration: Duration(seconds: 1)),
                );
              }
              setState(() => _selectedMessages.clear());
            },
          ),
          IconButton(
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            tooltip: 'Opsi Lainnya',
            onPressed: () {
              final singleMsg = _selectedMessages.values.first;
              setState(() => _selectedMessages.clear());
              _showMessageOptions(
                  singleMsg, singleMsg.senderNpm == widget.myNpm);
            },
          ),
        ],
        IconButton(
          icon: const Icon(Icons.delete_rounded, color: Colors.white),
          tooltip: 'Hapus Pesan',
          onPressed: _confirmDeleteSelectedMessages,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _selectedMessages.isNotEmpty
          ? _buildSelectionAppBar()
          : AppBar(
              backgroundColor: const Color(0xFF0D47A1),
              iconTheme: const IconThemeData(color: Colors.white),
              title: _isSearching
                  ? TextField(
                      controller: _searchController,
                      autofocus: true,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                      cursorColor: Colors.white,
                      decoration: const InputDecoration(
                        hintText: 'Cari pesan di obrolan...',
                        hintStyle:
                            TextStyle(color: Colors.white60, fontSize: 13.5),
                        border: InputBorder.none,
                      ),
                      onChanged: (val) {
                        setState(() {
                          _searchQuery = val.trim().toLowerCase();
                        });
                      },
                    )
                  : _buildRoomTitle(),
              actions: [
                if (_isSearching)
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Tutup Pencarian',
                    onPressed: () {
                      setState(() {
                        _isSearching = false;
                        _searchQuery = '';
                        _searchController.clear();
                      });
                    },
                  )
                else ...[
                  IconButton(
                    icon: const Icon(Icons.search_rounded, color: Colors.white),
                    tooltip: 'Cari Pesan',
                    onPressed: () {
                      setState(() {
                        _isSearching = true;
                      });
                    },
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert_rounded,
                        color: Colors.white),
                    tooltip: 'Menu Obrolan',
                    onSelected: (val) {
                      if (val == 'clear_chat') {
                        _showClearChatDialog();
                      } else if (val == 'group_info') {
                        _showGroupInfo();
                      } else if (val == 'leave_group') {
                        _confirmLeaveGroup();
                      }
                    },
                    // Di grup, "Bersihkan pesan" sengaja TIDAK ditawarkan:
                    // clearRoomMessages menghapus SELURUH baris ber-room_id itu untuk
                    // semua anggota, bukan hanya di layar yang menekannya.
                    itemBuilder: (context) => _isGroup
                        ? [
                            const PopupMenuItem(
                              value: 'group_info',
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline_rounded,
                                      color: Color(0xFF0D47A1), size: 20),
                                  SizedBox(width: 10),
                                  Text('Info grup'),
                                ],
                              ),
                            ),
                            const PopupMenuItem(
                              value: 'leave_group',
                              child: Row(
                                children: [
                                  Icon(Icons.logout_rounded,
                                      color: Colors.red, size: 20),
                                  SizedBox(width: 10),
                                  Text('Keluar dari grup',
                                      style: TextStyle(color: Colors.red)),
                                ],
                              ),
                            ),
                          ]
                        : [
                            const PopupMenuItem(
                              value: 'clear_chat',
                              child: Row(
                                children: [
                                  Icon(Icons.cleaning_services_rounded,
                                      color: Colors.red, size: 20),
                                  SizedBox(width: 10),
                                  Text('Bersihkan pesan',
                                      style: TextStyle(color: Colors.red)),
                                ],
                              ),
                            ),
                          ],
                  ),
                ],
              ],
            ),
      body: Column(
        children: [
          if (_isUploading || _isGettingLocation)
            LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Colors.grey.shade200,
              color: _isGettingLocation ? Colors.redAccent : Colors.blue,
            ),
          if (_isSearching && _searchQuery.isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: const Color(0xFFEFF6FF),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded,
                      size: 16, color: Color(0xFF1D4ED8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mencari: "$_searchQuery"',
                      style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF1E40AF),
                          fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: _aliranPesan,
              // Cache ruang dipakai sebagai isi awal. Emisi pertama bisa saja
              // terjadi sebelum StreamBuilder ini berlangganan, dan tanpa ini
              // ruang yang dibuka ulang menampilkan pemutar sampai
              // penyegaran berikutnya — padahal isinya sudah ada di memori.
              initialData: _ruangLive.pesan.isEmpty ? null : _ruangLive.pesan,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24.0),
                      child: Text(
                        'Gagal terhubung ke chat: ${snapshot.error}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.red, fontSize: 13),
                      ),
                    ),
                  );
                }

                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final msgs = List<ChatMessage>.from(snapshot.data!)
                  ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

                // Lokasi yang melewati batas 2 jam ditarik otomatis. Dipanggil
                // dari sini karena build adalah satu-satunya tempat yang
                // menerima daftar pesan terbaru; penjaga di dalam metodenya
                // yang memastikan tiap pesan hanya sekali ditarik.
                _sapuLokasiKedaluwarsa(msgs);

                // Scroll ke bawah hanya saat pertama kali membuka obrolan
                if (!_hasInitialScrolled &&
                    msgs.isNotEmpty &&
                    _ruangLive.dariServer) {
                  _hasInitialScrolled = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scrollController.hasClients) {
                      _scrollController.jumpTo(
                          _scrollController.position.maxScrollExtent + 120);
                    }
                  });
                }

                // Filter pesan saat mencari kata kunci
                final displayMsgs = _searchQuery.isEmpty
                    ? msgs
                    : msgs
                        .where((m) => (m.content ?? '')
                            .toLowerCase()
                            .contains(_searchQuery))
                        .toList();

                // Rujukan data terakhir untuk callback yang hidup di luar build
                // (ketukan pada kutipan, yang perlu mencari posisi pesan asal).
                // Sengaja TANPA setState: tulisannya tidak memicu pembangunan
                // ulang apa pun, hanya menyimpan daftar yang barusan digambar.
                _pesanTampil = displayMsgs;
                // Daftar yang BELUM disaring pencarian. Dipakai untuk memeriksa
                // keadaan pesan asal: saat pencarian aktif, pesan yang sudah
                // ditarik tidak ikut cocok dengan kata kuncinya, sehingga
                // pembacaan lewat daftar tersaring akan menyimpulkan pesannya
                // "tidak ada" — dan kutipannya kembali menampilkan isi yang
                // seharusnya sudah hilang.
                _pesanSemua = msgs;

                final nowUtc = DateTime.now().toUtc();
                ChatMessage? pinnedLocation;
                for (int i = msgs.length - 1; i >= 0; i--) {
                  final isLoc = msgs[i].attachmentType == 'location';
                  final isExpired = isLoc &&
                      nowUtc.difference(msgs[i].createdAt.toUtc()).inMinutes >=
                          120;
                  if (!msgs[i].isDeleted && isLoc && !isExpired) {
                    pinnedLocation = msgs[i];
                    break;
                  }
                }

                return Column(
                  children: [
                    if (pinnedLocation != null && !_isSearching)
                      _buildPinnedLocationBanner(pinnedLocation),
                    // Survei tersemat dibaca dari daftar surveinya sendiri, bukan
                    // dari pesan yang termuat — lihat _bukaLembarSurvei.
                    if (_pollState.pinned != null && !_isSearching)
                      _buildPinnedPollBanner(_pollState.pinned!),
                    Expanded(
                      child: msgs.isEmpty
                          ? Center(
                              // Padding + rata tengah: nama grup bisa panjang,
                              // dan tanpa keduanya teksnya meluber melewati
                              // tepi kiri-kanan layar.
                              child: Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 32),
                                child: Text(
                                  _isGroup
                                      ? 'Belum ada pesan di "$_groupName". Mulai percakapan!'
                                      : 'Mulai obrolan dengan ${widget.targetName}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: Colors.grey),
                                ),
                              ),
                            )
                          : _searchQuery.isNotEmpty && displayMsgs.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.search_off_rounded,
                                          size: 48,
                                          color: Colors.grey.shade400),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Pesan "$_searchQuery" tidak ditemukan',
                                        style: TextStyle(
                                            color: Colors.grey.shade600,
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                  itemCount: displayMsgs.length,
                                  itemBuilder: (context, i) {
                                    final msg = displayMsgs[i];
                                    final isMe = msg.senderNpm == widget.myNpm;
                                    final isSelected =
                                        _selectedMessages.containsKey(msg.id);
                                    final isDisorot =
                                        _highlightedMessageId == msg.id;
                                    return Container(
                                      // Kunci per pesan: dipakai menggulir ke
                                      // pesan asal saat kutipan diketuk.
                                      key: _kunciPesan(msg.id),
                                      color: isDisorot
                                          ? const Color(0x550D47A1)
                                          : (isSelected
                                              ? const Color(0x280D47A1)
                                              : Colors.transparent),
                                      child: SwipeToReply(
                                        // Dikunci per id supaya draf geseran
                                        // tidak hilang saat daftar pesan
                                        // disegarkan (realtime atau berkala).
                                        key: ValueKey<String>(msg.id),
                                        // Saat mode tandai menyala, geseran
                                        // hanya akan bertabrakan dengan
                                        // ketukan pemilihan.
                                        enabled: _selectedMessages.isEmpty,
                                        onReply: () => _mulaiBalas(msg),
                                        child: _buildChatBubble(msg, isMe),
                                      ),
                                    );
                                  },
                                ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Panel kutipan duduk persis di atas bilah input, memakai latar
          // halaman yang sama supaya tidak terbaca sebagai kotak kedua.
          // Dibaca dari salinan terbarunya, bukan dari objek yang tertangkap
          // saat Balas ditekan: pesan yang ditarik setelah itu harus langsung
          // terbaca "telah ditarik" di panel ini, bukan tetap memperlihatkan
          // isinya sampai layar ditutup.
          if (_replyTarget != null)
            _buildReplyBanner(_pesanTerkini(_replyTarget!.id) ?? _replyTarget!),
          _buildInputBar(),
        ],
      ),
    );
  }

  /// Bilah survei tersemat di atas daftar pesan.
  ///
  /// Mengetuknya membuka lembar berisi kartu surveinya — BUKAN menggulir ke
  /// pesannya. Menyematkan gunanya menahan survei berhari-hari, dan selama itu
  /// kartunya pasti sudah tergeser keluar dari 100 pesan yang dimuat.
  Widget _buildPinnedPollBanner(ChatPoll poll) {
    final penjawab = jumlahPenjawab(_pollState.votesFor(poll.id));
    final anggota = _pollState.memberCount;
    final sudahSayaIsi =
        suaraSaya(_pollState.votesFor(poll.id), widget.myNpm) != null;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(15),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _bukaLembarSurvei(poll),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8EFF9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    poll.isClosed ? Icons.lock_outline : Icons.poll_outlined,
                    size: 18,
                    color: const Color(0xFF0D47A1),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.push_pin,
                              size: 11, color: Colors.black45),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              poll.isClosed
                                  ? 'Survei Tersemat (ditutup)'
                                  : 'Survei Tersemat',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF202124),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        poll.question,
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade700),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 1),
                      Text(
                        anggota > 0
                            ? '$penjawab dari $anggota menjawab'
                            : '$penjawab orang menjawab',
                        style: TextStyle(
                            fontSize: 10.5, color: Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: poll.canVote
                        ? const Color(0xFF0D47A1)
                        : Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        poll.canVote
                            ? Icons.how_to_vote_outlined
                            : Icons.visibility_outlined,
                        size: 13,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        !poll.canVote
                            ? 'Lihat'
                            : (sudahSayaIsi ? 'Ubah' : 'Isi'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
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

  Widget _buildPinnedLocationBanner(ChatMessage msg) {
    final isMe = msg.senderNpm == widget.myNpm;
    final senderLabel = isMe ? 'Anda' : msg.senderName;
    final url = msg.attachmentUrl ?? '';

    // Hitung sisa waktu aktif lokasi (maks 2 jam)
    final elapsedMinutes =
        DateTime.now().toUtc().difference(msg.createdAt.toUtc()).inMinutes;
    final remainingMinutes = (120 - elapsedMinutes).clamp(0, 120);
    final remainingStr = remainingMinutes >= 60
        ? '${remainingMinutes ~/ 60}j ${remainingMinutes % 60}m'
        : '$remainingMinutes mnt';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(15),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
        border: Border(
          bottom: BorderSide(color: Colors.grey.shade200),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () async {
            if (url.isNotEmpty) {
              final uri = Uri.parse(url);
              if (await canLaunchUrl(uri)) {
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFDE8E8),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.location_on_rounded,
                      size: 18, color: Color(0xFFEA4335)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.push_pin,
                              size: 11, color: Colors.black45),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              'Lokasi Tersemat ($senderLabel) • Sisa $remainingStr',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF202124),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Ketuk untuk membuka rute di Google Maps',
                        style: TextStyle(
                            fontSize: 11, color: Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D47A1),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.directions, size: 13, color: Colors.white),
                      SizedBox(width: 4),
                      Text(
                        'Rute',
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold),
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

  /// Kotak kutipan di dalam gelembung balasan.
  ///
  /// [gelap] menandakan kotaknya berada di dalam gelembung biru milik sendiri,
  /// sehingga warnanya harus terang — bukan soal selera, teks gelap di atas
  /// biru tua tidak terbaca sama sekali.
  Widget _buildQuotedBlock(ChatMessage msg, bool gelap) {
    final idAsal = msg.replyToId ?? '';
    final now = DateTime.now().toUtc();

    // Pesan asal yang masih termuat ikut diperiksa, bukan hanya kolom
    // `reply_to_type`. Dua sebab: database yang belum menjalankan
    // supabase/chat_reply.sql tidak punya kolom itu, dan penarikan yang gagal
    // menular ke kutipan tetap harus terlihat di sini.
    //
    // Dibaca dari daftar TANPA saringan pencarian. Kalau memakai daftar yang
    // tersaring, mengetik kata kunci apa pun akan menyembunyikan pesan yang
    // sudah ditarik dari daftar itu — lalu kutipannya kembali menampilkan isi
    // yang seharusnya sudah dinyatakan hilang.
    final asal = _pesanTerkini(idAsal);
    final asalDitarik = asal != null &&
        (asal.isDeleted ||
            kedaluwarsaLokasi(
              createdAt: asal.createdAt,
              now: now,
              attachmentType: asal.attachmentType,
            ));

    final ditarik = msg.replyToType == 'deleted' || asalDitarik;

    return ChatQuoteBubble(
      label: (msg.replyToSender ?? '').trim(),
      preview: msg.replyToPreview ?? '',
      jenis: ditarik ? 'deleted' : (msg.replyToType ?? 'text'),
      gelap: gelap,
      onTap: () => _lompatKePesan(idAsal),
    );
  }

  /// Kartu barang BUMK di riwayat obrolan.
  ///
  /// Sengaja kecil — foto, nama, dan harga saja. Kartu ini PENANDA barang yang
  /// sedang dibicarakan, bukan salinan layar produk; keterangan lengkapnya
  /// sudah ikut terkirim sebagai pesan teks di bawahnya. Mengetuknya membuka
  /// rincian iklannya.
  Widget _buildKartuBarang(ChatMessage msg, bool isMe) {
    final idProduk = (msg.productId ?? '').trim();
    final ringkasan = BumkProdukService.getRingkasanTersimpan(idProduk);
    final diketahuiHilang = BumkProdukService.sudahTidakAda(idProduk);

    // Dibaca sekali per iklan: yang sudah tersimpan di cache tidak menembak
    // server lagi, padahal daftar pesannya menyegar sendiri tiap 2 detik.
    if (ringkasan == null && !diketahuiHilang) {
      BumkProdukService.fetchRingkasan(idProduk).then((hasil) {
        if (mounted && hasil != null) setState(() {});
      });
    }

    // Selama ringkasannya belum terbaca — termasuk ketika iklannya sudah
    // dihapus — isi pesannya yang dipakai. Isinya sudah berbunyi
    // "nama — harga", jadi barisnya tidak pernah kosong.
    final judul = ringkasan?.judul ?? (msg.content ?? 'Barang').trim();
    final harga = ringkasan?.harga ?? '';
    final gambar = ringkasan?.gambar ?? msg.attachmentUrl;
    final waktu = msg.createdAt.toLocal();
    final jam = '${waktu.hour.toString().padLeft(2, '0')}:'
        '${waktu.minute.toString().padLeft(2, '0')}';

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => _toggleSelectMessage(msg),
          onTap: () {
            if (_selectedMessages.isNotEmpty) {
              _toggleSelectMessage(msg);
              return;
            }
            _bukaIklan(idProduk);
          },
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              if (_isGroup && !isMe && msg.senderName.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    msg.senderName,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0D47A1),
                    ),
                  ),
                ),
              if (msg.isReply) _buildQuotedBlock(msg, false),
              Container(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.74,
                ),
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(9),
                      child: Container(
                        width: 44,
                        height: 44,
                        color: const Color(0xFFEFF3F9),
                        child: (gambar != null && gambar.trim().isNotEmpty)
                            ? NetImage(
                                imageUrl: gambar.trim(),
                                fit: BoxFit.cover,
                                placeholder: (_, __) => const Icon(
                                    Icons.sell_outlined,
                                    size: 18,
                                    color: Color(0xFF94A3B8)),
                                errorWidget: (_, __, ___) => const Icon(
                                    Icons.sell_outlined,
                                    size: 18,
                                    color: Color(0xFF94A3B8)),
                              )
                            : const Icon(Icons.sell_outlined,
                                size: 18, color: Color(0xFF94A3B8)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            judul,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              height: 1.25,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          if (harga.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              harga,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0D47A1),
                              ),
                            ),
                          ],
                          const SizedBox(height: 2),
                          Text(
                            // "Sudah tidak ada" hanya dipasang kalau database
                            // memang memastikannya — kegagalan jaringan tidak
                            // boleh menuduh iklannya terhapus.
                            diketahuiHilang
                                ? 'Iklan sudah tidak ada'
                                : 'Lihat iklan',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.chevron_right_rounded,
                        size: 16, color: Color(0xFF94A3B8)),
                  ],
                ),
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  jam,
                  style: const TextStyle(fontSize: 10, color: Colors.grey),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Membuka rincian iklan yang ditunjuk sebuah kartu barang.
  ///
  /// Iklannya diambil ULANG dari database, bukan disalin dari ringkasan yang
  /// menempel di pesannya: harganya bisa sudah berubah, dan iklannya bisa
  /// sudah dihapus — dua hal yang hanya diketahui server.
  Future<void> _bukaIklan(String productId) async {
    final baris = await BumkProdukService.fetchProduk(productId);
    if (!mounted) return;

    if (baris == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Iklan ini sudah tidak ada.'),
          duration: Duration(seconds: 2),
        ),
      );
      return;
    }

    // Peran pemilik akun dibaca dari penyimpanan sesi: ruang obrolan memang
    // tidak menerimanya, dan satu-satunya yang membutuhkannya adalah layar
    // rincian iklan — untuk memutuskan tombol ubah/hapus muncul atau tidak.
    final peran =
        (await SharedPreferences.getInstance()).getString('user_role') ??
            'Mahasiswa';
    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BumkProductDetailScreen(
          item: baris,
          currentUserId: widget.myNpm,
          currentUserName: widget.myName,
          currentUserRole: peran,
          categories: kBumkKategori,
          conditions: kBumkKondisi,
          campusLocations: kBumkLokasi,
          uploadProductImage: BumkProdukService.uploadFotoProduk,
          // Perubahan dari sini tidak perlu menyegarkan daftar marketplace
          // yang sedang tidak terlihat; layar itu memuat ulang daftarnya saat
          // dibuka. Yang penting rincian yang dibuka ini benar isinya.
          onProductUpdated: (_) {},
          onProductDeleted: (_) {},
        ),
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, bool isMe) {
    final nowUtc = DateTime.now().toUtc();
    final isLocation = msg.attachmentType == 'location';
    final isLocationExpired =
        isLocation && nowUtc.difference(msg.createdAt.toUtc()).inMinutes >= 120;
    final isDeleted = msg.isDeleted || isLocationExpired;
    final localTime = msg.createdAt.toLocal();
    final timeStr =
        '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

    if (!isDeleted && isLocation) {
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            onLongPress: () => _toggleSelectMessage(msg),
            onTap: () {
              if (_selectedMessages.isNotEmpty) {
                _toggleSelectMessage(msg);
              }
            },
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (_isGroup && !isMe && msg.senderName.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      msg.senderName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                  ),
                // Kutipan berlatar terang: kartu lokasi ini duduk langsung di
                // atas latar layar, bukan di dalam gelembung berwarna.
                if (msg.isReply) _buildQuotedBlock(msg, false),
                _buildLocationCard(msg, isMe),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    timeStr,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Cabang survei berdiri sendiri, setingkat cabang lokasi di atas, dan
    // BUKAN di dalam gelembung. Kartunya berwarna terang dan punya sasaran
    // ketuk sendiri; menaruhnya di dalam gelembung biru milik sendiri
    // menghasilkan teks gelap di atas biru tua yang tidak terbaca.
    final survei = _surveiUntukPesan(msg);
    if (!isDeleted && msg.isPoll && survei != null) {
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            onLongPress: () => _toggleSelectMessage(msg),
            onTap: () {
              if (_selectedMessages.isNotEmpty) {
                _toggleSelectMessage(msg);
              }
            },
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (_isGroup && !isMe && msg.senderName.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      msg.senderName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                  ),
                // Kutipannya berlatar terang, sama seperti pada kartu lokasi:
                // keduanya duduk langsung di atas latar layar.
                if (msg.isReply) _buildQuotedBlock(msg, false),
                ChatPollCard(
                  // Dikunci per id survei supaya jawaban teks yang sedang
                  // diketik tidak ikut terbuang saat daftar pesan menyegar
                  // sendiri tiap 2 detik.
                  key: ValueKey('poll-${survei.id}'),
                  poll: survei,
                  votes: _pollState.votesFor(survei.id),
                  myNpm: widget.myNpm,
                  memberCount: _pollState.memberCount,
                  bolehMengelola: _bolehMengelolaSurvei(survei),
                  onVote: ({int? optionIndex, String? answerText}) =>
                      _kirimSuara(survei,
                          optionIndex: optionIndex, answerText: answerText),
                  onClosePoll: () => _tutupSurvei(survei),
                  onPin: () => _sematkanSurvei(survei),
                ),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    timeStr,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Cabang stiker, setingkat cabang survei dan lokasi di atas, dan BUKAN di
    // dalam gelembung. Stiker punya latar transparan sendiri; membungkusnya
    // dengan balon biru/putih membuat gambarnya tampak seperti ditempel di atas
    // kotak, bukan seperti stiker. Ini juga yang membuat stiker kiriman sendiri
    // dan kiriman orang lain tampil sama.
    //
    // Pesan yang sudah ditarik tidak sampai ke sini: `unsendMessage` sudah
    // mengosongkan `attachment_type`-nya, jadi ia jatuh ke gelembung biasa dan
    // tampil sebagai keterangan abu-abu.
    if (!isDeleted &&
        msg.attachmentType == 'sticker' &&
        (msg.attachmentUrl ?? '').trim().isNotEmpty) {
      final gambarStiker = msg.attachmentUrl!.trim();
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            // `opaque`, bukan bawaan `deferToChild`.
            //
            // Stikernya sendiri tidak punya latar dan tidak punya gestur, jadi
            // tanpa ini sentuhan pada gambarnya diteruskan ke bawah dan tidak
            // ada yang menerimanya — tekan lama untuk membalas jadi mati di
            // persis bagian yang paling wajar ditekan. Lebih buruk lagi selama
            // gambarnya masih dimuat atau gagal dimuat: saat itu
            // CachedNetworkImage membungkus isinya dengan IgnorePointer,
            // sehingga tidak ada satu pun bagian blok ini yang bisa disentuh.
            behavior: HitTestBehavior.opaque,
            onLongPress: () => _toggleSelectMessage(msg),
            onTap: () {
              if (_selectedMessages.isNotEmpty) {
                _toggleSelectMessage(msg);
              }
            },
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                if (_isGroup && !isMe && msg.senderName.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(
                      msg.senderName,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0D47A1),
                      ),
                    ),
                  ),
                // Kutipannya berlatar terang, sama seperti pada kartu lokasi:
                // keduanya duduk langsung di atas latar layar.
                if (msg.isReply) _buildQuotedBlock(msg, false),
                // Tanpa onTap, dan itu disengaja: mengetuk stiker TIDAK
                // membuka tampilan penuh layar seperti pada lampiran gambar.
                // Menekan lama tetap membuka menu pesan, dan geser tetap
                // membalas — dua kebiasaan obrolan yang tidak berubah.
                ChatStickerBubble(imageUrl: gambarStiker),
                const SizedBox(height: 3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    timeStr,
                    style: const TextStyle(fontSize: 10, color: Colors.grey),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Kartu barang BUMK. Setingkat cabang stiker dan survei, dan BUKAN di
    // dalam gelembung: kartunya berwarna terang dengan sasaran ketuk sendiri,
    // jadi menaruhnya di dalam gelembung biru milik sendiri hanya menghasilkan
    // kartu putih di atas balon biru.
    //
    // `product_id` yang kosong — pesan dari database yang belum menjalankan
    // supabase/chat_product_share.sql — jatuh ke gelembung teks biasa di
    // bawah, bukan kartu tanpa isi.
    if (!isDeleted &&
        msg.attachmentType == 'produk' &&
        (msg.productId ?? '').trim().isNotEmpty) {
      return _buildKartuBarang(msg, isMe);
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _toggleSelectMessage(msg),
        onTap: () {
          if (_selectedMessages.isNotEmpty) {
            _toggleSelectMessage(msg);
          }
        },
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.78),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: isDeleted
                ? Colors.grey.shade300
                : (isMe ? const Color(0xFF0D47A1) : Colors.grey[200]),
            borderRadius: BorderRadius.only(
              topLeft: const Radius.circular(12),
              topRight: const Radius.circular(12),
              bottomLeft: Radius.circular(isMe ? 12 : 0),
              bottomRight: Radius.circular(isMe ? 0 : 12),
            ),
          ),
          child: Column(
            crossAxisAlignment:
                isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
              // Pesan yang sudah ditarik tidak lagi memperlihatkan kutipannya:
              // seluruh gelembungnya sudah berubah jadi keterangan penarikan,
              // dan kutipan di atasnya hanya menyisakan kotak yang membingungkan
              // (teks gelap di atas latar abu-abu milik pesan ditarik).
              if (msg.isReply && !isDeleted) _buildQuotedBlock(msg, isMe),
              // Nama pengirim hanya perlu di grup, dan hanya pada pesan orang
              // lain — di obrolan 1:1 lawan bicaranya sudah tampil di judul.
              if (_isGroup && !isMe && msg.senderName.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    msg.senderName,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0D47A1),
                    ),
                  ),
                ),
              if (isDeleted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isLocation ? Icons.timer_off_outlined : Icons.block,
                      size: 14,
                      color: Colors.grey.shade700,
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        isLocation
                            ? (isLocationExpired
                                ? 'Lokasi kedaluwarsa & ditarik (2 jam)'
                                : (msg.content?.contains('ditarik') == true ||
                                        msg.content?.contains('kedaluwarsa') ==
                                            true
                                    ? msg.content!
                                    : 'Lokasi telah ditarik'))
                            : 'Pesan ini telah ditarik',
                        style: TextStyle(
                          fontStyle: FontStyle.italic,
                          color: Colors.grey.shade700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                )
              else if (msg.attachmentType == 'image' &&
                  msg.attachmentUrl != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: GestureDetector(
                    onDoubleTap: () => _openFullScreenImage(
                        msg.attachmentUrl!, msg.senderName),
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        // NetImage, bukan Image.network — aturan yang sama
                        // dengan penampil penuh layar di bawah. Di PWA, foto
                        // gelembung ini dulu berubah gelap atau hilang tiap
                        // kali layar obrolan dibuka ulang.
                        NetImage(
                          imageUrl: msg.attachmentUrl!,
                          height: 190,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(
                            height: 190,
                            color: Colors.black12,
                            child: const Center(
                                child:
                                    CircularProgressIndicator(strokeWidth: 2)),
                          ),
                          errorWidget: (_, __, ___) => Container(
                            height: 120,
                            color: Colors.black12,
                            child: const Center(
                                child: Icon(Icons.broken_image, size: 40)),
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.all(6),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.touch_app,
                                  color: Colors.white, size: 12),
                              SizedBox(width: 3),
                              Text('Ketuk 2x',
                                  style: TextStyle(
                                      color: Colors.white, fontSize: 10)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Text(
                  msg.content ?? '',
                  style: TextStyle(
                      color: isMe ? Colors.white : Colors.black87,
                      fontSize: 14),
                ),
              const SizedBox(height: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (msg.isEdited && !isDeleted) ...[
                    Text(
                      'diedit • ',
                      style: TextStyle(
                        fontSize: 10,
                        fontStyle: FontStyle.italic,
                        color: isMe ? Colors.white70 : Colors.black45,
                      ),
                    ),
                  ],
                  Text(
                    timeStr,
                    style: TextStyle(
                        fontSize: 10,
                        color: isMe ? Colors.white60 : Colors.black45),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLocationCard(ChatMessage msg, bool isMe) {
    final url = msg.attachmentUrl ?? '';
    final coords = msg.content ?? '';

    // Hitung sisa waktu aktif lokasi (2 jam)
    final elapsedMinutes =
        DateTime.now().toUtc().difference(msg.createdAt.toUtc()).inMinutes;
    final remainingMinutes = (120 - elapsedMinutes).clamp(0, 120);
    final remainingStr = remainingMinutes >= 60
        ? '${remainingMinutes ~/ 60}j ${remainingMinutes % 60}m'
        : '$remainingMinutes mnt';

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 250,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade300, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(18),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () async {
              if (url.isNotEmpty) {
                final uri = Uri.parse(url);
                if (await canLaunchUrl(uri)) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              }
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 110,
                  width: double.infinity,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const CustomPaint(
                        size: Size(250, 110),
                        painter: _MapTilePainter(),
                      ),
                      Positioned(
                        bottom: 30,
                        child: Container(
                          width: 14,
                          height: 6,
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(50),
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const Positioned(
                        bottom: 32,
                        child: Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFFEA4335),
                          size: 38,
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(235),
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withAlpha(25),
                                  blurRadius: 3),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.map_outlined,
                                  size: 11, color: Color(0xFF1A73E8)),
                              SizedBox(width: 4),
                              Text(
                                'Google Maps',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF3C4043),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Lokasi Terkini',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF202124),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                  color: Colors.amber.shade300, width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.timer_outlined,
                                    size: 11, color: Colors.amber.shade900),
                                const SizedBox(width: 3),
                                Text(
                                  remainingStr,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.amber.shade900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        coords.isNotEmpty ? coords : 'Koordinat GPS',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: Colors.grey.shade200),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Petunjuk Arah',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1A73E8),
                        ),
                      ),
                      Icon(
                        Icons.directions_outlined,
                        size: 16,
                        color: Color(0xFF1A73E8),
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

  /// Panel "Membalas ..." di atas kotak ketik.
  ///
  /// Warnanya sengaja memakai latar yang sama dengan bilah input supaya keduanya
  /// terbaca sebagai satu bidang, bukan dua kotak bertumpuk.
  Widget _buildReplyBanner(ChatMessage target) {
    final now = DateTime.now().toUtc();
    final kedaluwarsa = kedaluwarsaLokasi(
      createdAt: target.createdAt,
      now: now,
      attachmentType: target.attachmentType,
    );
    final pratinjau = pratinjauKutipan(
      attachmentType: target.attachmentType,
      content: target.content,
      isDeleted: target.isDeleted,
      isLocationExpired: kedaluwarsa,
    );
    final label = labelPengirimKutipan(
      isMe: target.senderNpm == widget.myNpm,
      senderName: target.senderName,
    );
    final jenis = jenisKutipan(
      attachmentType: target.attachmentType,
      isDeleted: target.isDeleted,
      isLocationExpired: kedaluwarsa,
    );

    return ChatReplyBanner(
      label: label,
      preview: pratinjau,
      jenis: jenis,
      onClose: _batalBalas,
      onTap: _inputFocus.requestFocus,
    );
  }

  /// Apakah pilihan "Survei" boleh ditawarkan di lembar lampiran.
  ///
  /// Hanya untuk admin grup, dan hanya setelah perannya benar-benar diketahui
  /// (`null` = belum). Menampilkan pilihan yang pasti ditolak hanya membuat
  /// bingung.
  bool get _bolehSurvei => _isGroup && _isGroupAdmin == true;

  /// Membuka lembar lampiran, lalu menjalankan pilihan yang diketuk.
  ///
  /// Bilah ketiknya sendiri hanya punya satu tombol lampiran sejak tata
  /// letaknya dirapikan — lihat lib/widgets/chat_composer.dart untuk alasannya.
  Future<void> _bukaLampiran() async {
    if (_isUploading || _isGettingLocation || _isLocationLocked) return;

    final jenis = await showChatAttachSheet(
      context: context,
      bolehSurvei: _bolehSurvei,
    );
    if (jenis == null) return; // Dibatalkan — bukan galat.
    if (!mounted) return;

    switch (jenis) {
      case JenisLampiran.gambar:
        await _pickAndSendImage();
      case JenisLampiran.lokasi:
        await _handleShareLocation();
      case JenisLampiran.survei:
        await _buatSurvei();
    }
  }

  Widget _buildInputBar() {
    return ChatComposer(
      controller: _msgController,
      focusNode: _inputFocus,
      isLocked: _isUploading || _isGettingLocation || _isLocationLocked,
      onLampiran: _bukaLampiran,
      onStiker: _kirimStiker,
      onKirim: _handleSendText,
    );
  }
}

class _MapTilePainter extends CustomPainter {
  const _MapTilePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final bgPaint = Paint()..color = const Color(0xFFE8ECE9);
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, size.height), bgPaint);

    final parkPaint = Paint()..color = const Color(0xFFD7EBD8);
    final parkPath = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * 0.4, 0)
      ..lineTo(size.width * 0.22, size.height * 0.5)
      ..lineTo(0, size.height * 0.35)
      ..close();
    canvas.drawPath(parkPath, parkPaint);

    final roadPaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, size.height * 0.75),
        Offset(size.width, size.height * 0.55), roadPaint);
    canvas.drawLine(Offset(size.width * 0.25, 0),
        Offset(size.width * 0.45, size.height), roadPaint);
    canvas.drawLine(Offset(size.width * 0.8, 0),
        Offset(size.width * 0.65, size.height), roadPaint);

    final highwayBorder = Paint()
      ..color = const Color(0xFFF0D6A3)
      ..strokeWidth = 10
      ..style = PaintingStyle.stroke;
    final highway = Paint()
      ..color = const Color(0xFFFDE293)
      ..strokeWidth = 7
      ..style = PaintingStyle.stroke;

    final mainRoadPath = Path()
      ..moveTo(0, size.height * 0.25)
      ..cubicTo(
        size.width * 0.35,
        size.height * 0.35,
        size.width * 0.65,
        size.height * 0.8,
        size.width,
        size.height * 0.85,
      );
    canvas.drawPath(mainRoadPath, highwayBorder);
    canvas.drawPath(mainRoadPath, highway);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class FullScreenImageViewer extends StatefulWidget {
  final String imageUrl;
  final String title;

  const FullScreenImageViewer({
    super.key,
    required this.imageUrl,
    required this.title,
  });

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  bool _isDownloading = false;

  Future<void> _downloadImage() async {
    setState(() => _isDownloading = true);
    try {
      // Minta izin penyimpanan lengkap sebelum menulis ke folder publik.
      await StoragePermissionService.mintaIzin();
      final response = await http.get(Uri.parse(widget.imageUrl));
      if (response.statusCode != 200) {
        throw Exception('Gagal mengunduh gambar');
      }

      final fileName = 'chat_img_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final file = await StoragePermissionService.simpanBerkas(
        response.bodyBytes,
        fileName,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text('Gambar tersimpan:\n${file.path}'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: Text('Gagal menyimpan gambar: $e'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  Future<void> _openExternal() async {
    final uri = Uri.parse(widget.imageUrl);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.title,
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: Colors.white),
            color: Colors.grey.shade900,
            onSelected: (value) {
              if (value == 'download') {
                _downloadImage();
              } else if (value == 'open_browser') {
                _openExternal();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'download',
                child: Row(
                  children: [
                    Icon(Icons.download, color: Colors.white, size: 20),
                    SizedBox(width: 10),
                    Text('Simpan ke Perangkat',
                        style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'open_browser',
                child: Row(
                  children: [
                    Icon(Icons.open_in_browser, color: Colors.white, size: 20),
                    SizedBox(width: 10),
                    Text('Buka di Browser',
                        style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: InteractiveViewer(
              panEnabled: true,
              boundaryMargin: const EdgeInsets.all(20),
              minScale: 0.5,
              maxScale: 4.0,
              // NetImage, bukan Image.network.
              //
              // Di PWA, `Image.network` memakai elemen `<img>` milik mesin
              // Flutter, dan elemen itu dikosongkan begitu handle gambarnya
              // dilepas — sehingga gambar yang masih ditahan RepaintBoundary
              // tercetak hitam atau hilang setelah layar ini ditutup dan
              // dibuka lagi. NetImage mengambil byte-nya lalu mendekode di
              // Dart, jadi tidak bergantung pada elemen itu. Aturan ini berlaku
              // untuk SELURUH gambar jaringan di aplikasi; uraian lengkapnya
              // ada di kepala lib/widgets/net_image.dart.
              //
              // Tanpa memCacheWidth: penampil ini bisa di-zoom sampai 4x, dan
              // batas ukuran dekode akan membuat hasil zoom-nya kabur.
              child: NetImage(
                imageUrl: widget.imageUrl,
                fit: BoxFit.contain,
                fadeInDuration: Duration.zero,
                placeholder: (_, __) => const Center(
                    child: CircularProgressIndicator(color: Colors.white)),
                errorWidget: (_, __, ___) => const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image, color: Colors.white54, size: 60),
                      SizedBox(height: 8),
                      Text('Gagal memuat gambar',
                          style: TextStyle(color: Colors.white70)),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (_isDownloading)
            Container(
              color: Colors.black45,
              child: const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: Colors.white),
                    SizedBox(height: 12),
                    Text('Menyimpan gambar...',
                        style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
