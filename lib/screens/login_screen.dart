import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import '../services/auth_service.dart';
import '../widgets/contact_admin_dialog.dart';
import 'home_screen.dart';
import 'register_screen.dart';
import 'admin/admin_login_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _npmController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;

  int _currentImageIndex = 0;
  Timer? _wallpaperTimer;

  final List<String> _wallpapers = const [
    'assets/images/login wallpaper/login.jpg',
    'assets/images/halaman utama/a1.jpg',
    'assets/images/halaman utama/a2.jpg',
    'assets/images/halaman utama/a3.jpg',
    'assets/images/widget_background/mesjid.jpg',
  ];

  @override
  void initState() {
    super.initState();
    initializeDateFormatting('id_ID', null);

    _wallpaperTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
      if (mounted) {
        setState(() {
          _currentImageIndex = (_currentImageIndex + 1) % _wallpapers.length;
        });
      }
    });
  }

  @override
  void dispose() {
    _wallpaperTimer?.cancel();
    _npmController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final authService = Provider.of<AuthService>(context, listen: false);
    final npm = _npmController.text.trim();
    final password = _passwordController.text.trim();

    final result = await authService.loginWithRole(npm, password);
    if (!mounted) return;

    setState(() => _isLoading = false);

    if (result['success'] == true) {
      if (result['isAdmin'] == true) {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (context) => AdminLoginScreen(npm: npm),
          ),
        );
      } else {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const HomeScreen()),
        );
      }
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result['message'] ?? 'Login gagal!'),
          backgroundColor: Colors.red.shade700,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  void _openContactDialog() {
    showDialog(
      context: context,
      builder: (_) => const ContactAdminDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Scaffold(
        body: Stack(
          children: [
            // 1. Wallpaper Animasi Kampus
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 1200),
                child: Image.asset(
                  _wallpapers[_currentImageIndex],
                  key: ValueKey<int>(_currentImageIndex),
                  cacheWidth: 1080,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (context, error, stackTrace) => Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // 2. Dark Overlay
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.35),
                      Colors.black.withValues(alpha: 0.55),
                    ],
                  ),
                ),
              ),
            ),

            // 3. Tombol Bantuan Kanan Atas
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.only(top: 8, right: 14),
                  child: IconButton(
                    icon: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white70, width: 1.8),
                      ),
                      child: const Icon(Icons.question_mark_rounded, color: Colors.white, size: 18),
                    ),
                    tooltip: 'Hubungi Pak Perpus',
                    onPressed: _openContactDialog,
                  ),
                ),
              ),
            ),

            // 4. Kartu Glassmorphism Dark Card
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        constraints: const BoxConstraints(maxWidth: 390),
                        padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B).withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.22),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.4),
                              blurRadius: 30,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Logo dengan Glow Biru & Background Hitam Elegan
                                Center(
                                  child: Container(
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.black,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: const Color(0xFF0284C7).withValues(alpha: 0.3),
                                          blurRadius: 16,
                                          spreadRadius: 2,
                                        ),
                                      ],
                                    ),
                                    child: CircleAvatar(
                                      radius: 52,
                                      backgroundColor: Colors.black,
                                      child: Padding(
                                        padding: const EdgeInsets.all(6),
                                        child: Image.asset(
                                          'assets/images/Ikon APK/latifah36.png',
                                          height: 80,
                                          width: 80,
                                          fit: BoxFit.contain,
                                          filterQuality: FilterQuality.high,
                                        errorBuilder: (_, __, ___) => const Icon(
                                          Icons.school_rounded,
                                          size: 40,
                                          color: Color(0xFF0D47A1),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 18),

                              const Text(
                                'Selamat Datang',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.3,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                'Sistem Informasi Perpustakaan STIELM',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.75),
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                              const SizedBox(height: 20),

                              // Jam Digital & Tanggal (Terisolasi)
                              const LiveDigitalClock(),
                              const SizedBox(height: 20),

                              // Input NPM
                              TextFormField(
                                controller: _npmController,
                                keyboardType: TextInputType.text,
                                style: const TextStyle(fontSize: 13.5, color: Colors.black87, fontWeight: FontWeight.w600),
                                decoration: InputDecoration(
                                  hintText: 'User ID',
                                  hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                                  prefixIcon: Icon(Icons.person_rounded, color: Colors.blueGrey.shade600, size: 20),
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                validator: (value) =>
                                    (value == null || value.trim().isEmpty) ? 'User ID wajib diisi' : null,
                              ),
                              const SizedBox(height: 12),

                              // Input Password
                              TextFormField(
                                controller: _passwordController,
                                obscureText: _obscurePassword,
                                style: const TextStyle(fontSize: 13.5, color: Colors.black87, fontWeight: FontWeight.w600),
                                decoration: InputDecoration(
                                  hintText: 'Password',
                                  hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                                  prefixIcon: Icon(Icons.lock_rounded, color: Colors.blueGrey.shade600, size: 20),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _obscurePassword
                                          ? Icons.visibility_off_outlined
                                          : Icons.visibility_outlined,
                                      color: Colors.grey.shade600,
                                      size: 20,
                                    ),
                                    onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                                  ),
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                validator: (value) =>
                                    (value == null || value.trim().isEmpty) ? 'Password wajib diisi' : null,
                              ),
                              const SizedBox(height: 18),

                              // Tombol Masuk
                              SizedBox(
                                width: double.infinity,
                                height: 48,
                                child: ElevatedButton(
                                  onPressed: _isLoading ? null : _handleLogin,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.white,
                                    foregroundColor: Colors.black87,
                                    elevation: 2,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  child: _isLoading
                                      ? const SizedBox(
                                          height: 22,
                                          width: 22,
                                          child: CircularProgressIndicator(
                                            color: Colors.black87,
                                            strokeWidth: 2.2,
                                          ),
                                        )
                                      : const Text(
                                          'Masuk',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.3,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(height: 14),

                              // Tombol Hubungi Pak Perpus
                              InkWell(
                                onTap: _openContactDialog,
                                borderRadius: BorderRadius.circular(12),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.support_agent_rounded, size: 16, color: const Color(0xFF38BDF8).withValues(alpha: 0.9)),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Bantuan & Hubungi Pak Perpus',
                                        style: TextStyle(
                                          color: const Color(0xFF38BDF8).withValues(alpha: 0.9),
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (context) => const RegisterScreen()),
                          );
                        },
                        child: RichText(
                          text: const TextSpan(
                            text: 'Belum punya akun? ',
                            style: TextStyle(color: Colors.white70, fontSize: 12.5),
                            children: [
                              TextSpan(
                                text: 'Daftar Disini',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 10),
                      Text(
                        '© 2026 UPT Perpustakaan STIELM',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.45),
                          fontSize: 10.5,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ========== WIDGET JAM DIGITAL TERISOLASI ==========
class LiveDigitalClock extends StatefulWidget {
  const LiveDigitalClock({super.key});

  @override
  State<LiveDigitalClock> createState() => _LiveDigitalClockState();
}

class _LiveDigitalClockState extends State<LiveDigitalClock> {
  late Timer _timer;
  DateTime _currentTime = DateTime.now();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() => _currentTime = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('HH : mm : ss').format(_currentTime);
    final dateStr = DateFormat('EEEE, d MMMM yyyy', 'id_ID').format(_currentTime).toUpperCase();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A).withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.12),
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            timeStr,
            style: const TextStyle(
              color: Color(0xFF38BDF8),
              fontSize: 24,
              fontWeight: FontWeight.w900,
              letterSpacing: 2.2,
              fontFamily: 'monospace',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            dateStr,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.6),
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.8,
            ),
          ),
        ],
      ),
    );
  }
}
