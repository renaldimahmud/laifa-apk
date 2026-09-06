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
    return Book(
      id: json['ID'] ?? '',
      title: json['title'] ?? '',
      author: json['author'] ?? '',
      category: json['category'] ?? '',
      coverUrl: json['cover_url'] ?? '',
      pdfUrl: json['pdf_url'] ?? '',
      totalCopies: int.tryParse(json['total_copies']?.toString() ?? '0') ?? 0,
      availableCopies: int.tryParse(json['available_copies']?.toString() ?? '0') ?? 0,
      description: json['description'] ?? '',
    );
  }
}



