import '../widgets/net_image.dart';
import '../widgets/deepseek_assistant_sheet.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import '../services/auth_service.dart';
import '../services/borrowing_service.dart';
import '../widgets/web_iframe.dart';

class BookDetailScreen extends StatefulWidget {
  final dynamic book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  bool _isReading = false;
  DateTime? _readingStartTime;

  double _bubbleX = 20.0;
  double _bubbleY = 120.0;

  /// Di web tidak diisi sama sekali: pembaca PDF di sana memakai iframe.
  late WebViewController _webViewController;
  late final String _readerUrl;

  String _extractFileId(String url) {
    final trimmed = url.trim();
    if (trimmed.contains('drive.google.com/file/d/')) {
      final match = RegExp(r'/file/d/([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) return match.group(1) ?? '';
    } else if (trimmed.contains('id=')) {
      final match = RegExp(r'[?&]id=([a-zA-Z0-9_-]+)').firstMatch(trimmed);
      if (match != null) return match.group(1) ?? '';
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    final fileId = _extractFileId(widget.book.pdfUrl);
    
    String targetUrl;
    if (fileId.isNotEmpty) {
      targetUrl = 'https://drive.google.com/file/d/$fileId/preview?rm=minimal';
    } else {
      targetUrl = widget.book.pdfUrl;
    }
    _readerUrl = targetUrl;

    // Peramban tidak punya WebView: webview_flutter tidak mendaftarkan
    // implementasi web, jadi membuat WebViewController di sana langsung
    // melempar error dan layar detail buku gagal dibuka. Di web pembaca PDF
    // memakai iframe (lihat _buildReader), jadi controller-nya tidak dibuat.
    if (kIsWeb) return;

    _webViewController = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..enableZoom(true)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (String url) {
            _webViewController.runJavaScript('''
              (function() {
                var meta = document.querySelector('meta[name="viewport"]');
                if (!meta) {
                  meta = document.createElement('meta');
                  meta.name = 'viewport';
                  document.head.appendChild(meta);
                }
                meta.content = 'width=device-width, initial-scale=1.0, maximum-scale=5.0, user-scalable=yes';
                
                var style = document.createElement('style');
                style.innerHTML = '* { -webkit-user-select: text !important; user-select: text !important; } .ndfHFb-c4YZDc-Wrql6b, .drive-viewer-toolstrip { display: none !important; }';
                document.head.appendChild(style);
              })();
            ''');
          },
        ),
      )
      ..loadRequest(Uri.parse(targetUrl));
  }

  void _toggleReading() {
    setState(() {
      _isReading = !_isReading;
      if (_isReading) {
        _readingStartTime = DateTime.now();
      } else {
        _submitReadingStat();
      }
    });
  }

  void _submitReadingStat() {
    if (_readingStartTime != null) {
      final duration = DateTime.now().difference(_readingStartTime!);
      final minutes = duration.inMinutes;
      if (minutes >= 1) {
        final auth = Provider.of<AuthService>(context, listen: false);
        if (auth.currentNpm != null) {
          Provider.of<BorrowingService>(context, listen: false)
              .updateReadingDuration(auth.currentNpm!, minutes);
        }
      }
      _readingStartTime = null;
    }
  }

  String _normalizeCoverUrl(String url) {
    final trimmed = url.trim();
    final fileId = _extractFileId(trimmed);
    if (fileId.isNotEmpty) {
      return 'https://drive.google.com/thumbnail?id=$fileId&sz=w600';
    }
    return trimmed;
  }

