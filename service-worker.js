// PokéPOS 2.0 · service worker de instalação e abertura offline.
// Rede primeiro. O keepalive e as chamadas de dados ao Supabase não são armazenados no cache.
const CACHE = 'pokepos-v2.0.3';
const ROOT = self.registration.scope;
const SHELL = ['./','manifest.webmanifest','config.js','favicon.ico','icon-192.png','icon-512.png','apple-touch-icon.png','favicon-16.png','favicon-32.png','favicon-48.png','logo.png','og-image.jpg'];
self.addEventListener('install', event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(SHELL)));
  self.skipWaiting();
});
self.addEventListener('activate', event => {
  event.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(key => key !== CACHE).map(key => caches.delete(key)))).then(() => self.clients.claim()));
});
self.addEventListener('fetch', event => {
  const request = event.request, url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== self.location.origin) return;
  event.respondWith(fetch(request).then(response => {
    if (response.ok) {
      const copy = response.clone();
      caches.open(CACHE).then(cache => cache.put(request.mode === 'navigate' ? ROOT : request, copy));
    }
    return response;
  }).catch(() => caches.match(request.mode === 'navigate' ? ROOT : request).then(hit => hit || caches.match(ROOT))));
});
