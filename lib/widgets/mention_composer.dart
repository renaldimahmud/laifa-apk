import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/chat_service.dart';
import 'secure_avatar_dialog.dart';
import 'user_avatar.dart';

/// Indeks nama civitas yang dipakai bersama oleh penyorotan `@Nama` dan
/// penyelesaian nama -> profil saat nama di-tag diketuk.
///
/// Dimuat sekali per proses (data civitas jarang berubah) lalu dipakai ulang.
/// Berupa [ChangeNotifier] agar penyorot teks ikut membangun ulang begitu data
/// selesai dimuat.
class MentionNameIndex extends ChangeNotifier {
  MentionNameIndex._();

  static final MentionNameIndex instance = MentionNameIndex._();

  final Map<String, Map<String, dynamic>> _byName = {};
  List<String>? _sortedNames;
  Future<void>? _loading;

  /// Nama kanonik (lowercase) -> data profil.
  Map<String, Map<String, dynamic>> get byName => _byName;

  /// Nama diurutkan terpanjang lebih dulu, agar pencocokan tidak memotong nama
  /// majemuk (mis. "Ani Suryani" menang atas "Ani").
  List<String> get sortedNames =>
      _sortedNames ??= _byName.keys.toList()..sort((a, b) => b.length.compareTo(a.length));

  bool get isLoaded => _byName.isNotEmpty;

  Future<void> ensureLoaded() {
    if (_byName.isNotEmpty) return Future.value();
    return _loading ??= _load();
  }

  Future<void> _load() async {
    try {
      final res = await Supabase.instance.client
          .from('chat_profiles')
          .select('npm, name, role')
          .order('name', ascending: true)
          .limit(250);
      for (final row in List<Map<String, dynamic>>.from(res)) {
        final name = (row['name'] ?? '').toString().trim();
        if (name.isEmpty) continue;
        _byName.putIfAbsent(name.toLowerCase(), () => row);
      }
      if (_byName.isNotEmpty) {
        _sortedNames = null;
        notifyListeners();
      }
    } catch (_) {
      _loading = null; // biarkan bisa dicoba lagi
    }
  }

  Map<String, dynamic>? lookup(String name) => _byName[name.trim().toLowerCase()];

  /// Awali pemuatan tanpa menunggu (untuk pemanasan saat daftar dibuka).
  void warmUp() {
    if (_byName.isEmpty) {
      _loading ??= _load();
    }
  }
}

final RegExp _kWhitespace = RegExp(r'\s');
final RegExp _kWordBoundary = RegExp(r'[\s.,!?;:)]');

/// Merender teks biasa dengan setiap token `@Nama` yang cocok dengan civitas
/// ditampilkan biru tebal dan bisa diketuk untuk membuka kartu profil.
///
/// Token yang tidak dikenal tetap teks biasa, sehingga email ("a@b.com") dan
/// nama acak tidak ikut tersorot.
class MentionText extends StatefulWidget {
  const MentionText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  State<MentionText> createState() => _MentionTextState();
}

class _MentionTextState extends State<MentionText> {
  @override
  void initState() {
    super.initState();
    MentionNameIndex.instance.addListener(_onIndexChanged);
    MentionNameIndex.instance.warmUp();
  }

  @override
  void dispose() {
    MentionNameIndex.instance.removeListener(_onIndexChanged);
    super.dispose();
  }

  void _onIndexChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = widget.style ?? const TextStyle(fontSize: 14, height: 1.4, color: Color(0xFF1E293B));
    final spans = _parseMentions(widget.text, baseStyle);

    if (spans == null) {
      return Text(
        widget.text,
        style: baseStyle,
        maxLines: widget.maxLines,
        overflow: widget.overflow,
      );
    }

