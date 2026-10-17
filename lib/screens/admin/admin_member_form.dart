import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/member.dart';
import '../../services/admin_service.dart';
import '../../utils/chat_semester.dart' show angkatanDariNim, prodiDariNim;
import '../../utils/prodi_rules.dart';
import '../../widgets/admin_password_prompt.dart';

/// Menambah satu anggota baru, atau memperbaiki data anggota yang sudah ada.
///
/// Satu layar untuk dua pekerjaan, mengikuti pola `admin_add_book.dart`: yang
/// membedakan hanya ada-tidaknya [member] dan mana kolom yang boleh diubah.
///
/// Yang TIDAK bisa diubah dari sini — dan itu keputusan, bukan kelalaian:
///   * **role** — database mematok 'Mahasiswa' untuk anggota baru, dan tidak
///     menyediakan kolomnya di sini, supaya penjagaan "hanya Dosen/Alumni yang
///     boleh menulis di Forum Alumni" tidak bisa dilewati dari layar ini.
///   * **sandi** — anggota baru selalu dibuat dengan hash User ID-nya (belum
///     diaktifkan), lalu memakai layar Daftar seperti anggota lain. Sandi ada
///     di tombol Reset Password pada kartu anggotanya.
///   * **alumni/angkatan/tahun lulus** saat mengubah — kolom itu punya satu
///     penulis di bagian "Status Alumni" lembar detail anggota; menggandakannya
///     di sini berarti dua aturan yang bisa saling bertabrakan.
class AdminMemberFormScreen extends StatefulWidget {
  const AdminMemberFormScreen({super.key, this.member});

  /// null = tambah anggota baru.
  final Member? member;

  @override
  State<AdminMemberFormScreen> createState() => _AdminMemberFormScreenState();
}

