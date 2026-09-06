class AdminBorrowing {
  final String id;
  final String npm;
  final String nama;
  final String bookTitle;
  final String borrowDate;
  final String dueDate;
  final String? returnDate;
  final String status;

  AdminBorrowing({
    required this.id,
    required this.npm,
    this.nama = 'Mahasiswa',
    required this.bookTitle,
    required this.borrowDate,
    required this.dueDate,
    this.returnDate,
    required this.status,
  });

  factory AdminBorrowing.fromJson(Map<String, dynamic> json) {
    dynamic getValue(List<String> keys) {
      for (var key in keys) {
        if (json.containsKey(key) && json[key] != null && json[key].toString().isNotEmpty) {
          return json[key];
        }
      }
      return null;
    }

    return AdminBorrowing(
      id: getValue(['id', 'ID', 'Id'])?.toString() ?? '',
      npm: getValue(['npm', 'NPM', 'Npm'])?.toString() ?? '',
      nama: getValue(['nama', 'Nama', 'name'])?.toString() ?? 'Mahasiswa',
      bookTitle: getValue(['book_title', 'bookTitle', 'title', 'judul', 'Judul'])?.toString() ?? 'Buku Tanpa Judul',
      borrowDate: getValue(['borrow_date', 'borrowDate', 'tgl_pinjam'])?.toString() ?? '',
      dueDate: getValue(['due_date', 'dueDate', 'tgl_kembali'])?.toString() ?? '',
      returnDate: getValue(['return_date', 'returnDate', 'tgl_dikembalikan'])?.toString(),
      status: (getValue(['status', 'Status'])?.toString() ?? 'active').toLowerCase(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'npm': npm,
      'nama': nama,
      'book_title': bookTitle,
      'borrow_date': borrowDate,
      'due_date': dueDate,
      'return_date': returnDate,
      'status': status,
    };
  }
}
