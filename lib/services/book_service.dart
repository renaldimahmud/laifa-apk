import '../constants/api_constants.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/book.dart';

class BookService extends ChangeNotifier {
  List<Book> _books = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<Book> get books => _books;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  static const String apiUrl =
      ApiConstants.gasMainUrl;

  // ========== FETCH BUKU ==========
  Future<void> fetchBooks() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      var response = await http.get(Uri.parse(apiUrl));

      // 🔥 FOLLOW REDIRECT MANUAL UNTUK 302/301
      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

              debugPrint('📦 Raw response fetchBooks: ${response.body}');
        if (response.statusCode == 200) {
          final dynamic decoded = jsonDecode(response.body);
          List<dynamic> rawList = [];

          if (decoded is List) {
            rawList = decoded;
          } else if (decoded is Map<String, dynamic>) {
            if (decoded['data'] is List) {
              rawList = decoded['data'];
            } else if (decoded['books'] is List) {
              rawList = decoded['books'];
            }
          }

          _books = rawList.map((json) => Book.fromJson(json as Map<String, dynamic>)).toList();
          debugPrint('✅ Berhasil memuat ${_books.length} buku!');
        _errorMessage = null;
      } else {
        _errorMessage = 'Gagal memuat data: ${response.statusCode}';
        _books = [];
      }
    } catch (e) {
      _errorMessage = 'Error: $e';
      _books = [];
      debugPrint('Error fetching books: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // ========== GET BUKU BY ID ==========
  Book? getBookById(String id) {
    try {
      return _books.firstWhere((book) => book.id == id);
    } catch (e) {
      return null;
    }
  }

  // ========== SEARCH BUKU ==========
  List<Book> searchBooks(String query) {
    if (query.isEmpty) return _books;
    return _books.where((book) =>
      book.title.toLowerCase().contains(query.toLowerCase()) ||
      book.author.toLowerCase().contains(query.toLowerCase()) ||
      book.category.toLowerCase().contains(query.toLowerCase())
    ).toList();
  }
}



