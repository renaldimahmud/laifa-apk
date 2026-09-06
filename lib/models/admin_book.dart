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
    return AdminBook(
      id: json['id'].toString(),
      title: json['title'] ?? '',
      author: json['author'] ?? '',
      category: json['category'] ?? '',
      coverUrl: json['cover_url'] ?? '',
      pdfUrl: json['pdf_url'] ?? '',
      totalCopies: int.tryParse(json['total_copies'].toString()) ?? 0,
      availableCopies: int.tryParse(json['available_copies'].toString()) ?? 0,
      description: json['description'] ?? '',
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




