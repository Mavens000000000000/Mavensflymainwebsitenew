/// Non-web platforms: CSV download not wired yet (admin is web-first).
Future<void> downloadTextFile(
    String filename, String content, String mime) async {
  throw UnsupportedError('File download is available in the web admin.');
}
