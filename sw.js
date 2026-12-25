/* i3dNut SALA — Service Worker v10
   Navegación y HTML: red primero para evitar servir interfaces antiguas.
   Offline: fallback a la última copia válida de index.html.
   Recursos estáticos: caché primero. Supabase nunca pasa por la caché.
*/
const CACHE = 'i3dnut-sala-v10';
const ASSETS = [
  './', './index.html', './config.js', './ventas.js',
  './manifest.webmanifest', './icon-192.png', './icon-512.png',
  './apple-touch-icon.png', './logo-sala.png', './privacidad.html'
];
const OPCIONALES = ['./config.js', './ventas.js', './privacidad.html'];

self.addEventListener('install', event => {
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => Promise.all(ASSETS.map(url =>
        cache.add(new Request(url, { cache: 'reload' })).catch(err => {
          if (!OPCIONALES.includes(url)) throw err;
        })
      )))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener('activate', event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys
        .filter(key => key.startsWith('i3dnut-sala-') && key !== CACHE)
        .map(key => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

async function networkFirst(request, fallbackKey) {
  try {
    const response = await fetch(request, { cache: 'no-store' });
    if (response && response.ok) {
      const copy = response.clone();
      caches.open(CACHE).then(cache => cache.put(fallbackKey, copy)).catch(() => {});
    }
    return response;
  } catch (error) {
    const cached = await caches.match(fallbackKey);
    if (cached) return cached;
    throw error;
  }
}

self.addEventListener('fetch', event => {
  const request = event.request;
  const url = new URL(request.url);

  if (url.origin !== self.location.origin || request.method !== 'GET') return;
  if (url.hostname.endsWith('.supabase.co') || url.hostname.endsWith('.supabase.in')) return;

  const editable = ['/config.js', '/ventas.js', '/manifest.webmanifest']
    .find(path => url.pathname.endsWith(path));
  if (editable) {
    event.respondWith(networkFirst(request, '.' + editable));
    return;
  }

  // Las páginas HTML siempre intentan obtener la versión publicada.
  if (request.mode === 'navigate' || url.pathname.endsWith('.html') || url.pathname.endsWith('/')) {
    event.respondWith(networkFirst(request, './index.html').catch(() =>
      caches.match('./index.html').then(cached => cached || Response.error())
    ));
    return;
  }

  // Imágenes, iconos y demás recursos estáticos: caché primero con fallback de red.
  event.respondWith(
    caches.match(request).then(cached => cached || fetch(request).then(response => {
      if (response && response.ok) {
        const copy = response.clone();
        caches.open(CACHE).then(cache => cache.put(request, copy)).catch(() => {});
      }
      return response;
    }).catch(() => Response.error()))
  );
});
