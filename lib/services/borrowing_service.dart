import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';

class BorrowingService extends ChangeNotifier {
  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  List<Borrowing> _borrowings = [];
  List<ReadingStat> _leaderboard = [];
  ReadingStat? _myStat;
  bool _isLoading = false;
  String? _errorMessage;

  List<Borrowing> get borrowings => _borrowings;
  List<ReadingStat> get leaderboard => _leaderboard;
  ReadingStat? get myStat => _myStat;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> fetchBorrowings(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({'action': 'get_borrowings', 'npm': npm}),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _borrowings = (data['data'] as List)
              .map((item) => Borrowing.fromJson(item))
              .toList();
        } else {
          _errorMessage = data['message'];
        }
      }
    } catch (e) {
      _errorMessage = 'Gagal memuat data peminjaman: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> fetchReadingStats(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({'action': 'get_reading_stats', 'npm': npm}),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _leaderboard = (data['leaderboard'] as List)
              .map((item) => ReadingStat.fromJson(item))
              .toList();
          if (data['my_stat'] != null) {
            _myStat = ReadingStat.fromJson(data['my_stat']);
          }
        } else {
          _errorMessage = data['message'];
        }
      }
    } catch (e) {
      _errorMessage = 'Gagal memuat statistik: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> returnBook(String borrowingId) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({'action': 'return_book', 'id': borrowingId}),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      _isLoading = false;
      notifyListeners();
      return response.statusCode == 200 && jsonDecode(response.body)['success'] == true;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> updateReadingDuration(String npm, int minutes) async {
    try {
      await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({
          'action': 'update_reading_time',
          'npm': npm,
          'minutes': minutes,
        }),
      );
    } catch (e) {
      debugPrint('Error updating reading duration: $e');
    }
  }

  Future<void> updateVisits(String npm) async {
    try {
      await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({
          'action': 'update_visits',
          'npm': npm,
        }),
      );
    } catch (e) {
      debugPrint('Error updating visits: $e');
    }
  }
}




