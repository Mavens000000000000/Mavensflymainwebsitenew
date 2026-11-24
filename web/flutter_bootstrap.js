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

// Vendor Firebase gate (19 Nov 2026): index.html starts the vendored
// SDK download in parallel with Flutter boot and publishes the combined
// outcome as window.__mfVendorFirebase (true = all four modules loaded
// and window.firebase_* published; false = vendored load failed, the
// plugin falls back to the CDN). Await it here — after the entrypoint
// has downloaded, before the engine starts — so Firebase.initializeApp()
// in main() still never runs before the vendor outcome is known. The
// gate moved here from index.html; it was not removed, and main()'s own
// 4 s timeout still backstops the initializeApp call itself.
//
// The 4 s race is the only other exit: a vendor import that hangs
// (neither resolves nor rejects) must not hold the app hostage — the old
// shape never booted at all in that case. Worst case is 4 s here plus up
// to 4 s in main(), only when the vendor hangs AND the CDN fallback is
// slow. A missing promise (stale cached index.html, or this file loaded
// on its own) means "unknown": proceed at once and let initializeApp
// decide, exactly as it did before this change.
_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    try {
      var vendor = window.__mfVendorFirebase;
      if (vendor && typeof vendor.then === 'function') {
        await Promise.race([
          vendor,
          new Promise(function (resolve) {
            setTimeout(function () { resolve(false); }, 4000);
          }),
        ]);
      }
    } catch (e) {
      // Never let the gate itself stop the boot: main()'s 4 s timeout
      // and the fail-visible banner still apply.
    }
    var appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
  },
});
