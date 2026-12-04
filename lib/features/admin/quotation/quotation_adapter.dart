/// Quotation data adapter — the seam between the wizard and the system of
/// record (the deployed Apps Script web app, per DRIVE-INTEGRATION-CONTRACT
/// and the confirmed `.gs` actions in `apps-script-source/GS-READ-SUMMARY.md`).
///
/// TRANSPORT: the browser NEVER calls the web app directly and NEVER holds
/// the per-workspace token. Every call goes through the Node gateway
/// (`POST /admin/gateway`, see `lib/data/admin_api.dart`): Firebase ID
/// token in, job polling out. The server attaches the vault-held workspace
/// token to the `/exec` POST (`functions/quotation-channel.js`). A direct
/// `/exec` call from this client would ship the token inside the JS bundle
/// — disqualified. See `PHASE-1-ADAPTER-CONTRACT.md` for the shared
/// contract, the wire/error tables, and the reconciliation log.
///
/// NUMBERING (the 9-UNKNOWN-numbers lesson): `saveQuotation` does NOT call
/// `next` then `upsert` from here. It calls ONE gateway action,
/// `quotationSave`, and the server runs `next` → `upsert` inside one job
/// — no browser round-trip between the number and the save. If `upsert`
/// fails after `next`, the failure carries the issued number
/// (`QuotationAdapterException.issuedNumber`) and the wizard retries with
/// the SAME number (`retryQuotationNo`); a second number is never issued
/// for the same quotation.
///
/// PDF (D-09, owner decision 2026-11-10: render locally in the browser,
/// no server-side render any more): after the gateway save returns the
/// real number, the adapter renders the PDF LOCALLY with the Dart
/// renderers (`document/document_pdf.dart`, theme from the draft) and
/// stores the bytes through the gateway action `quotationPdfStore`. A
/// render or store failure after a landed save is a `pdfError` WARNING
/// on a successful save (contract M-3) — never a failed save, never
/// silent success. The stored document is the REAL one: it is built
/// with the saved number, so the renderers print no SAMPLE banner (see
/// `buildQuotationDocumentFromDraft` and `QuotationDocument.isSample`).
///
/// SOURCES (honest): the list reads the Firestore `quotations` mirror
/// (server-written on save; console-saved quotations only — the 322
/// historical Sheets rows are NOT in it until a backfill or the live
/// `list` action lands, deploy-gated). Masters come from an injected
/// source; the default is the live-first fallback chain (Batch 3):
/// the native `quotationMasters` read when the server engine serves
/// it, else the labelled MOCK (sample rows, rates 0 — never invented
/// real rates) — sheet mode answers "unsupported action", so the
/// wizard keeps showing the labelled samples exactly as before.
/// `mastersIsMock` tells the UI which it is. Bookings, voucher and
/// status go live through the gateway.
///
/// No secret ever passes through this file: no token, no URL, no
/// password. Tests use "test-token-placeholder" — and only in the fake
/// transport, which never touches a network.
///
/// MERGE NOTE (2026-11-10 ~20:40 PKT): this file started as the wizard
/// specialist's stub (shapes + `UnconnectedQuotationAdapter`). The adapter
/// specialist merged the live implementation into it, keeping every
/// wizard-side definition backward-compatible: constructors keep their
/// required params, call sites are unchanged, additions are optional
/// named params / new methods / new classes only.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/utils/app_messenger.dart';
import '../../../data/admin_api.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import 'admin_quotation_bookings.dart';
import 'admin_quotation_list.dart';
import 'admin_quotation_models.dart';
import 'document/document_models.dart';
import 'document/document_pdf.dart';
import 'document/document_pdf_fonts.dart';
import 'document/document_wiring.dart';

DateTime? _parseDate(Object? v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  return null;
}

