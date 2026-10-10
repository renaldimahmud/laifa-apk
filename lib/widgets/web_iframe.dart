/// Penampil konten web (iframe) yang hanya ada di PWA.
///
/// Android/iOS memakai WebView lewat `webview_flutter`, sedangkan peramban
/// tidak punya WebView sama sekali. Berkas ini memilih implementasi yang tepat
/// saat kompilasi: versi web asli untuk PWA, dan versi cadangan yang menolak
/// dipakai untuk platform lain.
library;

export 'web_iframe_stub.dart' if (dart.library.js_interop) 'web_iframe_web.dart';
