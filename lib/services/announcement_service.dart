import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/announcement.dart';

class AnnouncementService with ChangeNotifier {
  List<Announcement> _announcements = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<Announcement> get announcements => _announcements;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  void setAnnouncementsFromDashboard(dynamic items) {
    if (items is List<Announcement>) {
      _announcements = items;
    } else if (items is List) {
      _announcements = items.map((e) {
        if (e is Announcement) return e;
        return Announcement.fromJson(Map<String, dynamic>.from(e));
      }).toList();
    }
    notifyListeners();
  }

  Future<void> fetchAnnouncements() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client
          .from('announcements')
          .select()
          .order('created_at', ascending: false);

      _announcements = (response as List)
          .map((item) => Announcement.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error fetch pengumuman dari Supabase: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addAnnouncement(Announcement announcement) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = {
        'title': announcement.title,
        'content': announcement.content,
        'date': announcement.date,
        'priority': announcement.priority,
      };

      await Supabase.instance.client.from('announcements').insert(data);
      await fetchAnnouncements();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error add announcement: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> updateAnnouncement(Announcement announcement) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final data = {
        'title': announcement.title,
        'content': announcement.content,
        'date': announcement.date,
        'priority': announcement.priority,
      };

      await Supabase.instance.client
          .from('announcements')
          .update(data)
          .eq('id', announcement.id);

      await fetchAnnouncements();
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error update announcement: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteAnnouncement(dynamic idOrItem) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final id = idOrItem is Announcement ? idOrItem.id : idOrItem.toString();
      await Supabase.instance.client
          .from('announcements')
          .delete()
          .eq('id', id);

      _announcements.removeWhere((item) => item.id == id);
      return true;
    } catch (e) {
      _errorMessage = e.toString();
      debugPrint('Error delete announcement: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}
