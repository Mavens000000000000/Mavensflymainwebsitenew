import 'dart:js_interop';

/// Bridges to the beforeinstallprompt plumbing in web/index.html.
@JS('mfPwaCanInstall')
external JSBoolean _canInstall();

@JS('mfPwaInstall')
external JSPromise<JSString> _install();

@JS('mfPwaStandalone')
external JSBoolean _standalone();

/// True when this page runs as the installed app, in its own window.
bool pwaStandalone() {
  try {
    return _standalone().toDart;
  } catch (_) {
    return false;
  }
}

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
