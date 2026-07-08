import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// Company logo for PDF headers, loaded once from the bundled asset.
Uint8List? _logoBytes;
bool _logoTried = false;

Future<pw.MemoryImage?> mfLogoImage() async {
  if (!_logoTried) {
    _logoTried = true;
    try {
      final data = await rootBundle.load('assets/images/logo.png');
      _logoBytes = data.buffer.asUint8List();
    } catch (_) {
      _logoBytes = null;
    }
  }
  return _logoBytes == null ? null : pw.MemoryImage(_logoBytes!);
}

/// Default terms shown on customer documents until the admin sets their
/// own in Settings → Document Branding.
const kDefaultTerms =
    'All bookings are subject to availability and confirmation. Rates '
    'may change with airline/hotel inventory until confirmed in writing. '
    'Payments are refundable per our refund policy at '
    'mavensflytravel.com/info/refund-policy.';
