// Platform-neutral facade for the fresh reload after a release. Web builds
// get the js-interop bridge to window.mfFreshReload (web/index.html);
// tests and native builds get the stub, which reports that no reload was
// started.
export 'fresh_reload_stub.dart'
    if (dart.library.js_interop) 'fresh_reload_web.dart';
export 'fresh_reload_logic.dart';
