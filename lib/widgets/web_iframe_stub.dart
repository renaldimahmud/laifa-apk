import 'package:flutter/widgets.dart';

/// Versi cadangan [WebIframe] untuk platform non-web (Android/iOS).
///
/// Platform tersebut memakai WebView, jadi widget ini tidak pernah benar-benar
/// dipasang. Kalau sampai dipanggil, itu tanda ada percabangan web yang bocor
/// ke APK — lebih baik gagal berisik daripada menampilkan layar kosong diam-diam.
class WebIframe extends StatelessWidget {
  final String src;

  const WebIframe({super.key, required this.src});

  @override
  Widget build(BuildContext context) {
    throw UnsupportedError(
      'WebIframe hanya tersedia di web. Di Android/iOS gunakan WebView.',
    );
  }
}