  @override
  void dispose() {
    if (_isReading) {
      _submitReadingStat();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;

    return PopScope(
      canPop: !_isReading,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_isReading) {
          _toggleReading();
        }
      },
      child: _isReading
          ? _buildReadingView(context, book)
          : _buildStandardView(context, book),
    );
  }

  /// Pembaca PDF: WebView di APK, iframe di PWA. Keduanya memuat URL yang sama
  /// (_readerUrl), jadi isi dan perilakunya tetap seragam.
  Widget _buildReader() {
    if (kIsWeb) return WebIframe(src: _readerUrl);
    return WebViewWidget(controller: _webViewController);
  }

  void _openTranslator(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _QuickTranslatorModal(),
    );
  }

  Widget _buildReadingView(BuildContext context, dynamic book) {
    final screenSize = MediaQuery.of(context).size;
    return Scaffold(
      appBar: AppBar(
        title: Text('Baca: ${book.title}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: _toggleReading,
          tooltip: 'Tutup Pembaca PDF',
        ),
        actions: [
          // Di web gelembung penerjemah tidak bisa dipakai karena iframe pembaca
          // menelan ketukan (lihat catatan di bawah), jadi tombolnya dipindah ke
          // AppBar — area ini tidak tertutup iframe dan ketukan sampai normal.
          if (kIsWeb)
            IconButton(
              icon: const Icon(Icons.g_translate_rounded, size: 24),
              tooltip: 'STIELM Translator',
              onPressed: () => _openTranslator(context),
            ),
          _DeepSeekButton(
            onTap: () => DeepSeekAssistantSheet.show(context),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Stack(
        children: [
          Positioned.fill(
            top: -56,
            child: ClipRect(
              child: _buildReader(),
            ),
          ),
          // Gelembung penerjemah tidak ditampilkan di web. Flutter melukiskan
          // widget di atas platform view, tapi ketukan tetap milik iframe,
          // jadi gelembungnya terlihat namun tidak pernah bereaksi. Di
          // Android/iOS WebView tidak berperilaku begitu, jadi gelembungnya
          // tetap dipakai apa adanya.
          if (!kIsWeb)
            Positioned(
              left: _bubbleX.clamp(10.0, screenSize.width - 70.0),
              top: _bubbleY.clamp(20.0, screenSize.height - 180.0),
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _bubbleX += details.delta.dx;
                    _bubbleY += details.delta.dy;
                  });
                },
                child: Material(
                  elevation: 8,
                  shape: const CircleBorder(),
                  color: const Color(0xFF0D47A1),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _openTranslator(context),
                    child: Container(
                      width: 54,
                      height: 54,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.25),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.g_translate_rounded, color: Colors.white, size: 26),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStandardView(BuildContext context, dynamic book) {
    return Scaffold(
      appBar: AppBar(
        title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
      ),
      body: _buildBookDetail(book),
      floatingActionButton: book.pdfUrl.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _toggleReading,
              backgroundColor: const Color(0xFF2E7D32),
              foregroundColor: Colors.white,
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('Baca Buku PDF'),
            )
          : null,
    );
  }

  Widget _buildBookDetail(dynamic book) {
    final directCover = _normalizeCoverUrl(book.coverUrl);

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              Container(
                height: 250,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [const Color(0xFF2E7D32), Colors.green.shade100],
                  ),
                ),
              ),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: Hero(
                    tag: 'book-${book.id}',
                    child: Container(
                      height: 220,
                      width: 160,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(color: Colors.black.withValues(alpha: 0.3), blurRadius: 20, offset: const Offset(0, 10)),
                        ],
                        image: directCover.isNotEmpty
                            ? DecorationImage(image: netImageProvider(directCover), fit: BoxFit.cover)
                            : null,
                      ),
                      child: directCover.isEmpty ? Icon(Icons.book, size: 60, color: Colors.grey.shade300) : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(book.title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF1A237E), letterSpacing: -0.5)),
                const SizedBox(height: 8),
                Text(book.author, style: TextStyle(fontSize: 16, color: Colors.blue.shade900, fontWeight: FontWeight.w500)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: Colors.grey.shade100),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildInfoItem(Icons.category_outlined, 'Kategori', book.category),
                      Container(height: 30, width: 1, color: Colors.grey.shade300),
                      _buildInfoItem(Icons.copy_outlined, 'Stok Buku', '${book.availableCopies}/${book.totalCopies}'),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text('Deskripsi Buku', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF1A237E))),
                const SizedBox(height: 8),
                Text(book.description, style: TextStyle(fontSize: 15, height: 1.6, color: Colors.grey.shade700)),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(IconData icon, String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: const Color(0xFF2E7D32)),
          const SizedBox(height: 4),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(value, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}

// ==============================================================
// MODAL PENERJEMAH MULTI-BAHASA OTOMATIS (AUTO-TRANSLATE)
// ==============================================================
class _QuickTranslatorModal extends StatefulWidget {
  const _QuickTranslatorModal();

  @override
  State<_QuickTranslatorModal> createState() => _QuickTranslatorModalState();
}

class _QuickTranslatorModalState extends State<_QuickTranslatorModal> {
  final TextEditingController _textController = TextEditingController();
  String _translatedText = '';
  bool _isLoading = false;
  Timer? _debounceTimer;

  String _sourceLang = 'auto';
  String _targetLang = 'id';

  final Map<String, String> _sourceLanguages = {
    'auto': 'Deteksi Otomatis',
    'en': 'Inggris',
    'ar': 'Arab',
    'id': 'Indonesia',
  };

  final Map<String, String> _targetLanguages = {
    'id': 'Indonesia',
    'en': 'Inggris',
    'ar': 'Arab',
  };

