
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
      npm: json['npm'].toString(),
      nama: json['nama'] ?? 'User',
      totalMinutes: int.tryParse(json['total_minutes'].toString()) ?? 0,
      totalVisits: int.tryParse(json['total_visits'].toString()) ?? 0,
      lastRead: json['last_read'] != null && json['last_read'].toString().isNotEmpty
          ? DateTime.parse(json['last_read'])
          : null,
      rewardPoints: int.tryParse(json['reward_points'].toString()) ?? 0,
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
    if (totalMinutes >= 1000) return 1.0;
    if (totalMinutes >= 500) return (totalMinutes - 500) / 500;
    if (totalMinutes >= 300) return (totalMinutes - 300) / 200;
    if (totalMinutes >= 100) return (totalMinutes - 100) / 200;
    return totalMinutes / 100;
  }

  int get nextGoal {
    if (totalMinutes >= 1000) return 1000;
    if (totalMinutes >= 500) return 1000;
    if (totalMinutes >= 300) return 500;
    if (totalMinutes >= 100) return 300;
    return 100;
  }
}





