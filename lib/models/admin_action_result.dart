/// Hasil satu tindakan tulis admin atas data anggota.
///
/// Ada supaya layar TIDAK perlu meminjam `isLoading`/`errorMessage` milik
/// AdminService. Keduanya menggerbangi seluruh daftar anggota: satu kegagalan
/// menghapus akan mengganti seluruh daftar dengan layar galat, dan satu
/// keberhasilan akan memunculkan pemutar layar penuh — padahal yang gagal atau
/// berhasil hanya satu baris.
class HasilAksi {
  final bool berhasil;

  /// Kalimat yang layak ditampilkan ke admin. Kosong bila berhasil dan tidak
  /// ada yang perlu dikatakan.
  final String pesan;

  /// Isi balasan server, bila ada (mis. jumlah impor).
  final Map<String, dynamic>? data;

  const HasilAksi._(this.berhasil, this.pesan, this.data);

  const HasilAksi.sukses([String pesan = '', Map<String, dynamic>? data])
      : this._(true, pesan, data);

  const HasilAksi.gagal(String pesan) : this._(false, pesan, null);

  @override
  String toString() => berhasil ? 'HasilAksi.sukses($pesan)' : 'HasilAksi.gagal($pesan)';
}
