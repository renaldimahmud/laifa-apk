import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/feed_palette.dart';
import 'net_image.dart';

class SecureAvatarDialog extends StatefulWidget {
  final String name;
  final String? photoUrl;
  final String? subtitle;

  /// Versi gelap, disalin dari tema konteks pemanggil oleh [show].
  ///
  /// Dialognya dipasang di Navigator akar, jadi di dalam dirinya sendiri yang
  /// terbaca hanya tema aplikasi — bukan tema layar yang membukanya (linimasa
  /// memakai paletnya sendiri lewat `theme/feed_palette.dart`). Karena itu
  /// modenya dititipkan, bukan dibaca di dalam sini.
  final bool dark;

  const SecureAvatarDialog({
    super.key,
    required this.name,
    this.photoUrl,
    this.subtitle,
    this.dark = false,
  });

  static const MethodChannel _securityChannel = MethodChannel('perpus_stielm/security');

  static Future<void> enableSecurity() async {
    try {
      await _securityChannel.invokeMethod('enableSecure');
    } catch (_) {}
  }

  static Future<void> disableSecurity() async {
    try {
      await _securityChannel.invokeMethod('disableSecure');
    } catch (_) {}
  }

  /// Membuka pop-up foto profil.
  ///
  /// Mode terang/gelapnya dibaca dari [context] PEMANGGIL, bukan dari dalam
  /// dialog — dan itu sekaligus memperbaiki satu cacat lama: pemanggil yang
  /// tidak menyetel mode (ruang obrolan) selalu mendapat kartu putih, sehingga
  /// di mode gelap pop-up-nya tampak sebagai lubang bercahaya.
  static Future<void> show(
    BuildContext context, {
    required String name,
    String? photoUrl,
    String? subtitle,
  }) {
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (_) => SecureAvatarDialog(
        name: name,
        photoUrl: photoUrl,
        subtitle: subtitle,
        dark: dark,
      ),
    );
  }

  @override
  State<SecureAvatarDialog> createState() => _SecureAvatarDialogState();
}

class _SecureAvatarDialogState extends State<SecureAvatarDialog> {
  @override
  void initState() {
    super.initState();
    // Kunci FLAG_SECURE saat pop-up dibuka
    SecureAvatarDialog.enableSecurity();
  }

  @override
  void dispose() {
    // Lepas FLAG_SECURE saat pop-up ditutup
    SecureAvatarDialog.disableSecurity();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = widget.photoUrl != null && widget.photoUrl!.isNotEmpty;
    final bool dark = widget.dark;
    final Color metaColor = dark ? FeedPalette.textSecondary : const Color(0xFF64748B);

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          constraints: const BoxConstraints(maxWidth: 360),
          decoration: BoxDecoration(
            color: dark ? FeedPalette.surface : Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 20,
                offset: Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header nama & tombol tutup
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: dark ? FeedPalette.accentSolid : const Color(0xFF0D47A1),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.subtitle != null && widget.subtitle!.isNotEmpty)
                            Text(
                              widget.subtitle!,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ),
              ),

              // Area Pratinjau Foto Profil Persegi
              AspectRatio(
                aspectRatio: 1,
                child: Container(
                  color: dark ? FeedPalette.surfaceHigh : const Color(0xFFF1F5F9),
                  child: hasPhoto
                      // NetImage, bukan Image.network: di PWA yang terakhir
                      // bergantung pada elemen <img> milik mesin Flutter yang
                      // dikosongkan begitu handle gambarnya dilepas, sehingga
                      // pratinjau foto di sini bisa tampil kosong padahal
                      // fotonya ada. Uraiannya di kepala net_image.dart.
                      ? NetImage(
                          imageUrl: widget.photoUrl!,
                          fit: BoxFit.cover,
                          fadeInDuration: Duration.zero,
                          placeholder: (_, __) => const Center(
                            child: CircularProgressIndicator(strokeWidth: 2.5),
                          ),
                          errorWidget: (_, __, ___) => _buildFallback(),
                        )
                      : _buildFallback(),
                ),
              ),

              // Keterangan Keamanan Privasi
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                color: dark ? FeedPalette.surface : const Color(0xFFF8FAFC),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shield_outlined, size: 14, color: metaColor),
                    const SizedBox(width: 6),
                    Text(
                      'Tangkapan layar diproteksi demi privasi',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: metaColor,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFallback() {
    final Color seed = widget.dark ? FeedPalette.accent : const Color(0xFF0D47A1);
    return Center(
      child: CircleAvatar(
        radius: 64,
        backgroundColor: seed.withValues(alpha: widget.dark ? 0.20 : 0.15),
        child: Text(
          widget.name.isNotEmpty ? widget.name[0].toUpperCase() : '?',
          style: TextStyle(
            fontSize: 54,
            fontWeight: FontWeight.bold,
            color: seed,
          ),
        ),
      ),
    );
  }
}