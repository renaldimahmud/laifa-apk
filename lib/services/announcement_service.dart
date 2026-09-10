import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/announcement.dart';

class AnnouncementService extends ChangeNotifier {
  void setAnnouncementsFromDashboard(List<dynamic> rawList) {
    try {
      _announcements = rawList.map((item) => Announcement.fromJson(item)).toList();
      _isLoading = false;
      notifyListeners();
    } catch (e) {
      debugPrint('Error parse announcements: $e');
    }
  }
  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  List<Announcement> _announcements = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<Announcement> get announcements => _announcements;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  AnnouncementService() {
    fetchAnnouncements();
  }

  Future<void> fetchAnnouncements() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      debugPrint('🚀 Fetching announcements from $apiUrl');
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_announcements'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Fetch announcements response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _announcements = (data['data'] as List)
              .map((item) => Announcement.fromJson(item))
              .toList();
        } else {
          _errorMessage = data['message'] ?? 'Gagal mengambil pengumuman';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      debugPrint('❌ Error fetching announcements: $e');
      _errorMessage = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> addAnnouncement(Announcement item) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      debugPrint('🚀 Adding announcement: ${item.toJson()}');
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'add_announcement',
          ...item.toJson(),
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Add announcement response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _isLoading = false;
          notifyListeners();
          fetchAnnouncements();
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal menambahkan pengumuman';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      debugPrint('❌ Error adding announcement: $e');
      _errorMessage = e.toString();
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> updateAnnouncement(Announcement item) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      debugPrint('🚀 Updating announcement: ${item.toJson()}');
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'update_announcement',
          ...item.toJson(),
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Update announcement response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _isLoading = false;
          notifyListeners();
          fetchAnnouncements();
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal meng-update pengumuman';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      debugPrint('❌ Error updating announcement: $e');
      _errorMessage = e.toString();
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  Future<bool> deleteAnnouncement(String id) async {
    _errorMessage = null;

    // 1. Optimistic UI: langsung hapus dari list lokal agar UI seketika terupdate
    final previousList = List<Announcement>.from(_announcements);
    _announcements.removeWhere((item) => item.id == id);
    notifyListeners();

    try {
      debugPrint('🚀 Deleting announcement: $id');
      
      // Kirim via GET query parameter untuk respon tercepat tanpa antre
      final uri = Uri.parse(apiUrl).replace(queryParameters: {
        'action': 'delete_announcement',
        'id': id,
      });

      var response = await http.get(uri).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Delete announcement response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          return true;
        }
      }

      // Fallback via POST jika backend menuntut POST
      final postRes = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'delete_announcement',
          'id': id,
        }),
      ).timeout(const Duration(seconds: 15));

      final postData = jsonDecode(postRes.body);
      if (postData['success'] == true) {
        return true;
      }

      _errorMessage = 'Gagal menghapus pengumuman';
    } catch (e) {
      debugPrint('❌ Error deleting announcement: $e');
      _errorMessage = e.toString();
    }

    // Jika server gagal total, kembalikan data
    _announcements = previousList;
    notifyListeners();
    return false;
  }
}








