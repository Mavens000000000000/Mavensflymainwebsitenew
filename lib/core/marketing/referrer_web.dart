import 'package:web/web.dart' as web;

/// `document.referrer` — empty when the visitor typed the address, came
/// from a bookmark, or the referring site sent a no-referrer policy.
///
/// Only the HOST of this is ever stored: a referrer path can carry the
/// search terms somebody typed, and those are not ours to keep.
String documentReferrer() {
  try {
    return web.document.referrer;
  } catch (_) {
    return '';
  }
}
