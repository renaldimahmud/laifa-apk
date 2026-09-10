class AdminBook {
  final String id;
  final String title;
  final String author;
  final String category;
  final String coverUrl;
  final String pdfUrl;
  final int totalCopies;
  final int availableCopies;
  final String description;

  AdminBook({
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

  factory AdminBook.fromJson(Map<String, dynamic> json) {
    final cover = json['cover_url'] ?? json['cover'] ?? json['gambar'] ?? '';
    final total = int.tryParse((json['total_copies'] ?? json['stock'] ?? json['stok'] ?? 0).toString()) ?? 0;
    final available = int.tryParse((json['available_copies'] ?? json['available'] ?? total).toString()) ?? total;

    return AdminBook(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? json['judul'] ?? '').toString(),
      author: (json['author'] ?? json['penulis'] ?? '').toString(),
      category: (json['category'] ?? json['kategori'] ?? 'Umum').toString(),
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





