/// Pure helpers for the fresh reload after a release; no browser access,
/// so they are tested on the VM.
///
/// Why this exists: Cloudflare gives every .js file a 4-hour browser
/// lifetime and overrides the server's no-cache. After a release a
/// browser can therefore run the OLD main.dart.js with NEW part files,
/// and dart2js fails with "Loading …main.dart.js_12.part.js?dart2jsRetry=3
/// failed: Success callback invoked but part main.dart.js_12.part.js not
/// loaded." (seen by the owner on 8 Dec 2026, 22:2x Lahore time).
library;

/// True when a deferred-load failure has the signature of a stale cached
/// build: the part file arrived (the success callback ran) but it was not
/// the part this main.dart.js expected.
bool isStaleBuildLoadError(Object error) {
  final s = '$error';
  return s.contains('not loaded') && s.contains('.part.js');
}

/// True for any failure of a deferred load (stale build, network, a part
/// that could not be fetched). Used to decide whether "Try again" should
/// fetch the newest files before reloading.
bool isDeferredLoadError(Object error) {
  final s = '$error';
  return s.contains('DeferredLoadException') || s.contains('.part.js');
}

final _partUrl = RegExp(r"""https?://[^\s'"]+?\.part\.js""");

/// The part files named in a load error, each with the three retry
/// variants dart2js itself requests (?dart2jsRetry=1..3), so that a
/// fresh fetch replaces every cached copy the loader may read.
List<String> partUrlsIn(Object error) {
  final out = <String>[];
  for (final m in _partUrl.allMatches('$error')) {
    final base = m.group(0)!;
    for (final u in [
      base,
      '$base?dart2jsRetry=1',
      '$base?dart2jsRetry=2',
      '$base?dart2jsRetry=3',
    ]) {
      if (!out.contains(u)) out.add(u);
    }
  }
  return out;
}
