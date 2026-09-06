class AdminStats {
  final int totalMembers;
  final int activeBorrowings;
  final int overdueBorrowings;
  final int todayVisits;
  final Map<String, int> visitsLast7Days;
  final Map<String, int> categoryBorrowings;

  AdminStats({
    required this.totalMembers,
    required this.activeBorrowings,
    required this.overdueBorrowings,
    required this.todayVisits,
    required this.visitsLast7Days,
    required this.categoryBorrowings,
  });

  factory AdminStats.fromJson(Map<String, dynamic> json) {
    return AdminStats(
      totalMembers: int.tryParse(json['total_members'].toString()) ?? 0,
      activeBorrowings: int.tryParse(json['active_borrowings'].toString()) ?? 0,
      overdueBorrowings: int.tryParse(json['overdue_borrowings'].toString()) ?? 0,
      todayVisits: int.tryParse(json['today_visits'].toString()) ?? 0,
      visitsLast7Days: Map<String, int>.from(json['visits_7_days'] ?? {}),
      categoryBorrowings: Map<String, int>.from(json['category_borrowings'] ?? {}),
    );
  }
}




