/// Suppliers: who MavensFly buys from, and how a request reaches them.
library;

/// A supplier, with a dedicated Google Sheet connection.
///
/// This was `HotelVendor` in `hotelVendors`, and the name was load-bearing
/// in the wrong direction: the same people supply transport, Ziyarat, air
/// tickets and ground handling, and a class called HotelVendor is how a
/// generic procurement engine quietly becomes a hotel one again.
///
/// The collection is `vendors`. `hotelVendors` is left in place and is
/// migrated by Admin → Procurement → "Migrate vendors" — see
/// [AdminRepo.migrateVendors]. Nothing deletes the old collection.
/// True when a stamped vendor error describes a transport-level abort
/// (status 0, AbortError, reset/timeout) rather than a confirmed sheet
/// failure. Such an error is OUR side of the wire flaking — Apps Script
/// answers roughly 1 in 6 calls that way on a bad minute — and the
/// desk must render it as "unknown — retrying", never as the vendor's
/// fault. Covers values stamped before the server learned to file
/// these under lastTransient.
bool isTransientVendorError(String e) =>
    RegExp(r'\b0: AbortError|readQuotes 0:|AbortError|fetch failed|'
            r'network|ECONNRESET|ETIMEDOUT|operation was aborted',
        caseSensitive: false)
        .hasMatch(e);

class Vendor {
  const Vendor({
    this.id = '',
    this.service = 'hotel',
    this.services = const [],
    this.servicesFieldPresent = false,
    required this.name,
    this.contact = '',
    this.phone = '',
    this.email = '',
    this.driveFolderUrl = '',
    this.dept = '',
    this.priority = 0,
    this.sheetUrl = '',
    this.sheetWebhookUrl = '',
    this.notifyWhatsApp = true,
    this.whatsappVerified = false,
    this.sheetId = '',
    this.gid = '',
    this.enabled = true,
    this.quotesCount = 0,
    this.acceptedCount = 0,
    this.lastSyncAt,
    this.lastTabSyncAt,
    this.lastGatewayAttemptAt,
    this.lastGatewayAction = '',
    this.syncHealthy = true,
    this.lastSyncError = '',
    this.lastError = '',
    this.tokenOk = true,
    this.notifyOnQuote,
    this.tier = 'standard',
    this.includeInFanout = true,
    this.usualCurrency = '',
  });

  final String id;

  /// Which desk this vendor supplies: hotel | transport | flight.
  ///
  /// Kept because every existing vendor document carries it. [services]
  /// supersedes it; this is the fallback when that is empty.
  final String service;

  /// Every service this vendor can quote for.
  ///
  /// The desk was built when there were three of them. The site now takes
  /// requests for Umrah, Hajj, visas, tours, group tickets and air
  /// tickets as well, and a supplier is rarely a supplier of exactly one
  /// thing — the transport vendor who also does Ziyarat, the ticketing
  /// agent who also handles group fares. A single-value field forced
  /// duplicate vendor records to express that, and duplicate records mean
  /// duplicate WhatsApps to the same person.
  final List<String> services;

  /// Whether the document CARRIES a `services` field at all. Absent
  /// (legacy record) means general-purpose match-all in the fan-out;
  /// present-but-empty means the admin unticked every service. A plain
  /// list cannot express the difference, and it is load-bearing.
  final bool servicesFieldPresent;

  /// Set to false when the shared sheet token is rotated; flipped back
  /// to true by the next successful sync from this vendor's endpoint —
  /// proof their sheet's SHARED_TOKEN was actually updated.
  final bool tokenOk;

  /// Per-vendor override of Integrations' "notify us when a vendor
  /// quotes". Null = follow the global default.
  final bool? notifyOnQuote;

  /// Preferred / Standard / Backup. The fan-out fills Preferred first up
  /// to the cap; Backup is only reached when the SLA passes with no
  /// quote in hand (server-side escalation).
  final String tier;

  /// Off keeps a supplier on the books without sending them anything —
  /// independent of [enabled], which hides them from the pipeline
  /// entirely.
  final bool includeInFanout;

  /// The currency this supplier quotes in when they leave the Currency
  /// cell empty (decision 8): `''` (not set), 'PKR', 'SAR', 'USD' or
  /// 'AED'. Not set: the desk picks the currency before the quote can be
  /// priced — an empty cell is never read as rupees. Read by the server's
  /// pull (functions/vendor-pull.js) and by the desk.
  final String usualCurrency;