/// D-09: the `%PDF` magic bytes (the server's `storePdf` validation
/// checks the same magic — a render that is not a PDF never uploads).
bool _isPdf(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x25 && // %
    bytes[1] == 0x50 && // P
    bytes[2] == 0x44 && // D
    bytes[3] == 0x46; // F

/// Failure the UI can show verbatim: plain words, no codes, no stack.
///
/// `code` is the machine-readable reason (contract §7.6 table);
/// `issuedNumber` is set ONLY when a number was issued but the save
/// failed (`upsert_failed`) — the wizard offers "Retry save with the
/// SAME number" from it and never issues a second number.
class QuotationAdapterException implements Exception {
  const QuotationAdapterException(this.message, {this.code, this.issuedNumber});

  /// Build from a `gatewayJobs/{id}` document: the server writes `code`
  /// and `issuedNumber` alongside `error` on the job.
  factory QuotationAdapterException.fromJob(
      Map<String, dynamic> job, String fallbackMessage) {
    return QuotationAdapterException(
      (job['error'] as String?) ?? fallbackMessage,
      code: job['code'] as String?,
      issuedNumber: job['issuedNumber'] as String?,
    );
  }

  final String message;

  /// e.g. `upsert_failed`, `number_state_unknown`, `voucher_refused`,
  /// `pdf_render_failed`, `pdf_store_failed`, `masters_deploy_gated`,
  /// `quotation_not_configured`.
  final String? code;

  /// The `MFLY-…` number that was issued but not saved, if any.
  final String? issuedNumber;

  @override
  String toString() => message;
}

/// One master tab.
enum MasterKind { hotel, visa, transport, service }

/// One master row, exactly as the workbook stores it. Rates are the
/// workbook's stored numbers, never invented by the adapter. A rate of 0
/// means "no rate stored" — the UI shows a dash, never a made-up price.
class MasterRow {
  const MasterRow({
    required this.kind,
    required this.name,
    this.city = '',
    this.stars = '',
    this.roomType = '',
    this.duration = '',
    this.route = '',
    this.vehicle = '',
    this.category = '',
    this.rateB2CAdult = 0,
    this.rateB2BAdult = 0,
    this.rateB2CChild = 0,
    this.rateB2BChild = 0,
    this.rateB2CInfant = 0,
    this.rateB2BInfant = 0,
    this.childInfantRule = '',
    this.currency = 'SAR',
    this.extraBedRateSar = 0,
  });

  /// Hotel name / visa type / service name.
  final String name;
  final MasterKind kind;
  final String city;
  final String stars;
  final String roomType;
  final String duration;
  final String route;
  final String vehicle;
  final String category;

  /// Pre-fill rate (adult, per the rate basis). B2C is the wizard default;
  /// B2B quotations pre-fill from [rateB2BAdult].
  final double rateB2CAdult;
  final double rateB2BAdult;

  /// Child / infant pre-fill rates (same basis as the adult rate).
  final double rateB2CChild;
  final double rateB2BChild;
  final double rateB2CInfant;
  final double rateB2BInfant;

  /// "Same as adult" / "Own rate" / "Free" / "Not available".
  final String childInfantRule;
  final String currency;
  final double extraBedRateSar;
}

/// A quotation ready to save: the wizard's typed state plus its JSON
/// shape (DRIVE-INTEGRATION-CONTRACT §3). Dates serialise as ISO
/// `yyyy-MM-dd`. Empty strings / 0 stay empty / 0 — nothing is invented.
class QuotationDraft {
  const QuotationDraft({
    required this.type,
    required this.clientType,
    required this.header,
    required this.hotels,
    required this.visas,
    required this.transport,
    required this.services,
    required this.payments,
    required this.roe,
    required this.discountType,
    required this.discountValue,
    required this.theme,
    required this.language,
    required this.preparedBy,
    this.status = QuotationStatus.draft,
  });

  final QuotationType type;
  final QuotationClientType clientType;
  final QuotationHeader header;
  final List<HotelLine> hotels;
  final List<VisaLine> visas;
  final List<TransportLine> transport;
  final List<ServiceLine> services;
  final List<QuotationPayment> payments;
  final double roe;
  final DiscountType discountType;

  /// The discount value as typed, or null while BLANK (no discount —
  /// sheet `discBlank`, V-19 D1; see [QuotationPricing.discountValue]).
  final double? discountValue;
  final DocumentTheme theme;
  final DocumentLanguage language;
  final String preparedBy;
  final QuotationStatus status;

  static String _day(DateTime? d) => d == null
      ? ''
      : '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  /// V-19 D7: round a stored total to the sheet's stored precision
  /// (PKR figures 0dp, SAR figures 2dp). Dart's roundToDouble is
  /// ties-away-from-zero — identical to the sheet's roundTo_ for the
  /// positive amounts stored here.
  static double _roundTo(double v, int dp) {
    final f = dp == 0 ? 1.0 : 100.0;
    return (v * f).roundToDouble() / f;
  }

  Map<String, dynamic> toJson() {
    // Batch 3 (totals decision, web-native programme): the client
    // sends the totals it computed with the SAME grammar the stored
    // PDF prints (`liveQuotationPricing` — the on-screen summary and
    // the PDF path share it, so the stored total always equals the
    // printed total). The server stores them verbatim
    // (`totalsSource: "client"`) and never recomputes money from an
    // unproven grammar — the sheet's rounding/allocation rules are
    // UNVERIFIED (V-19) and are never guessed. Additive keys: a
    // payload without them still saves (totals stay absent).
    final totals = liveQuotationPricing(
      hotels: hotels,
      visas: visas,
      transport: transport,
      services: services,
      roe: roe,
      discountType: discountType,
      discountValue: discountValue,
    );
    return {
      'typeCode': type.code,
      'clientType': clientType.label,
      'customer': {
        'name': header.customer,
        'contact': header.contact,
        'whatsapp': header.whatsapp,
        'email': header.email,
        'nationality': header.nationality,
        'city': header.city,
      },
      'trip': {
        'adults': header.adults,
        'children': header.children,
        'infants': header.infants,
        'takeOff': _day(header.takeOff),
        'return': _day(header.returnDate),
        'preparedBy': preparedBy,
      },
      'lines': {
        'hotels': [
          for (final h in hotels)
            {
              'city': h.city,
              'hotel': h.hotel,
              'stars': h.stars,
              'metersFromHaram': h.metersFromHaram,
              'roomType': h.roomType,
              'rooms': h.rooms,
              'pax': h.pax,
              'checkIn': _day(h.checkIn),
              'checkOut': _day(h.checkOut),
              'rateSar': h.rateSar,
              'basis': h.basis.label,
              'extraBeds': h.extraBeds,
              'extraBedRatePerNightSar': h.extraBedRatePerNightSar,
            },
        ],
        'visas': [
          for (final v in visas)
            {
              'visaType': v.visaType,
              'duration': v.duration,
              'category': v.category,
              'pax': v.pax,
              'rateSar': v.rateSar,
            },
        ],
        'transport': [
          for (final t in transport)
            {
              'service': t.service,
              'route': t.route,
              'vehicle': t.vehicle,
              'date': _day(t.date),
              'basis': t.basis.label,
              'qty': t.qty,
              'rate': t.rate,
              'currency': t.currency,
              'category': t.category,
            },
        ],
        'services': [
          for (final s in services)
            {
              'service': s.service,
              'route': s.route,
              'details': s.details,
              'travelClass': s.travelClass,
              'type': s.type,
              'date': _day(s.date),
              'basis': s.basis.label,
              'qty': s.qty,
              'rate': s.rate,
              'currency': s.currency,
              'category': s.category,
            },
        ],
      },
      'pricing': {
        'roe': roe,
        'discountType': discountType.label,
        // V-19 D1: a blank value travels as null + discBlank — never
        // coerced to 0 (the sheet's discBlank guard refuses to
        // discount while the value is blank; a coerced 0 defeated it
        // and produced NET 0 for "Round To Total").
        'discountValue': discountValue,
        'discBlank': discountValue == null,
        // Batch 3 additive totals (see the note at the top of toJson):
        // the four totals the server stores verbatim. V-19 D7: rounded
        // at this boundary to the sheet's stored figures (PKR 0dp,
        // SAR 2dp) so stored == central-DB numbers exactly.
        'grossTotalSar': _roundTo(totals.grossTotalSar, 2),
        'grossTotalPkr': _roundTo(totals.grossTotalPkr, 0),
        'netTotalSar': _roundTo(totals.netTotalSar, 2),
        'netTotalPkr': _roundTo(totals.netTotalPkr, 0),
      },
      'payments': [
        for (final p in payments)
          {
            'date': _day(p.date),
            'method': p.method,
            'reference': p.reference,
            'amountPkr': p.amountPkr,
            'recordedBy': p.recordedBy,
          },
      ],
      'status': status.label,
    };
  }

  /// Inverse of [toJson] — rebuilds a draft from a stored quotation
  /// payload (the native engine keeps the complete payload verbatim
  /// on `quotations/{number}`; see `writeQuotation` in
  /// `functions/quotation-native.js`). This is what makes REOPEN
  /// work: without it the builder opened saved quotations with only
  /// a header and every line blank (Step E follow-up, 2026-11-28).
  ///
  /// Parsing is tolerant, never throwing: unknown enum labels fall
  /// back to the safe default (type → [QuotationType.customOther],
  /// which shows every block so nothing is hidden), missing numbers
  /// read 0, missing strings read ''. [quotationNo] is stamped onto
  /// the header (the payload itself does not carry it — the document
  /// id is the number). [theme] / [language] are not in the payload
  /// either (theme rides on the document's top-level field); the
  /// caller supplies what it knows.
  factory QuotationDraft.fromJson(
    Map<String, dynamic> json, {
    required String quotationNo,
    DocumentTheme theme = DocumentTheme.premium,
    DocumentLanguage language = DocumentLanguage.english,
    String preparedByFallback = '',
  }) {
    final customer = _jsonMap(json['customer']);
    final trip = _jsonMap(json['trip']);
    final lines = _jsonMap(json['lines']);
    final pricing = _jsonMap(json['pricing']);
    final preparedBy = _jsonString(trip['preparedBy']);
    return QuotationDraft(
      type: QuotationType.values.firstWhere(
        (t) => t.code == _jsonString(json['typeCode']),
        orElse: () => QuotationType.customOther,
      ),
      clientType: QuotationClientType.values.firstWhere(
        (c) => c.label == _jsonString(json['clientType']),
        orElse: () => QuotationClientType.b2c,
      ),
      header: QuotationHeader(
        clientType: QuotationClientType.values.firstWhere(
          (c) => c.label == _jsonString(json['clientType']),
          orElse: () => QuotationClientType.b2c,
        ),
        quotationNo: quotationNo,
        status: QuotationStatus.values.firstWhere(
          (s) => s.label == _jsonString(json['status']),
          orElse: () => QuotationStatus.draft,
        ),
        customer: _jsonString(customer['name']),
        contact: _jsonString(customer['contact']),
        whatsapp: _jsonString(customer['whatsapp']),
        email: _jsonString(customer['email']),
        nationality: _jsonString(customer['nationality']),
        city: _jsonString(customer['city']),
        adults: _jsonInt(trip['adults']),
        children: _jsonInt(trip['children']),
        infants: _jsonInt(trip['infants']),
        takeOff: _parseDate(trip['takeOff']),
        returnDate: _parseDate(trip['return']),
        preparedBy: preparedBy.isNotEmpty ? preparedBy : preparedByFallback,
      ),
      hotels: [
        for (final h in _jsonList(lines['hotels']))
          HotelLine(
            city: _jsonString(h['city']),
            hotel: _jsonString(h['hotel']),
            stars: _jsonString(h['stars']),
            metersFromHaram: _jsonString(h['metersFromHaram']),
            roomType: _jsonString(h['roomType']),
            rooms: _jsonInt(h['rooms']),
            pax: _jsonInt(h['pax']),
            checkIn: _parseDate(h['checkIn']),
            checkOut: _parseDate(h['checkOut']),
            rateSar: _jsonDouble(h['rateSar']),
            basis: RateBasis.values.firstWhere(
              (b) => b.label == _jsonString(h['basis']),
              orElse: () => RateBasis.perRoom,
            ),
            extraBeds: _jsonInt(h['extraBeds']),
            extraBedRatePerNightSar:
                _jsonDouble(h['extraBedRatePerNightSar']),
          ),
      ],
      visas: [
        for (final v in _jsonList(lines['visas']))
          VisaLine(
            visaType: _jsonString(v['visaType']),
            duration: _jsonString(v['duration']),
            category: _jsonString(v['category']).isEmpty
                ? 'Adult'
                : _jsonString(v['category']),
            pax: _jsonInt(v['pax']),
            rateSar: _jsonDouble(v['rateSar']),
          ),
      ],
      transport: [
        for (final t in _jsonList(lines['transport']))
          TransportLine(
            service: _jsonString(t['service']),
            route: _jsonString(t['route']),
            vehicle: _jsonString(t['vehicle']),
            date: _parseDate(t['date']),
            basis: RateBasis.values.firstWhere(
              (b) => b.label == _jsonString(t['basis']),
              orElse: () => RateBasis.perVehicle,
            ),
            qty: _jsonInt(t['qty']),
            rate: _jsonDouble(t['rate']),
            currency: _jsonString(t['currency']).isEmpty
                ? 'SAR'
                : _jsonString(t['currency']),
            category: _jsonString(t['category']),
          ),
      ],
      services: [
        for (final s in _jsonList(lines['services']))
          ServiceLine(
            service: _jsonString(s['service']),
            route: _jsonString(s['route']),
            details: _jsonString(s['details']),
            travelClass: _jsonString(s['travelClass']),
            type: _jsonString(s['type']),
            date: _parseDate(s['date']),
            basis: RateBasis.values.firstWhere(
              (b) => b.label == _jsonString(s['basis']),
              orElse: () => RateBasis.perPerson,
            ),
            qty: _jsonInt(s['qty']),
            rate: _jsonDouble(s['rate']),
            currency: _jsonString(s['currency']).isEmpty
                ? 'SAR'
                : _jsonString(s['currency']),
            category: _jsonString(s['category']),
          ),
      ],
      payments: [
        for (final p in _jsonList(json['payments']))
          QuotationPayment(
            date: _parseDate(p['date']),
            method: _jsonString(p['method']),
            reference: _jsonString(p['reference']),
            amountPkr: _jsonDouble(p['amountPkr']),
            recordedBy: _jsonString(p['recordedBy']),
          ),
      ],
      roe: pricing['roe'] == null
          ? QuotationPricing.defaultRoe
          : _jsonDouble(pricing['roe']),
      discountType: DiscountType.values.firstWhere(
        (d) => d.label == _jsonString(pricing['discountType']),
        orElse: () => DiscountType.none,
      ),
      // V-19 D1: blank stays blank. discBlank (or a missing /
      // unparseable value) → null; a stored number (incl. a typed 0
      // from older saves) is preserved exactly as stored.
      discountValue: pricing['discBlank'] == true
          ? null
          : _jsonDoubleOrNull(pricing['discountValue']),
      theme: theme,
      language: language,
      preparedBy: preparedBy.isNotEmpty ? preparedBy : preparedByFallback,
      status: QuotationStatus.values.firstWhere(
        (s) => s.label == _jsonString(json['status']),
        orElse: () => QuotationStatus.draft,
      ),
    );
  }
}

/// Tolerant JSON readers for [QuotationDraft.fromJson]: a stored
/// payload must never crash the reopen path. Numbers may arrive as
/// int/double (Firestore) or numeric strings (migration tooling).
Map<String, dynamic> _jsonMap(Object? v) =>
    v is Map<String, dynamic> ? v : const {};

List<Map<String, dynamic>> _jsonList(Object? v) => [
      if (v is List)
        for (final e in v)
          if (e is Map<String, dynamic>) e,
    ];

String _jsonString(Object? v) => v == null ? '' : '$v';

double _jsonDouble(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

/// Nullable variant for the discount value (V-19 D1): missing /
/// unparseable reads as BLANK (null), never as a typed 0.
double? _jsonDoubleOrNull(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v);
  return null;
}

int _jsonInt(Object? v) {
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? (double.tryParse(v)?.toInt() ?? 0);
  return 0;
}

/// What a successful save returns. [quotationNo] is the real number
/// issued by the web app under its lock. [pdfUrl]/[driveFileId] are set
/// only when the adapter also rendered the PDF to Drive.
class QuotationSaveResult {
  const QuotationSaveResult({
    required this.quotationNo,
    this.pdfUrl,
    this.driveFileId,
    this.snapshotId,
    this.pdfError,
  });

  final String quotationNo;
  final String? pdfUrl;
  final String? driveFileId;
  final String? snapshotId;

  /// Set ONLY when the save landed but the PDF render failed. The wizard
  /// must show it next to the saved number ("Saved as MFLY-… but the PDF
  /// could not be rendered: [pdfError]. Tap Save PDF to Drive to try
  /// again.") — never as a failed save, never as silence.
  final String? pdfError;
}

/// What a "Save PDF to Drive" call returns.
class QuotationPdfResult {
  const QuotationPdfResult({required this.pdfUrl, required this.driveFileId});

  final String pdfUrl;
  final String driveFileId;
}

/// What a voucher issuance returns.
class QuotationVoucherResult {
  const QuotationVoucherResult({
    required this.quotationNo,
    required this.voucherNo,
    required this.scope,
    this.pdfUrl,
  });

  final String quotationNo;

  /// The real issued `MFLY-VCH-YYYY-NNNN`.
  final String voucherNo;
  final VoucherScope scope;
  final String? pdfUrl;
}

/// What a status change returns.
class QuotationStatusResult {
  const QuotationStatusResult({
    required this.quotationNo,
    required this.status,
    this.bookingNo,
    this.bookingError,
  });

  final String quotationNo;
  final QuotationStatus status;

  /// `MFLY-BKG-YYYY-NNNN`, when the status change created (or found)
  /// a booking.
  final String? bookingNo;

  /// Set ONLY when the status change landed but the booking leg failed
  /// — the status stands, the booking must be chased, not re-saved.
  final String? bookingError;
}

/// The transport behind the adapter: one gateway action call.
/// The default is [GatewayQuotationTransport]; tests inject a fake.
abstract class QuotationTransport {
  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> params);
}

