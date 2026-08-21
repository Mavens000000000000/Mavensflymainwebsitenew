import 'package:web/web.dart' as web;

/// `localStorage`, not `sessionStorage`: first touch has to survive the
/// visitor closing the tab and coming back a day later to enquire, which
/// is the case attribution exists for.
///
/// Every accessor throws in a browser configured to block site data, so
/// both are wrapped by the caller.
String? readAttributionRaw(String key) => web.window.localStorage.getItem(key);

void writeAttributionRaw(String key, String value) =>
    web.window.localStorage.setItem(key, value);