  final String name;
  final String contact;

  /// WhatsApp. Every outbound message — new request, reminder, revision
  /// request — goes here, so a vendor without one hears nothing.
  final String phone;

  /// For the paper trail: contracts, rate cards, anything not urgent
  /// enough for WhatsApp.
  final String email;

  /// Where this supplier's own documents live, if the agency keeps a
  /// folder per supplier as well as the per-request archive. Shown as
  /// a link on the vendor detail panel.
  final String driveFolderUrl;

  /// Which desk owns this relationship (a Department id). Blank means
  /// no owner, which is the honest default — inventing one puts a
  /// supplier in somebody's queue without their knowing.
  final String dept;

  /// Order of preference, highest first, when two suppliers are equal.
  /// 0 means unranked, which is most of them.
  final int priority;

  /// The sheet a human opens to read quotes. Display only.
  final String sheetUrl;

  /// The Apps Script Web App that new requests are appended to.
  ///
  /// This is what makes the vendor's sheet fill itself. See
  /// tool/sheets/mavensfly-sheet-endpoint.gs for the script and the
  /// five-minute setup.
  ///
  /// It is a BEARER CREDENTIAL: whoever holds the URL can append to that
  /// sheet. It lives here because Firestore rules keep vendor documents
  /// staff-only, it is never read by the storefront, and only the Cloud
  /// Function ever posts to it. Do not surface it in any customer-facing
  /// widget.
  final String sheetWebhookUrl;

  /// Whether this vendor gets a WhatsApp on each new request. Some
  /// suppliers want the sheet only.
  final bool notifyWhatsApp;

  /// The supplier's WhatsApp number has been confirmed reachable —
  /// either through the OTP flow or an admin's manual attestation.
  /// Display/vetting only: delivery still sends to every enabled
  /// vendor with a number, because a missed verification step must not
  /// silently cut a supplier out of the fan-out.
  final bool whatsappVerified;

  final String sheetId;
  final String gid;
  final bool enabled;

  /// Lifetime counters powering the reliability score.
  final int quotesCount;
  final int acceptedCount;
  /// When the reply-PULL cron last ran against this vendor.
  final DateTime? lastSyncAt;

  /// When somebody last pressed Sync tabs. A different fact from
  /// [lastSyncAt] — the vendor list showed only the pull, so a vendor
  /// whose tabs had just been synced still read "—".
  final DateTime? lastTabSyncAt;

  /// When a gateway button was last PRESSED against this vendor, and
  /// which one.
  ///
  /// Separate from [lastTabSyncAt], which records a call that came
  /// back. The gap between them is the diagnosis: no attempt stamp at
  /// all means the press never reached the code; an attempt with no
  /// later result means the call went out and never returned. On 16
  /// August two buttons appeared to do nothing and the record showed
  /// nothing either, so those two cases could not be told apart.
  final DateTime? lastGatewayAttemptAt;
  final String lastGatewayAction;

  /// System health, owned by the gateway. NEVER conflated with
  /// [enabled], which is a commercial decision only a human makes: a
  /// failed sync used to be indistinguishable from a supplier being
  /// switched off, and a real supplier silently left every fan-out.
  final bool syncHealthy;
  final String lastSyncError;
  final String lastError;

  double get acceptanceRate =>
      quotesCount == 0 ? 0 : acceptedCount / quotesCount;

  /// Every service key this vendor answers for, with the legacy single
  /// field as the fallback. Used by the fan-out to decide who hears about
  /// a request.
  List<String> get serviceKeys =>
      services.isNotEmpty ? services : (service.isEmpty ? const [] : [service]);