/// Gateway transport: `adminGateway()` (202 + `gatewayJobs/{id}`
/// polling) with structured-failure recovery — a failed job's `code` /
/// `issuedNumber` are re-read from the job document, because the
/// plain-words message alone cannot drive the retry path.
class GatewayQuotationTransport implements QuotationTransport {
  const GatewayQuotationTransport();

  @override
  Future<Map<String, dynamic>> call(
      String action, Map<String, dynamic> params) async {
    try {
      return await adminGateway({'action': action, ...params});
    } on GatewayFailure catch (e) {
      if (e.jobId != null) {
        try {
          final job = (await FirebaseFirestore.instance
                  .doc('gatewayJobs/${e.jobId}')
                  .get()
                  .timeout(const Duration(seconds: 10)))
              .data();
          if (job != null) {
            throw QuotationAdapterException.fromJob(job, e.message);
          }
        } on QuotationAdapterException {
          rethrow;
        } catch (_) {
          // The job document could not be re-read: fall through to the
          // plain message. A channel problem is not a gateway result.
        }
      }
      throw QuotationAdapterException(e.message);
    } catch (e) {
      if (e is QuotationAdapterException) rethrow;
      throw const QuotationAdapterException(
          'Could not reach the quotation system. Check the connection '
          'and try again.');
    }
  }
}

