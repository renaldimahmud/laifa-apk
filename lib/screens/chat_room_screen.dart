import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    if (_isUploading) return;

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
        return SafeArea(
          child: Wrap(
            children: [
              if (msg.content != null && msg.attachmentType != 'image')
                ListTile(
                  leading: const Icon(Icons.copy),
                  title: const Text('Salin Teks'),
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: msg.content ?? ''));
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Pesan disalin'), duration: Duration(seconds: 1)),
                    );
                  },
                ),
              if (canModify && msg.attachmentType != 'image')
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
                  title: const Text('Tarik Pesan (Unsend)', style: TextStyle(color: Colors.red)),
                  subtitle: const Text('Hapus pesan untuk semua orang'),
                  onTap: () {
                    Navigator.pop(ctx);
                    _confirmUnsend(msg);
                  },
                ),
            ],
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
            Text('NPM: ${widget.targetNpm}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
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
          if (_isUploading) const LinearProgressIndicator(minHeight: 3),
          Expanded(
            child: StreamBuilder<List<ChatMessage>>(
              stream: ChatService.getMessagesStream(_roomId),
              builder: (context, snapshot) {
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final msgs = snapshot.data!;
                WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());

                if (msgs.isEmpty) {
                  return Center(
                    child: Text('Mulai obrolan dengan ${widget.targetName}', style: const TextStyle(color: Colors.grey)),
                  );
                }

                return ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  itemCount: msgs.length,
                  itemBuilder: (context, i) {
                    final msg = msgs[i];
                    final isMe = msg.senderNpm == widget.myNpm;
                    return _buildChatBubble(msg, isMe);
                  },
                );
              },
            ),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildChatBubble(ChatMessage msg, bool isMe) {
    final isDeleted = msg.isDeleted;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: GestureDetector(
        onLongPress: () => _showMessageOptions(msg, isMe),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 4),
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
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
                    '${msg.createdAt.hour.toString().padLeft(2, '0')}:${msg.createdAt.minute.toString().padLeft(2, '0')}',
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

  Widget _buildInputBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      color: Theme.of(context).cardColor,
      child: SafeArea(
        child: Row(
          children: [
            IconButton(
              icon: Icon(
                Icons.photo,
                color: _isUploading ? Colors.grey : Colors.blue,
              ),
              onPressed: _isUploading ? null : _pickAndSendImage,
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
