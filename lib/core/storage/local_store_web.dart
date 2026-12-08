import 'package:web/web.dart' as web;

/// `localStorage`, not `sessionStorage`.
///
/// Both callers need the value to survive the tab closing: marketing
/// attribution because first touch has to still be there when the
/// visitor comes back a day later to enquire, and the console's
/// brightness because a setting that forgets itself overnight is not a
/// setting.
///
/// Every accessor throws in a browser configured to block site data, so
/// both are wrapped by the caller.
String? readLocal(String key) => web.window.localStorage.getItem(key);

void writeLocal(String key, String value) =>
    web.window.localStorage.setItem(key, value);

/// Loads the page afresh. Used at console sign-out, so that nothing one
/// person's session loaded is left in the tab's memory for the next.
void reloadPage() => web.window.location.reload();