/// Loads the admin's document settings (`settings/docs`: terms,
/// included/excluded) for the local PDF render (D-09). The default
/// reads Firestore; tests inject a canned map (or null). Any failure
/// reads as "no settings" — the renderers hide empty term lists,
/// exactly like the builder's preview does with no settings.
typedef QuotationDocSettingsLoader = Future<Map<String, dynamic>?>
    Function();

Future<Map<String, dynamic>?> _defaultDocSettingsLoader() async {
  // Mirror `mfDocSettings()`: never touch Firestore before the app
  // initialised it (in tests this is false — no Firebase at all).
  if (!FirebaseBootstrap.initialized) return null;
  // A read FAILURE throws on purpose: the one caller
  // ([LiveQuotationAdapter._loadDocSettings]) turns it into an
  // operator-visible warning (M-12) and still renders. A missing
  // doc returns null data — legitimately no settings, no warning.
  return (await FirebaseFirestore.instance
          .doc('settings/docs')
          .get()
          .timeout(const Duration(seconds: 10)))
      .data();
}

/// Where master rows come from. The live source is deploy-gated (the
/// script has no masters action yet); the mock is the local default.
abstract class QuotationMastersSource {
  Future<List<MasterRow>> fetch(MasterKind kind);

  /// True while the rows this source serves are the labelled mock
  /// (SAMPLE rows, rates 0). The UI must say so via
  /// [QuotationAdapter.mastersIsMock]. The live source is never mock;
  /// the fallback chain reports mock until a live fetch succeeds.
  bool get isMock;
}

/// LOCAL ONLY — clearly-labelled sample rows so the wizard UI can be
/// built and tested without the live script. Rates are 0 (never
/// invented); names carry a SAMPLE prefix. The UI must label these as
/// samples via [QuotationAdapter.mastersIsMock]; they must never be
/// presented as real workbook rates.
class MockQuotationMastersSource implements QuotationMastersSource {
  const MockQuotationMastersSource();

  @override
  bool get isMock => true;

  @override
  Future<List<MasterRow>> fetch(MasterKind kind) async {
    switch (kind) {
      case MasterKind.hotel:
        return const [
          MasterRow(
              kind: MasterKind.hotel,
              name: 'SAMPLE — Mock Hotel (not a real rate)',
              city: 'Makkah',
              stars: '5',
              roomType: 'Double',
              currency: 'SAR'),
          MasterRow(
              kind: MasterKind.hotel,
              name: 'SAMPLE — Mock Hotel 2 (not a real rate)',
              city: 'Madinah',
              stars: '4',
              roomType: 'Triple',
              currency: 'SAR'),
        ];
      case MasterKind.visa:
        return const [
          MasterRow(
              kind: MasterKind.visa,
              name: 'SAMPLE — Umrah Visa (not a real rate)',
              duration: '30 days',
              currency: 'SAR'),
        ];
      case MasterKind.transport:
        return const [
          MasterRow(
              kind: MasterKind.transport,
              name: 'SAMPLE — Mock Transfer (not a real rate)',
              route: 'Jeddah Airport – Makkah',
              vehicle: 'Bus',
              currency: 'SAR'),
        ];
      case MasterKind.service:
        return const [
          MasterRow(
              kind: MasterKind.service,
              name: 'SAMPLE — Mock Ziyarat (not a real rate)',
              route: 'Makkah',
              currency: 'SAR'),
        ];
    }
  }
}

/// Live masters source — implemented against the deploy-gated additive
/// `masters` script action (contract §7.5) and, in the web-native
/// programme, the native `quotationMasters` gateway action (same wire
/// shape: `{kind}` → `{rows}`). Until an engine serves it the sheet
/// channel answers "unsupported action" and this maps it to the
/// deploy-gated message; it never invents rows and never falls back
/// to the mock by itself (the labelled fallback is
/// [FallbackQuotationMastersSource]).
class LiveQuotationMastersSource implements QuotationMastersSource {
  const LiveQuotationMastersSource(this.transport);

  final QuotationTransport transport;

  @override
  bool get isMock => false;

  @override
  Future<List<MasterRow>> fetch(MasterKind kind) async {
    // Batch 3 mapping (transport/ziyarat picker): the workbook keeps
    // TRANSPORT and ZIYARAT as two masters (S1 §20/§21) and the
    // native store keeps both kinds for migration fidelity, but the
    // wizard's Transport & Ziyarat block is ONE picker
    // (QuotationType sections 'T'). So a Dart `transport` fetch
    // merges the two server kinds — transport rows first, then
    // ziyarat, each in stored order — all tagged MasterKind.transport
    // (they are picked into TransportLine either way). Every other
    // Dart kind maps 1:1 to its server kind.
    final serverKinds = kind == MasterKind.transport
        ? const ['transport', 'ziyarat']
        : [kind.name];
    final out = <MasterRow>[];
    for (final serverKind in serverKinds) {
      out.addAll(await _fetchServerKind(kind, serverKind));
    }
    return out;
  }

  Future<List<MasterRow>> _fetchServerKind(
      MasterKind kind, String serverKind) async {
    late final Map<String, dynamic> result;
    try {
      result = await transport.call('quotationMasters', {'kind': serverKind});
    } on QuotationAdapterException catch (e) {
      if (e.message.contains('unsupported action')) {
        throw const QuotationAdapterException(
          'Masters need the approved script update — showing the local '
          'copy for now.',
          code: 'masters_deploy_gated',
        );
      }
      rethrow;
    }
    final rows = (result['rows'] as List?) ?? const [];
    return [
      for (final r in rows)
        if (r is Map<String, dynamic>) _masterRow(kind, r),
    ];
  }

  MasterRow _masterRow(MasterKind kind, Map<String, dynamic> r) {
    double asDouble(Object? v) => (v as num?)?.toDouble() ?? 0;
    return MasterRow(
      kind: kind,
      name: '${r['name'] ?? ''}',
      city: '${r['city'] ?? ''}',
      stars: '${r['stars'] ?? ''}',
      roomType: '${r['roomType'] ?? ''}',
      duration: '${r['duration'] ?? ''}',
      route: '${r['route'] ?? ''}',
      vehicle: '${r['vehicle'] ?? ''}',
      category: '${r['category'] ?? ''}',
      rateB2CAdult: asDouble(r['b2cAdult']),
      rateB2BAdult: asDouble(r['b2bAdult']),
      rateB2CChild: asDouble(r['b2cChild']),
      rateB2BChild: asDouble(r['b2bChild']),
      rateB2CInfant: asDouble(r['b2cInfant']),
      rateB2BInfant: asDouble(r['b2bInfant']),
      childInfantRule: '${r['childInfantRule'] ?? ''}',
      currency: '${r['currency'] ?? 'SAR'}',
      extraBedRateSar: asDouble(r['extraBedRateSar']),
    );
  }
}

