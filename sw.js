/* Service worker: l'app funziona offline dopo la prima apertura. Aumenta VERSION a ogni aggiornamento. */
const VERSION = '730scan-2026-12-26-4';
const CORE = ['./', 'index.html', 'manifest.webmanifest', 'paddle.js', 'jspdf.umd.min.js', 'ort.wasm.min.js', 'ort-wasm-simd-threaded.mjs', 'ort-wasm-simd-threaded.wasm', 'det.onnx', 'rec.onnx', 'chars.json', 'rec_hand.onnx', 'chars_hand.json', 'icon-192.png', 'icon-512.png', 'apple-touch-icon.png'];
/* cache:'reload' = si scarica sempre dal server, mai dalla copia temporanea del browser (GitHub la tiene fino a 10 minuti) */
self.addEventListener('install', e => { e.waitUntil(caches.open(VERSION).then(c => Promise.all(CORE.map(u => fetch(new Request(u, { cache: 'reload' })).then(r => { if (!r.ok) throw new Error(u); return c.put(u, r); }).catch(err => { if (u !== './') throw err; })))).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== VERSION).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  if (u.origin === location.origin) {
    const isPage = e.request.mode === 'navigate' || /\/(index\.html)?$/.test(u.pathname);
    if (isPage) {
      /* la pagina dell'app: prima la versione più recente dal server, solo se non c'è rete quella salvata */
      e.respondWith(fetch(e.request, { cache: 'no-cache' }).then(r => { if (r.ok) { const cp = r.clone(); caches.open(VERSION).then(c => c.put('index.html', cp)).catch(() => {}); } return r; }).catch(() => caches.match('index.html').then(r => r || caches.match(e.request, { ignoreSearch: true }))));
      return;
    }
    e.respondWith(caches.match(e.request, { ignoreSearch: true }).then(r => r || fetch(e.request)));
    return;
  }
  e.respondWith(fetch(e.request).then(r => { const cp = r.clone(); caches.open(VERSION).then(c => c.put(e.request, cp)).catch(() => {}); return r; }).catch(() => caches.match(e.request)));
});
