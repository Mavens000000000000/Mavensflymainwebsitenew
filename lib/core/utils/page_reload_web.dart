/// Web build: a real browser reload — the one reliable way out of a
/// tab whose Firestore persistence layer has wedged.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

void reloadPage() => web.window.location.reload();

/// Forgets the sign-in this browser remembers, then reloads: the way
/// out when a remembered sign-in cannot be renewed and the console
/// will not start. Nothing on the server changes.
void forgetSignInAndReload() {
  try {
    final r = web.window.indexedDB.deleteDatabase('firebaseLocalStorageDb');
    void go(web.Event _) => web.window.location.reload();
    r.onsuccess = go.toJS;
    r.onerror = go.toJS;
    r.onblocked = go.toJS;
  } catch (_) {
    web.window.location.reload();
  }
}
