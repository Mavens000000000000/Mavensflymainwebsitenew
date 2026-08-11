/// The two vendor URLs, told apart — and the per-service column hints.
///
/// A vendor record carries TWO links that look alike and do different
/// jobs: the Google Sheet URL (the human sheet a supplier types into)
/// and the Apps Script endpoint (…/exec) the backend talks to. Swapping
/// them breaks sync silently — the fan-out POSTs a request row at a
/// spreadsheet page that answers 200 with HTML, and nothing anywhere
/// says a word. These validators make the swap loud at the moment it is
/// typed instead of a support call three days later.
///
/// Pure Dart, no Flutter imports — see test/vendor_urls_test.dart.
library;

/// `https://docs.google.com/spreadsheets/d/<id>…` — the human sheet.
final RegExp _sheetUrl =
    RegExp(r'^https://docs\.google\.com/spreadsheets/d/[\w-]+');

/// `https://script.google.com/macros/s/<id>/exec` — the machine endpoint.
final RegExp _execUrl =
    RegExp(r'^https://script\.google\.com/macros/s/[\w-]+/exec$');

/// `/dev` is Apps Script's test deployment: it serves the LATEST saved
/// code to the script's owner only, and a plain 401/login page to
/// everyone else — including our server.
final RegExp _devUrl =
    RegExp(r'^https://script\.google\.com/macros/s/[\w-]+/dev');

/// Trims and strips a query string from an /exec URL.
///
/// People paste `…/exec?usp=sharing` from the deployment dialog; the
/// query is noise and defeats the exact-match validator, so it is
/// removed rather than rejected.
String normalizeVendorUrl(String raw) {
  var s = raw.trim();
  final q = s.indexOf('?');
  if (q > 0 && s.substring(0, q).endsWith('/exec')) s = s.substring(0, q);
  return s;
}

/// Null when fine; otherwise the message to show inline.
String? sheetUrlError(String raw) {
  final s = normalizeVendorUrl(raw);
  if (s.isEmpty) return null; // optional field
  if (_execUrl.hasMatch(s) || _devUrl.hasMatch(s)) {
    return 'This is the Apps Script endpoint — it belongs in the '
        '"Sheet endpoint URL" field below. This field wants the sheet '
        'itself (docs.google.com/spreadsheets/…).';
  }
  if (!_sheetUrl.hasMatch(s)) {
    return 'Not a Google Sheets link. Expected '
        'https://docs.google.com/spreadsheets/d/…';
  }
  return null;
}

/// Null when fine; otherwise the message to show inline.
String? endpointUrlError(String raw) {
  final s = normalizeVendorUrl(raw);
  if (s.isEmpty) return null; // optional field
  if (_sheetUrl.hasMatch(s)) {
    return 'This is the sheet itself — it belongs in the "Google Sheet '
        'URL" field above. This field wants the deployed Web App '
        'address ending in /exec.';
  }
  if (_devUrl.hasMatch(s)) {
    return 'This is the /dev TEST deployment — it only answers to the '
        'script\'s owner, so the server will get a login page. Deploy '
        'the Web App and paste the /exec URL.';
  }
  if (!_execUrl.hasMatch(s)) {
    return 'Not an Apps Script Web App URL. Expected '
        'https://script.google.com/macros/s/…/exec';
  }
  return null;
}

/// The columns a supplier of these services actually fills, as a human
/// hint. The stored contract is the same 14 columns for everybody —
/// this is a label, not a schema.
String columnsHintFor(Set<String> services) {
  const perService = <String, String>{
    'hotel': 'Room type · Meal plan · Rate · Currency · Validity',
    'flight': 'Route / destination · Fare · Currency · Fare valid until · Notes',
    'transport': 'Vehicle · Rate · Currency · Validity',
    'umrah': 'Package tier · Nights · Rate · Currency · Validity',
    'hajj': 'Package tier · Rate · Currency · Validity',
    'visa': 'Visa type · Fee · Currency · Processing days',
    'tour': 'Package · Rate · Currency · Validity',
    'groupTicket': 'Route · Seats · Group fare · Currency · Validity',
  };
  if (services.isEmpty) {
    return 'Each vendor works in their own Google Sheet. This vendor '
        'hears about every request — columns vary by service; see the '
        'vendor\'s sheet.';
  }
  if (services.length == 1) {
    final hint = perService[services.first];
    if (hint != null) {
      return 'Each vendor works in their own Google Sheet — they fill: '
          '$hint.';
    }
  }
  return 'Each vendor works in their own Google Sheet — columns vary '
      'by service; see the vendor\'s sheet.';
}
