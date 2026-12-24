/// The staff-only bridge to the backend API's admin routes.
///
/// The browser never holds the sheet token or the Gateway URL: the
/// signed-in admin's Firebase ID token rides in the Authorization
/// header, the server verifies it against the staff list, and the
/// server performs the Gateway call with its own credentials. See
/// server/app.js (/admin/gateway) for the whitelist.
library;

import '../core/utils/speed_log.dart';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

/// Calls one whitelisted Gateway action through the API and waits for
/// the truthful result. Throws with a readable message on failure —
/// callers surface it inline.
///
/// The route is ASYNC (DEFECT C): Apps Script legitimately takes 15s+
/// and the proxy in front of the API timed out first, answering 502 for
/// work that succeeded — so operators saw red and re-clicked. Now the
/// API answers 202 {jobId} instantly, does the work unhurried, and
/// writes the outcome to gatewayJobs/{jobId}; this function watches
/// that document. If the result has not landed inside 90s the error
/// says "still running" — it NEVER reports failure for unfinished work.
/// What a gateway action is called in the speed report.
String gatewayActionLabel(String action) => switch (action) {
      'quotationSaveJson' => 'Save quotation',
      'quotationList' => 'Load quotation list',
      'quotationGet' => 'Open quotation',
      'quotationSetStatus' => 'Change quotation status',
      '' => 'Server action',
      _ => 'Server action: $action',
    };

Future<Map<String, dynamic>> adminGateway(Map<String, dynamic> body) =>
    timed(gatewayActionLabel('${body['action'] ?? ''}'),
        () => _adminGateway(body));

Future<Map<String, dynamic>> _adminGateway(Map<String, dynamic> body) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw Exception('Sign in as staff first.');
  }
  final idToken = await user.getIdToken();
  final r = await http
      .post(
        Uri.parse('$kApiBase/admin/gateway'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $idToken',
        },
        body: json.encode(body),
      )
      .timeout(const Duration(seconds: 30));
  dynamic decoded;
  try {
    decoded = json.decode(r.body);
  } catch (_) {
    throw Exception('API answered ${r.statusCode} with no JSON.');
  }
  if (decoded is! Map || decoded['ok'] != true) {
    final why = decoded is Map ? decoded['error'] : null;
    throw Exception(why?.toString() ?? 'API error ${r.statusCode}');
  }
  final jobId = decoded['jobId'] as String?;
  // The outcome came back in the response itself (quotation actions):
  // nothing to poll for.
  final inline = decoded['job'];
  if (inline is Map && inline['status'] != 'running') {
    if (inline['status'] == 'failed') {
      throw GatewayFailure(
        inline['error']?.toString() ?? 'Gateway action failed',
        jobId: jobId,
      );
    }
    return {
      'ok': true,
      ...Map<String, dynamic>.from(inline['result'] as Map? ?? const {}),
    };
  }
  if (jobId == null) {
    // An API still answering the old synchronous contract.
    return Map<String, dynamic>.from(decoded);
  }
  // POLL with per-attempt error absorption, deliberately not a stream
  // subscription: the night this shipped, the browser's Firestore
  // Listen channel was answering 503 and every aborted subscription was
  // surfaced as "failed 0: AbortError" for deliveries that had
  // demonstrably COMPLETED. A dropped channel is not a failed job — the
  // only statements this function ever makes are the job document's own
  // status, or "still running". Transport errors just mean try again.
  // ── HOW LONG TO WAIT DEPENDS ON WHAT WAS ASKED FOR ─────────────────
  //
  // A flat 90 seconds was fine for a read and wrong for a migration.
  // Sync tabs on eight tabs legitimately runs past it, and a client that
  // stops watching does not stop the script — it just stops knowing.
  // The server now allows a migration five minutes; this waits for it,
  // and the counting strip in the admin keeps saying so out loud.
  final action = body['action']?.toString() ?? '';
  final deadline = DateTime.now().add(kGatewayWait[action] ??
      const Duration(seconds: 90));
  var wait = 300;
  while (DateTime.now().isBefore(deadline)) {
    Map<String, dynamic>? job;
    try {
      job = (await FirebaseFirestore.instance
              .doc('gatewayJobs/$jobId')
              .get()
              .timeout(const Duration(seconds: 10)))
          .data();
    } on Exception {
      // 503, abort, offline blip — absorb and re-poll. Never let a
      // channel problem masquerade as a Gateway result.
    }
    if (job != null && job['status'] != 'running') {
      if (job['status'] == 'failed') {
        // Structured failure: the message stays exactly what the job
        // recorded (existing callers read it as an Exception), and the
        // jobId lets a caller re-read the job document for the
        // structured fields the server wrote alongside it (`code`,
        // `issuedNumber` — e.g. the quotation adapter's retry path).
        throw GatewayFailure(
          job['error']?.toString() ?? 'Gateway action failed',
          jobId: jobId,
        );
      }
      return {
        'ok': true,
        ...Map<String, dynamic>.from(job['result'] as Map? ?? const {}),
      };
    }
    // Quick at first, for the actions that finish in a moment; then
    // the unhurried pace a long sheet job needs.
    await Future<void>.delayed(Duration(milliseconds: wait));
    if (wait < 1500) wait = (wait * 1.6).round().clamp(300, 1500);
  }
  throw Exception('Still running — the Gateway is taking longer than '
      'usual. It has NOT failed: check again shortly, do not re-click.');
}

