import 'package:flutter/material.dart';

import 'exporter.dart' deferred as ex;
import 'package_pdf.dart' deferred as pkg;
import '../../../data/models/travel_package.dart';
import '../../pwa/fresh_reload.dart';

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
  /// Branded PDF table, saved straight to the user's downloads.
  static Future<void> exportPdf(
    BuildContext context,
    String title,
    List<String> headers,
    List<List<String>> rows, {
    String? note,
    bool signature = false,
  }) async {
    await _run(context, () async {
      await ex.loadLibrary();
      await ex.exportPdf(title, headers, rows,
          note: note, signature: signature);
    });
  }

  /// The package quotation sheet.
  static Future<void> printPackagePdf(
      BuildContext context, TravelPackage package) async {
    await _run(context, () async {
      await pkg.loadLibrary();
      await pkg.printPackagePdf(package);
    });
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
    await _run(context, () async {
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
    });
  }

  /// A press that silently does nothing for a second reads as a broken
  /// button, and on a slow connection the deferred part file is not instant.
  ///
  /// `deliverPdf` replaces "Preparing…" with "Saved …" the moment the file
  /// lands, so the happy path needs nothing here. The failure path does: a
  /// `loadLibrary()` that cannot reach the part file used to leave
  /// "Preparing the PDF…" sitting there for its full twenty seconds and then
  /// vanish, with no document and no explanation.
  static Future<void> _run(
      BuildContext context, Future<void> Function() body) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(const SnackBar(
      content: Text('Preparing the PDF…'),
      duration: Duration(seconds: 20),
    ));
    try {
      await body();
    } catch (e) {
      // A deferred-load failure after a release means this tab runs an
      // older copy of the console (see fresh_reload_logic.dart). Say so in
      // plain words and offer the fresh reload; never reload by itself,
      // because the page may hold unsaved work.
      if (isDeferredLoadError(e)) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: const Text('The PDF maker did not load, usually '
                'because the console was just updated. Save your work, '
                'then press Reload.'),
            duration: const Duration(seconds: 12),
            action: SnackBarAction(
              label: 'Reload',
              onPressed: () async {
                final started =
                    await startFreshReload(partUrlsIn(e), force: true);
                if (started) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(
                    content: Text('Could not reach MavensFly. Check the '
                        'internet connection, then try the PDF again.'),
                    duration: Duration(seconds: 12),
                  ));
              },
            ),
          ));
        return;
      }
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text('Could not build the PDF. $e'),
          duration: const Duration(seconds: 6),
        ));
    }
  }

}
