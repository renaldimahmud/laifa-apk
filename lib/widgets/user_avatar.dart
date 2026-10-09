import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/auth_service.dart';
import '../services/chat_service.dart';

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

  const UserAvatar({
    super.key,
    required this.npm,
    required this.name,
    this.radius = 20,
    this.explicitUrl,
  });

  @override
  Widget build(BuildContext context) {
    final url = _resolveUrl(context);
    if (url == null) return _initialAvatar();

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: CachedNetworkImage(
          imageUrl: url,
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, __) => _initialAvatar(),
          errorWidget: (_, __, ___) => _initialAvatar(),
        ),
      ),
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
