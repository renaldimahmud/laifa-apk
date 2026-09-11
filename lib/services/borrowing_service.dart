import '../constants/api_constants.dart';
import '../utils/network_helper.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';

class BorrowingService extends ChangeNotifier {
  static const String apiUrl = ApiConstants.gasMainUrl;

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

  // Helper internal untuk mengeksekusi request POST dengan penanganan redirect GAS
  Future<http.Response> _postGas(Map<String, dynamic> body) async {
    return await NetworkHelper.retry(
      maxAttempts: 2,
      delay: const Duration(milliseconds: 1500),
      action: () async {
        var response = await http.post(
          Uri.parse(apiUrl),
          body: jsonEncode(body),
        ).timeout(const Duration(seconds: 15));

        if (response.statusCode == 302 || response.statusCode == 301) {
          final location = response.headers['location'];
          if (location != null) {
            response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
          }
        }
        return response;
      },
    );
  }

  Future<void> fetchBorrowings(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await _postGas({'action': 'get_borrowings', 'npm': npm});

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
      final response = await _postGas({'action': 'get_reading_stats', 'npm': npm});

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
      final response = await _postGas({'action': 'return_book', 'id': borrowingId});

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
      await _postGas({
        'action': 'update_reading_time',
        'npm': npm,
        'minutes': minutes,
      });
    } catch (e) {
      debugPrint('Error updating reading duration: $e');
    }
  }

  Future<void> updateVisits(String npm) async {
    try {
      await _postGas({
        'action': 'update_visits',
        'npm': npm,
      });
    } catch (e) {
      debugPrint('Error updating visits: $e');
    }
  }
}