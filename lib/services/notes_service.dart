import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class NoteItem {
  final String id;
  String title;
  String content;
  DateTime updatedAt;

  NoteItem({
    required this.id,
    required this.title,
    required this.content,
    required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'content': content,
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory NoteItem.fromJson(Map<String, dynamic> json) => NoteItem(
    id: json['id'] ?? '',
    title: json['title'] ?? '',
    content: json['content'] ?? '',
    updatedAt: DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
  );
}

class NotesService {
  static const String _storageKey = 'user_personal_notes';

  static Future<List<NoteItem>> getNotes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List list = jsonDecode(raw);
      return list.map((e) => NoteItem.fromJson(e)).toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveNote(NoteItem note) async {
    final notes = await getNotes();
    final idx = notes.indexWhere((e) => e.id == note.id);
    if (idx >= 0) {
      notes[idx] = note;
    } else {
      notes.insert(0, note);
    }
    await _persist(notes);
  }

  static Future<void> deleteNote(String id) async {
    final notes = await getNotes();
    notes.removeWhere((e) => e.id == id);
    await _persist(notes);
  }

  static Future<void> _persist(List<NoteItem> notes) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(notes.map((e) => e.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }
}
