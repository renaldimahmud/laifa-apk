// Model survei obrolan grup — tanpa impor Supabase, sama seperti
// lib/models/chat_group.dart, supaya bisa diimpor unit test dengan murah.

import 'dart:convert';

/// Sebuah survei di obrolan grup.
class ChatPoll {
  final String id;

  /// UUID grup (`chat_groups.id`), BUKAN kunci ruang teks 'group_<uuid>'.
  /// Lihat supabase/chat_polls.sql untuk alasannya.
  final String groupId;

  /// Id baris `chat_messages` yang menampilkan survei ini. Bisa kosong
  /// sekejap saat survei baru dibuat — survei yang belum punya pesan tidak
  /// pernah ditampilkan aplikasi.
  final String? messageId;

  final String question;

  /// Daftar opsi. Kosong berarti survei ini hanya menerima jawaban teks.
  final List<String> options;

  /// Boleh menulis jawaban sendiri. Bisa menyala bersamaan dengan [options].
  final bool allowText;

  final String createdBy;
  final String createdByName;
  final DateTime createdAt;

  /// Terisi bila survei sudah ditutup. Survei tertutup tetap memperlihatkan
  /// rekapan, tetapi tidak bisa lagi diisi.
  final DateTime? closedAt;

  /// Pertanyaannya bertahan di bilah atas ruang obrolan.
  final bool pinned;

  const ChatPoll({
    required this.id,
    required this.groupId,
    this.messageId,
    required this.question,
    this.options = const <String>[],
    this.allowText = false,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.closedAt,
    this.pinned = false,
  });

  factory ChatPoll.fromMap(Map<String, dynamic> map) {
    return ChatPoll(
      id: map['id']?.toString() ?? '',
      groupId: map['group_id']?.toString() ?? '',
      messageId: map['message_id']?.toString(),
      question: map['question']?.toString() ?? '',
      options: _bacaOpsi(map['options']),
      allowText: map['allow_text'] == true,
      createdBy: map['created_by']?.toString() ?? '',
      createdByName: map['created_by_name']?.toString() ?? '',
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      closedAt: DateTime.tryParse(map['closed_at']?.toString() ?? ''),
      pinned: map['pinned'] == true,
    );
  }

  /// Kolom `options` bertipe jsonb, jadi ia bisa datang sebagai List sungguhan
  /// atau — pada sebagian jalur PostgREST — sebagai teks JSON. Keduanya
  /// diterima; nilai yang tidak terbaca menghasilkan daftar kosong, bukan
  /// lemparan, supaya satu baris rusak tidak mematikan seluruh kartu.
  static List<String> _bacaOpsi(dynamic nilai) {
    dynamic mentah = nilai;
    if (mentah is String) {
      final teks = mentah.trim();
      if (teks.isEmpty) return const <String>[];
      try {
        mentah = jsonDecode(teks);
      } catch (_) {
        return const <String>[];
      }
    }
    if (mentah is! List) return const <String>[];
    return mentah
        .map((e) => e?.toString().trim() ?? '')
        .where((e) => e.isNotEmpty)
        .toList();
  }

  bool get isClosed => closedAt != null;

  bool get hasOptions => options.isNotEmpty;

  /// Survei yang hanya menerima jawaban teks.
  bool get isTextOnly => options.isEmpty && allowText;

  /// Boleh diisi sekarang.
  bool get canVote => !isClosed && (hasOptions || allowText);

  ChatPoll copyWith({DateTime? closedAt, bool? pinned}) {
    return ChatPoll(
      id: id,
      groupId: groupId,
      messageId: messageId,
      question: question,
      options: options,
      allowText: allowText,
      createdBy: createdBy,
      createdByName: createdByName,
      createdAt: createdAt,
      closedAt: closedAt ?? this.closedAt,
      pinned: pinned ?? this.pinned,
    );
  }
}

/// Satu orang, satu suara. Mengganti pilihan berarti menimpa baris ini, bukan
/// menambah baris baru.
class ChatPollVote {
  final String pollId;
  final String voterNpm;
  final String voterName;

  /// Opsi yang dipilih. Null berarti orang ini hanya menulis jawaban teks.
  final int? optionIndex;

  /// Jawaban yang diketik sendiri. Null berarti hanya memilih opsi.
  final String? answerText;

  final DateTime createdAt;
  final DateTime? updatedAt;

  const ChatPollVote({
    required this.pollId,
    required this.voterNpm,
    required this.voterName,
    this.optionIndex,
    this.answerText,
    required this.createdAt,
    this.updatedAt,
  });

  factory ChatPollVote.fromMap(Map<String, dynamic> map) {
    final opsi = map['option_index'];
    return ChatPollVote(
      pollId: map['poll_id']?.toString() ?? '',
      voterNpm: map['voter_npm']?.toString() ?? '',
      voterName: map['voter_name']?.toString() ?? '',
      optionIndex: opsi is int ? opsi : int.tryParse(opsi?.toString() ?? ''),
      answerText: (map['answer_text']?.toString().trim().isEmpty ?? true)
          ? null
          : map['answer_text'].toString().trim(),
      createdAt: DateTime.tryParse(map['created_at']?.toString() ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(map['updated_at']?.toString() ?? ''),
    );
  }

  bool get hasText => answerText != null;

  bool get hasOption => optionIndex != null;
}
