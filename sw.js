// SPDX-License-Identifier: GPL-2.0-or-later
// The emulator needs a "cross-origin isolated" page (for SharedArrayBuffer / WebAssembly threads).
// Hosts like GitHub Pages can't send the two headers that turn this on, so this service worker
// adds them to every response from this site. Play.bat's local server sends them itself.
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.cache === 'only-if-cached' && req.mode !== 'same-origin') return;
  if (new URL(req.url).origin !== self.location.origin) return;
  event.respondWith((async () => {
    // always check for a newer copy (GitHub Pages otherwise lets browsers reuse files for 10 minutes)
    const res = await (req.mode === 'navigate'
      ? fetch(req.url, { cache: 'no-cache', credentials: 'same-origin' })
      : fetch(new Request(req, { cache: 'no-cache' })));
    if (res.status === 0 || res.type === 'opaque') return res;
    const headers = new Headers(res.headers);
    headers.set('Cross-Origin-Opener-Policy', 'same-origin');
    headers.set('Cross-Origin-Embedder-Policy', 'require-corp');
    headers.set('Cross-Origin-Resource-Policy', 'same-origin');
    return new Response(res.body, { status: res.status, statusText: res.statusText, headers });
  })());
});
