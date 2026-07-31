import 'dart:js_interop';

/// Bridges to the beforeinstallprompt plumbing in web/index.html.
@JS('mfPwaCanInstall')
external JSBoolean _canInstall();

@JS('mfPwaInstall')
external JSPromise<JSString> _install();

bool pwaCanInstall() {
  try {
    return _canInstall().toDart;
  } catch (_) {
    return false;
  }
}

/// Fires Chrome's install dialog; resolves 'accepted', 'dismissed'
/// or 'unavailable'.
Future<String> pwaInstall() async {
  try {
    final r = await _install().toDart;
    return r.toDart;
  } catch (_) {
    return 'unavailable';
  }
}
