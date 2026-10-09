'use strict';

// ---------------------------------------------------------------------------
// Service worker untuk Perpus STIELM.
//
// Kenapa berkas ini ada: sejak Flutter 3.47, `flutter build web` tidak lagi
// menghasilkan service worker offline. Opsi --pwa-strategy sudah deprecated dan
// tersembunyi, dan yang di-generate hanya stub yang membatalkan registrasi
// dirinya sendiri. Akibatnya PWA ini tidak punya cache sama sekali dan selalu
// mengunduh ulang main.dart.js (~4,5 MB) setiap kali dibuka.
//
// Versi cache menempel di query string sw.js (lihat web/flutter_bootstrap.js):
// flutter_tools menyubstitusi hash acak per build, jadi tiap build baru memicu
// install ulang service worker dan cache lama dibuang di activate.
// ---------------------------------------------------------------------------

const BUILD = new URL(self.location.href).searchParams.get('v') || 'dev';
const CACHE = 'perpus-stielm-' + BUILD;
const CDN_CACHE = 'perpus-stielm-canvaskit';

// Kerangka aplikasi. main.dart.js dan flutter_bootstrap.js TIDAK memakai nama
// ber-hash, jadi seluruh isi cache diikat ke nomor build dan cache lama dibuang
// saat activate. Aset gambar dan font sengaja tidak didaftarkan di sini: jumlahnya
// banyak, lebih baik di-cache saat benar-benar dipakai (aturan 4 di bawah).
const PRECACHE = [
  './',
  'index.html',
  'flutter_bootstrap.js',
  'main.dart.js',
  'manifest.json',
  'version.json',
  'icons/Icon-192.png',
  'icons/logo.png',
];

self.addEventListener('install', (event) => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    // allSettled, bukan addAll: addAll bersifat atomik, jadi satu berkas yang
    // gagal akan menggagalkan seluruh precache dan menyisakan cache kosong.
    await Promise.allSettled(
      PRECACHE.map((url) => cache.add(new Request(url, { cache: 'reload' }))),
    );
    await self.skipWaiting();
  })());
});

self.addEventListener('activate', (event) => {
  event.waitUntil((async () => {
    const names = await caches.keys();
    await Promise.all(
      names
        .filter((name) => name !== CACHE && name !== CDN_CACHE)
        .map((name) => caches.delete(name)),
    );
    await self.clients.claim();
  })());
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  const url = new URL(request.url);

  // 1. CanvasKit diambil dari CDN gstatic (lihat buildConfig di
  //    flutter_bootstrap.js). URL-nya memuat engineRevision sehingga isinya
  //    abadi, jadi aman di-cache tanpa batas waktu. CDN_CACHE sengaja TIDAK
  //    ikut dibuang saat build baru supaya membuka offline tetap bekerja.
  if (url.origin === 'https://www.gstatic.com' && url.pathname.startsWith('/flutter-canvaskit/')) {
    event.respondWith((async () => {
      const cache = await caches.open(CDN_CACHE);
      const cached = await cache.match(request);
      if (cached) return cached;
      const response = await fetch(request);
      if (response && response.ok) await cache.put(request, response.clone());
      return response;
    })());
    return;
  }

  // 2. Asal lain (API Supabase di api.perpusstielm.my.id, YouTube, dan
  //    seterusnya): jangan pernah di-cache.
  if (url.origin !== self.location.origin) return;

  // 3. Dokumen dan berkas penentu versi build: network-first, cache hanya
  //    sebagai cadangan offline. Ini yang mencegah kombinasi "index.html baru
  //    dengan main.dart.js lama" yang membuat aplikasi rusak setelah deploy.
  if (
    request.mode === 'navigate' ||
    url.pathname.endsWith('/index.html') ||
    url.pathname.endsWith('/flutter_bootstrap.js') ||
    url.pathname.endsWith('/version.json') ||
    url.pathname.endsWith('/sw.js')
  ) {
    event.respondWith((async () => {
      try {
        const response = await fetch(request);
        const cache = await caches.open(CACHE);
        await cache.put(request, response.clone());
        return response;
      } catch (_) {
        const cached = await caches.match(request, { ignoreSearch: true });
        return cached || (await caches.match('index.html')) || Response.error();
      }
    })());
    return;
  }

  // 4. Sisa aset satu asal: cache-first. Aman karena nama cache terikat build
  //    dan cache lama dibuang saat activate.
  event.respondWith((async () => {
    const cached = await caches.match(request, { ignoreSearch: true });
    if (cached) return cached;
    const response = await fetch(request);
    if (response && response.ok && response.type === 'basic') {
      const cache = await caches.open(CACHE);
      await cache.put(request, response.clone());
    }
    return response;
  })());
});
