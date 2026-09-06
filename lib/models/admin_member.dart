class AdminMember {
  final String npm;
  final String nama;
  final String status;
  final int totalBorrowings;
  final int totalMinutes;
  final String rewardLevel;

  AdminMember({
    required this.npm,
    required this.nama,
    required this.status,
    required this.totalBorrowings,
    required this.totalMinutes,
    required this.rewardLevel,
  });

  factory AdminMember.fromJson(Map<String, dynamic> json) {
    return AdminMember(
      npm: json['npm'].toString(),
      nama: json['nama'] ?? '',
      status: json['status'] ?? 'Tidak Aktif',
      totalBorrowings: int.tryParse(json['total_borrowings'].toString()) ?? 0,
      totalMinutes: int.tryParse(json['total_minutes'].toString()) ?? 0,
      rewardLevel: json['reward_level'] ?? 'Newbie',
    );
  }
}




