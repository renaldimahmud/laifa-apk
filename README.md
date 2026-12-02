# LAIFA

Aplikasi Perpustakaan Digital **LAIFA** — Flutter untuk Android (APK), iOS,
web/PWA, Windows, dan Linux.

## Menjalankan & membangun

```bash
flutter pub get
flutter run
flutter build apk --release
```

APK hasil build ada di `build/app/outputs/flutter-apk/app-release.apk`.

## Rilis & notifikasi pembaruan otomatis

Aplikasi memeriksa rilis terbaru di
[GitHub Releases](https://github.com/renaldimahmud/laifa-apk/releases) paling
banyak sekali per 6 jam, lalu menampilkan notifikasi Android + dialog kalau ada
versi yang lebih baru. Mengetuk notifikasi membuka tautan unduhan.

Supaya terdeteksi, **setiap rilis LAIFA harus**:

1. Memakai tag berawalan `laifa-v`, misalnya `laifa-v1.0.2`.
2. Menyertakan aset berakhiran `.apk`.
3. Menaikkan `version` di `pubspec.yaml` (mis. `1.0.2+2`).

Rilis lama `v1.0.0`–`v1.0.14` (Perpus STIELM) sengaja diabaikan oleh pemeriksa
karena tag-nya tidak berawalan `laifa-v`.

Contoh membuat rilis:

```bash
gh release create laifa-v1.0.2 \
  build/app/outputs/flutter-apk/app-release.apk \
  --title "LAIFA v1.0.2" \
  --notes "Catatan perubahan..."
```

Pengguna yang sudah memasang APK LAIFA cukup mengetuk notifikasi untuk
mengunduh versi baru. Karena `applicationId` adalah `id.laifa.app`, pembaruan
dipasang di atas aplikasi yang sama — data dan sesi login tetap tersimpan.

## Kunci rilis

APK rilis ditandatangani dengan `android/app/perpus-release-key.jks` (nama
berkas historis; isinya kunci LAIFA). Simpan berkas itu dan
`android/key.properties` — tanpa keduanya, pembaruan berikutnya tidak bisa
dipasang di atas versi sebelumnya.
