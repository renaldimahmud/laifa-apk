import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../constants/api_constants.dart';
import '../models/book.dart';

class BookService extends ChangeNotifier {
  List<Book> _books = [];
  bool _isLoading = false;
  String? _errorMessage;

  List<Book> get books => _books;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  static const String apiUrl = ApiConstants.gasMainUrl;

  // ========== FETCH BUKU ==========
  Future<void> fetchBooks({bool forceRefresh = false}) async {
    // 1. Jika data buku sudah tersimpan di memori dan bukan paksa refresh, langsung gunakan cache
    if (_books.isNotEmpty && !forceRefresh) {
      return;
    }

    // Hanya tampilkan status loading jika memori masih kosong atau sedang ditarik manual
    if (_books.isEmpty || forceRefresh) {
      _isLoading = true;
      _errorMessage = null;
      notifyListeners();
    }

    final client = http.Client();
    try {
      var response = await client.post(
        Uri.parse(apiUrl),
        headers: {
          // Google Apps Script menjawab preflight CORS (OPTIONS) dengan 200
          // TANPA header Access-Control-Allow-Origin. Karena itu
          // 'application/json' membuat peramban memblokir request di PWA,
          // sehingga daftar buku tidak pernah termuat. 'text/plain' termasuk
          // tipe yang diizinkan CORS, jadi peramban mengirim request langsung
          // tanpa preflight. Isi body tetap JSON dan dibaca server lewat
          // e.postData.contents seperti biasa. APK tidak mengenal CORS, jadi
          // header lamanya dipertahankan apa adanya.
          'Content-Type': kIsWeb ? 'text/plain;charset=utf-8' : 'application/json',
        },
        body: jsonEncode({'action': 'get_all_books'}),
      ).timeout(const Duration(seconds: 20));

      // Ikuti redirect 302/301 dari Google Apps Script
      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null && location.isNotEmpty) {
          response = await client.get(Uri.parse(location)).timeout(const Duration(seconds: 20));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        List<dynamic> rawList = [];

        if (data is Map<String, dynamic> && data['data'] != null && data['data'] is List) {
          rawList = data['data'];
        } else if (data is List) {
          rawList = data;
        } else if (data is Map && data['books'] is List) {
          rawList = data['books'];
        }

        _books = rawList
            .map((item) => Book.fromJson(Map<String, dynamic>.from(item as Map)))
            .where((b) => b.title.trim().isNotEmpty)
            .toList();

        debugPrint('✅ [BookService] Berhasil memuat ${_books.length} buku!');
        _errorMessage = null;
      } else {
        _errorMessage = 'Gagal memuat data: ${response.statusCode}';
      }
    } catch (e) {
      debugPrint('❌ [BookService] Error fetching books: $e');
      if (_books.isEmpty) {
        _errorMessage = 'Koneksi bermasalah: $e';
      }
    } finally {
      client.close();
      _isLoading = false;
      notifyListeners();
    }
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
