// Model stiker obrolan — tanpa impor Supabase, sama seperti
// lib/models/chat_poll.dart dan lib/models/chat_group.dart, supaya bisa
// diimpor unit test dengan murah.

/// Satu stiker di katalog.
///
/// Ini baris KATALOG, bukan stiker yang sudah terkirim. Stiker yang terkirim
/// adalah baris `chat_messages` biasa dengan `attachment_type = 'sticker'`;
/// satu-satunya hal yang menghubungkan keduanya adalah [imageUrl] yang sama.
class ChatSticker {
  final String id;

  /// Label untuk layar Admin. Tidak pernah ditampilkan di gelembung obrolan.
  final String nama;

  /// URL publik gambar di bucket `campus-media`.
  final String imageUrl;

  final String uploadedBy;
  final String uploadedByName;
  final DateTime createdAt;

  const ChatSticker({
    required this.id,
    required this.nama,
    required this.imageUrl,
    required this.uploadedBy,
    this.uploadedByName = '',
    required this.createdAt,
  });

  factory ChatSticker.fromMap(Map<String, dynamic> map) {
    return ChatSticker(
      id: map['id']?.toString() ?? '',
      nama: namaStiker(map['nama']),
      imageUrl: map['image_url']?.toString() ?? '',
      uploadedBy: map['uploaded_by']?.toString() ?? '',
      uploadedByName: map['uploaded_by_name']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  /// Stiker yang URL-nya kosong tidak bisa digambar sama sekali — gelembungnya
  /// akan jadi kotak gagal-muat, dan di grid pemilih ia jadi lubang kosong yang
  /// membingungkan. Lebih baik tidak ditampilkan.
  bool get bisaDipakai => imageUrl.trim().isNotEmpty;
}

/// Nama stiker yang sudah dirapikan, dengan cadangan 'Stiker'.
///
/// Kolomnya `not null default 'Stiker'`, tetapi baris lama atau baris yang
/// disunting langsung di database bisa berisi spasi saja. Label kosong membuat
/// baris di layar Admin tampak rusak.
String namaStiker(dynamic nilai) {
  final teks = nilai?.toString().trim() ?? '';
  return teks.isEmpty ? 'Stiker' : teks;
}