  Map<String, dynamic> toMap() => {
        'service': service,
        'services': services,
        'name': name,
        'contact': contact,
        'phone': phone,
        'email': email,
        'driveFolderUrl': driveFolderUrl,
        'dept': dept,
        'priority': priority,
        'sheetUrl': sheetUrl,
        'sheetWebhookUrl': sheetWebhookUrl,
        'notifyWhatsApp': notifyWhatsApp,
        'whatsappVerified': whatsappVerified,
        'sheetId': sheetId,
        'gid': gid,
        'enabled': enabled,
        'quotesCount': quotesCount,
        'acceptedCount': acceptedCount,
        'lastSyncAt': lastSyncAt?.toUtc().toIso8601String(),
        'lastTabSyncAt': lastTabSyncAt?.toUtc().toIso8601String(),
        'lastGatewayAttemptAt':
            lastGatewayAttemptAt?.toUtc().toIso8601String(),
        'lastGatewayAction': lastGatewayAction,
        'syncHealthy': syncHealthy,
        'lastSyncError': lastSyncError,
        'lastError': lastError,
        'tokenOk': tokenOk,
        'tier': tier,
        'includeInFanout': includeInFanout,
        if (notifyOnQuote != null) 'notifyOnQuote': notifyOnQuote,
        'usualCurrency': usualCurrency,
      };

  factory Vendor.fromMap(String id, Map<String, dynamic> m) =>
      Vendor(
        id: id,
        service: m['service'] as String? ?? 'hotel',
        services: [
          for (final s in (m['services'] as List? ?? const []))
            if (s is String && s.trim().isNotEmpty) s.trim(),
        ],
        // Absent field vs empty list carry OPPOSITE meanings in the
        // fan-out (legacy match-all vs admin-unticked-everything); a
        // plain List can't tell them apart, so the distinction rides
        // along explicitly.
        servicesFieldPresent: m.containsKey('services'),
        name: m['name'] as String? ?? '',
        contact: m['contact'] as String? ?? '',
        phone: m['phone'] as String? ?? '',
        email: m['email'] as String? ?? '',
        driveFolderUrl: m['driveFolderUrl'] as String? ?? '',
        dept: m['dept'] as String? ?? '',
        priority: (m['priority'] as num?)?.toInt() ?? 0,
        sheetUrl: m['sheetUrl'] as String? ?? '',
        sheetWebhookUrl: m['sheetWebhookUrl'] as String? ?? '',
        notifyWhatsApp: m['notifyWhatsApp'] as bool? ?? true,
        whatsappVerified: m['whatsappVerified'] as bool? ?? false,
        sheetId: m['sheetId'] as String? ?? '',
        gid: m['gid'] as String? ?? '',
        enabled: m['enabled'] as bool? ?? true,
        quotesCount: (m['quotesCount'] as num?)?.toInt() ?? 0,
        acceptedCount: (m['acceptedCount'] as num?)?.toInt() ?? 0,
        tokenOk: m['tokenOk'] as bool? ?? true,
        notifyOnQuote: m['notifyOnQuote'] as bool?,
        tier: m['tier'] as String? ?? 'standard',
        includeInFanout: m['includeInFanout'] as bool? ?? true,
        usualCurrency: m['usualCurrency'] is String
            ? (m['usualCurrency'] as String).trim().toUpperCase()
            : '',
        lastSyncAt: _dateFrom(m['lastSyncAt']),
        lastTabSyncAt: _dateFrom(m['lastTabSyncAt']),
        // Absent means healthy. A vendor record written before this
        // field existed has never failed a sync, and defaulting it to
        // false would paint every existing supplier red.
        lastGatewayAttemptAt: _dateFrom(m['lastGatewayAttemptAt']),
        lastGatewayAction: m['lastGatewayAction'] as String? ?? '',
        syncHealthy: m['syncHealthy'] as bool? ?? true,
        lastSyncError: m['lastSyncError'] as String? ?? '',
        lastError: m['lastError'] as String? ?? '',
      );
}

/// A stored moment, whichever way it was written.
///
/// Most of this record is written by the client as an ISO string; the
/// gateway attempt stamp is written with a server timestamp, which comes
/// back as a Firestore Timestamp object. Reading only one of the two
/// shapes drops the value silently — and this particular value exists to
/// prove that a button was pressed, so losing it defeats the point. The
/// model stays free of a cloud_firestore import by asking the object for
/// its own toDate().
DateTime? _dateFrom(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v.toLocal();
  if (v is String) return DateTime.tryParse(v)?.toLocal();
  try {
    final d = (v as dynamic).toDate();
    if (d is DateTime) return d.toLocal();
  } catch (_) {
    // not a Timestamp; fall through
  }
  return null;
}
