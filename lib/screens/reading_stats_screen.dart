import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/borrowing_service.dart';
import '../services/auth_service.dart';
import '../models/reading_stat.dart';

class ReadingStatsScreen extends StatefulWidget {
  const ReadingStatsScreen({super.key});

  @override
  State<ReadingStatsScreen> createState() => _ReadingStatsScreenState();
}

class _ReadingStatsScreenState extends State<ReadingStatsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadStats();
    });
  }

  Future<void> _loadStats() async {
    final npm = Provider.of<AuthService>(context, listen: false).currentNpm;
    if (npm != null) {
      await Provider.of<BorrowingService>(context, listen: false).fetchReadingStats(npm);
    }
  }

  @override
  Widget build(BuildContext context) {
    final borrowingService = Provider.of<BorrowingService>(context);
    final myStat = borrowingService.myStat;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Statistik Membaca'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
      ),
      body: borrowingService.isLoading
          ? const Center(child: CircularProgressIndicator(color: Color(0xFF0D47A1)))
          : RefreshIndicator(
              color: const Color(0xFF0D47A1),
              onRefresh: _loadStats,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (myStat != null) _buildMyStatsCard(myStat),
                    const SizedBox(height: 24),
                    const Text(
                      '🏆 Peringkat Pembaca (Top 10)',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 12),
                    _buildLeaderboard(borrowingService.leaderboard),
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildMyStatsCard(ReadingStat stat) {
    return Card(
      elevation: 8,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      color: const Color(0xFF0D47A1),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 35,
                  backgroundColor: Colors.white,
                  child: Text(stat.badge, style: const TextStyle(fontSize: 40)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stat.nama,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Level: ${stat.level}',
                        style: const TextStyle(color: Colors.white70, fontSize: 14),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildStatItem('Menit Baca', stat.totalMinutes.toString(), Icons.timer),
                _buildStatItem('Kunjungan', stat.totalVisits.toString(), Icons.location_on),
                _buildStatItem('Poin', stat.rewardPoints.toString(), Icons.stars),
              ],
            ),
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Progress ke ${stat.nextGoal} Menit', style: const TextStyle(color: Colors.white70, fontSize: 12)),
                    Text('${(stat.progress * 100).toInt()}%', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: stat.progress,
                  backgroundColor: Colors.white24,
                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.amber),
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(5),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: Colors.amber, size: 24),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
      ],
    );
  }

  Widget _buildLeaderboard(List<ReadingStat> leaderboard) {
    if (leaderboard.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        alignment: Alignment.center,
        child: const Text(
          'Belum ada data peringkat.',
          style: TextStyle(color: Colors.grey, fontSize: 13),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: leaderboard.length,
      itemBuilder: (context, index) {
        final stat = leaderboard[index];
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: index == 0
                ? Colors.amber
                : index == 1
                    ? Colors.grey.shade300
                    : index == 2
                        ? Colors.orange.shade300
                        : Colors.blue.shade50,
            child: Text(
              '${index + 1}',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: index < 3 ? Colors.black : Colors.blue,
              ),
            ),
          ),
          title: Text(stat.nama, style: const TextStyle(fontWeight: FontWeight.bold)),
          subtitle: Text('${stat.totalMinutes} menit • ${stat.totalVisits} kunjungan'),
          trailing: Text(stat.badge, style: const TextStyle(fontSize: 20)),
        );
      },
    );
  }
}
