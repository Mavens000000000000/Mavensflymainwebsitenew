// Platform-neutral facade for the PWA install prompt. Web builds get
// the real js-interop bridge; mobile/desktop builds get the stub.
export 'pwa_install_stub.dart'
    if (dart.library.js_interop) 'pwa_install_web.dart';
