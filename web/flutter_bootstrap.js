{{flutter_js}}
{{flutter_build_config}}

// MavensFly: no service worker. Firebase Hosting already serves the app
// with no-cache headers; the default Flutter service worker would pin
// visitors to a stale cached bundle across deploys (owner kept seeing
// old versions). Unregister any previously-installed worker — but do
// NOT touch its caches: a still-controlling old worker reads from them
// during this very page load (wiping them mid-flight blanks the page).
// After unregister, the next navigation is served from the network.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then(function (regs) {
    regs.forEach(function (r) { r.unregister(); });
  }).catch(function () {});
}

_flutter.loader.load();
