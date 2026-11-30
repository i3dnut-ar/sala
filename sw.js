/* =========================================================
   i3dNut SALA — Service Worker v3
   - La app se guarda en el teléfono: abre sin señal (Modo Avión).
   - Supabase (subidas, links compartidos, audios en la nube): SIEMPRE por la red
     (NetworkOnly). Nunca se guarda en caché ni bloquea el modo offline.
   - config.js: primero la red (para que tomes al instante los datos que pegues),
     y si no hay señal, la copia guardada.
   Para publicar una versión nueva, cambiá el número de CACHE.
   ========================================================= */
const CACHE = 'i3dnut-sala-v3';
const ASSETS = [
  './',
  './index.html',
  './config.js',
  './manifest.webmanifest',
  './icon-192.png',
  './icon-512.png',
  './apple-touch-icon.png',
  './logo-sala.png'
];

// Instalación: descarga TODOS los archivos frescos (sin la caché vieja del navegador)
self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE)
      .then((c) => c.addAll(ASSETS.map((url) => new Request(url, { cache: 'reload' }))))
      .then(() => self.skipWaiting())
  );
});

// Activación: borra las cachés v1/v2 y toma el control de inmediato
self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  const url = new URL(req.url);

  // 1) Supabase u otro dominio externo → NetworkOnly (el SW no intercepta nada)
  if (url.hostname.endsWith('.supabase.co') || url.hostname.endsWith('.supabase.in')) return;
  if (url.origin !== self.location.origin) return;
  if (req.method !== 'GET') return;

  // 2) config.js → red primero, caché si no hay señal
  if (url.pathname.endsWith('/config.js')) {
    event.respondWith(
      fetch(req, { cache: 'no-store' })
        .then((res) => {
          if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put('./config.js', copy)); }
          return res;
        })
        .catch(() => caches.match('./config.js'))
    );
    return;
  }

  // 3) Todo lo demás → caché primero (offline-first). Los links ?ensayo=ID abren el mismo index.html.
  event.respondWith(
    caches.match(req, { ignoreSearch: true }).then((cached) => {
      if (cached) return cached;
      return fetch(req)
        .then((res) => {
          if (res.ok) { const copy = res.clone(); caches.open(CACHE).then((c) => c.put(req, copy)); }
          return res;
        })
        .catch(() => (req.mode === 'navigate' ? caches.match('./index.html') : Response.error()));
    })
  );
});