/// Live-first masters chain (Batch 3, web-native programme): try the
/// live source; ONLY the deploy-gated signal (`masters_deploy_gated`
/// — the sheet engine does not serve masters) falls back to the
/// labelled mock. Any other failure (network, gateway) propagates
/// honestly — a real failure must never silently become sample data.
///
/// This is how the wizard runs on native masters behind the
/// server-side `QUOTATION_ENGINE` flag without the client knowing
/// the flag: sheet mode answers unsupported → mock rows, labelled
/// SAMPLE exactly as before (visible behaviour unchanged); native
/// mode answers real rows from `quotationMasters/{kind}`.
///
/// [isMock] tracks the last fetch outcome in a STATIC (the same
/// pattern as the adapter's skip counters — this class is const-
/// constructed as the adapter default, so it cannot hold mutable
/// per-instance state; each screen reads the flag right after its
/// own load, so sharing is harmless). It starts `true` — the
/// conservative label — until a live fetch actually succeeds.
class FallbackQuotationMastersSource implements QuotationMastersSource {
  const FallbackQuotationMastersSource({
    required this.live,
    this.mock = const MockQuotationMastersSource(),
  });

  final QuotationMastersSource live;
  final QuotationMastersSource mock;

  static bool _usedMock = true;

  @override
  bool get isMock => _usedMock;

  @override
  Future<List<MasterRow>> fetch(MasterKind kind) async {
    try {
      final rows = await live.fetch(kind);
      _usedMock = false;
      return rows;
    } on QuotationAdapterException catch (e) {
      if (e.code == 'masters_deploy_gated') {
        _usedMock = true;
        return mock.fetch(kind);
      }
      rethrow;
    }
  }
}

/// Where the list reads from. The default reads the Firestore
/// `quotations` mirror (server-written on save). Tests inject canned rows.
abstract class QuotationListSource {
  Future<List<Map<String, dynamic>>> fetchRows();
}

/// Firestore mirror source. Rows are the mirror documents written by
/// the gateway job after a successful save — console-saved quotations
/// only (see the file header). A missing collection reads as empty.
class FirestoreQuotationListSource implements QuotationListSource {
  const FirestoreQuotationListSource();

  @override
  Future<List<Map<String, dynamic>>> fetchRows() async {
    final snap = await FirebaseFirestore.instance
        .collection('quotations')
        .orderBy('date', descending: true)
        .get();
    return [
      for (final d in snap.docs)
        {'number': d.id, ...d.data()},
    ];
  }
}

/// One saved quotation as read back for REOPEN (Step E follow-up,
/// 2026-11-28). [draft] is the full hydrated draft when the stored
/// document carries the complete payload (native engine docs); it is
/// null for summary-only mirror docs (sheet engine), where the lines
/// live in the Sheets system and cannot be loaded here — the UI must
/// say so honestly instead of opening blank fields that look saved.
class SavedQuotation {
  const SavedQuotation({
    required this.number,
    required this.draft,
    required this.status,
    required this.customer,
    required this.preparedBy,
    required this.theme,
    required this.pdfUrl,
    required this.driveFileId,
  });

  final String number;

  /// The full draft, or null when only the summary mirror exists.
  final QuotationDraft? draft;
  final QuotationStatus status;
  final String customer;
  final String preparedBy;
  final DocumentTheme theme;

  /// Stored PDF pointer ('' until a PDF is stored).
  final String pdfUrl;
  final String driveFileId;

  bool get hasFullRecord => draft != null;
}

/// Where one saved quotation document reads from. The default reads
/// the Firestore `quotations/{number}` document (the same collection
/// the list reads — full records in native mode, summary mirror in
/// sheet mode). Tests inject canned documents.
abstract class QuotationDocSource {
  Future<Map<String, dynamic>?> fetchDoc(String number);
}

/// Firestore single-document source. A missing document reads null.
class FirestoreQuotationDocSource implements QuotationDocSource {
  const FirestoreQuotationDocSource();

  @override
  Future<Map<String, dynamic>?> fetchDoc(String number) async {
    final snap = await FirebaseFirestore.instance
        .collection('quotations')
        .doc(number)
        .get();
    if (!snap.exists) return null;
    return {'number': snap.id, ...?snap.data()};
  }
}

/// The seam the wizard calls. Implemented by the ADAPTER specialist;
/// see PHASE-1-ADAPTER-CONTRACT.md §1.
/// The visible stages of a save, reported through the optional
/// `onStage` callback on [QuotationAdapter.saveQuotation] and
/// [QuotationAdapter.savePdfToDrive] so the builder can show
/// "Saving quotation… → Rendering PDF… → Storing in Drive…"
/// instead of one anonymous spinner for two gateway jobs
/// (Console UX Phase 1, item 3). Reporting only — stages never
/// change what the save does.
enum QuotationSaveStage { saving, rendering, storing }

abstract class QuotationAdapter {
  /// All quotations in the CENTRAL QUOTATION DATABASE, newest first.
  /// (Live list is the Firestore mirror until the additive `list`
  /// script action lands — see the file header. Rows that cannot be
  /// parsed are skipped, never invented, and counted in
  /// [lastListSkipped].)
  Future<List<QuotationRow>> listQuotations();

  /// One saved quotation for reopening in the builder. Returns null
  /// when no document exists for [number]. When the document is a
  /// summary-only mirror (sheet engine), [SavedQuotation.draft] is
  /// null — the caller must not pretend the lines loaded.
  Future<SavedQuotation?> getQuotation(String number);

  /// One master tab's rows, in workbook order.
  Future<List<MasterRow>> getMasters(MasterKind kind);

  /// Confirmed bookings (MFLY-BKG-YYYY-NNNN), newest first.
  Future<List<AdminBooking>> listBookings();

  /// Save a full draft. The adapter owns the web-app calls (`next` then
  /// `upsert`); the returned number is the real issued `MFLY-` number.
  /// Pass [retryQuotationNo] (from a previous failure's `issuedNumber`)
  /// to retry the SAME number after an `upsert` failure — never a
  /// second number for the same quotation. After the save lands, the
  /// PDF is rendered LOCALLY from the draft and stored via
  /// `quotationPdfStore` (D-09); a render/store failure leaves the save
  /// standing with [QuotationSaveResult.pdfError] set. [onStage], when
  /// given, is called as each stage begins (saving → rendering →
  /// storing) for progress display only.
  Future<QuotationSaveResult> saveQuotation(QuotationDraft draft,
      {String? retryQuotationNo,
      void Function(QuotationSaveStage stage)? onStage});

  /// Same save, for a pre-assembled contract-§3 JSON map. Saves ONLY —
  /// no PDF is rendered or stored (a JSON map has no draft to render
  /// from). Callers that need the Drive PDF use [saveQuotation] or
  /// [savePdfToDrive].
  Future<QuotationSaveResult> saveQuotationJson(
      Map<String, dynamic> quotationJson,
      {DocumentTheme theme = DocumentTheme.premium,
      String? retryQuotationNo});

