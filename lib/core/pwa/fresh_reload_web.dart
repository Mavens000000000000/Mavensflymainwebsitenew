import 'dart:js_interop';

import 'package:web/web.dart' as web;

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

/// True when the error screen may reload by itself once more: at most
/// four times in ten minutes per tab, so a release that is still being
/// installed heals without a press and a broken one does not loop.
bool takeAutoRetry() {
  try {
    const key = 'mfAutoRetry';
    final now = DateTime.now().millisecondsSinceEpoch;
    final parts = (web.window.sessionStorage.getItem(key) ?? '').split('|');
    var count = int.tryParse(parts.first) ?? 0;
    final since = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    if (now - since > 600000) count = 0;
    if (count >= 4) return false;
    web.window.sessionStorage
        .setItem(key, '${count + 1}|${count == 0 ? now : since}');
    return true;
  } catch (_) {
    return false;
  }
}
