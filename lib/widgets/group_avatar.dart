import 'package:flutter/material.dart';

import 'net_image.dart';

/// Avatar grup obrolan — sejajar dengan UserAvatar untuk orang.
///
/// Grup tidak punya User ID, jadi tidak ada sumber foto cadangan seperti pada
/// avatar orang: yang ada hanya [photoUrl] dari kolom `chat_groups.photo_url`.
/// Bila belum diisi admin, atau fotonya gagal dimuat, tampil ikon grup.
/// Ketukan TIDAK ditangani di sini — pemanggilnyalah yang tahu apakah ketukan
/// berarti "buka info grup" atau tidak.
class GroupAvatar extends StatelessWidget {
  final String name;
  final String? photoUrl;
  final double radius;

  const GroupAvatar({
    super.key,
    required this.name,
    this.photoUrl,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final url = photoUrl?.trim();
    if (url == null || url.isEmpty) return _fallback();

    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: NetImage(
          imageUrl: url,
          fit: BoxFit.cover,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, __) => _fallback(),
          errorWidget: (_, __, ___) => _fallback(),
        ),
      ),
    );
  }

  Widget _fallback() {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF0D47A1),
      child: Icon(
        Icons.groups_rounded,
        color: Colors.white,
        size: radius * 1.1,
      ),
    );
  }
}