  /// Render the saved quotation's PDF LOCALLY (D-09) in the selected
  /// theme from [draft] and store it in the workspace's Drive PDF folder
  /// via `quotationPdfStore`. Requires a saved quotation number:
  /// [quotationNo] is authoritative — the draft's header may not carry
  /// it yet. The rendered document is the real one (no SAMPLE banner:
  /// it is built with the saved number — see
  /// [buildQuotationDocumentFromDraft]). [onStage], when given, is
  /// called as each stage begins (rendering → storing) for progress
  /// display only.
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  });

  /// Issue a price-free voucher (`MFLY-VCH-YYYY-NNNN`) for a quotation.
  /// [carriesAmounts] must be false — the caller proves the view-model
  /// is price-free (see `VoucherDocument.issue`); a true value refuses
  /// BEFORE any call, mirroring the web app's rule.
  Future<QuotationVoucherResult> issueVoucher(
      {required String quotationNo,
      required VoucherScope scope,
      required bool carriesAmounts});

  /// Change a quotation's status. A confirmed-family status creates (or
  /// finds) the `MFLY-BKG-` booking; [QuotationStatusResult.bookingNo]
  /// carries it.
  Future<QuotationStatusResult> changeStatus(
      {required String quotationNo, required QuotationStatus status});

  /// True while masters come from the labelled mock (live read is
  /// deploy-gated). The UI must say so.
  bool get mastersIsMock;

  /// Rows skipped by the last [listQuotations] / [listBookings] call
  /// (unparseable — never silently invented, never silently dropped).
  int get lastListSkipped;
  int get lastBookingsSkipped;
}

/// D-09 — builds the renderable [QuotationDocument] from a saved draft.
///
/// Pure mapping over the same wiring the builder's preview uses
/// ([buildQuotationSections] / [buildQuotationPricing]), so the stored
/// PDF and the preview download are the same document. [quotationNo]
/// is the saved number the gateway just issued — it is stamped onto a
/// copy of the draft header, which is what turns the document real
/// (`isSample: false`, no SAMPLE banner). [theme] overrides
/// [draft.theme] when the caller passes it (the builder's explicit
/// theme); otherwise the draft's theme is used. Terms / included /
/// excluded come from the admin's document settings when the caller
/// supplies them (the adapter loads `settings/docs`); empty when not
/// supplied — the renderers hide empty lists, exactly like the preview
/// does with no settings.
QuotationDocument buildQuotationDocumentFromDraft(
  QuotationDraft draft, {
  required String quotationNo,
  DocumentTheme? theme,
  List<String> terms = const [],
  List<String> included = const [],
  List<String> excluded = const [],
}) {
  final header = draft.header.copyWith(quotationNo: quotationNo);
  return QuotationDocument.fromBuilder(
    theme: theme ?? draft.theme,
    language: draft.language,
    company: const DocumentCompany(),
    type: draft.type,
    header: header,
    pricing: buildQuotationPricing(
      hotels: draft.hotels,
      visas: draft.visas,
      transport: draft.transport,
      services: draft.services,
      roe: draft.roe,
      discountType: draft.discountType,
      discountValue: draft.discountValue,
      payments: draft.payments,
    ),
    sections: buildQuotationSections(
      hotels: draft.hotels,
      visas: draft.visas,
      transport: draft.transport,
      services: draft.services,
      roe: draft.roe,
    ),
    terms: terms,
    included: included,
    excluded: excluded,
    journeyTitle: _draftJourneyTitle(header),
    journeyRoute: _draftJourneyRoute(draft.transport),
  );
}

/// Journey hero lines, same derivation as the builder's `_journeyTitle`
/// / `_journeyRoute` (kept in sync by the D-09 tests — both render the
/// same document from the same draft).
String _draftJourneyTitle(QuotationHeader header) {
  final days = header.tripDays;
  final pax = header.totalPax;
  final bits = <String>[];
  if (days != null) bits.add('$days days');
  if (pax > 0) bits.add('$pax travellers');
  return bits.join(' · ');
}

String _draftJourneyRoute(List<TransportLine> transport) {
  final routes =
      transport.map((t) => t.route).where((r) => r.isNotEmpty).toList();
  return routes.isEmpty ? '' : routes.first;
}

/// The wired adapter: gateway transport + Firestore mirror list +
/// injected masters source (live-first fallback chain by default —
/// Batch 3; see [FallbackQuotationMastersSource]).
///
/// The constructor is `const` deliberately: the wizard's widgets may
/// default to `const LiveQuotationAdapter()` or fall back to a non-const
/// `LiveQuotationAdapter()` (both forms coexist at the call sites). The
/// skip counters are therefore STATIC (shared across instances) — a const
/// constructor cannot hold mutable per-instance state. In the app each
/// screen reads its count right after its own call, so sharing is
/// harmless; tests assert immediately after their call.
class LiveQuotationAdapter implements QuotationAdapter {
  const LiveQuotationAdapter({
    QuotationTransport? transport,
    QuotationListSource? listSource,
    QuotationDocSource? docSource,
    QuotationMastersSource? mastersSource,
    this._docSettingsLoader,
    this._pdfRenderer,
  })  : _transport = transport ?? const GatewayQuotationTransport(),
        _listSource = listSource ?? const FirestoreQuotationListSource(),
        _docSource = docSource ?? const FirestoreQuotationDocSource(),
        // Batch 3: the default masters source is the live-first
        // fallback chain on the gateway transport (the only
        // transport the app wires). Sheet mode → labelled mock,
        // exactly as before; native mode → real masters. Tests
        // inject `mastersSource` to control masters behaviour.
        _mastersSource = mastersSource ??
            const FallbackQuotationMastersSource(
              live: LiveQuotationMastersSource(GatewayQuotationTransport()),
            );

  final QuotationTransport _transport;
  final QuotationListSource _listSource;
  final QuotationDocSource _docSource;
  final QuotationMastersSource _mastersSource;

  /// D-09: document-settings loader (null = the Firestore default) and
  /// PDF renderer (null = the theme dispatch). Injected so tests can
  /// run the whole save flow with no Firebase and no asset bundle.
  final QuotationDocSettingsLoader? _docSettingsLoader;
  final Future<Uint8List> Function(QuotationDocument doc)? _pdfRenderer;

  static int _lastListSkipped = 0;
  static int _lastBookingsSkipped = 0;

  @override
  bool get mastersIsMock => _mastersSource.isMock;

  @override
  int get lastListSkipped => _lastListSkipped;

  @override
  int get lastBookingsSkipped => _lastBookingsSkipped;

  @override
  Future<List<QuotationRow>> listQuotations() async {
    final rows = await _listSource.fetchRows();
    final out = <QuotationRow>[];
    var skipped = 0;
    for (final r in rows) {
      final row = _quotationRow(r);
      if (row == null) {
        skipped++;
        continue;
      }
      out.add(row);
    }
    _lastListSkipped = skipped;
    return out;
  }

  @override
  Future<SavedQuotation?> getQuotation(String number) async {
    final doc = await _docSource.fetchDoc(number);
    if (doc == null) return null;
    final theme = DocumentTheme.values.firstWhere(
      (t) => t.code == _jsonString(doc['theme']),
      orElse: () => DocumentTheme.premium,
    );
    final status = QuotationStatus.values.firstWhere(
      (s) => s.label == _jsonString(doc['status']),
      orElse: () => QuotationStatus.draft,
    );
    final preparedBy = _jsonString(doc['preparedBy']);
    // The native engine stores the complete payload verbatim under
    // `quotation`; the sheet mirror does not. Only a real payload
    // hydrates a draft — a summary-only doc returns draft: null so
    // the builder can say so instead of opening blank fields.
    final payload = doc['quotation'];
    final draft = payload is Map<String, dynamic>
        ? QuotationDraft.fromJson(
            payload,
            quotationNo: number,
            theme: theme,
            preparedByFallback: preparedBy,
          )
        : null;
    return SavedQuotation(
      number: number,
      draft: draft,
      status: status,
      customer: _jsonString(doc['customer']),
      preparedBy: preparedBy,
      theme: theme,
      pdfUrl: _jsonString(doc['pdfUrl']),
      driveFileId: _jsonString(doc['driveFileId']),
    );
  }

