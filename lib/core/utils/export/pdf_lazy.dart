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
  /// Starts the fresh reload after a release; replaced in tests.
  @visibleForTesting
  static Future<bool> Function(List<String> extraUrls, {bool force})
      reloadHook = startFreshReload;

  /// [_run] for tests: the guard around one PDF button press.
  @visibleForTesting
  static Future<void> runGuarded(
          BuildContext context, Future<void> Function() body) =>
      _run(context, body);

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
    required num totalPkr,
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
  /// `deliverPdf` replaces "Preparing…" with "Download started …" the moment
  /// the browser has the file, so the happy path needs nothing here. The
  /// failure path does: a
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
      // older copy of the website (see fresh_reload_logic.dart). These
      // buttons are on public pages, so the words are for customers. Offer
      // the fresh reload; never reload by itself, because the page may hold
      // a form the customer has filled in.
      if (isDeferredLoadError(e)) {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: const Text('The PDF could not be made: MavensFly was '
                'updated while this page was open. Try the button again, '
                'or press Reload (note any reference shown on this page '
                'first).'),
            duration: const Duration(seconds: 12),
            // A SnackBar with an action stays until pressed unless told
            // otherwise (Flutter 3.38+); this one goes after 12 s, and can
            // be closed.
            persist: false,
            showCloseIcon: true,
            action: SnackBarAction(
              label: 'Reload',
              onPressed: () async {
                final started =
                    await reloadHook(partUrlsIn(e), force: true);
                if (started) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(
                    content: Text('Could not reach MavensFly. Check your '
                        'internet connection, then try the PDF again.'),
                    duration: Duration(seconds: 8),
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
