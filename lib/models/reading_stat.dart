class ReadingStat {
  final String npm;
  final String nama;
  final int totalMinutes;
  final int totalVisits;
  final DateTime? lastRead;
  final int rewardPoints;

  ReadingStat({
    required this.npm,
    required this.nama,
    required this.totalMinutes,
    required this.totalVisits,
    this.lastRead,
    required this.rewardPoints,
  });

  factory ReadingStat.fromJson(Map<String, dynamic> json) {
    return ReadingStat(
      npm: (json['npm'] ?? '').toString(),
      nama: (json['nama'] ?? 'User').toString(),
      totalMinutes: int.tryParse(json['total_minutes']?.toString() ?? '0') ?? 0,
      totalVisits: int.tryParse(json['total_visits']?.toString() ?? '0') ?? 0,
      lastRead: json['last_read'] != null && json['last_read'].toString().isNotEmpty
          ? DateTime.tryParse(json['last_read'].toString())
          : null,
      rewardPoints: int.tryParse(json['reward_points']?.toString() ?? '0') ?? 0,
    );
  }

  String get level {
    if (totalMinutes >= 1000) return 'Platinum';
    if (totalMinutes >= 500) return 'Gold';
    if (totalMinutes >= 300) return 'Silver';
    if (totalMinutes >= 100) return 'Bronze';
    return 'Newbie';
  }

  String get badge {
    if (totalMinutes >= 1000) return '👑';
    if (totalMinutes >= 500) return '🥇';
    if (totalMinutes >= 300) return '🥈';
    if (totalMinutes >= 100) return '🥉';
    return '📖';
  }

  double get progress {
    if (totalMinutes <= 0) return 0.0;
    if (totalMinutes >= 1000) return 1.0;
    
    double val;
    if (totalMinutes >= 500) {
      val = (totalMinutes - 500) / 500.0;
    } else if (totalMinutes >= 300) {
      val = (totalMinutes - 300) / 200.0;
    } else if (totalMinutes >= 100) {
      val = (totalMinutes - 100) / 200.0;
    } else {
      val = totalMinutes / 100.0;
    }

    return val.clamp(0.0, 1.0);
  }

  int get nextGoal {
    if (totalMinutes >= 1000) return 1000;
    if (totalMinutes >= 500) return 1000;
    if (totalMinutes >= 300) return 500;
    if (totalMinutes >= 100) return 300;
    return 100;
  }
}
