/// Awalan kunci ruang grup pada `chat_messages.room_id`.
///
/// Ruang 1:1 selalu berbentuk '<npm>_<npm>' (dua User ID diurutkan), sedangkan
/// ruang grup berbentuk 'group_<uuid>'. Awalan inilah yang membedakan keduanya
/// — dan yang diperiksa trigger keanggotaan di database, lihat
/// supabase/forum_alumni_and_group_chat.sql. uuid tidak mengandung garis bawah,
/// jadi tidak mungkin bertabrakan dengan bentuk ruang 1:1.
const String kGroupRoomPrefix = 'group_';

/// Kunci ruang obrolan sebuah grup, yaitu 'group_' + uuid grup.
///
/// Dipakai HANYA untuk `chat_messages.room_id`. Tabel `chat_groups` dan
/// `chat_group_members` memakai uuid aslinya (lihat [ChatGroup.id]).
String groupChatRoomId(String groupId) => '$kGroupRoomPrefix$groupId';

/// Kebalikan dari [groupChatRoomId] — mengambil uuid grup dari kunci ruang
/// obrolan. Mengembalikan null bila [roomId] bukan ruang grup.
String? groupIdFromChatRoomId(String roomId) {
  final clean = roomId.trim();
  if (!clean.startsWith(kGroupRoomPrefix)) return null;
  final id = clean.substring(kGroupRoomPrefix.length);
  return id.isEmpty ? null : id;
}

/// Satu grup obrolan (tabel `chat_groups`).
///
/// Dua kunci, dan bedanya penting:
///  - [id]   — uuid grup. Ini kunci di tabel `chat_groups` dan nilai kolom
///             `chat_group_members.room_id`. Dipakai untuk keanggotaan, nama,
///             foto, dan status baca.
///  - [roomId] — 'group_' + [id]. Ini nilai `chat_messages.room_id`. Dipakai
///             untuk mengambil dan mengirim pesan.
///
/// Keduanya dipisah supaya tidak ada tempat yang perlu menebak sedang memegang
/// yang mana. Gunakan [groupIdFromChatRoomId] untuk berpindah dari yang kedua
/// ke yang pertama.
class ChatGroup {
  final String id;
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
    required this.id,
    required this.name,
    required this.createdBy,
    required this.createdAt,
    String? roomId,
    this.photoUrl,
    this.role = 'member',
    this.lastReadAt,
    this.memberCount = 0,
  }) : roomId = roomId ?? '$kGroupRoomPrefix$id';

  bool get isAdmin => role.toLowerCase() == 'admin';

  ChatGroup copyWith({
    String? name,
    String? photoUrl,
    String? role,
    DateTime? lastReadAt,
    int? memberCount,
  }) {
    return ChatGroup(
      id: id,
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
      id: row['id']?.toString() ?? '',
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
