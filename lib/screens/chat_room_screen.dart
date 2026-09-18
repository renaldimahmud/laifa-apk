import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/call_service.dart';
import '../services/chat_service.dart';
import 'voice_call_screen.dart';

class ChatRoomScreen extends StatefulWidget {
  final String myNpm;
  final String myName;
  final String targetNpm;
  final String targetName;
  final String gasUrl;

  const ChatRoomScreen({
    super.key,
    required this.myNpm,
    required this.myName,
    required this.targetNpm,
    required this.targetName,
    required this.gasUrl,
  });

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late final String _roomId;
  bool _isUploading = false;
  bool _isGettingLocation = false;
  bool _isLocationLocked = false; // Kunci tombol 5 detik

  @override
  void initState() {
    super.initState();
    _roomId = ChatService.getRoomId(widget.myNpm, widget.targetNpm);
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

  Future<void> _handleSendText() async {
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    _msgController.clear();

    await ChatService.sendTextMessage(
      roomId: _roomId,
      senderNpm: widget.myNpm,
      senderName: widget.myName,
      receiverNpm: widget.targetNpm,
      receiverName: widget.targetName,
      content: text,
    );
    _scrollToBottom();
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
        gasUrl: widget.gasUrl,
        file: File(picked.path),
        fileName: picked.name,
        roomId: _roomId,
        senderNpm: widget.myNpm,
        senderName: widget.myName,
        receiverNpm: widget.targetNpm,
        receiverName: widget.targetName,
        isImage: true,
      );
      _scrollToBottom();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal upload ke Drive: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<void> _handleShareLocation() async {
    // 1. Kunci seketika: abaikan jika tombol sedang terkunci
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
        receiverNpm: widget.targetNpm,
        receiverName: widget.targetName,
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
      // Biarkan tombol terkunci selama 5 detik setelah proses selesai
      Future.delayed(const Duration(seconds: 5), () {
        _isLocationLocked = false;
        if (mounted) setState(() {});
      });
    }
  }

  Future<void> _initiateVoiceCall() async {
    final session = await CallService.startCall(
      callerNpm: widget.myNpm,
      callerName: widget.myName,
      receiverNpm: widget.targetNpm,
      receiverName: widget.targetName,
    );

    if (session == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Gagal memulai panggilan suara.')),
        );
      }
      return;
    }

    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (ctx) => VoiceCallScreen(
            callId: session.id,
            channelId: session.channelId,
            targetName: widget.targetName,
            targetNpm: widget.targetNpm,
            isCaller: true,
          ),
        ),
      );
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

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        final canModify = isMe && msg.canModify;
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: SafeArea(
            child: Wrap(
              children: [
                if (msg.content != null && msg.attachmentType != 'image')
                  ListTile(
                    leading: const Icon(Icons.copy),
                    title: const Text('Salin Koordinat / Teks'),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: msg.content ?? ''));
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Teks disalin'), duration: Duration(seconds: 1)),
                      );
                    },
                  ),
                if (canModify && msg.attachmentType != 'image' && msg.attachmentType != 'location')
                  ListTile(
                    leading: const Icon(Icons.edit, color: Colors.blue),
                    title: const Text('Edit Pesan'),
                    subtitle: const Text('Tersedia hingga 10 menit sejak dikirim'),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showEditDialog(msg);
                    },
                  ),
                if (canModify)
                  ListTile(
                    leading: const Icon(Icons.delete_outline, color: Colors.red),
                    title: const Text('Tarik Lokasi / Pesan (Unsend)', style: TextStyle(color: Colors.red)),
                    subtitle: const Text('Hapus pesan untuk semua orang'),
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
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tarik Pesan?'),
        content: const Text('Pesan ini akan ditarik untuk semua orang dalam obrolan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              Navigator.pop(ctx);
              await ChatService.unsendMessage(messageId: msg.id);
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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF0D47A1),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.targetName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            Text('User ID: ${widget.targetNpm}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.phone, color: Colors.white),
            tooltip: 'Panggilan Suara',
            onPressed: _initiateVoiceCall,
          ),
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
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: ChatService.getMessagesStream(_roomId),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }

                final msgs = List<ChatMessage>.from(snapshot.data!)
                  ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

                WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

                ChatMessage? pinnedLocation;
                for (int i = msgs.length - 1; i >= 0; i--) {
                  if (!msgs[i].isDeleted && msgs[i].attachmentType == 'location') {
                    pinnedLocation = msgs[i];
                    break;
                  }
                }

                return Column(
                  children: [
                    if (pinnedLocation != null)
                      _buildPinnedLocationBanner(pinnedLocation),
                    Expanded(
                      child: msgs.isEmpty
                          ? Center(
                              child: Text('Mulai obrolan dengan ${widget.targetName}', style: const TextStyle(color: Colors.grey)),
                            )
                          : ListView.builder(
                              controller: _scrollController,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              itemCount: msgs.length,
                              itemBuilder: (context, i) {
                                final msg = msgs[i];
                                final isMe = msg.senderNpm == widget.myNpm;
                                return _buildChatBubble(msg, isMe);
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
                          Text(
                            'Lokasi Tersemat ($senderLabel)',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF202124),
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
    final isDeleted = msg.isDeleted;
    final localTime = msg.createdAt.toLocal();
    final timeStr = '${localTime.hour.toString().padLeft(2, '0')}:${localTime.minute.toString().padLeft(2, '0')}';

    if (!isDeleted && msg.attachmentType == 'location') {
      return Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          child: GestureDetector(
            onLongPress: () => _showMessageOptions(msg, isMe),
            child: Column(
              crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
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
        onLongPress: () => _showMessageOptions(msg, isMe),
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
              if (isDeleted)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.block, size: 14, color: Colors.grey.shade700),
                    const SizedBox(width: 4),
                    Text(
                      'Pesan ini telah ditarik',
                      style: TextStyle(
                        fontStyle: FontStyle.italic,
                        color: Colors.grey.shade700,
                        fontSize: 13,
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
                      const Text(
                        'Lokasi Terkini',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF202124),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        coords.isNotEmpty ? coords : 'Koordinat GPS',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                          fontFamily: 'monospace',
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
          children: [
            IconButton(
              icon: Icon(
                Icons.photo,
                color: isLocked ? Colors.grey : Colors.blue,
              ),
              tooltip: 'Kirim Gambar',
              onPressed: isLocked ? null : _pickAndSendImage,
            ),
            IconButton(
              icon: Icon(
                Icons.location_on,
                color: isLocked ? Colors.grey : Colors.redAccent,
              ),
              tooltip: 'Bagikan Lokasi',
              onPressed: isLocked ? null : _handleShareLocation,
            ),
            Expanded(
              child: TextField(
                controller: _msgController,
                decoration: const InputDecoration(
                  hintText: 'Tulis pesan...',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(horizontal: 10),
                ),
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _handleSendText(),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.send, color: Colors.blue),
              onPressed: _handleSendText,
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
