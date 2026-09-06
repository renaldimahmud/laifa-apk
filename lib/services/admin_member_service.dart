import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import '../models/admin_member.dart';

class AdminMemberService extends ChangeNotifier {
  static const String apiUrl =
      'https://script.google.com/macros/s/AKfycbwDRhX4zplBW6ENpJpJ4lI7g1ksYW3EOFyF0aMNXmmwl2qUsvFAgbimXG_mKtZyfr6H/exec';

  List<AdminMember> _members = [];
  bool _isLoading = false;

  List<AdminMember> get members => _members;
  bool get isLoading => _isLoading;

  Future<void> fetchAllMembers() async {
    _isLoading = true;
    notifyListeners();

    try {
      var response = await http.post(
        Uri.parse(apiUrl),
        body: jsonEncode({'action': 'get_all_members'}),
      );

      if (response.statusCode == 302 || response.statusCode == 301) {
        final location = response.headers['location'];
        if (location != null) {
          response = await http.get(Uri.parse(location));
        }
      }

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['success'] == true) {
          _members = (data['data'] as List)
              .map((item) => AdminMember.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('Error fetching members: $e');
    }

    _isLoading = false;
    notifyListeners();
  }
}




