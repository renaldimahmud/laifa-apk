class Member {
  final String npm;
  final String name;
  final int totalBorrowings;

  Member({
    required this.npm,
    required this.name,
    this.totalBorrowings = 0,
  });

  // Getter agar kompatibel dengan UI yang memanggil member.nama
  String get nama => name;

  factory Member.fromJson(dynamic raw) {
    if (raw is List) {
      // Sheet pengunjung: [no, Nama, Npm, Password]
      final nameVal = raw.length > 1 ? raw[1]?.toString().trim() ?? '' : '';
      final npmVal = raw.length > 2 ? raw[2]?.toString().trim() ?? '' : '';
      return Member(
        name: nameVal.isNotEmpty ? nameVal : 'Tanpa Nama',
        npm: npmVal.isNotEmpty ? npmVal : '-',
        totalBorrowings: 0,
      );
    }

    if (raw is Map) {
      final json = Map<String, dynamic>.from(raw);
      final nameVal = (json['Nama'] ?? json['nama'] ?? json['name'] ?? '').toString().trim();
      final npmVal = (json['Npm'] ?? json['npm'] ?? json['NPM'] ?? json['student_npm'] ?? '').toString().trim();
      final total = int.tryParse((json['total_borrowings'] ?? json['totalBorrowings'] ?? 0).toString()) ?? 0;
      return Member(
        name: nameVal.isNotEmpty ? nameVal : 'Tanpa Nama',
        npm: npmVal.isNotEmpty ? npmVal : '-',
        totalBorrowings: total,
      );
    }

    return Member(name: 'Tanpa Nama', npm: '-');
  }

  Map<String, dynamic> toJson() => {
    'npm': npm,
    'name': name,
    'total_borrowings': totalBorrowings,
  };
}