/// §14 — issue (or re-fetch) the customer-facing service voucher for a
/// request, and return the link that serves it.
///
/// Synchronous, unlike [adminGateway]: there is no Apps Script in this
/// path, only a Firestore transaction and a write, so the job/poll
/// machinery would be ceremony around a sub-second call.
///
/// Idempotent on the server — the voucher number is allocated once and
/// stored, and every press after the first returns the same number and
/// the same link. A voucher whose reference changes between the email
/// and the hotel desk is worse than no voucher.
///
/// Throws [VoucherNotReady] when the booking is not far enough along,
/// carrying the list of what is missing so the desk sees what to fix
/// rather than "failed".
Future<VoucherLink> issueVoucher(String requestId) =>
    _issueVoucherAt('/admin/voucher/$requestId');

/// Booking CRM — issue (or re-fetch) the voucher for ONE COMPONENT of a
/// confirmed booking.
///
/// Per component, not per booking: an Umrah booking is a flight, two
/// hotels and a visa, the traveller needs four documents, and the Makkah
/// hotel must not be handed the Madinah one.
///
/// Same endpoint contract as [issueVoucher] and deliberately the same
/// code path — a second copy of "what a 409 means" is how one of the two
/// buttons ends up showing "failed" where the other shows what to fix.
Future<VoucherLink> issueBookingVoucher(
        String bookingNumber, String componentId) =>
    _issueVoucherAt('/admin/booking-voucher/'
        '${Uri.encodeComponent(bookingNumber)}/'
        '${Uri.encodeComponent(componentId)}');

Future<VoucherLink> _issueVoucherAt(String path) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) {
    throw Exception('Sign in as staff first.');
  }
  final idToken = await user.getIdToken();
  final r = await http.post(
    Uri.parse('$kApiBase$path'),
    headers: {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $idToken',
    },
  ).timeout(const Duration(seconds: 30));
  dynamic decoded;
  try {
    decoded = json.decode(r.body);
  } catch (_) {
    throw Exception('API answered ${r.statusCode} with no JSON.');
  }
  final map = decoded is Map
      ? Map<String, dynamic>.from(decoded)
      : <String, dynamic>{};
  if (r.statusCode == 409) {
    throw VoucherNotReady(
        ((map['blockers'] as List?) ?? const []).map((e) => '$e').toList());
  }
  if (map['ok'] != true) {
    throw Exception(map['error']?.toString() ?? 'API error ${r.statusCode}');
  }
  return VoucherLink(
    number: '${map['number'] ?? ''}',
    url: '$kApiBase${map['url'] ?? ''}',
  );
}

/// Ask the server for the next sequential invoice number
/// (`POST /admin/next-invoice-number`, gate `invoices.create`).
///
/// Returns the allocated `MF-INV-YYYYMMDD-NNNN`, or null on ANY
/// failure — no signed-in user, network error, timeout, non-200
/// (including the allocator's own 503), unreadable JSON, or a number
/// that does not match the shape the app accepts. Null is the
/// signal to fall back to the legacy client mint
/// (`newInvoiceNumber` in admin_invoices.dart): invoice creation
/// must never block on the allocator being reachable.
///
/// Synchronous like the voucher calls: one Firestore transaction
/// server-side, no job/poll machinery. [b2b] draws from the
/// separate B2B daily counter but keeps the same `MF-INV` shape.
Future<String?> nextInvoiceNumber({bool b2b = false}) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final idToken = await user.getIdToken();
    final r = await http
        .post(
          Uri.parse('$kApiBase/admin/next-invoice-number'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: json.encode({'b2b': b2b}),
        )
        .timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return null;
    final decoded = json.decode(r.body);
    if (decoded is! Map) return null;
    final number = decoded['number']?.toString() ?? '';
    // The same validator the server comment (app.js E.6) names: a
    // number outside this shape would be rejected downstream, so
    // treat it as no number rather than minting a broken document.
    if (!RegExp(r'^MF-INV-\d{8}-\d{4,}$').hasMatch(number)) {
      return null;
    }
    return number;
  } catch (_) {
    return null;
  }
}

