import '../constants/api_constants.dart';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/admin_stats.dart';
import '../models/member.dart';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';

class AdminService extends ChangeNotifier {
  static const String apiUrl =
      ApiConstants.gasMainUrl;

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

  // ========== FETCH DASHBOARD DATA ==========
  Future<void> fetchDashboardData() async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_admin_dashboard'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final rawStats = data['stats'] ?? (data['data'] != null ? data['data']['stats'] : null);
          if (rawStats != null) {
            _stats = AdminStats.fromJson(rawStats);
          }
          final rawTopReaders = data['top_readers'] ?? (data['data'] != null ? data['data']['top_readers'] : null);
          if (rawTopReaders is List) {
            _topReaders = rawTopReaders.map((item) => ReadingStat.fromJson(item)).toList();
          }
          debugPrint('✅ Admin stats berhasil dimuat');
        }
      }
    } catch (e) {
      debugPrint('❌ Error fetching admin stats: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }


  // ========== LOAD DASHBOARD FULL ==========
  Future<Map<String, dynamic>?> loadDashboardFull() async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_admin_dashboard'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          final rawStats = data['stats'] ?? (data['data'] != null ? data['data']['stats'] : null);
          if (rawStats != null) {
            _stats = AdminStats.fromJson(rawStats);
          }
          final rawTopReaders = data['top_readers'] ?? (data['data'] != null ? data['data']['top_readers'] : null);
          if (rawTopReaders is List) {
            _topReaders = rawTopReaders.map((item) => ReadingStat.fromJson(item)).toList();
          }
          debugPrint('✅ Admin stats berhasil dimuat');
          return data is Map<String, dynamic> ? data : Map<String, dynamic>.from(data);
        }
      }
    } catch (e) {
      debugPrint('❌ Error loadDashboardFull: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    return null;
  }
  // ========== FETCH MEMBERS ==========
  Future<void> fetchMembers() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await http.get(
        Uri.parse('$apiUrl?action=get_all_members'),
      );

      if (response.statusCode == 200) {
        final decoded = json.decode(response.body);
        final List<dynamic> memberList = (decoded is Map && decoded.containsKey('data'))
            ? decoded['data']
            : (decoded is List ? decoded : []);

        _members = memberList
            .map((item) => Member.fromJson(Map<String, dynamic>.from(item)))
            .toList();
        debugPrint('✅ Berhasil load ${_members.length} anggota dari Google Sheets');
      } else {
        throw Exception('Server error: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('❌ Error fetchMembers GAS: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RESET MEMBER PASSWORD ==========
  Future<bool> resetPassword(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'reset_password',
          'admin_secret': ApiConstants.adminSecret,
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
        if (data['success'] == true) {
          await fetchMembers();
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('❌ Error resetting password: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== FETCH ALL BORROWINGS ==========
  Future<void> fetchAllBorrowings() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_all_borrowings_admin'}),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true && data['data'] != null) {
          _allBorrowings = (data['data'] as List).map((i) => Borrowing.fromJson(i)).toList();
        }
      }
    } catch (e) {
      debugPrint('❌ Error fetchAllBorrowings: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== FETCH MEMBER BORROWINGS ==========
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
    return _allBorrowings.where((b) => b.studentNpm == npm).toList();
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
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          await fetchAllBorrowings();
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('❌ Error adding borrowing: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== RETURN BOOK (OPTIMISTIC UI) ==========
  Future<bool> returnBook(String borrowingId) async {
    final originalList = List<Borrowing>.from(_allBorrowings);
    final targetIndex = _allBorrowings.indexWhere(
      (b) => b.id.trim().toLowerCase() == borrowingId.trim().toLowerCase(),
    );

    if (targetIndex != -1) {
      final oldItem = _allBorrowings[targetIndex];
      _allBorrowings[targetIndex] = Borrowing(
        id: oldItem.id,
        studentNpm: oldItem.studentNpm,
        studentName: oldItem.studentName,
        bookTitle: oldItem.bookTitle,
        borrowDate: oldItem.borrowDate,
        dueDate: oldItem.dueDate,
        returnDate: DateTime.now(),
        status: 'returned',
      );
      notifyListeners();
    }

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'return_book',
          'borrowing_id': borrowingId,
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
        if (data['success'] == true) return true;
      }

      _allBorrowings = originalList;
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('❌ Error returnBook: $e');
      _allBorrowings = originalList;
      notifyListeners();
      return false;
    }
  }

  // ========== DELETE BORROWING (OPTIMISTIC UI) ==========
  Future<bool> deleteBorrowing(String borrowingId) async {
    final originalList = List<Borrowing>.from(_allBorrowings);

    _allBorrowings.removeWhere(
      (b) => b.id.trim().toLowerCase() == borrowingId.trim().toLowerCase(),
    );
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'delete_borrowing',
          'borrowing_id': borrowingId,
          'id': borrowingId,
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
        if (data['success'] == true) return true;
      }

      _allBorrowings = originalList;
      notifyListeners();
      return false;
    } catch (e) {
      debugPrint('❌ Error deleteBorrowing: $e');
      _allBorrowings = originalList;
      notifyListeners();
      return false;
    }
  }

  // ========== ADMIN LOGIN ==========
  Future<bool> adminLogin(String username, String password) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'admin_login',
          'username': username,
          'password': password,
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
        if (data['success'] == true) {
          _isAdminLoggedIn = true;
          _adminName = data['data']?['name'] ?? 'Admin';
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool('isAdminLoggedIn', true);
          await prefs.setString('adminName', _adminName!);
          return true;
        }
      }
      return false;
    } catch (e) {
      debugPrint('❌ Error adminLogin: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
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