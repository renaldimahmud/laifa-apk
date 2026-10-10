import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

/// Penampil konten web (iframe) untuk PWA.
///
/// Dipakai sebagai pengganti WebView di peramban. Tampilannya dibuat memenuhi
/// kotak yang disediakan Flutter, dan tidak bisa digulir sendiri oleh halaman
/// induk supaya gestur gulir tetap terasa seperti di aplikasi.
class WebIframe extends StatefulWidget {
  final String src;

  const WebIframe({super.key, required this.src});

  @override
  State<WebIframe> createState() => _WebIframeState();
}

class _WebIframeState extends State<WebIframe> {
  /// Setiap tipe platform view harus unik dan hanya boleh didaftarkan sekali,
  /// sedangkan nomor `viewId` Flutter dimulai ulang dari 0 tiap layar dibuka.
  /// Karena itu tiap instance memasang tipe miliknya sendiri.
  static int _viewTypeCounter = 0;

  late final String _viewType;

  @override
  void initState() {
    super.initState();
    _viewType = 'perpus-stielm-iframe-${_viewTypeCounter++}';
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int viewId) {
      final iframe = web.HTMLIFrameElement()
        ..src = widget.src
        ..style.border = 'none'
        ..style.width = '100%'
        ..style.height = '100%';
      // Pratinjau Google Drive perlu izin ini agar bisa tampil penuh dan
      // tidak mengirim referrer aplikasi ke Google.
      iframe.setAttribute('allow', 'autoplay; fullscreen');
      iframe.setAttribute('allowfullscreen', 'true');
      iframe.setAttribute('referrerpolicy', 'no-referrer');
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    return HtmlElementView(viewType: _viewType);
  }
}