    return Text.rich(
      TextSpan(children: spans),
      style: baseStyle,
      maxLines: widget.maxLines,
      overflow: widget.overflow,
    );
  }

  /// Mengembalikan null bila tidak ada mention yang dikenali, agar pemanggil
  /// bisa memakai Text biasa (lebih murah).
  List<InlineSpan>? _parseMentions(String text, TextStyle baseStyle) {
    final index = MentionNameIndex.instance;
    if (!index.isLoaded || text.isEmpty) return null;

    final names = index.sortedNames;

    final spans = <InlineSpan>[];
    var cursor = 0;
    var found = false;

    for (var i = 0; i < text.length; i++) {
      if (text[i] != '@') continue;
      // '@' harus di awal teks atau didahului spasi.
      if (i > 0 && !_kWhitespace.hasMatch(text[i - 1])) continue;

      final rest = text.substring(i + 1).toLowerCase();
      String? matched;
      for (final name in names) {
        if (rest.startsWith(name)) {
          // Batas kata: setelah nama harus spasi, tanda baca, atau akhir teks.
          final next = text.length > i + 1 + name.length ? text[i + 1 + name.length] : ' ';
          if (_kWordBoundary.hasMatch(next)) {
            matched = name;
            break;
          }
        }
      }
      if (matched == null) continue;

      if (i > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, i)));
      }
      final profile = index.lookup(matched)!;
      final displayName = text.substring(i + 1, i + 1 + matched.length);
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: GestureDetector(
          onTap: () => _openProfile(displayName, profile),
          child: Text(
            '@$displayName',
            style: baseStyle.copyWith(
              color: const Color(0xFF1769FF),
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ));
      cursor = i + 1 + matched.length;
      found = true;
      i = cursor - 1;
    }

    if (!found) return null;
    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
    }
    return spans;
  }

  void _openProfile(String name, Map<String, dynamic> profile) {
    final npm = (profile['npm'] ?? '').toString();
    SecureAvatarDialog.show(
      context,
      name: name,
      photoUrl: npm.isEmpty ? null : ChatService.getAvatar(npm),
      subtitle: npm.isEmpty ? null : 'NPM: $npm',
    );
  }
}

/// Kartu saran mention di atas kolom tulis.
class MentionSuggestions extends StatelessWidget {
  const MentionSuggestions({
    super.key,
    required this.suggestions,
    required this.onSelected,
  });

  final List<Map<String, dynamic>> suggestions;
  final void Function(Map<String, dynamic> user) onSelected;

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    // Column, bukan ListView: daftar ini diletakkan di dalam SingleChildScrollView
    // milik composer, dan dua scrollable vertikal bersarang saling berebut gestur.
    // Jumlah saran dibatasi kecil sehingga tidak perlu menggulir sendiri.
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: Color(0xFFE2E8F0)),
          bottom: BorderSide(color: Color(0xFFE2E8F0)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < suggestions.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 50),
            _tile(suggestions[i]),
          ],
        ],
      ),
    );
  }

  Widget _tile(Map<String, dynamic> u) {
    final name = (u['name'] ?? 'Civitas').toString();
    final npm = (u['npm'] ?? '').toString();
    return InkWell(
      onTap: () => onSelected(u),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        child: Row(
          children: [
            UserAvatar(npm: npm, name: name, radius: 15),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F172A)),
                  ),
                  if (npm.isNotEmpty)
                    Text(
                      '$npm • ${u['role'] ?? 'Mahasiswa'}',
                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                    ),
                ],
              ),
            ),
            const Icon(Icons.alternate_email_rounded, size: 15, color: Color(0xFF1769FF)),
          ],
        ),
      ),
    );
  }
}

/// Mesin autocomplete `@` yang dapat dipakai ulang oleh kolom tulis mana pun.
/// Pemilik state cukup memanggil [handleTextChanged] dari listener controller.
class MentionAutocomplete {
  MentionAutocomplete({int maxSuggestions = 6}) : _maxSuggestions = maxSuggestions;

  final int _maxSuggestions;
  final List<Map<String, dynamic>> _suggestions = [];
  bool _visible = false;
  int _startIndex = -1;

