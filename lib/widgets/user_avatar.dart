import 'net_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/chat_service.dart';
import 'secure_avatar_dialog.dart';

/// Avatar user yang dipakai konsisten di seluruh aplikasi.
///
/// Urutan sumber foto:
/// 1. [explicitUrl] — bila pemanggil sudah punya URL sendiri.
/// 2. `AuthService.currentPhotoUrl` — bila ini user yang sedang login.
/// 3. [ChatService.getAvatar] — peta `userAvatars`, sumbernya tabel `members`.
///
/// Bila tidak ada foto, atau foto gagal dimuat, tampil inisial nama.
/// Agar fotonya segar, panggil `ChatService.syncAllAvatars()` lalu `setState`
/// di layar yang memakainya.
class UserAvatar extends StatelessWidget {
  final String npm;
  final String name;
  final double radius;
  final String? explicitUrl;

  /// Benar bila mengetuk avatar membuka pop-up foto profil
  /// ([SecureAvatarDialog]).
  ///
  /// Dinyalakan di tempat yang menampilkan ORANG LAIN — daftar obrolan,
  /// komentar, profil penjual BUMK — supaya tiap foto di aplikasi bisa dibuka
  /// dengan cara yang sama dan orangnya mudah dikenali.
  ///
  /// Sengaja TIDAK default `true`: avatar milik sendiri sudah punya arti lain
  /// saat diketuk (di laci: membuka pemilih foto), dan itu tidak boleh ikut
  /// berubah hanya karena avatar ini dipakai di sana juga.
  final bool previewable;

  /// Keterangan tambahan di bawah nama pada pop-up, mis. "User ID: 2065".
  final String? previewSubtitle;

  const UserAvatar({
    super.key,
    required this.npm,
    required this.name,
    this.radius = 20,
    this.explicitUrl,
    this.previewable = false,
    this.previewSubtitle,
  });

  @override
  Widget build(BuildContext context) {
    final url = _resolveUrl(context);
    final Widget avatar = url == null
        ? _initialAvatar()
        : ClipOval(
            child: SizedBox(
              width: radius * 2,
              height: radius * 2,
              child: NetImage(
                imageUrl: url,
                fit: BoxFit.cover,
                fadeInDuration: const Duration(milliseconds: 150),
                placeholder: (_, __) => _initialAvatar(),
                errorWidget: (_, __, ___) => _initialAvatar(),
              ),
            ),
          );

    if (!previewable) return avatar;

    return GestureDetector(
      // opaque: seluruh kotak avatar yang menangkap ketukan, bukan hanya bagian
      // yang tergambar — inisial bulat lebih kecil dari kotaknya, dan di daftar
      // obrolan avatar ini bersaing dengan onTap baris ListTile di sekitarnya.
      behavior: HitTestBehavior.opaque,
      onTap: () => SecureAvatarDialog.show(
        context,
        name: name,
        photoUrl: url,
        subtitle: previewSubtitle,
      ),
      child: avatar,
    );
  }

  String? _resolveUrl(BuildContext context) {
    final explicit = explicitUrl?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;

    final id = npm.trim();

    // Foto milik user yang sedang login diutamakan (paling mutakhir,
    // tersimpan lokal setelah unggah).
    final auth = _authService(context);
    if (auth != null &&
        auth.currentNpm != null &&
        auth.currentNpm!.trim() == id) {
      final mine = auth.currentPhotoUrl;
      if (mine != null && mine.isNotEmpty) return mine;
    }

    final cached = ChatService.getAvatar(id);
    if (cached != null && cached.isNotEmpty) return cached;
    return null;
  }

  AuthService? _authService(BuildContext context) {
    try {
      return Provider.of<AuthService>(context, listen: false);
    } catch (_) {
      return null;
    }
  }

  Widget _initialAvatar() {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF0D47A1),
      child: Text(
        name.isNotEmpty ? name[0].toUpperCase() : '?',
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}
