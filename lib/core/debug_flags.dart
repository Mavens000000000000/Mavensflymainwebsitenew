/// Diagnostic layer switches, frozen at startup (the router rewrites the
/// URL later, so live Uri.base reads are unstable). Load the site with
/// e.g. ?p=0&s=0 to disable layers while bisecting rendering bugs.
library;

Map<String, String> _flags = const {};

/// Called once from main() before runApp.
void captureDebugFlags(Uri uri) {
  _flags = Map.unmodifiable(uri.queryParameters);
}

/// True unless the layer was disabled with ?key=0 at load time.
bool layerOn(String key) => _flags[key] != '0';
