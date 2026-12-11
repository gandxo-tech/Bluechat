const CACHE = 'bluechat-shell-v11';

// Le socle complet, avec les mêmes versions que index.html : sans cela le
// mode hors ligne sert d'anciens fichiers.
const SHELL = [
  '/',
  '/index.html',
  '/manifest.webmanifest',
  '/css/style.css?v=15',
  '/vendor/qrcode.js?v=3',
  '/js/main.js?v=11',
  '/js/ui/app.js?v=11',
  '/js/ui/onboarding.js?v=11',
  '/js/ui/icons.js?v=11',
  '/js/core/crypto.js?v=11',
  '/js/core/vault.js?v=11',
  '/js/core/store.js?v=11',
  '/js/core/protocol.js?v=11',
  '/js/core/mesh.js?v=11',
  '/js/core/media.js?v=11',
  '/js/core/transport/index.js?v=11',
  '/js/core/transport/loopback.js?v=11',
  '/js/core/transport/ble.js?v=11',
  '/icons/icon-192.png',
  '/icons/icon-512.png',
  '/icons/icon-maskable-192.png',
  '/icons/icon-maskable-512.png',
  '/icon.svg',
  '/icon-maskable.svg',
];

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE)
      .then((cache) => cache.addAll(SHELL))
      .then(() => self.skipWaiting()),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE).map((key) => caches.delete(key))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  // Une page : le réseau d'abord, le socle hors ligne ensuite.
  if (request.mode === 'navigate') {
    event.respondWith(
      (async () => {
        try {
          const response = await fetch(request);
          if (response.ok) {
            const cache = await caches.open(CACHE);
            await cache.put('/index.html', response.clone());
          }
          return response;
        } catch {
          const cache = await caches.open(CACHE);
          return (await cache.match(request)) || (await cache.match('/index.html')) || Response.error();
        }
      })(),
    );
    return;
  }

  // Un fichier versionné (?v=) ne change jamais : le cache passe d'abord.
  if (url.searchParams.has('v')) {
    event.respondWith(
      (async () => {
        const cache = await caches.open(CACHE);
        const cached = await cache.match(request);
        if (cached) return cached;
        const response = await fetch(request);
        if (response.ok) await cache.put(request, response.clone());
        return response;
      })(),
    );
    return;
  }

  event.respondWith(
    (async () => {
      const cache = await caches.open(CACHE);
      try {
        const response = await fetch(request);
        if (response.ok) await cache.put(request, response.clone());
        return response;
      } catch {
        const cached = await cache.match(request);
        if (cached) return cached;
        return Response.error();
      }
    })(),
  );
});

// Notification locale : l'app envoie le texte, le service worker l'affiche
// même quand l'onglet n'est pas au premier plan.
self.addEventListener('message', (event) => {
  const data = event.data;
  if (!data || data.type !== 'notify') return;
  event.waitUntil(
    self.registration.showNotification(data.title || 'Bluechat', {
      body: data.body || 'Nouveau message',
      icon: '/icons/icon-192.png',
      badge: '/icons/icon-192.png',
      tag: 'bluechat-message',
      renotify: true,
      data: { url: '/' },
    }),
  );
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  event.waitUntil(
    (async () => {
      const clientsList = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
      const existing = clientsList.find((client) => client.url.startsWith(self.location.origin));
      if (existing) return existing.focus();
      return self.clients.openWindow('/');
    })(),
  );
});
