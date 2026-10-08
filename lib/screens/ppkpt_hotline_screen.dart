import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/auth_service.dart';

class PpkptHotlineScreen extends StatefulWidget {
  const PpkptHotlineScreen({super.key});

  @override
  State<PpkptHotlineScreen> createState() => _PpkptHotlineScreenState();
}

class _PpkptHotlineScreenState extends State<PpkptHotlineScreen> {
  final _formKey = GlobalKey<FormState>();
  final _kronologiCtrl = TextEditingController();
  final _buktiUrlCtrl = TextEditingController();

  String _selectedCategory = 'Pelecehan Seksual';
  bool _isSubmitting = false;

  final List<String> _kategoriList = [
    'Pelecehan Seksual',
    'Perundungan / Bullying',
    'Kekerasan Fisik',
    'Intoleransi & Diskriminasi',
    'Pungutan Liar / Pemerasan',
    'Lainnya',
  ];

  @override
  void dispose() {
    _kronologiCtrl.dispose();
    _buktiUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitReport(AuthService auth) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);
    try {
      final npm = auth.currentNpm ?? 'Anonim';
      final nama = auth.currentNama ?? 'Civitas Akademika';

      await Supabase.instance.client.from('ppkpt_reports').insert({
        'reporter_npm': npm,
        'reporter_nama': nama,
        'kategori_kasus': _selectedCategory,
        'kronologi': _kronologiCtrl.text.trim(),
        'bukti_url': _buktiUrlCtrl.text.trim().isNotEmpty ? _buktiUrlCtrl.text.trim() : null,
        'status': 'Menunggu Verifikasi',
      });

      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (dialogCtx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.green, size: 28),
              SizedBox(width: 8),
              Text('Laporan Diterima'),
            ],
          ),
          content: const Text(
            'Laporan pengaduan rahasia Anda telah berhasil tersimpan dan diteruskan ke Satgas PPKPT. Data identitas Anda dijaga secara ketat dan aman.',
          ),
          actions: [
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF881337), foregroundColor: Colors.white),
              onPressed: () {
                Navigator.pop(dialogCtx);
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Kembali ke Beranda'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim aduan: $e'), backgroundColor: Colors.red),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthService>(context);

    return Scaffold(
      backgroundColor: const Color(0xFFFDF2F4),
      appBar: AppBar(
        title: const Text('PPKPT Hotline', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
        backgroundColor: const Color(0xFF881337),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFECDD3)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF881337).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.shield_rounded, color: Color(0xFF881337), size: 30),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Kotak Pengaduan Rahasia', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF881337))),
                          const SizedBox(height: 3),
                          Text(
                            'Identitas pelapor (${auth.currentNama ?? '-'}) direkam otomatis oleh sistem untuk verifikasi Satgas dan hanya bisa diakses oleh Admin.',
                            style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              const Text('Kategori Kasus / Kejadian', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF4C0519))),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12)))),
                  items: _kategoriList.map((k) => DropdownMenuItem(value: k, child: Text(k))).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedCategory = val);
                  },
                ),
              ),
              const SizedBox(height: 18),
              const Text('Kronologi Lengkap Kejadian', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF4C0519))),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: TextFormField(
                  controller: _kronologiCtrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText: 'Tuliskan waktu, tempat, pihak yang terlibat, dan urutan peristiwa sedetail mungkin...',
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Kronologi wajib diceritakan' : null,
                ),
              ),
              const SizedBox(height: 18),
              const Text('Tautan / Link Bukti Pendukung (Opsional)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF4C0519))),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: TextFormField(
                  controller: _buktiUrlCtrl,
                  decoration: const InputDecoration(
                    hintText: 'Link Google Drive dokumen / rekaman / foto (opsional)',
                    border: OutlineInputBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF881337),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _isSubmitting ? null : () => _submitReport(auth),
                  icon: _isSubmitting
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  label: Text(_isSubmitting ? 'Mengirim Pengaduan...' : 'Kirim Aduan Rahasia', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
