import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:web/web.dart' as web;

bool get _supported => web.window.has('Notification');

/// 'granted', 'denied', 'default' (not asked yet) or 'unsupported'.
String alertPermission() {
  try {
    return _supported ? web.Notification.permission : 'unsupported';
  } catch (_) {
    return 'unsupported';
  }
}

/// Shows the browser's own "allow notifications?" question.
Future<String> askAlertPermission() async {
  try {
    if (!_supported) return 'unsupported';
    return (await web.Notification.requestPermission().toDart).toDart;
  } catch (_) {
    return alertPermission();
  }
}

/// One desktop alert; a click brings the console's window forward.
void showDesktopAlert(String title, String body, {String tag = ''}) {
  try {
    if (alertPermission() != 'granted') return;
    final n = web.Notification(
        title,
        web.NotificationOptions(
            body: body, tag: tag, icon: '/icons/Icon-192.png'));
    n.onclick = ((web.Event _) {
      web.window.focus();
      n.close();
    }).toJS;
  } catch (_) {}
}
