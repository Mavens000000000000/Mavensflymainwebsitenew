import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Non-web fallback: no browser tabs — use the system print dialog.
Future<void> openPdfInNewTab(Uint8List bytes, String filename) =>
    Printing.layoutPdf(onLayout: (_) async => bytes, name: filename);
