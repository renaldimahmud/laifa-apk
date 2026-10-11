import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/chat_group.dart';
import '../services/chat_service.dart';
import '../services/chat_group_service.dart';
import '../widgets/group_avatar.dart';
import '../widgets/secure_avatar_dialog.dart';
import 'group_info_sheet.dart';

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
  late final String _roomId;
  bool _isUploading = false;
  bool _isGettingLocation = false;
  bool _isLocationLocked = false;

  // Kontrol auto-scroll & pencarian pesan
  bool _hasInitialScrolled = false;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Map<String, ChatMessage> _selectedMessages = <String, ChatMessage>{};

  /// Mode grup: room_id datang dari pemanggil, bukan dihitung dari dua NPM.
  bool get _isGroup => widget.groupRoomId != null && widget.groupRoomId!.isNotEmpty;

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
    } else {
      _roomId = ChatService.getRoomId(widget.myNpm, widget.targetNpm);
      ChatService.markMessagesAsRead(roomId: _roomId, myNpm: widget.myNpm);
      // Ambil foto lawan bicara terbaru (paksa lewati cache agar tidak basi)
      ChatService.fetchAvatar(widget.targetNpm, force: true).then((_) {
        if (mounted) setState(() {});
      });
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

  Future<void> _handleSendText() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    _msgController.clear();

    try {
      await ChatService.sendTextMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris TANPA receiver itulah
        // yang menandainya sebagai pesan grup. Mengirim string kosong di sini
        // akan membuatnya terbaca sebagai obrolan pribadi tanpa lawan bicara.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        content: text,
      );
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
      // Sebabnya ditampilkan APA ADANYA, bukan ditebak. Menuduh "Anda mungkin
      // sudah tidak menjadi anggota grup" padahal masalahnya kolom database
      // yang belum dimigrasi menyesatkan siapa pun yang menelusurinya — dan
      // itu sempat terjadi.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Pesan gagal terkirim.\n${_shortReason(e)}'),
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
    if (picked == null) return;

    setState(() => _isUploading = true);
    try {
      await ChatService.sendDriveFileMessage(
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
      );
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

  Future<void> _handleShareLocation() async {
    if (_isLocationLocked || _isGettingLocation || _isUploading) return;
    _isLocationLocked = true;
    setState(() => _isGettingLocation = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Layanan GPS nonaktif. Silakan aktifkan GPS terlebih dahulu.')),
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
            const SnackBar(content: Text('Izin lokasi ditolak permanen. Aktifkan lewat Pengaturan Aplikasi.')),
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

      await ChatService.sendLocationMessage(
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        // Pesan grup TIDAK punya satu penerima: baris tanpa receiver itulah
        // yang menandainya sebagai pesan grup.
        receiverNpm: _isGroup ? null : widget.targetNpm,
        receiverName: _isGroup ? null : widget.targetName,
        latitude: position.latitude,
        longitude: position.longitude,
      );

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

  void _showMessageOptions(ChatMessage msg, bool isMe) {
    if (msg.isDeleted) return;

    final isLocation = msg.attachmentType == 'location';
    final canModify = isMe && msg.canModify;
    // Lokasi terkini selalu bisa di-unsend kapan saja demi privasi
    final canUnsend = isMe && (msg.canModify || isLocation);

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
                if (msg.content != null && msg.attachmentType != 'image')
                  ListTile(
                    leading: const Icon(Icons.copy),
                    title: Text(isLocation ? 'Salin Koordinat GPS' : 'Salin Teks'),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.content ?? ''));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Teks disalin'), duration: Duration(seconds: 1)),
                      );
                    },
                  ),
                if (canModify && msg.attachmentType != 'image' && !isLocation)
                  ListTile(
                    leading: const Icon(Icons.edit, color: Colors.blue),
                    title: const Text('Edit Pesan'),
                    subtitle: const Text('Tersedia hingga 10 menit sejak dikirim'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showEditDialog(msg);
                    },
                  ),
                if (canUnsend)
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: Text(
                      isLocation ? 'Tarik Lokasi Sekarang (Unsend Kapan Saja)' : 'Tarik Pesan (Unsend)',
                      style: const TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(
                      isLocation
                          ? 'Hapus koordinat lokasi demi privasi untuk semua orang'
                          : 'Hapus pesan untuk semua orang',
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
                await ChatService.editMessage(messageId: msg.id, newContent: newTxt);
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isLocation ? 'Tarik Lokasi Terkini?' : 'Tarik Pesan?'),
        content: Text(
          isLocation
              ? 'Lokasi GPS Anda akan langsung dihapus dan ditarik dari obrolan untuk semua orang demi menjaga privasi.'
              : 'Pesan ini akan ditarik untuk semua orang dalam obrolan.',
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
              await ChatService.unsendMessage(
                messageId: msg.id,
                reason: isLocation
                    ? 'Lokasi telah ditarik oleh pengirim'
                    : 'Pesan ini telah ditarik',
              );
            },
            child: const Text('Tarik Pesan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _msgController.dispose();
    _scrollController.dispose();
    _searchController.dispose();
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
          content: Text('Hanya pesan Anda sendiri yang dapat ditandai di grup.'),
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
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$count pesan berhasil dihapus'), duration: const Duration(seconds: 2)),
        );
      }
    }
  }

  Future<void> _showClearChatDialog() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bersihkan pesan?'),
        content: const Text('Semua pesan dalam obrolan ini akan dihapus. Tindakan ini tidak dapat dibatalkan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bersihkan', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ChatService.clearRoomMessages(_roomId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Riwayat obrolan telah dibersihkan'), duration: Duration(seconds: 2)),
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

    final avatar = ChatService.getAvatar(widget.targetNpm) ?? widget.targetAvatar;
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
                    widget.targetName.isNotEmpty ? widget.targetName[0].toUpperCase() : '?',
                    style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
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
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (ChatService.isVerifiedUser(widget.targetRole, widget.targetNpm)) ...[
                    const SizedBox(width: 4),
                    const Icon(Icons.verified, color: Colors.lightBlueAccent, size: 15),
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
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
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
        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      actions: [
        if (_selectedMessages.length == 1) ...[
          IconButton(
            icon: const Icon(Icons.copy_rounded, color: Colors.white),
            tooltip: 'Salin Teks',
            onPressed: () {
              final singleMsg = _selectedMessages.values.first;
              if (singleMsg.content != null) {
                Clipboard.setData(ClipboardData(text: singleMsg.content!));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Teks disalin'), duration: Duration(seconds: 1)),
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
              _showMessageOptions(singleMsg, singleMsg.senderNpm == widget.myNpm);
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
                  hintStyle: TextStyle(color: Colors.white60, fontSize: 13.5),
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
              icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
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
                            Icon(Icons.info_outline_rounded, color: Color(0xFF0D47A1), size: 20),
                            SizedBox(width: 10),
                            Text('Info grup'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'leave_group',
                        child: Row(
                          children: [
                            Icon(Icons.logout_rounded, color: Colors.red, size: 20),
                            SizedBox(width: 10),
                            Text('Keluar dari grup', style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ]
                  : [
                      const PopupMenuItem(
                        value: 'clear_chat',
                        child: Row(
                          children: [
                            Icon(Icons.cleaning_services_rounded, color: Colors.red, size: 20),
                            SizedBox(width: 10),
                            Text('Bersihkan pesan', style: TextStyle(color: Colors.red)),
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
                  const Icon(Icons.search_rounded, size: 16, color: Color(0xFF1D4ED8)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Mencari: "$_searchQuery"',
                      style: const TextStyle(fontSize: 12, color: Color(0xFF1E40AF), fontWeight: FontWeight.w600),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: ChatService.getMessagesStream(_roomId),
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

                // Otomatis unsend lokasi yang sudah melewati batas waktu 2 jam (120 menit)
                final nowUtc = DateTime.now().toUtc();
                for (final m in msgs) {
                  if (!m.isDeleted && m.attachmentType == 'location') {
                    if (nowUtc.difference(m.createdAt.toUtc()).inMinutes >= 120) {
                      ChatService.unsendMessage(
                        messageId: m.id,
                        reason: 'Berbagi lokasi telah kedaluwarsa (otomatis ditarik demi privasi)',
                      );
                    }
                  }
                }

                // Scroll ke bawah hanya saat pertama kali membuka obrolan
                if (!_hasInitialScrolled && msgs.isNotEmpty) {
                  _hasInitialScrolled = true;
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (_scrollController.hasClients) {
                      _scrollController.jumpTo(_scrollController.position.maxScrollExtent + 120);
                    }
                  });
                }

                // Filter pesan saat mencari kata kunci
                final displayMsgs = _searchQuery.isEmpty
                    ? msgs
                    : msgs.where((m) => (m.content ?? '').toLowerCase().contains(_searchQuery)).toList();

                ChatMessage? pinnedLocation;
                for (int i = msgs.length - 1; i >= 0; i--) {
                  final isLoc = msgs[i].attachmentType == 'location';
                  final isExpired = isLoc && nowUtc.difference(msgs[i].createdAt.toUtc()).inMinutes >= 120;
                  if (!msgs[i].isDeleted && isLoc && !isExpired) {
                    pinnedLocation = msgs[i];
                    break;
                  }
                }

                return Column(
                  children: [
                    if (pinnedLocation != null && !_isSearching)
                      _buildPinnedLocationBanner(pinnedLocation),
                    Expanded(
                      child: msgs.isEmpty
                          ? Center(
                              // Padding + rata tengah: nama grup bisa panjang,
                              // dan tanpa keduanya teksnya meluber melewati
                              // tepi kiri-kanan layar.
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 32),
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
                                      Icon(Icons.search_off_rounded, size: 48, color: Colors.grey.shade400),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Pesan "$_searchQuery" tidak ditemukan',
                                        style: TextStyle(color: Colors.grey.shade600, fontSize: 13, fontWeight: FontWeight.bold),
                                      ),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  controller: _scrollController,
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  itemCount: displayMsgs.length,
                                  itemBuilder: (context, i) {
                                    final msg = displayMsgs[i];
                                    final isMe = msg.senderNpm == widget.myNpm;
                                    final isSelected = _selectedMessages.containsKey(msg.id);
                                    return Container(
                                      color: isSelected ? const Color(0x280D47A1) : Colors.transparent,
                                      child: _buildChatBubble(msg, isMe),
                                    );
                                  },
                                ),
                    ),
                  ],
                );
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildPinnedLocationBanner(ChatMessage msg) {
    final isMe = msg.senderNpm == widget.myNpm;
    final senderLabel = isMe ? 'Anda' : msg.senderName;
    final url = msg.attachmentUrl ?? '';

    // Hitung sisa waktu aktif lokasi (maks 2 jam)
    final elapsedMinutes = DateTime.now().toUtc().difference(msg.createdAt.toUtc()).inMinutes;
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
                  child: const Icon(Icons.location_on_rounded, size: 18, color: Color(0xFFEA4335)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.push_pin, size: 11, color: Colors.black45),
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
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                        style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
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

  Widget _buildChatBubble(ChatMessage msg, bool isMe) {
    final nowUtc = DateTime.now().toUtc();
    final isLocation = msg.attachmentType == 'location';
    final isLocationExpired = isLocation && nowUtc.difference(msg.createdAt.toUtc()).inMinutes >= 120;
    final isDeleted = msg.isDeleted || isLocationExpired;
    final localTime = msg.createdAt.toLocal();
    final timeStr = '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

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
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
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
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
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
            crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: [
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
                                : (msg.content?.contains('ditarik') == true || msg.content?.contains('kedaluwarsa') == true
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
              else if (msg.attachmentType == 'image' && msg.attachmentUrl != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: GestureDetector(
                    onDoubleTap: () => _openFullScreenImage(msg.attachmentUrl!, msg.senderName),
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        Image.network(
                          msg.attachmentUrl!,
                          height: 190,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          loadingBuilder: (context, child, loadingProgress) {
                            if (loadingProgress == null) return child;
                            return Container(
                              height: 190,
                              color: Colors.black12,
                              child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
                            );
                          },
                          errorBuilder: (_, __, ___) => Container(
                            height: 120,
                            color: Colors.black12,
                            child: const Center(child: Icon(Icons.broken_image, size: 40)),
                          ),
                        ),
                        Container(
                          margin: const EdgeInsets.all(6),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.touch_app, color: Colors.white, size: 12),
                              SizedBox(width: 3),
                              Text('Ketuk 2x', style: TextStyle(color: Colors.white, fontSize: 10)),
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
                  style: TextStyle(color: isMe ? Colors.white : Colors.black87, fontSize: 14),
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
                    style: TextStyle(fontSize: 10, color: isMe ? Colors.white60 : Colors.black45),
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
    final elapsedMinutes = DateTime.now().toUtc().difference(msg.createdAt.toUtc()).inMinutes;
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
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withAlpha(235),
                            borderRadius: BorderRadius.circular(6),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withAlpha(25), blurRadius: 3),
                            ],
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.map_outlined, size: 11, color: Color(0xFF1A73E8)),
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
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.amber.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.amber.shade300, width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.timer_outlined, size: 11, color: Colors.amber.shade900),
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

  Widget _buildInputBar() {
    final isLocked = _isUploading || _isGettingLocation || _isLocationLocked;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: Theme.of(context).cardColor,
      child: SafeArea(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: IconButton(
                icon: Icon(
                  Icons.photo,
                  color: isLocked ? Colors.grey : const Color(0xFF0D47A1),
                ),
                tooltip: 'Kirim Gambar',
                onPressed: isLocked ? null : _pickAndSendImage,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: IconButton(
                icon: Icon(
                  Icons.location_on,
                  color: isLocked ? Colors.grey : Colors.redAccent,
                ),
                tooltip: 'Bagikan Lokasi',
                onPressed: isLocked ? null : _handleShareLocation,
              ),
            ),
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 4),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: TextField(
                  controller: _msgController,
                  keyboardType: TextInputType.multiline,
                  minLines: 1,
                  maxLines: 5,
                  style: const TextStyle(fontSize: 14),
                  decoration: const InputDecoration(
                    hintText: 'Tulis pesan...',
                    hintStyle: TextStyle(color: Colors.grey, fontSize: 13.5),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Color(0xFF0D47A1)),
                tooltip: 'Kirim',
                onPressed: _handleSendText,
              ),
            ),
          ],
        ),
      ),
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
    canvas.drawLine(Offset(0, size.height * 0.75), Offset(size.width, size.height * 0.55), roadPaint);
    canvas.drawLine(Offset(size.width * 0.25, 0), Offset(size.width * 0.45, size.height), roadPaint);
    canvas.drawLine(Offset(size.width * 0.8, 0), Offset(size.width * 0.65, size.height), roadPaint);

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
        size.width * 0.35, size.height * 0.35,
        size.width * 0.65, size.height * 0.8,
        size.width, size.height * 0.85,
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
      final response = await http.get(Uri.parse(widget.imageUrl));
      if (response.statusCode != 200) {
        throw Exception('Gagal mengunduh gambar');
      }

      Directory? dir;
      if (Platform.isAndroid) {
        dir = Directory('/storage/emulated/0/Download');
        if (!dir.existsSync()) {
          dir = await getExternalStorageDirectory();
        }
      } else {
        dir = await getApplicationDocumentsDirectory();
      }

      final fileName = 'chat_img_${DateTime.now().millisecondsSinceEpoch}.jpg';
      final file = File('${dir!.path}/$fileName');
      await file.writeAsBytes(response.bodyBytes);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: Colors.green.shade700,
            content: Text('Gambar berhasil disimpan ke:\n${file.path}'),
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
                    Text('Simpan ke Perangkat', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'open_browser',
                child: Row(
                  children: [
                    Icon(Icons.open_in_browser, color: Colors.white, size: 20),
                    SizedBox(width: 10),
                    Text('Buka di Browser', style: TextStyle(color: Colors.white)),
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
              child: Image.network(
                widget.imageUrl,
                fit: BoxFit.contain,
                loadingBuilder: (context, child, progress) {
                  if (progress == null) return child;
                  return const Center(child: CircularProgressIndicator(color: Colors.white));
                },
                errorBuilder: (_, __, ___) => const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.broken_image, color: Colors.white54, size: 60),
                      SizedBox(height: 8),
                      Text('Gagal memuat gambar', style: TextStyle(color: Colors.white70)),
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
                    Text('Menyimpan gambar...', style: TextStyle(color: Colors.white)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
