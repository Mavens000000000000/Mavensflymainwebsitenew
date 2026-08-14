/// Web build: a real browser reload — the one reliable way out of a
/// tab whose Firestore persistence layer has wedged.
library;

import 'package:web/web.dart' as web;

void reloadPage() => web.window.location.reload();