class _AdminMemberFormScreenState extends State<AdminMemberFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _npmCtrl;
  late final TextEditingController _namaCtrl;
  late final TextEditingController _angkatanCtrl;
  late final TextEditingController _tahunLulusCtrl;

  late String _prodi;
  late String _status;
  late bool _alumni;

  /// true begitu admin memilih program studi sendiri. Setelah itu, isian
  /// otomatis dari User ID berhenti — pilihan manusia tidak boleh ditimpa.
  bool _prodiDisentuh = false;

  bool _menyimpan = false;

  bool get _modeUbah => widget.member != null;

  @override
  void initState() {
    super.initState();
    final m = widget.member;
    _npmCtrl = TextEditingController(text: m?.npm ?? '');
    _namaCtrl = TextEditingController(text: m?.nama ?? '');
    _angkatanCtrl = TextEditingController(text: m?.angkatan ?? '');
    _tahunLulusCtrl = TextEditingController(text: m?.tahunLulus ?? '');
    _alumni = m?.alumni ?? false;
    _prodi = prodiTersimpan(m?.prodi ?? '');
    _status = (m?.nonaktif ?? false) ? 'Nonaktif' : 'Aktif';

    if (!_modeUbah) _npmCtrl.addListener(_sarankanDariNim);
  }

  @override
  void dispose() {
    if (!_modeUbah) _npmCtrl.removeListener(_sarankanDariNim);
    _npmCtrl.dispose();
    _namaCtrl.dispose();
    _angkatanCtrl.dispose();
    _tahunLulusCtrl.dispose();
    super.dispose();
  }

  /// Mengisi program studi dan angkatan dari bentuk User ID — hanya bila
  /// kolomnya masih kosong.
  ///
  /// NIM mahasiswa berbentuk <2 digit angkatan><2 digit kode prodi><3 digit
  /// nomor>, dan aturan itu sudah dipakai di seluruh aplikasi
  /// (`lib/utils/chat_semester.dart`). Mengetiknya ulang di sini hanya
  /// menambah kesempatan salah ketik.
  void _sarankanDariNim() {
    final npm = _npmCtrl.text.trim();
    if (npm.length != 7) return;

    final prodi = prodiDariNim(npm);
    final angkatan = angkatanDariNim(npm);
    if (prodi == null && angkatan == null) return;

    setState(() {
      if (_angkatanCtrl.text.trim().isEmpty && angkatan != null) {
        _angkatanCtrl.text = angkatan.toString();
      }
      if (!_prodiDisentuh && prodi != null) _prodi = prodi;
    });
  }

  Future<void> _simpan() async {
    if (!_formKey.currentState!.validate()) return;

    if (!await pastikanSandiAdmin(context)) return;
    if (!mounted) return;

    setState(() => _menyimpan = true);
    final adminService = Provider.of<AdminService>(context, listen: false);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final hasil = _modeUbah
        ? await adminService.updateMember(
            npm: widget.member!.npm,
            nama: _namaCtrl.text,
            prodi: _prodi,
            status: _status,
          )
        : await adminService.createMember(
            npm: _npmCtrl.text,
            nama: _namaCtrl.text,
            prodi: _prodi,
            status: _status,
            angkatan: _angkatanCtrl.text,
            tahunLulus: _tahunLulusCtrl.text,
            alumni: _alumni,
          );

    if (!mounted) return;
    setState(() => _menyimpan = false);

    messenger.showSnackBar(
      SnackBar(
        content: Text(
          hasil.berhasil
              ? (_modeUbah
                  ? '✅ Data ${_namaCtrl.text.trim()} diperbarui.'
                  // Aktivasi disebut karena anggotanya memang belum bisa masuk
                  // sebelum melewati layar Daftar — kalau tidak, admin akan
                  // mengira akunnya sudah siap.
                  : '✅ ${_namaCtrl.text.trim()} ditambahkan. Anggotanya masih '
                      'harus aktivasi akun lewat layar Daftar sebelum bisa masuk.')
              : '❌ ${hasil.pesan}',
        ),
        backgroundColor: hasil.berhasil ? Colors.green : Colors.red,
        duration: Duration(seconds: hasil.berhasil ? 4 : 6),
      ),
    );

    if (hasil.berhasil) navigator.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.member;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: Text(_modeUbah ? 'Ubah Data Anggota' : 'Tambah Anggota'),
        backgroundColor: const Color(0xFF0D47A1),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _bagian(
                judul: 'Data Anggota',
                children: [
                  TextFormField(
                    controller: _npmCtrl,
                    enabled: !_modeUbah,
                    keyboardType: TextInputType.text,
                    decoration: InputDecoration(
                      labelText: 'User ID *',
                      hintText: 'mis. 2501040 atau NIDN',
                      prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                      helperText: _modeUbah
                          ? 'User ID tidak bisa diubah — ia kunci barisnya. '
                              'Untuk memindahkan, hapus lalu tambahkan lagi.'
                          : 'Sama dengan yang dipakai mahasiswa untuk aktivasi akun.',
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                    validator: (nilai) {
                      final teks = (nilai ?? '').trim();
                      if (teks.isEmpty) return 'User ID tidak boleh kosong';
                      if (teks.contains(' ')) return 'User ID tidak boleh berspasi';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _namaCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Nama Lengkap *',
                      prefixIcon: Icon(Icons.person_outline, size: 20),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    validator: (nilai) => (nilai ?? '').trim().isEmpty
                        ? 'Nama tidak boleh kosong'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _prodi,
                    // `key` ini bukan hiasan. `DropdownButtonFormField`
                    // menyimpan pilihannya di keadaan internal dan TIDAK ikut
                    // berubah saat `initialValue` diganti — jadi tanpa kunci
                    // ini, program studi yang terisi sendiri dari User ID akan
                    // tersimpan berbeda dari yang terbaca admin di layar.
                    // Kunci yang berubah memaksa kolomnya dibangun ulang.
                    key: ValueKey('prodi-$_prodi'),
                    decoration: const InputDecoration(
                      labelText: 'Program Studi',
                      prefixIcon: Icon(Icons.school_outlined, size: 20),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: kPilihanProdi
                        .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                        .toList(),
                    onChanged: _menyimpan
                        ? null
                        : (nilai) => setState(() {
                              _prodi = nilai ?? kProdiUmum;
                              _prodiDisentuh = true;
                            }),
                  ),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Status Akun',
                      prefixIcon: Icon(Icons.verified_user_outlined, size: 20),
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Aktif', child: Text('Aktif')),
                      DropdownMenuItem(value: 'Nonaktif', child: Text('Nonaktif')),
                    ],
                    onChanged: _menyimpan
                        ? null
                        : (nilai) => setState(() => _status = nilai ?? 'Aktif'),
                  ),
                ],
              ),
              if (!_modeUbah) ...[
                const SizedBox(height: 16),
                _bagian(
                  judul: 'Angkatan & Kelulusan ( opsional )',
                  children: [
                    // Angkatan SELALU tampil, bukan hanya saat sakelar alumni
                    // menyala. Ia terisi sendiri dari bentuk NIM saat User ID
                    // diketik, dan nilai yang tersimpan tanpa pernah terlihat
                    // admin adalah persis keadaan yang ingin dihindari di
                    // proyek ini.
                    TextFormField(
                      controller: _angkatanCtrl,
                      enabled: !_menyimpan,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Angkatan (tahun masuk)',
                        hintText: 'mis. 2015 — terisi sendiri dari User ID',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 8),
                    // `Material` di sini bukan hiasan: kartu bagian ini punya
                    // latar putih (DecoratedBox), dan tanpa Material di
                    // antaranya Flutter memperingatkan bahwa latar serta efek
                    // ketuk ListTile tidak akan terlihat — dalam mode debug ia
                    // bahkan melempar assertion. Widget test
                    // test/admin_member_form_test.dart yang menangkapnya.
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _alumni,
                        activeThumbColor: const Color(0xFF0EA5E9),
                        title: const Text(
                          'Alumni STIELM',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: const Text(
                          'Membuka hak menulis di Forum Alumni.',
                          style: TextStyle(fontSize: 11.5),
                        ),
                        onChanged: _menyimpan
                            ? null
                            : (nilai) => setState(() => _alumni = nilai),
                      ),
                    ),
                    if (_alumni) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _tahunLulusCtrl,
                        enabled: !_menyimpan,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Tahun lulus',
                          hintText: 'mis. 2019',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              const SizedBox(height: 20),
              // Anggota baru selalu berperan Mahasiswa; itu disebut apa adanya
              // supaya dosen/staf yang ditambahkan lewat layar ini tidak
              // dianggap sudah beres padahal belum.
              if (!_modeUbah)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFDBEAFE)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 16, color: Color(0xFF0D47A1)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Anggota baru dibuat sebagai Mahasiswa. Untuk dosen atau '
                          'staf, peran (role) diubah di database setelah ditambahkan.',
                          style: TextStyle(fontSize: 11.5, height: 1.4),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _menyimpan ? null : _simpan,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0D47A1),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _menyimpan
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : Text(
                        _modeUbah ? 'SIMPAN PERUBAHAN' : 'TAMBAH ANGGOTA',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
              ),
              if (_modeUbah && m != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Dibuat sebagai anggota dengan User ID ${m.npm}.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                ),
              ],
              const SizedBox(height: 32),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bagian({required String judul, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withAlpha(20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            judul,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: Color(0xFF0D47A1),
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }
}
