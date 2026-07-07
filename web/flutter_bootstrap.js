{{flutter_js}}
{{flutter_build_config}}

// MavensFly: no service worker. Firebase Hosting already serves the app
// with no-cache headers; the default Flutter service worker would pin
// visitors to a stale cached bundle across deploys (owner kept seeing
// old versions). Unregister any previously-installed worker, then boot
// without registering a new one.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then(function (regs) {
    regs.forEach(function (r) { r.unregister(); });
  }).catch(function () {});
  if (window.caches && caches.keys) {
    caches.keys().then(function (keys) {
      keys.forEach(function (k) { caches.delete(k); });
    }).catch(function () {});
  }
}

_flutter.loader.load();
