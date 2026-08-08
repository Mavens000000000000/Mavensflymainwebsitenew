import 'package:flutter/material.dart';

import 'exporter.dart' deferred as ex;
import 'package_pdf.dart' deferred as pkg;
import '../../../data/models/travel_package.dart';

/// Lazy entry points for everything that needs `package:pdf` and
/// `package:printing`.
///
/// Those two packages compile to a large slab of JavaScript, and until
/// now they were in the EAGER bundle — downloaded by every visitor to the
/// homepage — because four ordinary screens imported them directly:
/// the package detail page, the booking screen, and the flight and hotel
/// request forms. The admin console was already deferred, so admin was
/// never the reason they shipped up front; these four were.
///
/// Nobody arriving on the homepage is going to press "Download PDF", and
/// most visitors never will. Behind `loadLibrary()` the code arrives on
/// the first press instead, which is the one moment it is actually
/// wanted.
///
/// Every call site was already the ideal shape for this — a single
/// function call from an `onPressed`, with no deferred type appearing in
/// a widget tree — so the whole change is contained in this file plus
/// four import lines.
abstract final class LazyPdf {
  /// Branded PDF table → the browser's print/save dialog.
  static Future<void> exportPdf(
    BuildContext context,
    String title,
    List<String> headers,
    List<List<String>> rows, {
    String? note,
    bool signature = false,
  }) async {
    final messenger = _notify(context);
    await ex.loadLibrary();
    await ex.exportPdf(title, headers, rows,
        note: note, signature: signature);
    messenger?.hideCurrentSnackBar();
  }

  /// The package quotation sheet.
  static Future<void> printPackagePdf(
      BuildContext context, TravelPackage package) async {
    final messenger = _notify(context);
    await pkg.loadLibrary();
    await pkg.printPackagePdf(package);
    messenger?.hideCurrentSnackBar();
  }

  /// The booking confirmation sheet.
  static Future<void> printBookingPdf(
    BuildContext context, {
    required String reference,
    required TravelPackage package,
    required int travelers,
    required int totalPkr,
    DateTime? checkIn,
    DateTime? checkOut,
    required String paymentMethod,
  }) async {
    final messenger = _notify(context);
    await pkg.loadLibrary();
    await pkg.printBookingPdf(
      reference: reference,
      package: package,
      travelers: travelers,
      totalPkr: totalPkr,
      checkIn: checkIn,
      checkOut: checkOut,
      paymentMethod: paymentMethod,
    );
    messenger?.hideCurrentSnackBar();
  }

  /// A press that silently does nothing for a second reads as a broken
  /// button, and on a slow connection the part file is not instant. The
  /// message is cleared as soon as the document hands over to the print
  /// dialog, which has its own visible state from then on.
  static ScaffoldMessengerState? _notify(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(const SnackBar(
      content: Text('Preparing the PDF…'),
      duration: Duration(seconds: 20),
    ));
    return messenger;
  }
}
