const CACHE='geocapture-shell-v11';
const SHELL=['./','./index.html','./style.css','./app.js','./catalog.js','./v3.js','./connection.js','./cloud.js','./leaflet.js','./leaflet.css','./manifest.webmanifest','./icon-192.png','./icon-512.png','./geocapture-logo.png'];
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(SHELL)).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith('geocapture-shell-')&&k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{
 const u=new URL(e.request.url);
 if(e.request.method!=='GET'||u.origin!==self.location.origin)return;
 if(e.request.mode==='navigate') {e.respondWith(fetch(e.request).catch(()=>caches.match('./index.html')));return;}
 if(SHELL.some(p=>new URL(p,self.location.href).href===u.href))e.respondWith(caches.match(e.request).then(r=>r||fetch(e.request)));
});
