class Book {
  final String id;
  final String title;
  final String author;
  final String category;
  final String coverUrl;
  final String pdfUrl;
  final int totalCopies;
  final int availableCopies;
  final String description;

  Book({
    required this.id,
    required this.title,
    required this.author,
    required this.category,
    required this.coverUrl,
    required this.pdfUrl,
    required this.totalCopies,
    required this.availableCopies,
    required this.description,
  });

  factory Book.fromJson(Map<String, dynamic> json) {
    final cover = json['cover_url'] ?? json['cover'] ?? json['gambar'] ?? '';
    final total = int.tryParse((json['total_copies'] ?? json['stock'] ?? json['stok'] ?? 0).toString()) ?? 0;
    final available = int.tryParse((json['available_copies'] ?? json['available'] ?? total).toString()) ?? total;

    return Book(
      id: (json['id'] ?? json['ID'] ?? json['Id'] ?? '').toString(),
      title: (json['title'] ?? json['judul'] ?? json['Judul'] ?? '').toString(),
      author: (json['author'] ?? json['penulis'] ?? json['Penulis'] ?? '').toString(),
      category: (json['category'] ?? json['kategori'] ?? json['Kategori'] ?? 'Umum').toString(),
      coverUrl: cover.toString(),
      pdfUrl: (json['pdf_url'] ?? json['pdf'] ?? '').toString(),
      totalCopies: total,
      availableCopies: available,
      description: (json['description'] ?? json['deskripsi'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'author': author,
      'category': category,
      'cover_url': coverUrl,
      'pdf_url': pdfUrl,
      'total_copies': totalCopies,
      'available_copies': availableCopies,
      'description': description,
    };
  }
}