  QuotationRow? _quotationRow(Map<String, dynamic> r) {
    final number = '${r['number'] ?? ''}';
    if (number.isEmpty) return null;
    final date = _parseDate(r['date']) ?? _parseDate(r['updatedAt']);
    if (date == null) return null;
    // Native docs carry the full payload under `quotation`; the
    // summary fields are lifted from it at write time. Fall back to
    // the payload when a summary field is missing/zero (docs written
    // before the Batch 3 totals landed, or a totals-less re-save) —
    // the list must show the real total, never a Rs 0 it can avoid.
    final payload = _jsonMap(r['quotation']);
    final payloadPricing = _jsonMap(payload['pricing']);
    final payloadTrip = _jsonMap(payload['trip']);
    QuotationType? type;
    for (final t in QuotationType.values) {
      if (t.code == '${r['type'] ?? ''}') type = t;
    }
    if (type == null) return null;
    QuotationClientType clientType = QuotationClientType.b2c;
    var clientFound = false;
    for (final c in QuotationClientType.values) {
      if (c.label == '${r['clientType'] ?? ''}') {
        clientType = c;
        clientFound = true;
      }
    }
    if (!clientFound) return null;
    QuotationStatus? status;
    for (final s in QuotationStatus.values) {
      if (s.label == '${r['status'] ?? ''}') status = s;
    }
    if (status == null) return null;
    var netTotalPkr = _jsonDouble(r['netTotalPkr']);
    if (netTotalPkr == 0) {
      netTotalPkr = _jsonDouble(payloadPricing['netTotalPkr']);
    }
    var totalPax = _jsonInt(r['totalPax']);
    if (totalPax == 0) {
      totalPax = _jsonInt(payloadTrip['adults']) +
          _jsonInt(payloadTrip['children']) +
          _jsonInt(payloadTrip['infants']);
    }
    var customer = '${r['customer'] ?? ''}';
    if (customer.isEmpty) {
      customer = _jsonString(_jsonMap(payload['customer'])['name']);
    }
    return QuotationRow(
      number: number,
      date: date,
      customer: customer,
      type: type,
      clientType: clientType,
      totalPax: totalPax,
      netTotalPkr: netTotalPkr,
      status: status,
      preparedBy: '${r['preparedBy'] ?? ''}',
      pdfUrl: _jsonString(r['pdfUrl']),
      driveFileId: _jsonString(r['driveFileId']),
      theme: DocumentTheme.values.firstWhere(
        (t) => t.code == _jsonString(r['theme']),
        orElse: () => DocumentTheme.premium,
      ),
    );
  }

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) =>
      _mastersSource.fetch(kind);

  @override
  Future<List<AdminBooking>> listBookings() async {
    final result = await _transport.call('quotationBookings', {});
    final rows = (result['bookings'] as List?) ?? const [];
    final out = <AdminBooking>[];
    var skipped = 0;
    for (final r in rows) {
      if (r is! Map<String, dynamic>) {
        skipped++;
        continue;
      }
      final booking = _adminBooking(r);
      if (booking == null) {
        skipped++;
        continue;
      }
      out.add(booking);
    }
    _lastBookingsSkipped = skipped;
    return out;
  }

  AdminBooking? _adminBooking(Map<String, dynamic> r) {
    final number = '${r['number'] ?? ''}';
    if (number.isEmpty) return null;
    final takeOff = _parseDate(r['takeOff']);
    final returnDate = _parseDate(r['returnDate']);
    // Bookings without usable dates are skipped, never invented: the
    // AdminBooking shape requires real dates.
    if (takeOff == null || returnDate == null) return null;
    QuotationType? type;
    for (final t in QuotationType.values) {
      if (t.code == '${r['type'] ?? ''}') type = t;
    }
    if (type == null) return null;
    QuotationClientType clientType = QuotationClientType.b2c;
    var clientFound = false;
    for (final c in QuotationClientType.values) {
      if (c.label == '${r['clientType'] ?? ''}') {
        clientType = c;
        clientFound = true;
      }
    }
    if (!clientFound) return null;
    QuotationStatus? status;
    for (final s in QuotationStatus.values) {
      if (s.label == '${r['status'] ?? ''}') status = s;
    }
    if (status == null) return null;
    return AdminBooking(
      number: number,
      quotationNo: '${r['quotationNo'] ?? ''}',
      customer: '${r['customer'] ?? ''}',
      type: type,
      clientType: clientType,
      totalPax: (r['totalPax'] as num?)?.toInt() ?? 0,
      takeOff: takeOff,
      returnDate: returnDate,
      status: status,
    );
  }

  @override
  Future<QuotationSaveResult> saveQuotation(QuotationDraft draft,
      {String? retryQuotationNo,
      void Function(QuotationSaveStage stage)? onStage}) async {
    onStage?.call(QuotationSaveStage.saving);
    final saved = await saveQuotationJson(draft.toJson(),
        theme: draft.theme, retryQuotationNo: retryQuotationNo);
    // D-09: the server no longer renders the PDF. Render it LOCALLY
    // from the draft the wizard already holds, then store the bytes
    // in Drive. A render or store failure after a landed save is a
    // pdfError WARNING on a successful save (contract M-3) — never a
    // failed save, never silent success. No retry here: a lost store
    // reply may already have stored the file (server `pdf_store_failed`
    // wording), so the operator re-stores from the builder button.
    try {
      final stored = await _renderAndStorePdf(
        quotationNo: saved.quotationNo,
        theme: draft.theme,
        draft: draft,
        onStage: onStage,
      );
      return QuotationSaveResult(
        quotationNo: saved.quotationNo,
        pdfUrl: stored.pdfUrl,
        driveFileId: stored.driveFileId,
        snapshotId: saved.snapshotId,
      );
    } on QuotationAdapterException catch (e) {
      return QuotationSaveResult(
        quotationNo: saved.quotationNo,
        snapshotId: saved.snapshotId,
        pdfError: e.message,
      );
    } catch (_) {
      return QuotationSaveResult(
        quotationNo: saved.quotationNo,
        snapshotId: saved.snapshotId,
        pdfError: 'The PDF could not be rendered on this device. '
            'Tap Save PDF to Drive to try again.',
      );
    }
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
      Map<String, dynamic> quotationJson,
      {DocumentTheme theme = DocumentTheme.premium,
      String? retryQuotationNo}) async {
    final params = <String, dynamic>{
      'quotation': quotationJson,
      'theme': theme.code,
      if (retryQuotationNo != null && retryQuotationNo.isNotEmpty)
        'quotationNo': retryQuotationNo,
    };
    final result = await _transport.call('quotationSave', params);
    final number = '${result['quotationNo'] ?? ''}';
    if (number.isEmpty) {
      // The server reported success without a number: that is a broken
      // contract, never a success to display.
      throw const QuotationAdapterException(
        'The quotation system answered without a number — nothing was '
        'saved. Try again.',
        code: 'number_not_issued',
      );
    }
    // D-09: the server no longer renders, so `pdfUrl` / `pdfError`
    // read null on the new server. They are passed through only so an
    // old deploy's response still surfaces; [saveQuotation] ignores
    // them and renders locally instead.
    return QuotationSaveResult(
      quotationNo: number,
      pdfUrl: result['pdfUrl'] as String?,
      driveFileId: result['driveFileId'] as String?,
      snapshotId: result['snapshotId'] as String?,
      pdfError: result['pdfError'] as String?,
    );
  }

  /// D-09: render the draft's PDF locally and store it in Drive.
  /// Throws [QuotationAdapterException] on render or store failure —
  /// the caller ([saveQuotation]) turns it into a pdfError warning;
  /// [savePdfToDrive] lets it surface as the export error.
  Future<QuotationPdfResult> _renderAndStorePdf({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    onStage?.call(QuotationSaveStage.rendering);
    final settings = await _loadDocSettings();
    final doc = buildQuotationDocumentFromDraft(
      draft,
      quotationNo: quotationNo,
      theme: theme,
      terms: loadQuotationTerms(settings, draft.language),
      included: loadIncluded(settings),
      excluded: loadExcluded(settings),
    );
    await _ensureRenderFonts();
    final Uint8List bytes;
    try {
      bytes = await (_pdfRenderer ?? renderQuotationPdf)(doc);
    } catch (_) {
      throw const QuotationAdapterException(
        'The PDF could not be rendered on this device. '
        'Tap Save PDF to Drive to try again.',
        code: 'pdf_render_failed',
      );
    }
    if (bytes.isEmpty || !_isPdf(bytes)) {
      throw const QuotationAdapterException(
        'The PDF could not be rendered on this device — the render '
        'returned no PDF. Tap Save PDF to Drive to try again.',
        code: 'pdf_render_failed',
      );
    }
    onStage?.call(QuotationSaveStage.storing);
    return _storePdf(quotationNo: quotationNo, theme: theme, bytes: bytes);
  }

  /// D-09: store already-rendered PDF bytes in the workspace Drive
  /// folder via gateway `quotationPdfStore` (server `storePdf`). The
  /// server validates the payload (`invalid_pdf` on bad bytes) and
  /// returns the Drive link. Never retries: a lost reply may already
  /// have stored the file.
  Future<QuotationPdfResult> _storePdf({
    required String quotationNo,
    required DocumentTheme theme,
    required Uint8List bytes,
  }) async {
    final result = await _transport.call('quotationPdfStore', {
      'quotationNo': quotationNo,
      'theme': theme.code,
      'pdfBase64': base64Encode(bytes),
      'fileName': '$quotationNo.pdf',
    });
    final pdfUrl = '${result['pdfUrl'] ?? ''}';
    final driveFileId = '${result['driveFileId'] ?? ''}';
    if (pdfUrl.isEmpty) {
      throw const QuotationAdapterException(
        'The PDF could not be stored — no Drive link was returned. '
        'Check the Drive PDF folder before storing again.',
        code: 'pdf_store_failed',
      );
    }
    return QuotationPdfResult(pdfUrl: pdfUrl, driveFileId: driveFileId);
  }

  /// D-09: document settings for the local render. Injected in tests;
  /// the Firestore default returns null before initialisation and on
  /// any read failure (render with empty terms, like the preview).
  ///
  /// M-12: a FAILED load must not be silent — the stored PDF would
  /// go out without the saved terms/included/excluded and nobody
  /// would know until a customer did. The save still never fails
  /// over settings (render with empty terms), but the operator is
  /// told, in the same plain words as the font fallback below.
  Future<Map<String, dynamic>?> _loadDocSettings() async {
    final load = _docSettingsLoader ?? _defaultDocSettingsLoader;
    try {
      return await load();
    } catch (_) {
      showRootSnack(
          'The document settings could not be loaded, so this PDF '
          'was made without the saved terms. Check Settings, then '
          'save the PDF to Drive again.',
          error: true);
      return null;
    }
  }

  /// D-09: the renderers fall back to the pdf package's built-in
  /// fonts when [DocPdfFonts.init] never ran (documented in
  /// document_pdf_fonts.dart). Try to load the bundled brand fonts
  /// first — the stored PDF should match the preview — but a missing
  /// asset bundle must never fail a save: fall through to the
  /// built-in fonts.
  Future<void> _ensureRenderFonts() async {
    if (DocPdfFonts.ready) return;
    try {
      await DocPdfFonts.init(
        (name) => rootBundle
            .load('assets/pdf/$name')
            .then((d) => d.buffer.asUint8List()),
      );
    } catch (_) {
      // Built-in font fallback (see above) — keep going, but say so
      // once: a silent fallback renders Urdu in Helvetica (no Arabic
      // glyphs) and nobody finds out until a customer does.
      if (!DocPdfFonts.fallbackWarned) {
        DocPdfFonts.markFallbackWarned();
        showRootSnack(
            'Brand fonts could not be loaded, so PDFs are using '
            'fallback fonts. Urdu text may not render correctly.',
            error: true);
      }
    }
  }

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    return _renderAndStorePdf(
      quotationNo: quotationNo,
      theme: theme,
      draft: draft,
      onStage: onStage,
    );
  }

  @override
  Future<QuotationVoucherResult> issueVoucher(
      {required String quotationNo,
      required VoucherScope scope,
      required bool carriesAmounts}) async {
    // Defence in depth, before any call: the web app refuses amounts
    // too, but a refused voucher must never reach numbering at all.
    if (carriesAmounts) {
      throw const QuotationAdapterException(
        'Vouchers cannot carry prices — refused before numbering '
        '(mirrors the web app rule).',
        code: 'voucher_amount_local',
      );
    }
    final result = await _transport.call('quotationVoucher', {
      'quotationNo': quotationNo,
      'scope': scope.label,
    });
    final voucherNo = '${result['voucherNo'] ?? ''}';
    if (voucherNo.isEmpty) {
      throw const QuotationAdapterException(
        'The quotation system did not return a voucher number.',
        code: 'voucher_failed',
      );
    }
    return QuotationVoucherResult(
      quotationNo: quotationNo,
      voucherNo: voucherNo,
      scope: scope,
      pdfUrl: result['pdfUrl'] as String?,
    );
  }

  @override
  Future<QuotationStatusResult> changeStatus(
      {required String quotationNo, required QuotationStatus status}) async {
    final result = await _transport.call('quotationStatus', {
      'quotationNo': quotationNo,
      'status': status.label,
    });
    // L4: report the status the SERVER confirmed, not just the one
    // requested. When the reply carries a status label, it wins;
    // older deploys that don't echo one keep the requested value
    // (the call itself succeeded, which is the confirmation).
    var confirmed = status;
    for (final s in QuotationStatus.values) {
      if (s.label == '${result['status'] ?? ''}') confirmed = s;
    }
    return QuotationStatusResult(
      quotationNo: quotationNo,
      status: confirmed,
      bookingNo: result['bookingNo'] as String?,
      bookingError: result['bookingError'] as String?,
    );
  }
}

