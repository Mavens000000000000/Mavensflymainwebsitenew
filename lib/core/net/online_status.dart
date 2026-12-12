// Whether the browser has a connection. Web builds listen to the
// browser's online/offline events; tests and native builds get the stub,
// which is always online.
export 'online_status_stub.dart'
    if (dart.library.js_interop) 'online_status_web.dart';
export 'online_status_logic.dart';
