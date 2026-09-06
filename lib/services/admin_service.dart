import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/admin_stats.dart';
import '../models/member.dart';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';

class AdminService extends ChangeNotifier {
  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  bool _isAdminLoggedIn = false;
  String? _adminName;
  bool _isLoading = false;
  String? _errorMessage;

  AdminStats? _stats;
  List<Member> _members = [];
  List<Borrowing> _allBorrowings = [];
  List<ReadingStat> _topReaders = [];

  bool get isAdminLoggedIn => _isAdminLoggedIn;
  String? get adminName => _adminName;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  AdminStats? get stats => _stats;
  List<Member> get members => _members;
  List<Borrowing> get allBorrowings => _allBorrowings;
  List<ReadingStat> get topReaders => _topReaders;

  // ========== ADMIN LOGIN ==========
  Future<bool> adminLogin(String username, String password) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      // Hardcoded admin
      if (username == 'admin' && password == 'admin123') {
        _isAdminLoggedIn = true;
        _adminName = 'Kepala Perpustakaan';
        
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('isAdminLoggedIn', true);
        await prefs.setString('adminName', _adminName!);
        
        _isLoading = false;
        notifyListeners();
        return true;
      } else {
        // Try fetching from Sheets
        var response = await http.post(
          Uri.parse(apiUrl),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'action': 'admin_login',
            'username': username,
            'password': password,
          }),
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
            _isAdminLoggedIn = true;
            _adminName = data['data']?['name'] ?? 'Admin';
            
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool('isAdminLoggedIn', true);
            await prefs.setString('adminName', _adminName!);
            
            _isLoading = false;
            notifyListeners();
            return true;
          }
        }
        _errorMessage = 'Username atau Password Admin Salah';
      }
    } catch (e) {
      _errorMessage = 'Gagal login admin: $e';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  // ========== DASHBOARD ==========
  Future<void> fetchDashboardData() async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_admin_dashboard'}),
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
          _stats = AdminStats.fromJson(data['stats']);
          _topReaders = (data['top_readers'] as List)
              .map((item) => ReadingStat.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching admin stats: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // ========== MEMBERS ==========
  Future<void> fetchMembers() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_all_members'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location))
              .timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Members response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _members = (data['data'] as List)
              .map((item) => Member.fromJson(item))
              .toList();
          debugPrint('✅ Members count: ${_members.length}');
        } else {
          _errorMessage = data['message'] ?? 'Gagal mengambil data anggota';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      debugPrint('❌ Error fetching members: $e');
      _errorMessage = 'Koneksi bermasalah: $e';
    }

    _isLoading = false;
    notifyListeners();
  }

  // ========== RESET MEMBER PASSWORD ==========
  Future<bool> resetPassword(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      debugPrint('🚀 Resetting password for NPM: $npm');
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'reset_password',
          'npm': npm,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      debugPrint('✅ Reset password response: ${response.body}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        _isLoading = false;
        notifyListeners();
        if (data['success'] == true) {
          fetchMembers(); // Auto-refresh members list
          return true;
        } else {
          _errorMessage = data['message'] ?? 'Gagal mereset password';
        }
      } else {
        _errorMessage = 'Server Error (${response.statusCode})';
      }
    } catch (e) {
      debugPrint('❌ Error resetting password: $e');
      _errorMessage = 'Koneksi bermasalah: $e';
    }

    _isLoading = false;
    notifyListeners();
    return false;
  }

  // ========== ALL BORROWINGS ==========
  Future<void> fetchAllBorrowings() async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_all_borrowings_admin'}),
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
          _allBorrowings = (data['data'] as List)
              .map((item) => Borrowing.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching all borrowings: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<List<Borrowing>> fetchMemberBorrowings(String npm) async {
    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'get_member_detail',
          'npm': npm,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['borrowings'] != null) {
          return (data['borrowings'] as List)
              .map((item) => Borrowing.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching member borrowings: $e');
    }
    // Fallback if detail action not available: filter from allBorrowings
    return allBorrowings.where((b) => b.studentNpm == npm).toList();
  }

  // ========== ADD BORROWING ==========
  Future<bool> addBorrowing(String npm, String bookTitle, String borrowDate, String dueDate) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'add_borrowing',
          'npm': npm,
          'book_title': bookTitle,
          'borrow_date': borrowDate,
          'due_date': dueDate,
        }),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      _isLoading = false;
      notifyListeners();

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      debugPrint('Error adding borrowing: $e');
      return false;
    }
  }

  // ========== RETURN BOOK ==========
  Future<bool> returnBook(String borrowingId) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'return_book',
          'borrowing_id': borrowingId,
        }),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      _isLoading = false;
      notifyListeners();

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      debugPrint('Error returning book: $e');
      return false;
    }
  }

  // ========== UPDATE BOOK ==========
  Future<bool> updateBook(Map<String, dynamic> bookData) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'update_book',
          ...bookData,
        }),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      _isLoading = false;
      notifyListeners();

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      debugPrint('Error updating book: $e');
      return false;
    }
  }

  // ========== DELETE BOOK ==========
  Future<bool> deleteBook(String bookId) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'delete_book',
          'id': bookId,
        }),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      _isLoading = false;
      notifyListeners();

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['success'] == true;
      }
      return false;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      debugPrint('Error deleting book: $e');
      return false;
    }
  }

  // ========== ADMIN LOGOUT ==========
  Future<void> adminLogout() async {
    _isAdminLoggedIn = false;
    _adminName = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('isAdminLoggedIn');
    await prefs.remove('adminName');
    notifyListeners();
  }

  // ========== CHECK SESSION ==========
  Future<void> checkAdminSession() async {
    final prefs = await SharedPreferences.getInstance();
    _isAdminLoggedIn = prefs.getBool('isAdminLoggedIn') ?? false;
    _adminName = prefs.getString('adminName');
    if (_isAdminLoggedIn) notifyListeners();
  }
}