/// Placeholder until the real adapter lands: every call fails with a
/// plain-words message. The wizard shows the message and never claims
/// a save or a load happened.
class UnconnectedQuotationAdapter implements QuotationAdapter {
  const UnconnectedQuotationAdapter();

  static const _message =
      'The quotation system is not connected yet. Your work is still '
      'on this screen — nothing was saved. Try again later.';

  @override
  bool get mastersIsMock => true;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;

  @override
  Future<List<QuotationRow>> listQuotations() async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<SavedQuotation?> getQuotation(String number) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<List<AdminBooking>> listBookings() async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<QuotationSaveResult> saveQuotation(QuotationDraft draft,
      {String? retryQuotationNo,
      void Function(QuotationSaveStage stage)? onStage}) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<QuotationSaveResult> saveQuotationJson(
      Map<String, dynamic> quotationJson,
      {DocumentTheme theme = DocumentTheme.premium,
      String? retryQuotationNo}) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<QuotationVoucherResult> issueVoucher(
      {required String quotationNo,
      required VoucherScope scope,
      required bool carriesAmounts}) async {
    throw const QuotationAdapterException(_message);
  }

  @override
  Future<QuotationStatusResult> changeStatus(
      {required String quotationNo, required QuotationStatus status}) async {
    throw const QuotationAdapterException(_message);
  }
}
