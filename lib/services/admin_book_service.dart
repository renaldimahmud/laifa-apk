import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/admin_book.dart';

class AdminBookService extends ChangeNotifier {
  void setBooksFromDashboard(List<dynamic> rawBooks) {
    final List<AdminBook> parsed = [];
    for (var item in rawBooks) {
      try {
        if (item is Map<String, dynamic>) {
          if ((item['id'] != null && item['id'].toString().isNotEmpty) ||
              (item['title'] != null && item['title'].toString().isNotEmpty)) {
            parsed.add(AdminBook.fromJson(item));
          }
        } else if (item is Map) {
          parsed.add(AdminBook.fromJson(Map<String, dynamic>.from(item)));
        }
      } catch (e) {
        debugPrint('⚠️ Skip invalid book row: $e');
      }
    }
    _books = parsed;
    _isLoading = false;
    notifyListeners();
    debugPrint('📚 Berhasil memuat ${_books.length} buku ke Dashboard Admin');
  }
  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  List<AdminBook> _books = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<AdminBook> get books => _books;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  Future<void> fetchAllBooks() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'action': 'get_all_books'}),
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
          _books = (data['data'] as List)
              .map((item) => AdminBook.fromJson(item))
              .toList();
          debugPrint('✅ Berhasil memuat ${_books.length} buku');
        }
      }
    } catch (e) {
      debugPrint('❌ Error fetching books: $e');
      _errorMessage = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // Mendukung named parameters seperti yang dipanggil di admin_add_book.dart
  Future<bool> addBook({
    required String title,
    required String author,
    required String category,
    required String coverUrl,
    required String pdfUrl,
    required int totalCopies,
    required int availableCopies,
    required String description,
  }) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'add_book',
          'title': title,
          'author': author,
          'category': category,
          'cover_url': coverUrl,
          'pdf_url': pdfUrl,
          'total_copies': totalCopies,
          'available_copies': availableCopies,
          'description': description,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      final success = response.statusCode == 200;
      if (success) await fetchAllBooks();
      return success;
    } catch (e) {
      debugPrint('❌ Error adding book: $e');
      _errorMessage = e.toString();
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<String?> uploadPdfToDrive(File pdfFile) async {
    try {
      final bytes = await pdfFile.readAsBytes();
      final base64File = base64Encode(bytes);
      final fileName = pdfFile.path.split('/').last.split('\\').last;

      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'upload_pdf',
          'file_name': fileName,
          'file_data': base64File,
        }),
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 60));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          return data['url'] ?? data['pdf_url'];
        }
      }
      return null;
    } catch (e) {
      debugPrint('❌ Error uploading PDF: $e');
      return null;
    }
  }

  Future<bool> updateBook(AdminBook book) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'update_book',
          ...book.toJson(),
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      final success = response.statusCode == 200;
      if (success) await fetchAllBooks();
      return success;
    } catch (e) {
      debugPrint('❌ Error updating book: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> deleteBook(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'action': 'delete_book',
          'id': id,
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 15));
        }
      }

      final success = response.statusCode == 200;
      if (success) await fetchAllBooks();
      return success;
    } catch (e) {
      debugPrint('❌ Error deleting book: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }
}