  @override
  void initState() {
    super.initState();
    _checkClipboardOnOpen();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _checkClipboardOnOpen() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data != null && data.text != null && data.text!.trim().isNotEmpty) {
      if (mounted) {
        _textController.text = data.text!.trim();
        _translateText(data.text!.trim());
      }
    }
  }

  void _onTextChanged(String text) {
    _debounceTimer?.cancel();
    if (text.trim().isEmpty) {
      setState(() {
        _translatedText = '';
        _isLoading = false;
      });
      return;
    }

    setState(() => _isLoading = true);
    _debounceTimer = Timer(const Duration(milliseconds: 450), () {
      _translateText(text.trim());
    });
  }

  Future<void> _translateText(String query) async {
    if (query.isEmpty) return;

    try {
      final url = Uri.parse(
        'https://translate.googleapis.com/translate_a/single?client=gtx&sl=$_sourceLang&tl=$_targetLang&dt=t&q=${Uri.encodeComponent(query)}'
      );
      final response = await http.get(url);
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        String result = '';
        if (data is List && data.isNotEmpty && data[0] is List) {
          for (var item in data[0]) {
            if (item is List && item.isNotEmpty) {
              result += (item[0] ?? '').toString();
            }
          }
        }
        if (mounted) {
          setState(() {
            _translatedText = result.isNotEmpty ? result : 'Tidak ada hasil terjemahan.';
            _isLoading = false;
          });
        }
      } else {
        if (mounted) {
          setState(() {
            _translatedText = 'Gagal memproses (Kode: ${response.statusCode})';
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _translatedText = 'Periksa koneksi internet.';
          _isLoading = false;
        });
      }
    }
  }

  void _swapLanguages() {
    if (_sourceLang == 'auto') return;
    setState(() {
      final temp = _sourceLang;
      _sourceLang = _targetLang;
      _targetLang = temp;
    });
    if (_textController.text.trim().isNotEmpty) {
      _translateText(_textController.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        left: 20,
        right: 20,
        top: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.blue.shade50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(Icons.g_translate_rounded, color: Color(0xFF0D47A1), size: 22),
              ),
              const SizedBox(width: 10),
              const Text(
                'STIELM Translator',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.black54),
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
          const Divider(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _sourceLang,
                    icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                    style: const TextStyle(fontSize: 13, color: Colors.black87, fontWeight: FontWeight.w600),
                    items: _sourceLanguages.entries.map((e) {
                      return DropdownMenuItem(value: e.key, child: Text(e.value));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _sourceLang = val);
                        if (_textController.text.trim().isNotEmpty) {
                          _translateText(_textController.text.trim());
                        }
                      }
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.swap_horiz_rounded, color: Color(0xFF0D47A1)),
                  onPressed: _sourceLang == 'auto' ? null : _swapLanguages,
                  tooltip: 'Tukar Bahasa',
                ),
                DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _targetLang,
                    icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                    style: const TextStyle(fontSize: 13, color: Color(0xFF0D47A1), fontWeight: FontWeight.bold),
                    items: _targetLanguages.entries.map((e) {
                      return DropdownMenuItem(value: e.key, child: Text(e.value));
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _targetLang = val);
                        if (_textController.text.trim().isNotEmpty) {
                          _translateText(_textController.text.trim());
                        }
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _textController,
            maxLines: 3,
            onChanged: _onTextChanged,
            decoration: InputDecoration(
              hintText: 'Ketik atau tempel kalimat di sini (otomatis diterjemahkan)...',
              hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade300)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF0D47A1))),
              filled: true,
              fillColor: Colors.grey.shade50,
              contentPadding: const EdgeInsets.all(12),
              suffixIcon: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.paste_rounded, size: 20, color: Color(0xFF0D47A1)),
                    tooltip: 'Tempel Teks',
                    onPressed: () async {
                      final data = await Clipboard.getData(Clipboard.kTextPlain);
                      if (data != null && data.text != null) {
                        _textController.text = data.text!.trim();
                        _onTextChanged(_textController.text);
                      }
                    },
                  ),
                  if (_textController.text.isNotEmpty)
                    IconButton(
                      icon: const Icon(Icons.clear, size: 18, color: Colors.grey),
                      onPressed: () {
                        _textController.clear();
                        setState(() => _translatedText = '');
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0D47A1))),
                    SizedBox(width: 10),
                    Text('Menerjemahkan...', style: TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
              ),
            )
          else if (_translatedText.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4FF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.blue.shade100),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Hasil (${_targetLanguages[_targetLang]}):',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1)),
                      ),
                      InkWell(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: _translatedText));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Terjemahan disalin ke clipboard'), duration: Duration(seconds: 1)),
                          );
                        },
                        child: const Row(
                          children: [
                            Icon(Icons.copy_rounded, size: 14, color: Color(0xFF0D47A1)),
                            SizedBox(width: 4),
                            Text('Salin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0D47A1))),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    _translatedText,
                    style: const TextStyle(fontSize: 14, color: Colors.black87, height: 1.4),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DeepSeekButton extends StatefulWidget {
  final VoidCallback onTap;
  const _DeepSeekButton({required this.onTap});

  @override
  State<_DeepSeekButton> createState() => _DeepSeekButtonState();
}

class _DeepSeekButtonState extends State<_DeepSeekButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _isPressed = true),
      onTapUp: (_) {
        setState(() => _isPressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _isPressed = false),
      child: AnimatedScale(
        scale: _isPressed ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeInOut,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            color: _isPressed
                ? Colors.white.withValues(alpha: 0.35)
                : Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.3),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.15),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Image.asset(
            'assets/images/ai/deepseek.png',
            width: 22,
            height: 22,
            fit: BoxFit.contain,
            cacheWidth: 66,
            cacheHeight: 66,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.smart_toy_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }
}
