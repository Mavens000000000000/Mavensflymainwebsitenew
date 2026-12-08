import 'dart:js_interop';

/// Bridges to window.mfFreshReload in web/index.html.
@JS('mfFreshReload')
external JSPromise<JSBoolean>? _freshReload(
  JSArray<JSString> extra,
  JSBoolean force,
);

/// window.mfStaleGuard: read by the page script in web/index.html.
@JS('mfStaleGuard')
external set _staleGuard(JSBoolean value);

/// Downloads the start-up files and [extraUrls] past the browser cache,
/// then reloads the page. Completes with false when no reload will happen:
/// the page has no such function (a page from before 8 Dec 2026), the
/// automatic limit of one reload per two minutes applies, main.dart.js
/// could not be downloaded (e.g. offline), or anything throws. When the
/// reload happens, the page goes away.
Future<bool> startFreshReload(
  List<String> extraUrls, {
  bool force = false,
}) async {
  try {
    final p = _freshReload(
      extraUrls.map((u) => u.toJS).toList().toJS,
      force.toJS,
    );
    if (p == null) return false;
    return (await p.toDart).toDart;
  } catch (_) {
    return false;
  }
}

/// Tells the page script that this build repairs a stale cache itself, so
/// the page's own "Reload" bar for older builds stays hidden.
void markFreshReloadGuard() {
  try {
    _staleGuard = true.toJS;
  } catch (_) {}
}
