// Desktop alerts through the browser's Notification API. Web builds
// get the real bridge; tests and native builds get the stub.
export 'desktop_alert_stub.dart'
    if (dart.library.js_interop) 'desktop_alert_web.dart';
