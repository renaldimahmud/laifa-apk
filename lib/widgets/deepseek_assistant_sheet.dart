import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

class DeepSeekAssistantSheet extends StatefulWidget {
  const DeepSeekAssistantSheet({super.key});

  static const String _chatUrl = 'https://chat.deepseek.com';

  static void show(BuildContext context) {
    // Peramban tidak bisa memuat chat.deepseek.com selengkap WebView di APK:
    // cookie pihak ketiga diblokir di dalam iframe dan Google menolak halaman
    // loginnya dibingkai, jadi sesi DeepSeek tidak akan bertahan. Di PWA
    // tombol ini membuka tab baru supaya login pengguna tetap utuh.
    if (kIsWeb) {
      _openInNewTab();
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      enableDrag: false,
      builder: (context) => const DeepSeekAssistantSheet(),
    );
  }

  static Future<void> _openInNewTab() async {
    try {
      await launchUrl(
        Uri.parse(_chatUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      debugPrint('❌ [DeepSeek] Gagal membuka tab baru: $e');
    }
  }

  @override
  State<DeepSeekAssistantSheet> createState() => _DeepSeekAssistantSheetState();
}

class _DeepSeekAssistantSheetState extends State<DeepSeekAssistantSheet> {
  late final WebViewController _controller;
  final ImagePicker _picker = ImagePicker();
  bool _isLoading = true;
  double _sheetHeightFactor = 0.65;

  @override
  void initState() {
    super.initState();

    const PlatformWebViewControllerCreationParams params =
        PlatformWebViewControllerCreationParams();

    final WebViewController controller =
        WebViewController.fromPlatformCreationParams(params);

    controller
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setUserAgent(
        'Mozilla/5.0 (Linux; Android 13; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36',
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _isLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _isLoading = false);
            _injectResponsiveScaling();
          },
          onNavigationRequest: (NavigationRequest request) {
            final url = request.url.toLowerCase();
            if (url.contains('deepseek.com') ||
                url.contains('accounts.google.com') ||
                url.contains('appleid.apple.com')) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
        ),
      )
      ..loadRequest(Uri.parse('https://chat.deepseek.com'));

    // Buka galeri/file Android saat tombol lampiran / paperclip diklik
    if (controller.platform is AndroidWebViewController) {
      final androidController = controller.platform as AndroidWebViewController;
      androidController.setOnShowFileSelector((FileSelectorParams params) async {
        try {
          if (params.mode == FileSelectorMode.openMultiple) {
            final List<XFile> images = await _picker.pickMultiImage();
            return images.map((img) => Uri.file(img.path).toString()).toList();
          } else {
            final XFile? image = await _picker.pickMedia();
            if (image != null) {
              return [Uri.file(image.path).toString()];
            }
          }
        } catch (_) {}
        return [];
      });
    }

    _controller = controller;
  }

  void _injectResponsiveScaling() {
    _controller.runJavaScript('''
      (function() {
        var style = document.createElement('style');
        style.innerHTML = `
          body {
            zoom: 88% !important;
            -webkit-text-size-adjust: 88% !important;
          }
          html, body {
            overflow-y: auto !important;
            -webkit-overflow-scrolling: touch !important;
          }
        `;
        document.head.appendChild(style);
      })();
    ''');
  }

  void _setHeight(double target) {
    setState(() {
      _sheetHeightFactor = target.clamp(0.32, 0.96);
    });
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final currentHeight = screenHeight * _sheetHeightFactor;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      height: currentHeight,
      decoration: const BoxDecoration(
        color: Color(0xFF131722),
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 20,
            spreadRadius: 2,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        child: Column(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (details) {
                setState(() {
                  _sheetHeightFactor -= details.primaryDelta! / screenHeight;
                  _sheetHeightFactor = _sheetHeightFactor.clamp(0.32, 0.96);
                });
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: const BoxDecoration(
                  color: Color(0xFF181F2C),
                  border: Border(
                    bottom: BorderSide(
                      color: Color(0xFF28354A),
                      width: 0.8,
                    ),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: Container(
                        width: 36,
                        height: 3.5,
                        margin: const EdgeInsets.only(bottom: 5, top: 1),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Image.asset(
                          'assets/images/ai/deepseek.png',
                          width: 19,
                          height: 19,
                          fit: BoxFit.contain,
                          cacheWidth: 57,
                          cacheHeight: 57,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.smart_toy_rounded,
                            color: Color(0xFF00E5FF),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'DeepSeek AI',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE2E8F0),
                              letterSpacing: 0.2,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        _buildPresetChip('35%', 0.35),
                        const SizedBox(width: 4),
                        _buildPresetChip('65%', 0.65),
                        const SizedBox(width: 4),
                        _buildPresetChip('95%', 0.95),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => _controller.reload(),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.all(4.0),
                            child: Icon(
                              Icons.refresh_rounded,
                              size: 17,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        InkWell(
                          onTap: () => Navigator.pop(context),
                          borderRadius: BorderRadius.circular(6),
                          child: Padding(
                            padding: const EdgeInsets.all(4.0),
                            child: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            if (_isLoading)
              const LinearProgressIndicator(
                minHeight: 1.8,
                backgroundColor: Color(0xFF131722),
                valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF00E5FF)),
              ),

            Expanded(
              child: WebViewWidget(
                controller: _controller,
                gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
                  Factory<VerticalDragGestureRecognizer>(
                    () => VerticalDragGestureRecognizer(),
                  ),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPresetChip(String label, double size) {
    final isSelected = (_sheetHeightFactor - size).abs() < 0.1;
    return InkWell(
      onTap: () => _setHeight(size),
      borderRadius: BorderRadius.circular(6),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0D47A1)
              : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF1E88E5)
                : Colors.white.withValues(alpha: 0.12),
            width: 0.8,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }
}