/// Files ledger entries under the sub-heads of the chart
/// (`POST /admin/party-accounts/sync`): one party's when [partyId] is
/// given, else every entry still on a general account. Best effort.
Future<void> syncPartyAccounts({String partyId = ''}) async {
  try {
    final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
    if (idToken == null) return;
    await http
        .post(Uri.parse('$kApiBase/admin/party-accounts/sync'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: json.encode({'partyId': partyId}))
        .timeout(const Duration(seconds: 30));
  } catch (_) {}
}

/// Sales confirms an invoice: the server posts the sale to the customer
/// ledger (`POST /admin/invoice-ledger`). Null when posted; otherwise
/// the reason in plain words.
Future<String?> postInvoiceSaleOnServer(String id) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'You are signed out.';
    final idToken = await user.getIdToken();
    final r = await http
        .post(
          Uri.parse('$kApiBase/admin/invoice-ledger'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $idToken',
          },
          body: json.encode({'id': id}),
        )
        .timeout(const Duration(seconds: 12));
    final decoded = json.decode(r.body);
    if (r.statusCode == 200) return null;
    return decoded is Map && decoded['error'] != null
        ? '${decoded['error']}'
        : 'The server could not post it (${r.statusCode}).';
  } catch (_) {
    return 'The server could not be reached.';
  }
}

/// Makes the Posting Center follow this invoice as saved
/// (`POST /admin/posting/sync-invoice`, owner 21 Dec): a traveller
/// taken off the invoice goes back to Unposted there — account
/// cleared, selling amount retained — and a changed line amount
/// syncs the row. The same call puts its hotel stays and transfers on
/// Hotel check-ins and Transport dispatch (server/hotel-checkins.js).
/// Best effort: the invoice save itself never fails because of this,
/// and the reconcile preview can catch anything missed.
///
/// Answers what whoever saved is to be told: '' when all of it went
/// through, else [kBoardsBehind].
Future<String> syncPostingInvoice(String number,
    {bool deleted = false}) async {
  final String? idToken;
  try {
    idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
  } catch (_) {
    return '';
  }
  if (idToken == null || number.isEmpty) return '';
  try {
    final r = await http
        .post(Uri.parse('$kApiBase/admin/posting/sync-invoice'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: json.encode({'number': number, 'deleted': deleted}))
        .timeout(const Duration(seconds: 20));
    final answer = json.decode(r.body);
    if (r.statusCode == 200 &&
        answer is Map &&
        answer['boardsBehind'] != true) {
      return '';
    }
  } catch (_) {
    // No answer: it is not known whether they followed.
  }
  return kBoardsBehind;
}

/// Said of an invoice that is saved while its booking could not follow it.
const kBoardsBehind = 'If this invoice has a hotel or a transfer, Hotel '
    'check-ins and Transport dispatch may not show it as saved yet. Save it '
    'once more, or the daily check brings them in step.';

/// Ask the server for this quotation's customer share link
/// (`POST /admin/quotation-share/:number`, gate
/// `quotations.view`/`quotations.manage`) — the M6 Copy-link route.
///
/// The server mints (once) a 128-bit key on the quotation and returns
/// the tokenised summary URL; the number alone opens nothing. Returns
/// the absolute URL, or null on ANY failure — no signed-in user,
/// network error, timeout, non-200, unreadable JSON. Null means "no
/// link to copy": the caller says so in plain words and never copies
/// a guessed URL. Synchronous like the voucher calls.
Future<String?> quotationShareLink(String number) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return null;
    final idToken = await user.getIdToken();
    final r = await http.post(
      Uri.parse('$kApiBase/admin/quotation-share/'
          '${Uri.encodeComponent(number)}'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
    ).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return null;
    final decoded = json.decode(r.body);
    if (decoded is! Map) return null;
    final url = decoded['url']?.toString() ?? '';
    if (!url.startsWith('/quotation-view/')) return null;
    return '$kApiBase$url';
  } catch (_) {
    return null;
  }
}

