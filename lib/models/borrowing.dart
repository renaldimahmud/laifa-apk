class Borrowing {
  final String id;
  final String studentNpm;
  final String bookTitle;
  final DateTime borrowDate;
  final DateTime dueDate;
  final DateTime? returnDate;
  final String status;

  Borrowing({
    required this.id,
    required this.studentNpm,
    required this.bookTitle,
    required this.borrowDate,
    required this.dueDate,
    this.returnDate,
    required this.status,
  });

  factory Borrowing.fromJson(Map<String, dynamic> json) {
    return Borrowing(
      id: json['id'].toString(),
      studentNpm: json['student_npm'].toString(),
      bookTitle: json['book_title'],
      borrowDate: DateTime.parse(json['borrow_date']),
      dueDate: DateTime.parse(json['due_date']),
      returnDate: json['return_date'] != null && json['return_date'].toString().isNotEmpty
          ? DateTime.parse(json['return_date'])
          : null,
      status: json['status'],
    );
  }

  int get daysLeft {
    if (status == 'returned') return 0;
    return dueDate.difference(DateTime.now()).inDays;
  }

  int get daysOverdue {
    if (status != 'overdue' && status != 'active') return 0;
    if (DateTime.now().isBefore(dueDate)) return 0;
    return DateTime.now().difference(dueDate).inDays;
  }
}