  List<Map<String, dynamic>> get suggestions => _suggestions;
  bool get isVisible => _visible && _suggestions.isNotEmpty;

  Future<void> loadCivitas() async {
    await MentionNameIndex.instance.ensureLoaded();
  }

  List<Map<String, dynamic>> _civitas() {
    final profiles = MentionNameIndex.instance.byName.values.toList()
      ..sort((a, b) => (a['name'] ?? '').toString().compareTo((b['name'] ?? '').toString()));
    return profiles;
  }

  /// Memperbarui daftar saran berdasarkan teks & posisi kursor.
  bool handleTextChanged(TextEditingController controller) {
    final text = controller.text;
    final cursor = controller.selection.baseOffset;
    final before = cursor >= 0 && cursor <= text.length ? text.substring(0, cursor) : text;

    final atIndex = before.lastIndexOf('@');
    if (atIndex == -1 || (atIndex > 0 && !RegExp(r'\s').hasMatch(before[atIndex - 1]))) {
      return _hide();
    }

    final query = before.substring(atIndex + 1);
    if (query.contains('\n') || query.split(' ').length > 2 || query.length > 25) {
      return _hide();
    }

    final qClean = query.trim().toLowerCase();
    final all = _civitas();
    if (all.isEmpty) return _hide();

    final matches = all.where((u) {
      final name = (u['name'] ?? '').toString().toLowerCase();
      final npm = (u['npm'] ?? '').toString().toLowerCase();
      if (qClean.isEmpty) return true;
      return name.contains(qClean) || npm.contains(qClean);
    }).take(_maxSuggestions).toList();

    _startIndex = atIndex;
    _suggestions
      ..clear()
      ..addAll(matches);
    _visible = matches.isNotEmpty;
    return true;
  }

  /// Menyisipkan `@Nama ` menggantikan kueri yang sedang diketik.
  /// Mengembalikan true bila teks berubah.
  bool select(TextEditingController controller, Map<String, dynamic> user) {
    final name = (user['name'] ?? '').toString().trim();
    if (name.isEmpty || _startIndex == -1) return false;

    final text = controller.text;
    final cursor = controller.selection.baseOffset;
    final end = (cursor >= _startIndex && cursor <= text.length) ? cursor : text.length;

    final prefix = text.substring(0, _startIndex);
    final suffix = text.substring(end);
    final replacement = '@$name ';

    controller.value = TextEditingValue(
      text: '$prefix$replacement$suffix',
      selection: TextSelection.collapsed(offset: prefix.length + replacement.length),
    );

    _hide();
    return true;
  }

  bool _hide() {
    final wasVisible = _visible;
    _suggestions.clear();
    _visible = false;
    _startIndex = -1;
    return wasVisible ? true : false;
  }

  bool hide() => _hide();

  /// Profil civitas yang saat ini tertulis lengkap sebagai mention di [text].
  /// Dipakai untuk mengirim notifikasi ke orang yang benar-benar di-tag,
  /// sekaligus memberi `npm` (recipient_id) tanpa perlu kueri nama tambahan.
  static List<Map<String, dynamic>> mentionedProfilesIn(String text) {
    final index = MentionNameIndex.instance;
    if (!index.isLoaded || text.isEmpty) return const [];

    final names = index.sortedNames;
    final found = <String, Map<String, dynamic>>{};

    for (var i = 0; i < text.length; i++) {
      if (text[i] != '@') continue;
      if (i > 0 && !_kWhitespace.hasMatch(text[i - 1])) continue;
      final rest = text.substring(i + 1).toLowerCase();
      for (final name in names) {
        if (!rest.startsWith(name)) continue;
        final next = text.length > i + 1 + name.length ? text[i + 1 + name.length] : ' ';
        if (_kWordBoundary.hasMatch(next)) {
          found.putIfAbsent(name, () => index.byName[name]!);
          break;
        }
      }
    }
    return found.values.toList();
  }
}
