/// 'granted', 'denied', 'default' (not asked yet) or 'unsupported'.
String alertPermission() => 'unsupported';

Future<String> askAlertPermission() async => 'unsupported';

void showDesktopAlert(String title, String body, {String tag = ''}) {}
