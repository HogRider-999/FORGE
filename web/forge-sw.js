// Only cache static application files, never food lookups, photos or backups.
const cacheName = 'forge-app-0.6.0-BUILD_ID'
const root = new URL('./', self.location.href)
const shell = ['./', 'index.html', 'main.dart.js', 'flutter_bootstrap.js',
  'vision.js', 'manifest.json', 'sqlite3.wasm']

// Some WebKit implementations reject large CacheStorage entries. This fallback
// is a separate database from the user's SQLite and safety backup stores.
function fallback(url, value) {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open('forge_static_files', 1)
    req.onupgradeneeded = () => req.result.createObjectStore('files')
    req.onerror = () => reject(req.error)
    req.onsuccess = () => {
      const db = req.result
      const tx = db.transaction('files', value ? 'readwrite' : 'readonly')
      const store = tx.objectStore('files')
      const op = value ? store.put(value, url) : store.get(url)
      tx.oncomplete = () => { db.close(); resolve(op.result) }
      tx.onabort = () => { db.close(); reject(tx.error) }
    }
  })
}

async function remember(url, response) {
  if (!response.ok || response.status !== 200) return
  try {
    const cache = await caches.open(cacheName)
    await cache.put(url, response.clone())
  } catch {
    try {
      await fallback(url, {version: cacheName, bytes: await response.clone().arrayBuffer(),
        type: response.headers.get('content-type')})
    } catch { /* Storage unavailable. Online access must still work. */ }
  }
}

async function cached(url) {
  try {
    const hit = await (await caches.open(cacheName)).match(url)
    if (hit) return hit
  } catch {}
  try {
    const file = await fallback(url)
    if (file?.version === cacheName) {
      return new Response(file.bytes, {headers: {'Content-Type':file.type}})
    }
  } catch {}
}

self.addEventListener('install', event => event.waitUntil((async () => {
  for (const path of shell) {
    const url = new URL(path, root).href
    await remember(url, await fetch(url, {cache:'reload'}))
  }
  await self.skipWaiting()
})()))
self.addEventListener('activate', event => event.waitUntil((async () => {
  await self.clients.claim()
  try {
    const old = (await caches.keys()).filter(k => k.startsWith('forge-app-') && k !== cacheName)
    await Promise.all(old.map(k => caches.delete(k)))
  } catch {}
})()))
self.addEventListener('fetch', event => {
  const req = event.request, url = new URL(req.url)
  if (req.method !== 'GET' || req.headers.has('range') || !url.href.startsWith(root.href)) return
  const path = url.pathname.slice(root.pathname.length)
  if (!/^(vision|icons|assets|canvaskit)\//.test(path) && path && !shell.includes(path) && path !== 'flutter.js') return
  url.search = ''
  event.respondWith((async () => {
    if (path.startsWith('vision/')) {
      const hit = await cached(url.href)
      if (hit) return hit
    }
    try {
      const res = await fetch(req)
      if (!res.ok) return (await cached(url.href)) || res
      await remember(url.href, res)
      return res
    } catch {
      return (await cached(url.href)) || Response.error()
    }
  })())
})
