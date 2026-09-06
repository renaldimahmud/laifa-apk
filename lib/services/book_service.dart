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
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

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

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        _books = data.map((json) => Book.fromJson(json)).toList();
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



