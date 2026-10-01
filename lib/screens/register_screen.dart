import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../utils/hash_helper.dart';
import 'login_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final TextEditingController _npmController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  bool _isCheckingNpm = false;
  String? _verifiedNama;
  String? _npmErrorMessage;
  Timer? _debounceTimer;

  @override
  void initState() {
    super.initState();
    _npmController.addListener(_onNpmChanged);
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _npmController.removeListener(_onNpmChanged);
    _npmController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _onNpmChanged() {
    final npm = _npmController.text.trim();
    if (npm.isEmpty) {
      setState(() {
        _verifiedNama = null;
        _npmErrorMessage = null;
        _isCheckingNpm = false;
      });
      return;
    }

    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      if (npm.length >= 3) {
        _checkStudentNpm(npm);
      }
    });
  }

  Future<void> _checkStudentNpm(String npm) async {
    if (!mounted) return;
    setState(() {
      _isCheckingNpm = true;
      _verifiedNama = null;
      _npmErrorMessage = null;
    });

    try {
      final cleanNpm = npm.trim();
      final res = await Supabase.instance.client
          .from('members')
          .select('npm, nama, password, status')
          .eq('npm', cleanNpm)
          .maybeSingle();

      if (!mounted) return;

      if (res == null) {
        setState(() {
          _isCheckingNpm = false;
          _npmErrorMessage = 'User ID tidak ditemukan di database kampus.';
          _verifiedNama = null;
        });
        return;
      }

      final dbPassword = (res['password'] ?? '').toString().trim();
      final rawNama = (res['nama'] ?? '').toString().trim();
      final defaultHashed = HashHelper.hashPassword(cleanNpm);

      // Akun aktif jika kata sandinya sudah diisi dan bukan default User ID (baik plain maupun hash)
      final isDefault = dbPassword.isEmpty || dbPassword == cleanNpm || dbPassword == defaultHashed;

      if (!isDefault) {
        setState(() {
          _isCheckingNpm = false;
          _npmErrorMessage = 'Akun User ID ini sudah aktif. Silakan login.';
          _verifiedNama = null;
        });
      } else {
        setState(() {
          _isCheckingNpm = false;
          _verifiedNama = rawNama.isNotEmpty ? rawNama : 'Sivitas Kampus';
          _npmErrorMessage = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isCheckingNpm = false;
          _npmErrorMessage = 'Gagal memeriksa User ID. Periksa koneksi ke server.';
          _verifiedNama = null;
        });
      }
    }
  }

  Future<void> _handleRegister() async {
    final npm = _npmController.text.trim();
    final pass = _passwordController.text.trim();
    final confirm = _confirmPasswordController.text.trim();

    if (npm.isEmpty || pass.isEmpty || confirm.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Semua kolom wajib diisi')),
      );
      return;
    }

    if (pass.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Kata sandi minimal terdiri dari 6 karakter')),
      );
      return;
    }

    if (pass != confirm) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konfirmasi kata sandi tidak cocok')),
      );
      return;
    }

    if (_verifiedNama == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pastikan User ID terverifikasi resmi sebelum aktivasi')),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final hashedPass = HashHelper.hashPassword(pass);
      await Supabase.instance.client
          .from('members')
          .update({
            'password': hashedPass,
            'status': 'Aktif',
          })
          .eq('npm', npm);

      if (!mounted) return;
      setState(() => _isLoading = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Aktivasi akun berhasil! Silakan masuk dengan kata sandi baru Anda.'),
          backgroundColor: Color(0xFF15803D),
        ),
      );

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const LoginScreen()),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Gagal mengaktifkan akun: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: const Text('Aktivasi & Registrasi Akun', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          backgroundColor: const Color(0xFF0D47A1),
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0F2FE),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFBAE6FD)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: Color(0xFF0369A1), size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Masukkan User ID Anda. Sistem akan memverifikasi status Anda di database kampus secara instan.',
                        style: TextStyle(fontSize: 12.5, color: Color(0xFF0369A1), height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _npmController,
                keyboardType: TextInputType.text,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: 'User ID',
                  hintText: 'Contoh: 2101001 atau NIDN',
                  prefixIcon: const Icon(Icons.badge_outlined, color: Color(0xFF0D47A1)),
                  suffixIcon: _isCheckingNpm
                      ? const Padding(
                          padding: EdgeInsets.all(12),
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF0D47A1)),
                          ),
                        )
                      : null,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              if (_verifiedNama != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF15803D), size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Terverifikasi: $_verifiedNama',
                        style: const TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ),
                  ],
                ),
              ],
              if (_npmErrorMessage != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.cancel_rounded, color: Colors.red.shade700, size: 16),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _npmErrorMessage!,
                        style: TextStyle(color: Colors.red.shade700, fontWeight: FontWeight.w600, fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _passwordController,
                obscureText: _obscurePassword,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: 'Kata Sandi Baru',
                  prefixIcon: const Icon(Icons.lock_outline_rounded, color: Color(0xFF0D47A1)),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: Colors.grey,
                    ),
                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _confirmPasswordController,
                obscureText: _obscureConfirmPassword,
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  labelText: 'Konfirmasi Kata Sandi',
                  prefixIcon: const Icon(Icons.lock_reset_rounded, color: Color(0xFF0D47A1)),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscureConfirmPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      color: Colors.grey,
                    ),
                    onPressed: () => setState(() => _obscureConfirmPassword = !_obscureConfirmPassword),
                  ),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _handleRegister,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D47A1),
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Text(
                          'Aktivasi Akun Sekarang',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (context) => const LoginScreen()),
                    );
                  },
                  child: const Text(
                    'Sudah punya akun? Masuk disini',
                    style: TextStyle(color: Color(0xFF0D47A1), fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
