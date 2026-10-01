import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/admin_member.dart';

class AdminMemberService extends ChangeNotifier {
  List<AdminMember> _members = [];
  bool _isLoading = false;

  List<AdminMember> get members => _members;
  bool get isLoading => _isLoading;

  Future<void> fetchAllMembers() async {
    _isLoading = true;
    notifyListeners();

    try {
      final response = await Supabase.instance.client
          .from('members')
          .select('npm, nama, status, role')
          .order('nama', ascending: true);

      _members = (response as List).map((item) {
        return AdminMember(
          npm: item['npm']?.toString() ?? '',
          nama: item['nama']?.toString() ?? '',
          status: item['status']?.toString() ?? 'Aktif',
          totalBorrowings: 0,
          totalMinutes: 0,
          rewardLevel: item['role']?.toString() ?? 'Civitas',
        );
      }).toList();
    } catch (e) {
      debugPrint('Error fetching members from Supabase: $e');
    }

    _isLoading = false;
    notifyListeners();
  }
}