/// A Gateway job that finished as `failed`.
///
/// An [Exception] whose message is exactly the job's recorded error, so
/// existing callers are unaffected — plus the `jobId`, so a caller that
/// needs the structured fields the server wrote on the job document
/// (`code`, `issuedNumber`) can re-read `gatewayJobs/{jobId}` itself.
class GatewayFailure implements Exception {
  const GatewayFailure(this.message, {this.jobId});

  final String message;
  final String? jobId;

  @override
  String toString() => message;
}

/// A voucher and the unguessable link that serves it.
class VoucherLink {
  const VoucherLink({required this.number, required this.url});

  final String number;
  final String url;
}

/// The booking is not ready to be vouched for, and these are the
/// reasons — in the order a person would fix them.
class VoucherNotReady implements Exception {
  VoucherNotReady(this.blockers);

  final List<String> blockers;

  @override
  String toString() => blockers.join(' ');
}

/// How long the admin waits for each Gateway action's job to land.
///
/// Mirrors GATEWAY_ACTION_POLICY in functions/request-fanout.js, with
/// headroom: the client must always outlast the server, or it reports
/// "still running" for work that was about to be recorded as finished.
const Map<String, Duration> kGatewayWait = {
  'syncVendorTabs': Duration(minutes: 6),
  'planMigration': Duration(minutes: 4),
  'createVendorSheet': Duration(minutes: 3),
  'verifyLayout': Duration(minutes: 2),
  'listVendorSheets': Duration(seconds: 90),
  // Server allows 60s×2 attempts for the campaign-leads read.
  'readLeadsSheet': Duration(minutes: 3),
  // Read + map + import + stamps; a big first backfill takes a while.
  'syncLeadSheet': Duration(minutes: 4),
  // Central Leads register actions (server allows 45-90s each).
  'createCentralLeadsSheet': Duration(minutes: 3),
  'setCentralLeadsSheet': Duration(seconds: 90),
  'appendCentralLead': Duration(seconds: 90),
  'updateCentralLeads': Duration(minutes: 2),
  // Quotation wiring (Phase 1, D-09): save composes next -> upsert
  // server-side; the PDF renders locally in the browser for
  // download/print (nothing uploads it — Drive storing was removed
  // 2026-12-05 and `quotationPdfStore` now only refuses, so it needs
  // no long wait and has no entry here); voucher/status are single
  // script calls; bookings/list are reads.
  'quotationSave': Duration(minutes: 6),
  'quotationList': Duration(seconds: 90),
  // Server policy allows the voucher 180s (request-fanout.js); the
  // client must outlast it or slow renders read as "still running"
  // false alarms while the server is still working (S1).
  'quotationVoucher': Duration(seconds: 210),
  'quotationStatus': Duration(seconds: 90),
  'quotationBookings': Duration(seconds: 90),
};

/// Service key → the tab name on the vendor sheet, matching
/// functions/sheet-model.js. (ASCII on purpose — these are lookup keys
/// for the API, not rendered copy.)
const Map<String, String> kServiceTabNames = {
  'hotel': 'Hotels',
  'flight': 'Air Tickets',
  'transport': 'Transport',
  'umrah': 'Umrah',
  'hajj': 'Hajj',
  'visa': 'Visas',
  'tour': 'Tours',
  'groupTicket': 'Group Tickets',
};

/// Invoices that share a number, with the ledger entries on it
/// (`GET /admin/invoice-number-duplicates`). Read-only; Accounts and
/// the CEO. Throws a sentence the screen can show.
Future<List<Map<String, dynamic>>> fetchInvoiceNumberDuplicates() async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw StateError('You are signed out.');
  final r = await http.get(
      Uri.parse('$kApiBase/admin/invoice-number-duplicates'),
      headers: {
        'Authorization': 'Bearer ${await user.getIdToken()}'
      }).timeout(const Duration(seconds: 30));
  final decoded = json.decode(r.body);
  if (r.statusCode != 200 || decoded is! Map) {
    throw StateError(decoded is Map && decoded['error'] != null
        ? '${decoded['error']}'
        : 'The list could not be loaded (${r.statusCode}).');
  }
  return [
    for (final g in (decoded['groups'] as List? ?? const []))
      if (g is Map) Map<String, dynamic>.from(g),
  ];
}
