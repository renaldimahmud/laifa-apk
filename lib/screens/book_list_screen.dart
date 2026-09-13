import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/book_service.dart';
import '../models/book.dart';

class BookListScreen extends StatelessWidget {
  const BookListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bookService = Provider.of<BookService>(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Daftar Buku'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: bookService.isLoading
          ? const Center(child: CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: bookService.books.length,
              itemBuilder: (context, index) {
                final book = bookService.books[index];
                return _buildBookTile(context, book);
              },
            ),
    );
  }

  Widget _buildBookTile(BuildContext context, Book book) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        leading: Container(
          width: 50,
          height: 70,
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
            image: book.coverUrl.isNotEmpty
                ? DecorationImage(
                    image: CachedNetworkImageProvider(book.coverUrl),
                    fit: BoxFit.cover,
                  )
                : null,
          ),
          child: book.coverUrl.isEmpty
              ? const Icon(Icons.book, color: Colors.blue)
              : null,
        ),
        title: Text(
          book.title,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(book.author),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  book.availableCopies > 0
                      ? Icons.check_circle
                      : Icons.cancel,
                  size: 14,
                  color: book.availableCopies > 0
                      ? Colors.green
                      : Colors.red,
                ),
                const SizedBox(width: 4),
                Text(
                  book.availableCopies > 0
                      ? 'Tersedia (${book.availableCopies})'
                      : 'Habis',
                  style: TextStyle(
                    fontSize: 12,
                    color: book.availableCopies > 0
                        ? Colors.green
                        : Colors.red,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: const Icon(Icons.arrow_forward_ios, size: 16),
        onTap: () {
          // Navigasi ke detail buku
        },
      ),
    );
  }
}




