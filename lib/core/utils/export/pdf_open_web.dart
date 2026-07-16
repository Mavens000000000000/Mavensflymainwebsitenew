import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Opens PDF bytes in a separate browser tab (browser's own viewer:
/// view, download and print from there).
Future<void> openPdfInNewTab(Uint8List bytes, String filename) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(blob);
  web.window.open(url, '_blank');
  // Keep the blob alive long enough for the tab to load, then free it.
  Future.delayed(
      const Duration(minutes: 2), () => web.URL.revokeObjectURL(url));
}
