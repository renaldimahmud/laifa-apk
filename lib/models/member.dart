class Member {
  final int? no;
  final String npm;
  final String nama;
  final String password;
  final int totalBorrowings;

  Member({
    this.no,
    required this.npm,
    required this.nama,
    required this.password,
    this.totalBorrowings = 0,
  });

  factory Member.fromJson(Map<String, dynamic> json) {
    dynamic getValue(List<String> keys) {
      for (var key in keys) {
        if (json.containsKey(key) && json[key] != null) return json[key];
      }
      return null;
    }

    final rawNama = getValue(['nama', 'Nama', 'name', 'Name'])?.toString().trim();
    final rawNpm = getValue(['npm', 'Npm', 'NPM'])?.toString().trim();

    return Member(
      no: int.tryParse(getValue(['no', 'No'])?.toString() ?? '0'),
      npm: (rawNpm != null && rawNpm.isNotEmpty) ? rawNpm : 'N/A',
      nama: (rawNama != null && rawNama.isNotEmpty) ? rawNama : 'Tanpa Nama',
      password: getValue(['password', 'Password'])?.toString() ?? '',
      totalBorrowings: int.tryParse(getValue(['total_borrowings', 'Total Borrowings', 'borrowings', 'total_borrow'])?.toString() ?? '0') ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'no': no,
      'npm': npm,
      'nama': nama,
      'password': password,
      'total_borrowings': totalBorrowings,
    };
  }
}




