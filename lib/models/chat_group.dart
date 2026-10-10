/// Satu grup obrolan (tabel `chat_groups`).
///
/// [roomId] sengaja berbentuk teks `group_<hex>` dan dipakai ulang apa adanya
/// sebagai `chat_messages.room_id`, sehingga pengambilan pesan tidak butuh
/// kode jalur khusus untuk grup — lihat catatan di
/// supabase/forum_alumni_and_group_chat.sql.
class ChatGroup {
  final String roomId;
  final String name;
  final String? photoUrl;
  final String createdBy;
  final DateTime createdAt;

  /// Peran PEMILIK AKUN INI di dalam grup: 'admin' atau 'member'.
  final String role;

  /// Kapan pemilik akun ini terakhir membaca grup.
  ///
  /// Inilah pengganti kolom `is_read` pada pesan: `is_read` hanya satu boolean
  /// pada baris yang dibaca bersama, jadi tidak bisa mewakili "sudah dibaca
  /// 4 dari 7 anggota".
  final DateTime? lastReadAt;

  final int memberCount;

  const ChatGroup({
    required this.roomId,
    required this.name,
    required this.createdBy,
    required this.createdAt,
    this.photoUrl,
    this.role = 'member',
    this.lastReadAt,
    this.memberCount = 0,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  ChatGroup copyWith({
    String? name,
    String? photoUrl,
    String? role,
    DateTime? lastReadAt,
    int? memberCount,
  }) {
    return ChatGroup(
      roomId: roomId,
      name: name ?? this.name,
      photoUrl: photoUrl ?? this.photoUrl,
      createdBy: createdBy,
      createdAt: createdAt,
      role: role ?? this.role,
      lastReadAt: lastReadAt ?? this.lastReadAt,
      memberCount: memberCount ?? this.memberCount,
    );
  }

  /// [row] adalah isi `chat_groups`, [membership] isi baris `chat_group_members`
  /// milik pemilik akun. Dua-duanya digabung supaya pemanggil hanya perlu satu
  /// objek — kolomnya memang terpisah di database.
  factory ChatGroup.fromMap(
    Map<String, dynamic> row, {
    Map<String, dynamic>? membership,
    int memberCount = 0,
  }) {
    return ChatGroup(
      roomId: row['room_id']?.toString() ?? '',
      name: row['name']?.toString() ?? 'Grup',
      photoUrl: _clean(row['photo_url']),
      createdBy: row['created_by']?.toString() ?? '',
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? '') ?? DateTime.now(),
      role: membership?['role']?.toString() ?? 'member',
      lastReadAt: DateTime.tryParse(membership?['last_read_at']?.toString() ?? ''),
      memberCount: memberCount,
    );
  }

  /// Anggota grup, sudah dilengkapi nama & foto dari sumber lain.
  ///
  /// Nama dan foto TIDAK disimpan di `chat_group_members`; keduanya digabung
  /// dari `chat_profiles` dan `members` di ChatGroupService.getGroupMembers.
  static ChatGroupMember memberFromMap(
    Map<String, dynamic> row, {
    String? name,
    String? photoUrl,
    String? userRole,
  }) {
    return ChatGroupMember(
      npm: row['npm']?.toString() ?? '',
      role: row['role']?.toString() ?? 'member',
      joinedAt: DateTime.tryParse(row['joined_at']?.toString() ?? ''),
      name: name,
      photoUrl: photoUrl,
      userRole: userRole,
    );
  }
}

/// Satu anggota grup obrolan (tabel `chat_group_members`).
class ChatGroupMember {
  final String npm;

  /// Peran DI DALAM GRUP: 'admin' atau 'member'. Bukan peran kampus
  /// (itu ada di [userRole]).
  final String role;
  final DateTime? joinedAt;

  /// Nama tampilan, dari `chat_profiles`. Bisa null bila anggota belum pernah
  /// membuka tab obrolan — pemanggil sebaiknya memakai [displayName].
  final String? name;

  final String? photoUrl;

  /// Kolom `members.role` — dipakai hanya untuk centang biru lewat
  /// ChatService.isVerifiedUser, yang tetap memutuskan dari bentuk User ID.
  final String? userRole;

  const ChatGroupMember({
    required this.npm,
    this.role = 'member',
    this.joinedAt,
    this.name,
    this.photoUrl,
    this.userRole,
  });

  bool get isAdmin => role.toLowerCase() == 'admin';

  /// Nama yang selalu bisa ditampilkan, walau profilnya belum pernah tersinkron.
  String get displayName {
    final clean = name?.trim() ?? '';
    return clean.isEmpty ? npm : clean;
  }
}

String? _clean(dynamic value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}
