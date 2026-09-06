import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:dio/dio.dart' as dio_pkg;
import '../models/admin_book.dart';

class AdminBookService extends ChangeNotifier {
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
        if (data['success'] == true) {
          _books = (data['data'] as List)
              .map((item) => AdminBook.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching books: $e');
      _errorMessage = e.toString();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> addBook({
    required String title,
    required String author,
    required String category,
    required String description,
    required String coverUrl,
    required String pdfUrl,
    int totalCopies = 1,
    int availableCopies = 1,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({
          'action': 'add_book',
          'title': title,
          'author': author,
          'category': category,
          'description': description,
          'cover_url': coverUrl,
          'pdf_url': pdfUrl,
          'total_copies': totalCopies,
          'available_copies': availableCopies,
        }),
      ).timeout(const Duration(seconds: 20));

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location)).timeout(const Duration(seconds: 20));
        }
      }

      _isLoading = false;
      notifyListeners();
      final success = response.statusCode == 200 && jsonDecode(response.body)['success'] == true;
      if (success) fetchAllBooks();
      return success;
    } catch (e) {
      debugPrint('Error adding book: $e');
      _isLoading = false;
      _errorMessage = e.toString();
      notifyListeners();
      return false;
    }
  }

  Future<String?> uploadPdfToDrive(File pdfFile) async {
    try {
      final bytes = await pdfFile.readAsBytes();
      final base64File = base64Encode(bytes);
      final fileName = pdfFile.path.split('/').last.split('\\').last;

      var response = await http.post(
        Uri.parse(apiUrl),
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
        if (data['success'] == true && data['pdf_url'] != null) {
          return data['pdf_url'].toString();
        } else if (data['file_id'] != null) {
          return 'https://drive.google.com/file/d/${data['file_id']}/preview';
        }
      }
    } catch (e) {
      debugPrint('Error uploading PDF: $e');
    }
    return null;
  }

  Future<bool> updateBook(AdminBook book) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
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

      _isLoading = false;
      notifyListeners();
      final success = response.statusCode == 200 && jsonDecode(response.body)['success'] == true;
      if (success) fetchAllBooks();
      return success;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<bool> deleteBook(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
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

      _isLoading = false;
      notifyListeners();
      final success = response.statusCode == 200 && jsonDecode(response.body)['success'] == true;
      if (success) fetchAllBooks();
      return success;
    } catch (e) {
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }
}






