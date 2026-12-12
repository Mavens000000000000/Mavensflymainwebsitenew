import 'dart:js_interop';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import 'online_status_logic.dart';

bool _watching = false;

/// Follows the browser's online/offline events into [onlineStatus].
void watchOnlineStatus() {
  if (_watching) return;
  _watching = true;
  try {
    onlineStatus.value = web.window.navigator.onLine;
    web.window.addEventListener(
        'offline', ((web.Event _) => onlineStatus.value = false).toJS);
    web.window.addEventListener(
        'online', ((web.Event _) => onlineStatus.value = true).toJS);
  } catch (_) {}
}

/// Asks this site for a tiny file past the cache; true when it answers.
Future<bool> probeOnline() async {
  try {
    final url = Uri.base.resolve(
        '/favicon.png?online=${DateTime.now().millisecondsSinceEpoch}');
    final r = await http.head(url).timeout(const Duration(seconds: 6));
    return r.statusCode < 500;
  } catch (_) {
    return false;
  }
}
