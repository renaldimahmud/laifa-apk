import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/borrowing.dart';
import '../models/reading_stat.dart';

class BorrowingService extends ChangeNotifier {
  List<Borrowing> _borrowings = [];
  List<ReadingStat> _leaderboard = [];
  ReadingStat? _myStat;
  bool _isLoading = false;
  String? _errorMessage;

  List<Borrowing> get borrowings => _borrowings;
  List<ReadingStat> get leaderboard => _leaderboard;
  ReadingStat? get myStat => _myStat;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  // ========== PINJAMAN ANGGOTA ==========
  Future<void> fetchBorrowings(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final response = await Supabase.instance.client
          .from('borrowings')
          .select()
          .eq('student_npm', npm.trim())
          .order('borrow_date', ascending: false);

      _borrowings = (response as List)
          .map((item) => Borrowing.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (e) {
      _errorMessage = 'Gagal memuat data peminjaman: $e';
      debugPrint('Error fetchBorrowings Supabase: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== PENGEMBALIAN BUKU ==========
  Future<bool> returnBook(String borrowingId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final today = DateTime.now().toIso8601String().split('T')[0];
      await Supabase.instance.client.from('borrowings').update({
        'status': 'returned',
        'return_date': today,
      }).eq('id', borrowingId);

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error returnBook Supabase: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  // ========== STATISTIK & LEADERBOARD BACA ==========
  Future<void> fetchReadingStats(String npm) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final client = Supabase.instance.client;

      // 1. Ambil Leaderboard Top 50
      final leaderboardRes = await client
          .from('reading_stats')
          .select()
          .order('total_minutes', ascending: false)
          .limit(50);

      _leaderboard = (leaderboardRes as List)
          .map((item) => ReadingStat.fromJson(Map<String, dynamic>.from(item)))
          .toList();

      // 2. Ambil Statistik Pengguna Saat Ini
      final myRes = await client
          .from('reading_stats')
          .select()
          .eq('npm', npm.trim())
          .maybeSingle();

      if (myRes != null) {
        _myStat = ReadingStat.fromJson(Map<String, dynamic>.from(myRes));
      } else {
        _myStat = null;
      }
    } catch (e) {
      _errorMessage = 'Gagal memuat statistik: $e';
      debugPrint('Error fetchReadingStats Supabase: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  // ========== CATAT DURASI BACA PDF ==========
  Future<void> updateReadingDuration(String npm, int minutes) async {
    try {
      final cleanNpm = npm.trim();
      final client = Supabase.instance.client;

      final existing = await client
          .from('reading_stats')
          .select()
          .eq('npm', cleanNpm)
          .maybeSingle();

      final nowIso = DateTime.now().toIso8601String();

      if (existing != null) {
        final currentMin = int.tryParse(existing['total_minutes']?.toString() ?? '0') ?? 0;
        final currentPoints = int.tryParse(existing['reward_points']?.toString() ?? '0') ?? 0;

        await client.from('reading_stats').update({
          'total_minutes': currentMin + minutes,
          'reward_points': currentPoints + (minutes * 2),
          'last_read': nowIso,
          'updated_at': nowIso,
        }).eq('npm', cleanNpm);
      } else {
        final member = await client
            .from('members')
            .select('nama')
            .eq('npm', cleanNpm)
            .maybeSingle();

        final nama = member?['nama']?.toString() ?? 'Mahasiswa';

        await client.from('reading_stats').insert({
          'npm': cleanNpm,
          'nama': nama,
          'total_minutes': minutes,
          'total_visits': 1,
          'reward_points': minutes * 2,
          'last_read': nowIso,
          'updated_at': nowIso,
        });
      }
    } catch (e) {
      debugPrint('Error updating reading duration: $e');
    }
  }

  // ========== CATAT KUNJUNGAN KE PERPUS ==========
  Future<void> updateVisits(String npm) async {
    try {
      final cleanNpm = npm.trim();
      final client = Supabase.instance.client;

      final existing = await client
          .from('reading_stats')
          .select()
          .eq('npm', cleanNpm)
          .maybeSingle();

      final nowIso = DateTime.now().toIso8601String();

      if (existing != null) {
        final currentVisits = int.tryParse(existing['total_visits']?.toString() ?? '0') ?? 0;
        await client.from('reading_stats').update({
          'total_visits': currentVisits + 1,
          'updated_at': nowIso,
        }).eq('npm', cleanNpm);
      } else {
        final member = await client
            .from('members')
            .select('nama')
            .eq('npm', cleanNpm)
            .maybeSingle();

        final nama = member?['nama']?.toString() ?? 'Mahasiswa';

        await client.from('reading_stats').insert({
          'npm': cleanNpm,
          'nama': nama,
          'total_minutes': 0,
          'total_visits': 1,
          'reward_points': 0,
          'updated_at': nowIso,
        });
      }
    } catch (e) {
      debugPrint('Error updating visits: $e');
    }
  }
}
