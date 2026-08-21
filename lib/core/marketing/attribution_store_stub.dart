/// Non-web platforms have no `localStorage`. Attribution stays in memory
/// for the session, which is the right lifetime on a mobile client that
/// is launched rather than linked into.
String? readAttributionRaw(String key) => null;
void writeAttributionRaw(String key, String value) {}
