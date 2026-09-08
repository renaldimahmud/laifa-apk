class Borrowing {
  final String id;
  final String studentNpm;
  final String studentName;
  final String bookTitle;
  final DateTime borrowDate;
  final DateTime dueDate;
  final DateTime? returnDate;
  final String status;

  Borrowing({
    required this.id,
    required this.studentNpm,
    this.studentName = '',
    required this.bookTitle,
    required this.borrowDate,
    required this.dueDate,
    this.returnDate,
    required this.status,
  });

  factory Borrowing.fromJson(Map<String, dynamic> json) {
    // Ambil NPM baik dari student_npm maupun npm
    final rawNpm = json['student_npm'] ?? json['npm'] ?? '';
    final rawName = json['nama'] ?? json['student_name'] ?? '';

    DateTime parseDateSafe(dynamic val) {
      if (val == null || val.toString().trim().isEmpty) return DateTime.now();
      try {
        return DateTime.parse(val.toString());
      } catch (_) {
        return DateTime.now();
      }
    }

    DateTime? parseReturnDateSafe(dynamic val) {
      if (val == null || val.toString().trim().isEmpty) return null;
      try {
        return DateTime.parse(val.toString());
      } catch (_) {
        return null;
      }
    }

    return Borrowing(
      id: json['id']?.toString() ?? '',
      studentNpm: rawNpm.toString().trim(),
      studentName: rawName.toString().trim(),
      bookTitle: (json['book_title'] ?? json['title'] ?? 'Buku Perpustakaan').toString(),
      borrowDate: parseDateSafe(json['borrow_date']),
      dueDate: parseDateSafe(json['due_date']),
      returnDate: parseReturnDateSafe(json['return_date']),
      status: (json['status'] ?? 'active').toString().toLowerCase(),
    );
  }

  int get daysLeft {
    if (status == 'returned') return 0;
    return dueDate.difference(DateTime.now()).inDays;
  }

  int get daysOverdue {
    if (status != 'overdue' && status != 'active') return 0;
    final diff = DateTime.now().difference(dueDate).inDays;
    return diff > 0 ? diff : 0;
  }
}
