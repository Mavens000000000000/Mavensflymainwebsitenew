/// The desktop icon's right-click shortcuts open /admin?open=WHAT.
/// The address is read once at start, before sign-in can change it.
library;

String _open = '';

void captureLaunchShortcut([Uri? at]) {
  try {
    _open = (at ?? Uri.base).queryParameters['open'] ?? '';
  } catch (_) {}
}

/// The shortcut the app was opened with, once; '' afterwards.
String takeLaunchShortcut() {
  final o = _open;
  _open = '';
  return o;
}

/// The menu label a shortcut opens, from the labels this login has;
/// null when the login has none of them.
String? shortcutSection(String open, List<String> labels) {
  final wanted = switch (open) {
    'posting' => const ['Posting Center', 'Import & Posting'],
    'invoices' => const ['Invoices & Receipts'],
    'new-quotation' => const ['Quotations'],
    _ => const <String>[],
  };
  for (final w in wanted) {
    if (labels.contains(w)) return w;
  }
  return null;
}
