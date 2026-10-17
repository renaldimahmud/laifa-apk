class Member {
  final String npm;
  final String name;
  final int totalBorrowings;

  /// Kolom `members.alumni`. true = alumni STIELM, boleh menulis di Forum
  /// Alumni. Diisi admin dari halaman Admin > Anggota.
  final bool alumni;

  /// Kolom `members.angkatan` / `members.tahun_lulus` — teks bebas, boleh kosong.
  final String? angkatan;
  final String? tahunLulus;

  /// Kolom `members.prodi` — menentukan tab semester di daftar kontak obrolan.
  final String? prodi;

  /// Kolom `members.status` — 'Aktif' / 'Nonaktif'. Login menolak yang nonaktif.
  final String? status;

  /// Kolom `members.role` — DIBACA saja. Dipakai untuk mematikan tombol Hapus
  /// pada akun administrator sebelum server yang menolaknya; tidak ada satu pun
  /// layar yang mengubahnya.
  final String? role;

  Member({
    required this.npm,
    required this.name,
    this.totalBorrowings = 0,
    this.alumni = false,
    this.angkatan,
    this.tahunLulus,
    this.prodi,
    this.status,
    this.role,
  });

  // Getter agar kompatibel dengan UI yang memanggil member.nama
  String get nama => name;

  /// true bila akun ini ditangguhkan. Nilai apa pun selain 'aktif' yang tidak
  /// mengandung 'nonaktif'/'tidak aktif' dianggap aktif — sama dengan yang
  /// dilakukan layar penangguhan dan `auth_service.dart` saat login.
  bool get nonaktif {
    final teks = (status ?? '').trim().toLowerCase();
    return teks == 'nonaktif' || teks == 'tidak aktif';
  }

  /// true bila akun ini administrator. Server tetap menolak penghapusan akun
  /// admin; ini hanya supaya tombolnya tidak ditawarkan sejak awal.
  bool get administrator =>
      (role ?? '').trim().toLowerCase().contains('admin');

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
        alumni: json['alumni'] == true,
        angkatan: _clean(json['angkatan']),
        tahunLulus: _clean(json['tahun_lulus'] ?? json['tahunLulus']),
        prodi: _clean(json['prodi'] ?? json['Prodi']),
        status: _clean(json['status'] ?? json['Status']),
        role: _clean(json['role'] ?? json['Role']),
      );
    }

    return Member(name: 'Tanpa Nama', npm: '-');
  }

  /// Mengubah nilai apa pun dari server menjadi teks bersih, atau null bila
  /// kosong — supaya UI cukup memeriksa null, bukan string kosong.
  static String? _clean(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Map<String, dynamic> toJson() => {
    'npm': npm,
    'name': name,
    'total_borrowings': totalBorrowings,
    'alumni': alumni,
    'angkatan': angkatan,
    'tahun_lulus': tahunLulus,
  };
}
