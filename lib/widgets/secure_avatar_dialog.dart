import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class SecureAvatarDialog extends StatefulWidget {
  final String name;
  final String? photoUrl;
  final String? subtitle;

  const SecureAvatarDialog({
    super.key,
    required this.name,
    this.photoUrl,
    this.subtitle,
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

  static Future<void> show(
    BuildContext context, {
    required String name,
    String? photoUrl,
    String? subtitle,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black87,
      builder: (_) => SecureAvatarDialog(
        name: name,
        photoUrl: photoUrl,
        subtitle: subtitle,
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

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: MediaQuery.of(context).size.width * 0.85,
          constraints: const BoxConstraints(maxWidth: 360),
          decoration: BoxDecoration(
            color: Colors.white,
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
                color: const Color(0xFF0D47A1),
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
                  color: const Color(0xFFF1F5F9),
                  child: hasPhoto
                      ? Image.network(
                          widget.photoUrl!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => _buildFallback(),
                          loadingBuilder: (_, child, progress) {
                            if (progress == null) return child;
                            return const Center(
                              child: CircularProgressIndicator(strokeWidth: 2.5),
                            );
                          },
                        )
                      : _buildFallback(),
                ),
              ),

              // Keterangan Keamanan Privasi
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                color: const Color(0xFFF8FAFC),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.shield_outlined, size: 14, color: Color(0xFF64748B)),
                    SizedBox(width: 6),
                    Text(
                      'Tangkapan layar diproteksi demi privasi',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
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
    return Center(
      child: CircleAvatar(
        radius: 64,
        backgroundColor: const Color(0xFF0D47A1).withValues(alpha: 0.15),
        child: Text(
          widget.name.isNotEmpty ? widget.name[0].toUpperCase() : '?',
          style: const TextStyle(
            fontSize: 54,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0D47A1),
          ),
        ),
      ),
    );
  }
}