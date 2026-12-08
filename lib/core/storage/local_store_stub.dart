/// Non-web platforms have no `localStorage`. Whatever is stored here
/// stays in the caller's memory for the session, which is the right
/// lifetime on a mobile client that is launched rather than linked into.
String? readLocal(String key) => null;
void writeLocal(String key, String value) {}

/// Nothing to reload off the web: there is no page.
void reloadPage() {}
