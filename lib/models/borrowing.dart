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

  // Hitung sisa hari sebelum jatuh tempo
  int get daysLeft {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final diff = due.difference(today).inDays;
    return diff >= 0 ? diff : 0;
  }

  // Hitung hari keterlambatan jika melewati jatuh tempo
  int get daysOverdue {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final due = DateTime(dueDate.year, dueDate.month, dueDate.day);
    final diff = today.difference(due).inDays;
    return diff > 0 ? diff : 0;
  }

  factory Borrowing.fromJson(dynamic raw) {
    DateTime parseDate(dynamic val) {
      if (val == null || val.toString().trim().isEmpty) return DateTime.now();
      try {
        return DateTime.parse(val.toString());
      } catch (_) {
        return DateTime.now();
      }
    }

    if (raw is List) {
      final idVal = raw.isNotEmpty ? raw[0].toString() : '';
      final npmVal = raw.length > 1 ? raw[1].toString() : '';
      final nameVal = raw.length > 2 ? raw[2].toString() : '';
      final bookVal = raw.length > 3 ? raw[3].toString() : '';
      final bDate = raw.length > 4 ? parseDate(raw[4]) : DateTime.now();
      final dDate = raw.length > 5 ? parseDate(raw[5]) : DateTime.now().add(const Duration(days: 7));
      final statusVal = raw.length > 6 ? raw[6].toString() : 'borrowed';

      return Borrowing(
        id: idVal,
        studentNpm: npmVal,
        studentName: nameVal,
        bookTitle: bookVal,
        borrowDate: bDate,
        dueDate: dDate,
        status: statusVal,
      );
    }

    if (raw is Map) {
      final json = Map<String, dynamic>.from(raw);
      return Borrowing(
        id: (json['id'] ?? json['ID'] ?? '').toString(),
        studentNpm: (json['student_npm'] ?? json['npm'] ?? json['Npm'] ?? '').toString(),
        studentName: (json['student_name'] ?? json['nama'] ?? json['Nama'] ?? '').toString(),
        bookTitle: (json['book_title'] ?? json['judul'] ?? json['Judul'] ?? '').toString(),
        borrowDate: parseDate(json['borrow_date'] ?? json['tgl_pinjam']),
        dueDate: parseDate(json['due_date'] ?? json['tgl_kembali']),
        returnDate: json['return_date'] != null ? parseDate(json['return_date']) : null,
        status: (json['status'] ?? 'borrowed').toString(),
      );
    }

    return Borrowing(
      id: '',
      studentNpm: '',
      bookTitle: '',
      borrowDate: DateTime.now(),
      dueDate: DateTime.now(),
      status: 'borrowed',
    );
  }
}
