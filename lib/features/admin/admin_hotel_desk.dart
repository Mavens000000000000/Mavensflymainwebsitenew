import 'dart:convert' show base64Decode, json;
import 'dart:typed_data' show Uint8List;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart' show parsePkr;
import '../../core/utils/export/exporter.dart';
import '../../core/utils/export/guidebook_pdf.dart';
import '../../core/utils/export/internal_costing_pdf.dart';
import '../../core/utils/export/pdf_deliver.dart';
import '../../core/utils/export/quotation_pdf.dart';
import '../../core/widgets/external_links.dart';
import '../../data/finance_providers.dart'
    show docSettingsProvider, cosAccountFor, kAccountsPayableId;
import '../../data/admin_api.dart';
import '../../data/booking_document.dart';
import '../../data/api_base.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/cms_models.dart' show Department;
import '../../data/models/permissions.dart' show staffCan;
import '../../data/models/finance_models.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/fx.dart';
import '../../data/models/margin.dart';
import '../../data/models/quote_status.dart';
import '../../data/models/rate_table.dart'
    show
        RateTable,
        formatRate,
        formatRateShort,
        isRateStale,
        kLegacyDeskRatesPath,
        kRateCurrencies,
        kRateTablePath;
import '../../data/models/vendor.dart';
import '../../data/rate_table_repo.dart'
    show legacyDeskRatesProvider, rateTableProvider, remindIfRatesStale;
import '../../data/vendor_urls.dart';
import '../procurement/desk_metrics.dart';
import '../procurement/request_intake.dart';
import '../procurement/vendor_copy.dart';
import '../procurement/new_request_dialog.dart';
import '../procurement/quote_comparison.dart';
import 'admin_delivery.dart';
import 'procurement_settings.dart';
import '../../data/models/procurement.dart';
import '../../data/models/marketing_page.dart' show MarketingPage;
import '../../data/models/sheet_connection.dart';
import '../../data/sheets/sheets_sync.dart';
import 'admin_marketing.dart' show marketingPagesProvider;
import 'admin_providers.dart';
import 'voucher_action.dart';
import 'request_state.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';
import 'widgets/app_table.dart';
import 'widgets/admin_responsive.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// HOTEL DESK — enterprise procurement dashboard.
///
/// Requests pipeline → vendor distribution (per-vendor Google Sheets) →
/// two-way quote sync → comparison with smart sort + AI recommendation →
/// approval → customer status timeline (public mirror stays in step).
/// ─────────────────────────────────────────────────────────────────────────

final hotelRequestsProvider = StreamProvider<List<HotelRequest>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('hotelRequests')
      .orderBy('createdAt', descending: true)
      .limit(400)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) HotelRequest.fromMap(d.id, d.data())
          ]);
});

/// The supplier list. Reads `vendors`.
final vendorsProvider = StreamProvider<List<Vendor>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('vendors')
      .orderBy('name')
      .snapshots()
      .map((s) => [
            for (final d in s.docs) Vendor.fromMap(d.id, d.data())
          ]);
});

/// What is still sitting in the OLD `hotelVendors` collection.
///
/// Watched only so the desk can say "you have 9 suppliers that have not
/// been moved across yet" instead of showing an empty vendor list and
/// letting someone conclude the data is gone. It is never merged into
/// [vendorsProvider]: a desk reading two collections at once is how you
/// end up editing one and distributing from the other.
final legacyVendorsProvider = StreamProvider<List<Vendor>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('hotelVendors')
      .snapshots()
      .map((s) => [
            for (final d in s.docs) Vendor.fromMap(d.id, d.data())
          ]);
});

/// Does the signed-in staffer hold [perm]?
///
/// server/app.js checks the SAME key on /admin/gateway before it will
/// do any of this: the CRM registers on `crm.edit`, everything else on
/// `procurement.manage`. The desk asked nobody, so an operator with
/// procurement.view saw every button, pressed one, and got a 403 that
/// reads like a fault. Offering a button that can only refuse is worse
/// than not offering it: it teaches people the tool is broken.
///
/// Call it from a build method — it watches, so a permission change
/// takes the button away without a reload.
bool canReach(WidgetRef ref, String perm) =>
    staffCan(ref.watch(staffSelfProvider).value, perm);

/// The agency's margin rules — `settings/margins`.
///
/// Empty means every quote is sold at the supplier's own rate, which is
/// what the desk did before this existed. The comparison flags that
/// rather than letting it pass as a decision.
/// The procurement conversion table, as functions/vendor-pull.js reads
/// it: once the owner has saved the first rates (`settings/fxRates` is
/// live, design 1.4), the rate table's market rates for costs and agency
/// ROEs for prices; until then the desk's old table
/// (`settings/currencyRates`), one number for both, as before.
///
/// Deliberately NOT called `currencyRatesProvider`:
/// lib/core/currency/app_currency.dart already exports one by that name
/// and it is a different document (`settings/currency`), lower-cased,
/// converting PKR -> foreign for the public storefront, with a different
/// number for the same currency. Crossing them would be silent.
final procurementFxProvider = StreamProvider<FxRates>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(FxRates.empty);
  }
  return _deskFxStream(FirebaseFirestore.instance);
});

/// `settings/fxRates` and `settings/currencyRates`, folded into the one
/// table the desk converts with whenever either changes: the rate table
/// once it is live, the old table before (design 3.2). Emits once both
/// have answered — a desk that converted with the old table while the
/// rate table was still on its way would show a figure for a moment
/// that the next frame takes back.
Stream<FxRates> _deskFxStream(FirebaseFirestore db) {
  final out = StreamController<FxRates>();
  Map<String, dynamic>? table;
  Map<String, dynamic>? old;
  var haveTable = false;
  var haveOld = false;
  void emit() {
    if (haveTable && haveOld && !out.isClosed) {
      final t = RateTable.fromMap(table);
      out.add(t.isLive ? FxRates.fromRateTable(t) : FxRates.fromSettings(old));
    }
  }

  final subs = <StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>[
    db.doc(kRateTablePath).snapshots().listen((d) {
      table = d.data();
      haveTable = true;
      emit();
    }, onError: out.addError),
    db.doc(kLegacyDeskRatesPath).snapshots().listen((d) {
      old = d.data();
      haveOld = true;
      emit();
    }, onError: out.addError),
  ];
  out.onCancel = () async {
    for (final s in subs) {
      await s.cancel();
    }
  };
  return out.stream;
}

/// The two writes the desk's currency buttons make (design 1.6): W6, the
/// desk's pick on one quote whose Currency cell was empty, and W5, the
/// supplier's usual currency. A provider so a test can see them.
class DeskCurrencyWrites {
  const DeskCurrencyWrites();

  /// `update`, never a merge-set: a quote that is gone stays gone.
  Future<void> pickCurrency(String quoteId, Map<String, Object?> data) =>
      FirebaseFirestore.instance
          .collection('hotelQuotes')
          .doc(quoteId)
          .update(data);

  /// `update`, so a supplier that exists only in the old `hotelVendors`
  /// collection gets no stub `vendors` document — the failure is said in
  /// words instead (design 1.5).
  Future<void> setUsualCurrency(String vendorId, String code) =>
      FirebaseFirestore.instance
          .collection('vendors')
          .doc(vendorId)
          .update({'usualCurrency': code});
}

final deskCurrencyWritesProvider =
    Provider<DeskCurrencyWrites>((ref) => const DeskCurrencyWrites());

/// A request's quotations dialog, for its widget test (design 6.2).
@visibleForTesting
Widget requestDialogForTest(String requestId) =>
    _RequestDialog(requestId: requestId);

/// The supplier dialog, for its widget test (design 6.2).
@visibleForTesting
Widget vendorDialogForTest({Vendor? existing}) =>
    _VendorDialog(existing: existing);

/// The margins dialog, for its widget test (design 6.2).
@visibleForTesting
void showMarginsDialogForTest(BuildContext context, WidgetRef ref) =>
    _AdminHotelDeskState._editMargins(context, ref);

final marginPolicyProvider = StreamProvider<MarginPolicy>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const MarginPolicy());
  }
  return _marginPolicyStream(FirebaseFirestore.instance);
});

/// `settings/margins` and `settings/serviceRegistry`, folded into one
/// policy whenever either changes — the registry's per-service Margin %
/// is a margin rule too (MarginPolicy.fromSettings says how the two
/// combine), and a desk that read only one document priced the same
/// quote differently from the server's auto-send.
Stream<MarginPolicy> _marginPolicyStream(FirebaseFirestore db) {
  final out = StreamController<MarginPolicy>();
  Map<String, dynamic>? margins;
  Map<String, dynamic>? registry;
  var haveMargins = false;
  var haveRegistry = false;
  void emit() {
    if (haveMargins && haveRegistry && !out.isClosed) {
      out.add(MarginPolicy.fromSettings(margins, registry: registry));
    }
  }

  final subs = <StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>>[
    db.doc('settings/margins').snapshots().listen((d) {
      margins = d.data();
      haveMargins = true;
      emit();
    }, onError: out.addError),
    db.doc('settings/serviceRegistry').snapshots().listen((d) {
      registry = d.data();
      haveRegistry = true;
      emit();
    }, onError: out.addError),
  ];
  out.onCancel = () async {
    for (final s in subs) {
      await s.cancel();
    }
  };
  return out.stream;
}

final hotelQuotesProvider = StreamProvider<List<VendorQuote>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  // Ordered NEWEST-first: limit() alone takes Firestore's document-id
  // order, so once the collection outgrew the cap this window would
  // have quietly become an arbitrary 2000 — old quotes in, this week's
  // out. respondedAt is written by rowToQuote on every import.
  return FirebaseFirestore.instance
      .collection('hotelQuotes')
      .orderBy('respondedAt', descending: true)
      .limit(2000)
      .snapshots()
      .map((s) => [
            for (final d in s.docs) VendorQuote.fromMap(d.id, d.data())
          ]);
});

/// Desk metrics as a derived provider: recomputed when the REQUESTS or
/// QUOTES change, not on every keystroke of the search box (the KPI
/// Builder used to re-run the whole computation inside build()).
final deskMetricsProvider = Provider<DeskMetrics>((ref) {
  final requests = ref.watch(hotelRequestsProvider).value ?? const [];
  final quotes = ref.watch(hotelQuotesProvider).value ?? const [];
  return deskMetrics(
    requests: requests,
    quotes: quotes,
    rates: ref.watch(procurementFxProvider).value ?? FxRates.empty,
  );
});

// The desk said "PKR 45,000" for the same rupee Finance called
// "Rs 45,000" one click away, and neither parenthesised a negative.
// One definition now (widgets/admin_ui.dart), aliased so the call sites
// in this 7,000-line file are untouched.
const _rs = rs;
const _dt = momentOf;

/// ── Premium pass helpers (2026-12-05) ────────────────────────────────
///
/// Display-only building blocks for the console premium standard:
/// sectioned cards with an icon header for multi-section dialogs, and
/// an inline banner whose meaning is carried by icon + text (never
/// colour alone). No behaviour lives here.
Widget _premiumSection({
  required IconData icon,
  required String title,
  String? subtitle,
  required List<Widget> children,
}) {
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: AppSpace.md),
    padding: const EdgeInsets.all(AppSpace.md),
    decoration: BoxDecoration(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: cc.line),
      boxShadow: AppShadows.e1,
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: cc.ink50,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, size: 17, color: cc.ink700),
        ),
        const SizedBox(width: AppSpace.smd),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppType.h3().copyWith(fontSize: 14)),
                if (subtitle != null)
                  Text(subtitle,
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
              ]),
        ),
      ]),
      const SizedBox(height: AppSpace.smd),
      ...children,
    ]),
  );
}

/// Inline status banner: icon + words, tinted ground. Used for errors
/// and warnings that must stay inside their dialog (a snackbar renders
/// behind the modal barrier and reads as a dead button).
Widget _inlineBanner({
  required IconData icon,
  required String text,
  required Color color,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd, vertical: AppSpace.sm),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: AppSpace.sm),
      Expanded(
        child: Text(text,
            style: AppType.bodySmall(color: color)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    ]),
  );
}

/// Tabular figures for any figure that sits in a column or stack.
TextStyle _tab(TextStyle s) =>
    s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

// ── The rates the desk converts with, in words (design 3.5, 3.6) ────────

/// The built-in rates the server's pull falls back on before the first
/// rates (functions/vendor-pull.js DEFAULT_RATES). Shown, never used:
/// the desk converts only with a stored table.
const _kBuiltInRates = <String, double>{'SAR': 74, 'USD': 278, 'AED': 76};

/// The desk's old table, as the pull reads it before the first rates:
/// "SAR 74 · USD 278 · AED 76"; a missing value shows the built-in
/// number followed by "(built-in)".
String _oldTableLine(FxRates old) => [
      for (final c in kRateCurrencies)
        if (old.rateFor(c) case final rate?)
          '$c ${formatRateShort(rate)}'
        else
          '$c ${formatRateShort(_kBuiltInRates[c]!)} (built-in)',
    ].join(' · ');

/// Whether any currency of a live table is review due (decision 2).
bool _anyReviewDue(RateTable table, DateTime now) => [
      for (final c in kRateCurrencies) ?table.rows[c],
    ].any((row) => isRateStale(row.reviewed.when, now));

/// The margins dialog's read-only "Currency rates" block: the rates in
/// force after the switch, the old table before it.
class _DeskRatesBlock extends ConsumerWidget {
  const _DeskRatesBlock();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(rateTableProvider).value;
    final old = ref.watch(legacyDeskRatesProvider).value;
    if (table == null || (!table.isLive && old == null)) {
      return const LinearProgressIndicator(minHeight: 2);
    }
    final words = AppType.bodySmall(color: cc.textSecondary);
    final figures = _tab(AppType.bodySmall(color: cc.textPrimary));
    if (!table.isLive) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
            'The desk still converts with its old table until the owner '
            'saves the first rates in Settings › Currencies and rates:',
            style: words),
        const SizedBox(height: AppSpace.xs),
        Text(_oldTableLine(old!), style: figures),
      ]);
    }
    final now = DateTime.now();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
          'Set in Settings › Currencies and rates by the owner accounts. '
          'Supplier costs use the market rate; customer prices use the '
          'agency ROE.',
          style: words),
      const SizedBox(height: AppSpace.xs),
      for (final c in kRateCurrencies)
        if (table.rows[c] case final row?)
          Text.rich(
            TextSpan(children: [
              TextSpan(
                  text: '$c ${formatRate(row.market)} cost · '
                      '${formatRate(row.agency)} price'),
              if (isRateStale(row.reviewed.when, now))
                TextSpan(
                    text: ' · review due',
                    style: TextStyle(color: cc.warning)),
            ]),
            style: figures,
          ),
    ]);
  }
}

// ── A quote's rupees, in words (design 3.6) ─────────────────────────────

/// " (incl. Rs 2,370 rate cushion)" when a price carries a rate cushion
/// (decision 7), else nothing.
String _cushionNote(Quotation q) =>
    q.cushionPkr > 0 ? ' (incl. ${_rs(q.cushionPkr)} rate cushion)' : '';

/// "SAR 1,500": the supplier's own figure in their own currency.
String _nativeAmount(QuoteCost c) =>
    '${c.currency} ${NumberFormat('#,##0').format(c.native)}';

/// A figure worked out from the rate table: a server stamp taken after
/// the switch (only those say which rate they were taken at), or a live
/// conversion while the desk's rates are split.
bool _fromRateTable(CostInPkr c, FxRates rates) => switch (c.basis) {
      FxBasis.stamped => c.rateUsed != null,
      FxBasis.converted => rates.isSplit,
      FxBasis.native => false,
    };

/// The working under a quote tile's cost line, or null for a rupee quote
/// or one with no rupee figure: "SAR 1,500 × 74.92 = Rs 112,380 cost · ×
/// 76.50 = Rs 114,750 price before margin"; for a stamp taken before the
/// switch, "SAR 1,500 = Rs 111,000 cost (converted when the quote
/// arrived)". The rates are the desk's at the moment it draws.
@visibleForTesting
String? deskWorkingLine(QuoteCost cost, QuoteCost base, FxRates rates) {
  if (cost is! CostInPkr || cost.basis == FxBasis.native) return null;
  final rate = cost.rateUsed;
  if (rate == null) {
    return '${_nativeAmount(cost)} = ${_rs(cost.pkr)} cost (converted when '
        'the quote arrived)';
  }
  final fmt = _fromRateTable(cost, rates) ? formatRate : formatRateShort;
  final costPart =
      '${_nativeAmount(cost)} × ${fmt(rate)} = ${_rs(cost.pkr)} cost';
  final baseRate = base is CostInPkr ? base.rateUsed : null;
  if (base is! CostInPkr || baseRate == null) return costPart;
  return '$costPart · × ${fmt(baseRate)} = ${_rs(base.pkr)} price before '
      'margin';
}

/// The customer's price a quote tile shows, prints and sends: for the
/// quote the request was approved on, the request's own `sellingPkr` —
/// the figure every customer message sends — else the comparison's
/// selling price at the rates in force.
@visibleForTesting
int deskCustomerPkr(HotelRequest r, VendorQuote q, QuoteInsight? insight) =>
    q.id == r.selectedQuoteId && r.sellingPkr > 0
        ? r.sellingPkr
        : (insight?.quotation.sellingPkr ?? q.rate);

/// Why the desk will not approve this quote now, or null. [fx] is the
/// conversion table's current value: null while it is still loading, or
/// after a failed read with no earlier value — approving against an
/// empty table would refuse every foreign quote with the wrong reason,
/// or worse, price one with no rate behind it.
@visibleForTesting
String? approvalRefusal(VendorQuote q, FxRates? fx) {
  if (fx == null) {
    return 'Cannot approve yet — the rates are still loading. Try again.';
  }
  final cost = costOf(q, fx);
  if (cost is CostUnknown) return 'Cannot approve — ${cost.message}';
  if (priceBaseOf(q, fx) is CostUnknown) {
    return 'Cannot approve — there is no agency ROE for ${quoteCurrency(q)}. '
        'Ask the owner to set it in Settings › Currencies and rates.';
  }
  return null;
}

/// What the vendor bill's description says about the conversion: " — SAR
/// 1,500 × 74.92 market rate" for a figure from the rate table; " — SAR
/// 1,500 × 74 (old desk table)" for a live conversion with the old table
/// before the switch; " — SAR 1,500 (converted when the quote arrived)"
/// for a stamp taken before the switch, whose rate is not ours to claim;
/// nothing for a rupee quote.
@visibleForTesting
String billConversionNote(CostInPkr cost, FxRates rates) {
  if (cost.basis == FxBasis.native) return '';
  final rate = cost.rateUsed;
  if (rate != null && _fromRateTable(cost, rates)) {
    return ' — ${_nativeAmount(cost)} × ${formatRate(rate)} market rate';
  }
  if (rate != null && cost.basis == FxBasis.converted) {
    return ' — ${_nativeAmount(cost)} × ${formatRateShort(rate)} (old desk '
        'table)';
  }
  return ' — ${_nativeAmount(cost)} (converted when the quote arrived)';
}

/// The approval's private costing keys after `costPkr`, `marginPkr`,
/// `marginSource` and `at`: the rate cushion, the supplier's own figure,
/// and — for a foreign quote — the table it was converted with, and the
/// market rate and agency ROE when that is the rate table. Steps 2-4
/// read them (design 9).
@visibleForTesting
Map<String, Object> approvalCostingKeys({
  required CostInPkr cost,
  required CostInPkr base,
  required Quotation priced,
  required FxRates rates,
}) {
  final fromTable = _fromRateTable(cost, rates);
  return {
    'cushionPkr': priced.cushionPkr,
    'currency': cost.currency,
    'amountFx': cost.native,
    if (cost.currency != 'PKR') 'fxTable': fromTable ? 'fxRates' : 'legacy',
    if (fromTable && cost.rateUsed != null) 'fxMarket': cost.rateUsed!,
    if (fromTable && base.rateUsed != null) 'fxRoe': base.rateUsed!,
  };
}

/// The comparison's one read-only line at the top: the rates the figures
/// below were worked out with (design 3.6).
class _RatesInForceLine extends ConsumerWidget {
  const _RatesInForceLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final table = ref.watch(rateTableProvider).value;
    final old = ref.watch(legacyDeskRatesProvider).value;
    if (table == null || (!table.isLive && old == null)) {
      return const SizedBox.shrink();
    }
    final style = _tab(AppType.bodySmall(color: cc.textSecondary)
        .copyWith(fontSize: 12));
    if (!table.isLive) {
      return Text(
          "Rates in force (PKR for 1, the desk's old table): "
          '${_oldTableLine(old!)}.',
          style: style);
    }
    final parts = [
      for (final c in kRateCurrencies)
        if (table.rows[c] case final row?)
          '$c ${formatRate(row.market)} cost · '
              '${formatRate(row.agency)} price',
    ];
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'Rates in force (PKR for 1): ${parts.join('; ')}.'),
        if (_anyReviewDue(table, DateTime.now()))
          TextSpan(text: ' Review due.', style: TextStyle(color: cc.warning)),
      ]),
      style: style,
    );
  }
}

/// Advances a request's status, appends the timeline event, and keeps
/// the customer-facing mirror in step. One choke point = no drift.
///
/// Pass [audit] — `ref.read(adminRepoProvider)` — from anywhere a person
/// triggered the move. Every status change on a request is a decision
/// somebody made about somebody's money, and the audit entry records who,
/// which reference, and what the status was before. A background caller
/// (the sheet sync) leaves it null: the timeline still records the event,
/// but there is no staff member to attribute it to and inventing one
/// would be worse than the gap.
///
/// [confirmedRatePkr] is the FINAL selling price the desk confirmed. It
/// used to travel only in [mirrorExtra], onto the public tracker — so
/// the tracker said "FINAL CONFIRMED RATE PKR 190,000 — Book Now" while
/// the quotation PDF the customer had been sent (rebuilt from the
/// request on every open) and "Email quotation" both still said
/// 185,000: every customer document reads `sellingPkr` first, and
/// nothing wrote the confirmed rate onto the request. It is written as
/// the request's selling price here, which also bumps the quotation's
/// revision, so every render agrees with the tracker.
Future<void> advanceHotelRequest(
  HotelRequest r,
  RequestStatus to, {
  String note = '',
  String? selectedQuoteId,
  int? confirmedRatePkr,
  Map<String, dynamic> mirrorExtra = const {},
  AdminRepo? audit,
}) async {
  final db = FirebaseFirestore.instance;
  await db.collection('hotelRequests').doc(r.id).update({
    'status': to.id,
    ...?(selectedQuoteId == null
        ? null
        : {'selectedQuoteId': selectedQuoteId}),
    ...?(confirmedRatePkr == null
        ? null
        : {
            'confirmedRatePkr': confirmedRatePkr,
            'sellingPkr': confirmedRatePkr,
          }),
    'timeline': FieldValue.arrayUnion([
      StatusEvent(status: to.id, at: DateTime.now(), note: note).toMap()
    ]),
  });
  await db.collection('hotelRequestStatus').doc(r.number).set({
    'status': to.id,
    'hotel': r.hotelName.isEmpty ? r.city : r.hotelName,
    'city': r.city,
    ...?(confirmedRatePkr == null
        ? null
        : {'confirmedRatePkr': confirmedRatePkr}),
    ...mirrorExtra,
    'updatedAt': DateTime.now().toUtc().toIso8601String(),
  }, SetOptions(merge: true));
  await audit?.logChange(
    action: 'status',
    summary: note.isEmpty ? '${r.number} › ${to.label}' : note,
    requestRef: r.number,
    field: 'status',
    from: r.status.label,
    to: to.label,
  );
}

/// Vendor-sheet contract: header row must contain these columns (any
/// order, extra columns ignored): Request No, Available, Rate,
/// Currency, Room Type, Meal Plan, Notes, Validity.
Future<(int updated, String? error)> syncVendorSheet(
  Vendor vendor,
  List<HotelRequest> requests,
  SheetsSyncService sheets,
) async {
  // GATEWAY-MANAGED SHEETS ARE NEVER READ OVER CSV.
  //
  // The legacy manual sync fetches a sheet's public CSV export. A
  // gateway-managed sheet is deliberately PRIVATE — each vendor gets
  // per-email Editor access and quotes come back through the five-minute
  // server pull — so that fetch 404s, and the desk showed the vendor a
  // red "Make sure it is shared as 'Anyone with the link can view'".
  // That message asks the operator to publish a sheet full of supplier
  // pricing to the open web in order to silence an error that is not
  // real. A vendor with a sheetId and no legacy webhook is on the
  // Gateway; there is nothing here to sync.
  if (vendor.sheetId.isNotEmpty && vendor.sheetWebhookUrl.trim().isEmpty) {
    return (0, null);
  }
  try {
    final rows = await sheets.fetchRows(SheetConnection(
      name: vendor.name,
      sheetUrl: vendor.sheetUrl,
      sheetId: vendor.sheetId,
      gid: vendor.gid,
    ));
    if (rows.isEmpty) return (0, await _noteVendor(vendor, 'Sheet is empty'));
    final headers = [
      for (final h in rows.first) h.trim().toLowerCase()
    ];
    int col(List<String> names) => headers.indexWhere(
        (h) => names.any((n) => h.contains(n)));
    final cReq = col(['request']);
    final cAvail = col(['avail']);
    final cRate = col(['rate', 'price']);
    final cCur = col(['currency']);
    final cRoom = col(['room']);
    final cMeal = col(['meal']);
    final cNotes = col(['note']);
    final cValid = col(['valid']);
    if (cReq < 0) {
      // A MIGRATED sheet's first tab is START HERE (the Gateway's
      // instructions page), so this reader — which only understands the
      // old single-tab layout — used to stamp a scary "No Request No
      // column" error on a perfectly healthy vendor the moment their
      // tabs were created. Recognise the Gateway layout and say what is
      // actually true: the server pull owns this sheet now.
      final joined = headers.join(' ');
      if (joined.contains('mavensfly') ||
          joined.contains('how this sheet works')) {
        return (
          0,
          await _noteVendor(
              vendor,
              'Gateway-managed sheet — quotes arrive through the '
              'server pull automatically; this manual sync does not '
              'apply.'),
        );
      }
      return (
        0,
        await _noteVendor(
            vendor,
            'No "Request No" column. Found: '
            '${headers.where((h) => h.isNotEmpty).take(8).join(', ')}'),
      );
    }
    final byNumber = {for (final r in requests) r.number: r};
    final db = FirebaseFirestore.instance;
    var updated = 0;
    final skippedRates = <String>[];
    String cell(List<String> row, int i) =>
        i >= 0 && i < row.length ? row[i].trim() : '';
    for (final row in rows.skip(1)) {
      final number = cell(row, cReq).toUpperCase();
      final request = byNumber[number];
      if (request == null) continue;
      final availText = cell(row, cAvail).toLowerCase();
      final rateRaw = cell(row, cRate);
      if (availText.isEmpty && rateRaw.isEmpty) continue; // no answer yet
      // The sheet's rate goes through parsePkr, the spreadsheet-cell
      // parser: "185,000.00" reads as 185000. The old code stripped
      // every non-digit first, so that same cell landed as 18500000 —
      // a hundred times the supplier's price, written as their quote.
      // A rate the parser cannot read (real paisa, words, a typo) is
      // skipped and reported below, never written as a wrong number.
      final rate = rateRaw.isEmpty ? 0 : parsePkr(rateRaw);
      if (rate == null) {
        skippedRates.add('$number: "$rateRaw"');
        continue;
      }
      // A blank cell stays blank: it is not rupees (decision 8).
      final cellCurrency = cell(row, cCur).toUpperCase();
      final quote = VendorQuote(
        requestNumber: number,
        vendorId: vendor.id,
        vendorName: vendor.name,
        available: !availText.startsWith('n'),
        rate: rate,
        currency: cellCurrency,
        roomType: cell(row, cRoom),
        mealPlan: cell(row, cMeal),
        notes: cell(row, cNotes),
        validity: cell(row, cValid),
        respondedAt: DateTime.now(),
      );
      // Deterministic id: one quote per vendor per request; re-syncs
      // update in place, never duplicate.
      final quoteRef =
          db.collection('hotelQuotes').doc('${vendor.id}_$number');
      // The stored quote decides two things the row alone cannot
      // (design 3.3), the same two the server's pull decides:
      final stored = (await quoteRef.get()).data();
      final doc = quote.toMap();
      var rowCurrency = cellCurrency;
      // 1. A quote stored before step 1 (no `currencySource`: no step-1
      //    pull ever wrote one) keeps the currency it has when its cell
      //    is blank — the old code wrote 'PKR' for a blank cell, and a
      //    usual currency set on day one must not re-price it.
      if (cellCurrency.isEmpty &&
          stored != null &&
          !stored.containsKey('currencySource')) {
        doc.remove('currency');
        rowCurrency = '${stored['currency'] ?? ''}'.trim().toUpperCase();
      }
      // 2. An unchanged row keeps its stamp: the server's conversion
      //    stands while the supplier's rate and currency do ("a new rate
      //    never re-prices anything already saved"). A changed row is
      //    written with ratePkr 0 and converts afresh, as before.
      final storedRatePkr = stored?['ratePkr'];
      final storedRate = stored?['rate'];
      if (stored != null &&
          storedRatePkr is num &&
          storedRatePkr > 0 &&
          storedRate is num &&
          storedRate.toInt() == rate &&
          '${stored['currency'] ?? ''}'.trim().toUpperCase() == rowCurrency) {
        doc.remove('ratePkr');
      }
      await quoteRef.set(doc, SetOptions(merge: true));
      updated++;
      if (request.status.step <
          RequestStatus.quotationsReceived.step) {
        await advanceHotelRequest(
            request, RequestStatus.quotationsReceived,
            note: 'First quotations arrived (${vendor.name})');
      }
    }
    await db.collection('vendors').doc(vendor.id).update({
      'lastSyncAt': DateTime.now().toUtc().toIso8601String(),
      // Skipped rates are named on the vendor row, where the desk
      // reads sync health — a quote silently missing from the
      // comparison reads as "supplier never replied".
      'lastError': skippedRates.isEmpty
          ? ''
          : 'Unreadable rate skipped (not written): '
              '${skippedRates.join('; ')}',
      'quotesCount': FieldValue.increment(updated),
    });
    return (
      updated,
      skippedRates.isEmpty
          ? null
          : 'Unreadable rate skipped (not written): '
              '${skippedRates.join('; ')}',
    );
  } catch (e) {
    return (0, await _noteVendor(vendor, '$e'));
  }
}

/// Records WHY a sync did nothing, on the vendor row itself.
///
/// Three of the four ways this could fail used to return an error string
/// that was shown in a SnackBar and then vanished — no lastError, and no
/// lastSyncAt either. So a vendor whose sheet is empty, or whose header
/// row is missing "Request No", sat there reading "last sync —" with no
/// error, indefinitely, and the desk had no way to tell an unconfigured
/// vendor from a broken one from one nobody had tried yet.
///
/// Every exit now stamps the row. "Attempted at 14:20 and here is what
/// went wrong" is a diagnosis; a dash is not.
Future<String> _noteVendor(Vendor vendor, String error) async {
  if (vendor.id.isNotEmpty && FirebaseBootstrap.initialized) {
    try {
      await FirebaseFirestore.instance
          .collection('vendors')
          .doc(vendor.id)
          .update({
        'lastSyncAt': DateTime.now().toUtc().toIso8601String(),
        'lastError': error,
      });
    } catch (e) {
      // The stamp is the diagnosis the desk reads tomorrow. If IT is
      // refused, say so in the message the caller shows — a silent
      // catchError here left the row reading "last sync —" forever,
      // which is the exact blindness this function exists to end.
      return '$error (the vendor record could not be stamped either: $e)';
    }
  }
  return error;
}

/// One line a desk operator scans, in the vocabulary of the SERVICE.
///
/// The card used to say "1 room" on an air-ticket request, because the
/// desk grew up around hotels. A summary in the wrong trade's words
/// reads as a bug even when the data underneath is right.
String _requestSummary(HotelRequest r) {
  // The line itself is built by a pure function in request_intake.dart
  // so it can be asserted per service. This half's only job is to say
  // which stored values are REAL.
  //
  // It used to infer that from the value: `checkIn.year < 2000`. The
  // absent-date default is `DateTime(2000)` exactly, so the guard was
  // off by one on its own boundary and a dateless request still
  // printed "1 Jan". The model now records presence instead of us
  // trying to recognise a magic number.
  return requestSummaryLine(
    service: r.service,
    city: r.city,
    // ── NOTHING BUT A HOTEL NAME GOES IN THE HOTEL-NAME SLOT ──────
    //
    // A live request rendered as "Makkah · BB · 0 quotes". BB is the
    // meal plan. It got there through the fallback that used to live
    // on this line: with no hotel name it substituted `serviceType`,
    // which for a hotel is composed as "<category> · <meal plan>" —
    // so a request with only a meal plan filled in composed to "BB",
    // and the desk presented a board basis as the property.
    //
    // There is no substitute for a hotel name. An absent one is an
    // absent segment; the line drops it and the reader learns nothing
    // false. For every OTHER service `hotelName` genuinely holds the
    // subtype label (cabin, vehicle, visa type), which is what that
    // position means there.
    subtitle: r.hotelName,
    checkIn: r.hasCheckIn ? r.checkIn : null,
    checkOut: r.hasCheckOut ? r.checkOut : null,
    rooms: r.service == 'hotel' && r.hasRooms ? r.rooms : null,
    adults: r.hasPax ? r.adults : null,
    children: r.hasPax ? r.children : null,
    fmt: (d) => DateFormat('d MMM').format(d),
  );
}

class AdminHotelDesk extends ConsumerStatefulWidget {
  const AdminHotelDesk({super.key});

  @override
  ConsumerState<AdminHotelDesk> createState() => _AdminHotelDeskState();
}

class _AdminHotelDeskState extends ConsumerState<AdminHotelDesk> {
  String _filter = 'open';
  String _service = 'all';
  String _search = '';
  bool _syncing = false;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    // Decision 2: while a currency was last reviewed more than 7 days
    // ago, one in-app bell item a week for the owner. Written by the
    // console (once per item per session, best effort) whenever the desk
    // sees a live table that is review due.
    ref.listenManual<AsyncValue<RateTable>>(rateTableProvider, (_, next) {
      final table = next.value;
      if (table != null && table.isLive) remindIfRatesStale(table);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  // 250ms of quiet before re-filtering 400 requests — a keystroke used
  // to rebuild the whole desk per character (leads-screen pattern).
  void _setSearch(String v) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _search = v.trim().toLowerCase());
    });
  }

  static const _serviceIcons = <String, IconData>{
    'hotel': Icons.hotel_outlined,
    'transport': Icons.airport_shuttle_outlined,
    'flight': Icons.flight_takeoff,
    'umrah': Icons.mosque_outlined,
    'hajj': Icons.flag_outlined,
    'visa': Icons.approval_outlined,
    'tour': Icons.card_travel,
    'groupTicket': Icons.airplane_ticket_outlined,
    'groundHandling': Icons.support_agent,
  };

  /// The desk chips come from the service REGISTRY, not a hardcoded
  /// three: the intake accepts every ServiceCategory, so an umrah or
  /// visa request used to land on the board with no chip that could
  /// filter to it — present but unfindable. Core desks always show;
  /// the rest appear the moment a request of that service exists (or
  /// while it is the active filter, so the chip cannot vanish under
  /// your selection when the list refreshes).
  List<(String, String, IconData)> _serviceChips(
      List<HotelRequest> requests) {
    final present = {for (final r in requests) r.service};
    const core = {'hotel', 'transport', 'flight'};
    return [
      ('all', 'All desks', Icons.grid_view_rounded),
      for (final c in ServiceCategory.values)
        if (core.contains(c.id) ||
            present.contains(c.id) ||
            _service == c.id)
          (c.id, c.label, _serviceIcons[c.id] ?? Icons.category_outlined),
      // Campaign demand, separated from service demand. A promo request
      // routed to two hand-picked suppliers must not be read with the
      // same "why is nobody quoting?" instincts as a normal request sent
      // to the whole panel — and the desk had no way to tell them apart.
      ('campaign', 'Campaigns', Icons.campaign_outlined),
    ];
  }

  static const _filters = [
    ('open', 'Open'),
    ('quoted', 'Quoted'),
    ('approved', 'Approved'),
    ('done', 'Completed'),
    ('all', 'All'),
  ];

  // Every comparison is on `step`, not the enum's declaration order.
  // Cancelled carries step -1, so it is excluded from "open" and
  // "approved" by arithmetic rather than by a special case someone has to
  // remember to add.
  bool _inFilter(HotelRequest r) => switch (_filter) {
        'open' => r.status.step >= 0 &&
            r.status.step < RequestStatus.quotationsReceived.step,
        'quoted' => r.status == RequestStatus.quotationsReceived ||
            r.status == RequestStatus.partialResponse ||
            r.status == RequestStatus.underReview,
        'approved' => r.status.step >= RequestStatus.rateSelected.step &&
            r.status.step < RequestStatus.completed.step,
        'done' => r.status.isTerminal,
        _ => true,
      };

  Future<void> _syncAll() async {
    setState(() => _syncing = true);
    final vendors = (ref.read(vendorsProvider).value ?? const [])
        // Gateway-managed vendors have no manual sync: the server pull
        // owns their sheets. Including them here only produced CSV 404s.
        .where((v) =>
            v.enabled &&
            v.sheetId.isNotEmpty &&
            v.sheetWebhookUrl.trim().isNotEmpty);
    final requests = ref.read(hotelRequestsProvider).value ?? const [];
    final sheets = ref.read(sheetsSyncProvider);
    var total = 0;
    final errors = <String>[];
    for (final v in vendors) {
      final (n, err) = await syncVendorSheet(v, requests, sheets);
      total += n;
      if (err != null) errors.add('${v.name}: $err');
    }
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(errors.isEmpty
            ? 'Synced $total quotation${total == 1 ? '' : 's'} from all '
                'vendors.'
            : 'Synced $total. Issues: ${errors.join(' · ')}')));
  }

  /// "Mavens Fly — Central Leads": the INTERNAL master register.
  ///
  /// One Gateway-managed spreadsheet that receives a row for every lead
  /// the business takes in — website, campaign, desk, imported — one
  /// row per master Request Number. It carries the CUSTOMER, which is
  /// exactly why it is not a vendor sheet and must never be shared with
  /// one; the Gateway refuses central appends to any other sheet id.
  Future<void> _showCentralLeads(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
          builder: (context, setLocal) =>
              Consumer(builder: (context, ref, _) {
        final settings =
            ref.watch(integrationSettingsProvider).value ?? const {};
        final sheetId =
            (settings['centralLeadsSheetId'] as String?) ?? '';
        final url = (settings['centralLeadsUrl'] as String?) ?? '';
        final enabled = settings['centralLeadsEnabled'] != false;
        final configured = sheetId.isNotEmpty;
        return AlertDialog(
          title: const Text('Central Leads register'),
          content: SizedBox(
            width: dialogWidth(context, 520),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'One internal master sheet — every lead, every '
                    'service, every source, one row per request number. '
                    'It contains customer details: NEVER share it with '
                    'any supplier.',
                    style: AppType.bodySmall()),
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.smd),
                  decoration: BoxDecoration(
                    color: cc.mist,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(children: [
                  Icon(
                      configured
                          ? (enabled
                              ? Icons.check_circle
                              : Icons.pause_circle_outline)
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: configured && enabled
                          ? cc.success
                          : cc.textTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        configured
                            ? (enabled
                                ? 'Connected — new leads append '
                                    'automatically; statuses refresh '
                                    'every 5 minutes.'
                                : 'Connected but PAUSED — nothing is '
                                    'being appended.')
                            : 'Not set up yet. Create the sheet (one '
                                'click) or connect an existing one.',
                        style: AppType.bodySmall().copyWith(
                            color: cc.textPrimary)),
                  ),
                  ]),
                ),
                if (_testStatus.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AppSpace.sm),
                    decoration: BoxDecoration(
                      color: (_testOk ? cc.success : cc.error)
                          .withValues(alpha: .08),
                      border: Border.all(
                          color: (_testOk
                                  ? cc.success
                                  : cc.error)
                              .withValues(alpha: .45)),
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: SelectableText(_testStatus,
                        style: AppType.bodySmall(
                            color: _testOk
                                ? cc.success
                                : cc.error)),
                  ),
                ],
                if (configured) ...[
                  const SizedBox(height: 6),
                  SelectableText(
                      url.isEmpty
                          ? 'https://docs.google.com/spreadsheets/d/$sheetId'
                          : url,
                      style: AppType.bodySmall().copyWith(fontSize: 11)),
                ],
                const SizedBox(height: AppSpace.md),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (!configured)
                    FilledButton.icon(
                      icon: const Icon(Icons.add_chart, size: 16),
                      label: const Text('Create the sheet'),
                      onPressed: () =>
                          _centralAction(context, 'createCentralLeadsSheet',
                              const {}, 'Central Leads sheet created'),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link, size: 16),
                    label: Text(configured
                        ? 'Connect a different sheet'
                        : 'Connect existing sheet'),
                    onPressed: () => _connectCentralSheet(context),
                  ),
                  if (configured) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Open sheet'),
                      onPressed: () => openExternalWithFeedback(url.isEmpty
                          ? 'https://docs.google.com/spreadsheets/d/$sheetId'
                          : url),
                    ),
                    // ── A SILENT WRITE BUTTON IS A DATA BUG ────────
                    //
                    // This wrote a row and showed NOTHING: no spinner,
                    // no toast, no count, no error. On production it
                    // was pressed, looked dead, and pressed again — and
                    // the register holds the two rows to prove it:
                    // TEST-1787174155452 and TEST-1787174192379, 37
                    // seconds apart. Any operator does the same thing.
                    //
                    // It DID call ScaffoldMessenger. The snackbar was
                    // rendering behind this dialog's modal barrier, so
                    // the feedback existed and could not be seen —
                    // which is why the status has to be INLINE, in the
                    // dialog, like the Sync tabs and Verify layout
                    // controls already are.
                    OutlinedButton.icon(
                      icon: _testBusy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2))
                          : const Icon(Icons.science_outlined, size: 16),
                      label: Text(_testBusy
                          ? 'Sending test row…'
                          : 'Send test row'),
                      // Disabled while in flight: that is what stops the
                      // second press, whether it comes from the mouse or
                      // from Enter.
                      onPressed: _testBusy
                          ? null
                          : () => _sendTestRow(context, setLocal, sheetId),
                    ),
                    OutlinedButton.icon(
                      icon: Icon(
                          enabled
                              ? Icons.pause_outlined
                              : Icons.play_arrow_outlined,
                          size: 16),
                      label: Text(enabled ? 'Pause' : 'Resume'),
                      onPressed: () async {
                        await ref.read(adminRepoProvider).saveSettings(
                            'integrations',
                            {'centralLeadsEnabled': !enabled});
                      },
                    ),
                  ],
                ]),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ],
        );
      })),
    );
  }

  /// "MavensFLY Confirmed Booking Data": the booking register.
  ///
  /// The sibling of the Central Leads sheet, on the other side of the
  /// sale. One row per confirmed booking for the booking's whole life —
  /// the write is an upsert keyed on Booking ID and there is no append
  /// action, so no retry or re-sync can produce a duplicate.
  ///
  /// Nothing here sends a booking. Bookings reach the sheet from the
  /// server the moment they change; these buttons only create, connect,
  /// pause and repaint. A console that could write a booking row by
  /// hand is a console that can write one the CRM does not agree with.
  Future<void> _showBookingSheet(BuildContext context) async {
    await showDialog<void>(
      context: context,
      builder: (context) => Consumer(builder: (context, ref, _) {
        final settings =
            ref.watch(integrationSettingsProvider).value ?? const {};
        final sheetId = (settings['bookingSheetId'] as String?) ?? '';
        final url = (settings['bookingSheetUrl'] as String?) ?? '';
        final enabled = settings['bookingMirrorEnabled'] != false;
        final configured = sheetId.isNotEmpty;
        final link = url.isEmpty
            ? 'https://docs.google.com/spreadsheets/d/$sheetId'
            : url;
        return AlertDialog(
          title: const Text('Confirmed Booking Data'),
          content: SizedBox(
            width: dialogWidth(context, 540),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Every confirmed booking, one row each, updated as '
                    'it changes. A second tab holds one row per service '
                    'leg, and the per-service tabs are live views of it. '
                    'It contains customer details: NEVER share it with '
                    'any supplier.',
                    style: AppType.bodySmall()),
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.smd),
                  decoration: BoxDecoration(
                    color: cc.mist,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(children: [
                  Icon(
                      configured
                          ? (enabled
                              ? Icons.check_circle
                              : Icons.pause_circle_outline)
                          : Icons.radio_button_unchecked,
                      size: 18,
                      color: configured && enabled
                          ? cc.success
                          : cc.textTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        configured
                            ? (enabled
                                ? 'Connected — bookings sync as they '
                                    'change, and anything missed is '
                                    'picked up within five minutes.'
                                : 'Connected but PAUSED — nothing is '
                                    'being written. The CRM is '
                                    'unaffected.')
                            : 'Not set up yet. Nothing is lost while it '
                                'is off: bookings are kept in the CRM '
                                'and written to the sheet the first '
                                'time they change after you connect it.',
                        style: AppType.bodySmall()
                            .copyWith(color: cc.textPrimary)),
                  ),
                  ]),
                ),
                if (configured) ...[
                  const SizedBox(height: 6),
                  SelectableText(link,
                      style: AppType.bodySmall().copyWith(fontSize: 11)),
                  const SizedBox(height: 6),
                  Text(
                      'Repair & repaint is safe to press at any time. It '
                      'adds any per-service tab the sheet is missing, '
                      'rebuilds the dashboard and the colours, and '
                      'touches no booking data. Nothing is ever renamed '
                      'or deleted.',
                      style: AppType.bodySmall()
                          .copyWith(color: cc.textTertiary)),
                ],
                const SizedBox(height: AppSpace.md),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (!configured)
                    FilledButton.icon(
                      icon: const Icon(Icons.add_chart, size: 16),
                      label: const Text('Create the booking sheet'),
                      onPressed: () => _centralAction(
                          context,
                          'createBookingSheet',
                          const {},
                          'Booking sheet created — bookings appear as '
                          'they change'),
                    ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.link, size: 16),
                    label: Text(configured
                        ? 'Connect a different sheet'
                        : 'Connect existing sheet'),
                    onPressed: () => _connectBookingSheet(context),
                  ),
                  if (configured) ...[
                    OutlinedButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Open sheet'),
                      onPressed: () => openExternalWithFeedback(link),
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Repair & repaint'),
                      onPressed: () => _centralAction(
                          context,
                          'refreshBookingSheet',
                          {'sheetId': sheetId},
                          'Dashboard, per-service views and colours '
                          'rebuilt. No booking data was touched.'),
                    ),
                    OutlinedButton.icon(
                      icon: Icon(
                          enabled
                              ? Icons.pause_outlined
                              : Icons.play_arrow_outlined,
                          size: 16),
                      label: Text(enabled ? 'Pause' : 'Resume'),
                      onPressed: () async {
                        await ref.read(adminRepoProvider).saveSettings(
                            'integrations',
                            {'bookingMirrorEnabled': !enabled});
                      },
                    ),
                  ],
                ]),
                if (configured) ...[
                  const SizedBox(height: AppSpace.md),
                  // The audit log, where somebody sees it. A failure
                  // recorded only on the booking document is a failure
                  // nobody ever reads.
                  const _BookingSyncFailures(),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'The one column the sheet owns is Internal '
                      'Remarks — the CRM never writes it. Everything '
                      'else is rewritten the next time that booking '
                      'changes, so corrections belong in the console.',
                      style:
                          AppType.bodySmall(color: cc.textTertiary)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close')),
          ],
        );
      }),
    );
  }

  Future<void> _connectBookingSheet(BuildContext context) async {
    final id = await _askForSheetLink(context);
    if (id.isEmpty || !context.mounted) return;
    await _centralAction(context, 'setBookingSheet', {'sheetId': id},
        'Sheet connected as the Confirmed Booking Data register.');
  }

  /// Inline state for the Central Leads dialog's test-row button.
  ///
  /// On the widget, not inside the builder: a `StatefulBuilder`'s
  /// closure is rebuilt on every provider tick, and state declared in
  /// there resets under you mid-request.
  bool _testBusy = false;
  bool _testOk = false;
  String _testStatus = '';

  /// Writes one test row, and SAYS SO.
  ///
  /// Reports the row id the gateway actually returned rather than the
  /// one we sent, so "it is in the sheet" means the sheet said so. On
  /// failure it prints the gateway's own error string — a generic
  /// "failed" on a write button is what makes somebody press it twice.
  Future<void> _sendTestRow(BuildContext context,
      void Function(void Function()) setLocal, String sheetId) async {
    final id = 'TEST-${DateTime.now().millisecondsSinceEpoch}';
    setLocal(() {
      _testBusy = true;
      _testStatus = '';
    });
    try {
      final r = await adminGateway({
        'action': 'appendCentralLead',
        'sheetId': sheetId,
        'row': {
          'Request Number': id,
          'Date & Time': DateTime.now().toString(),
          'Customer Name': 'TEST ROW — safe to delete',
          'Service': 'test',
          'Source': 'desk test button',
          'Status': 'test',
        },
        // The same six-minute ceiling the other Gateway controls use.
        // Apps Script is slow from Lahore and a shorter timeout reports
        // a failure for a write that then lands anyway — which is the
        // other way to get two rows.
      }).timeout(const Duration(minutes: 6));
      final written = '${r['reference'] ?? r['requestNumber'] ?? id}';
      final tab = '${r['tab'] ?? 'Leads'}';
      setLocal(() {
        _testBusy = false;
        _testOk = true;
        _testStatus = r['duplicate'] == true
            ? 'Already there — $written was not written twice. The '
                'register is idempotent on the request number.'
            : 'Test row $written appended to the $tab tab. It is safe '
                'to delete from the sheet whenever you like.';
      });
    } catch (e) {
      setLocal(() {
        _testBusy = false;
        _testOk = false;
        _testStatus = 'The Gateway refused it: $e\n\nNothing was '
            'written. The row id would have been $id.';
      });
    }
  }

  Future<void> _centralAction(BuildContext context, String action,
      Map<String, dynamic> params, String successLine) async {
    try {
      final r = await adminGateway({'action': action, ...params});
      if (!context.mounted) return;
      // What the run actually CHANGED, not what the button is for. A
      // repair that added a tab and a repair that found nothing to do
      // used to read identically, which is how a register sat without
      // its Tours tab while the button said "rebuilt" every time.
      final added = (r['tabsAdded'] as List?)
              ?.map((t) => '$t')
              .where((t) => t.isNotEmpty)
              .toList() ??
          const <String>[];
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(r['duplicate'] == true
              ? 'That row already exists (the register is idempotent).'
              : added.isEmpty
                  ? successLine
                  : '$successLine Added the '
                      '${added.join(', ')} tab${added.length > 1 ? 's' : ''}.')));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Failed: $e')));
      }
    }
  }

  Future<void> _connectCentralSheet(BuildContext context) async {
    final id = await _askForSheetLink(context);
    if (id.isEmpty || !context.mounted) return;
    await _centralAction(context, 'setCentralLeadsSheet', {'sheetId': id},
        'Sheet connected as the Central Leads register.');
  }

  /// Asks for a Google Sheet link and returns its id, or ''.
  ///
  /// Shared by both registers: two copies of "is this a Sheets URL"
  /// is how one of them comes to accept a Drive folder link.
  Future<String> _askForSheetLink(BuildContext context) async {
    final url = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Connect existing sheet'),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: TextField(
            controller: url,
            decoration: const InputDecoration(
                labelText: 'Google Sheet link',
                hintText: 'https://docs.google.com/spreadsheets/d/…',
                helperText: 'Paste the sheet\'s web address from '
                    'your browser.'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Connect')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return '';
    final id = SheetConnection.parseSheetId(url.text.trim());
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('That is not a Google Sheet link.')));
      return '';
    }
    return id;
  }

  /// The audit brief's §13: a REAL health check, not static text. Every
  /// row is the live answer of the integration it names — the server's
  /// /healthz, the Gateway's own health endpoint (through the authed
  /// proxy), the settings documents, the template registry, and the
  /// vendor mapping — loaded fresh each time the dialog opens.
  Future<void> _showDiagnostics(BuildContext context) async {
    // (status, label, detail): status true=green, false=red, null=busy.
    final rows = <String, (bool?, String)>{
      'API server': (null, 'checking…'),
      'Email channel': (null, 'checking…'),
      'AI extraction': (null, 'checking…'),
      'Sheet Gateway': (null, 'asking the Gateway itself…'),
      'Gateway config': (null, 'reading settings…'),
      'WhatsApp (Twilio)': (null, 'reading settings…'),
      'Vendor templates': (null, 'reading registry…'),
      'Vendor mapping': (null, 'counting vendors…'),
      // P1 — the Firestore bill, in the one place somebody already
      // opens when they suspect something is wrong. The August outage
      // cost a day of trading and nothing on this screen would have
      // shown it coming.
      'Firestore reads': (null, 'asking the API…'),
    };
    void Function(void Function())? refresh;
    // Nullable on purpose: the map already models a third state — the
    // spinner shown while a check is still running — and "we could not
    // find out" is that state, not a failure.
    void put(String key, bool? ok, String detail) {
      rows[key] = (ok, detail);
      final r = refresh;
      if (r != null) r(() {});
    }

    // Fire every probe concurrently; each lands in its own row.
    () async {
      try {
        final resp = await http
            .get(Uri.parse('$kApiBase/healthz'))
            .timeout(const Duration(seconds: 12));
        final h = json.decode(resp.body) as Map<String, dynamic>;
        put('API server', h['ok'] == true,
            h['ok'] == true ? 'CONNECTED — up ${h['uptimeSec']}s' : 'ERROR');
        put(
            'Email channel',
            h['email'] == 'smtp' || h['email'] == 'gateway',
            h['email'] == 'smtp'
                ? 'CONNECTED — company mailbox (SMTP), verified '
                    '${verifiedDayText(h['emailVerifiedAt'])}'
                : h['email'] == 'gateway'
                    ? 'Google Gateway fallback (no SMTP vault yet)'
                    : 'ERROR — ${h['emailError'] ?? h['email']}');
        put('AI extraction', h['aiExtraction'] == 'configured',
            h['aiExtraction'] == 'configured'
                ? 'CONFIGURED'
                : 'OFF — add the key in Email & AI Setup');
      } catch (e) {
        put('API server', false, 'UNREACHABLE — $e');
        put('Email channel', false, 'unknown (API unreachable)');
        put('AI extraction', false, 'unknown (API unreachable)');
      }
    }();
    () async {
      try {
        final resp = await http
            .get(Uri.parse('$kApiBase/healthz/reads?limit=3'))
            .timeout(const Duration(seconds: 12));
        final r = json.decode(resp.body) as Map<String, dynamic>;
        final perDay = (r['projectedPerDay'] as num?)?.toInt() ?? 0;
        final hours = (r['observedHours'] as num?)?.toInt() ?? 0;
        final top = (r['top'] as List? ?? const [])
            .map((t) => '${(t as Map)['site']} ${t['docs']}')
            .join(' · ');
        // 10,000/day is the target this work was aimed at, and it is
        // also the old free-tier ceiling with room to spare — a number
        // worth staying under even on a paid plan.
        put(
            'Firestore reads',
            perDay < 10000,
            hours < 2
                ? '~$perDay/day projected (only ${hours}h observed — '
                    'check again later). Top: $top'
                : '~$perDay/day over ${hours}h. Top: $top',
        );
      } catch (e) {
        put('Firestore reads', false, 'unknown — $e');
      }
    }();
    () async {
      try {
        final r = await adminGateway({'action': 'testGateway'});
        final ok = r['reachable'] == true && r['auth'] == 'valid';
        put(
            'Sheet Gateway',
            ok,
            ok
                ? 'CONNECTED — version ${r['version']}, token valid'
                : 'ERROR — reachable: ${r['reachable']}, '
                    'auth: ${r['auth']}');
      } catch (e) {
        put('Sheet Gateway', false,
            'ERROR — ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }();
    () async {
      try {
        final s = (await FirebaseFirestore.instance
                    .doc('settings/integrations')
                    .get())
                .data() ??
            const {};
        final gw = (s['gatewayUrl'] as String? ?? '').isNotEmpty;
        final tok = (s['sheetToken'] as String? ?? '').isNotEmpty;
        put(
            'Gateway config',
            gw && tok,
            gw && tok
                ? 'CONFIGURED — URL + token stored, pull every '
                    '${s['pullMinutes'] ?? 5} min'
                : 'MISSING — ${gw ? '' : 'Gateway URL '}'
                    '${tok ? '' : 'sheet token '}not stored: open '
                    'Vendor pipeline and paste it');
        final n = (await FirebaseFirestore.instance
                    .doc('settings/notifications')
                    .get())
                .data() ??
            const {};
        put(
            'WhatsApp (Twilio)',
            n['twilioConfigured'] == true,
            n['twilioConfigured'] == true
                ? 'CONFIGURED — sender ${n['twilioFromDisplay'] ?? ''}'
                : 'MISSING — Twilio / WhatsApp Setup');
      } catch (e) {
        put('Gateway config', false, 'read failed — $e');
        put('WhatsApp (Twilio)', false, 'read failed');
      }
    }();
    () async {
      try {
        final t = await FirebaseFirestore.instance
            .collection('vendorWaTemplates')
            .get();
        // Report per EVENT, not one count that reads like a total.
        //
        // This line used to say "4 registered, 1 live for new requests"
        // — where "1" was the number of templates for the newRequest
        // event specifically, and the other three served reminder,
        // needBooking and paymentReceived perfectly well. It read as
        // "three of four are dead", and prompted an investigation into
        // templates that were never broken. A number whose meaning
        // depends on the words after it is a number that will be
        // misread.
        final live = t.docs.where((d) => d.data()['enabled'] != false);
        final byEvent = <String, int>{};
        for (final d in live) {
          final e = d.data()['event'] as String? ?? '';
          byEvent[e] = (byEvent[e] ?? 0) + 1;
        }
        final covered = byEvent.keys.where((e) => e.isNotEmpty).toList()
          ..sort();
        final disabled = t.size - live.length;
        put(
            'Vendor templates',
            covered.isNotEmpty,
            covered.isEmpty
                ? (t.size > 0
                    ? 'REGISTERED BUT ALL DISABLED — enable in Vendor WA '
                        'Templates'
                    : 'MISSING — free-form fallback only (24h window)')
                : '${covered.length} event'
                    '${covered.length == 1 ? '' : 's'} covered by '
                    '${live.length} enabled template'
                    '${live.length == 1 ? '' : 's'}: '
                    '${covered.join(', ')}'
                    '${disabled > 0 ? ' · $disabled disabled' : ''}'
                    '. Uncovered events fall back to free-form, which '
                    'Meta delivers only inside a 24h session.');
      } catch (e) {
        put('Vendor templates', false, 'read failed — $e');
      }
    }();
    () async {
      try {
        final v = await FirebaseFirestore.instance
            .collection('vendors')
            .where('enabled', isEqualTo: true)
            .get();
        final withSheet = v.docs
            .where((d) =>
                ((d.data()['sheetId'] as String?) ?? '').isNotEmpty ||
                ((d.data()['sheetWebhookUrl'] as String?) ?? '')
                    .isNotEmpty)
            .length;
        put(
            'Vendor mapping',
            v.size > 0 && withSheet > 0,
            v.size == 0
                ? 'MISSING — no enabled vendors'
                : '${v.size} enabled vendor${v.size == 1 ? '' : 's'}, '
                    '$withSheet with a sheet'
                    '${withSheet < v.size ? ' — ${v.size - withSheet} WhatsApp-only' : ''}');
      } catch (e) {
        put('Vendor mapping', false, 'read failed — $e');
      }
    }();

    // Name the silently-off suppliers.
    //
    // "1 enabled vendor" was the only visible symptom of a real supplier
    // having been deactivated, and it read as a normal count. A number
    // does not tell you a name, and nobody investigates a number that
    // looks plausible. Air Ticketing Mr Qasim Avenue sat inactive for a
    // day behind exactly that line.
    () async {
      try {
        final v = await FirebaseFirestore.instance
            .collection('vendors')
            .get();
        final off = <String>[];
        final failing = <String>[];
        for (final d in v.docs) {
          final m = d.data();
          final name = (m['name'] as String?) ?? d.id;
          if (m['enabled'] == false) off.add(name);
          if (m['syncHealthy'] == false) failing.add(name);
        }
        put(
            'Suppliers needing attention',
            off.isEmpty && failing.isEmpty,
            off.isEmpty && failing.isEmpty
                ? 'Every supplier is active and syncing.'
                : [
                    if (off.isNotEmpty)
                      'INACTIVE — receives nothing: ${off.join(', ')}',
                    if (failing.isNotEmpty)
                      'SYNC FAILING — still active, sheet may be stale: '
                          '${failing.join(', ')}',
                  ].join('\n'));
      } catch (e) {
        put('Suppliers needing attention', null, 'read failed — $e');
      }
    }();

    // Orphaned vendor sheets.
    //
    // A spreadsheet in the Vendors folder that no vendor record points
    // at is shared as Editor to somebody's email, holds supplier rates,
    // and is monitored by nobody. They are invisible by construction —
    // five were created in four minutes by a button that appeared to do
    // nothing — so something has to go looking.
    () async {
      try {
        final r = await adminGateway({'action': 'listVendorSheets'});
        final sheets = (r['sheets'] as List?) ?? const [];
        final v = await FirebaseFirestore.instance
            .collection('vendors')
            .get();
        final known = <String>{
          for (final d in v.docs)
            if ((d.data()['sheetId'] as String?)?.isNotEmpty ?? false)
              d.data()['sheetId'] as String,
        };
        final orphans = sheets
            .whereType<Map>()
            .where((x) => !known.contains('${x['id']}'))
            .toList();

        // ── AUDIT THE SHEETS THE VENDORS NAME, NOT A FOLDER ────────
        //
        // The privacy row below used to walk the Vendors folder and
        // report "10 sheets, every one private". True, and beside the
        // point: the two sheets carrying live suppliers are not IN that
        // folder, so the audit was never looking at them. A check
        // scoped to a folder answers a question about the folder.
        final vendorSheetIds = <String, String>{
          for (final d in v.docs)
            if ((d.data()['sheetId'] as String?)?.isNotEmpty ?? false)
              d.data()['sheetId'] as String:
                  (d.data()['name'] as String?) ?? d.id,
        };
        Map<String, dynamic> audit = const {};
        if (vendorSheetIds.isNotEmpty) {
          try {
            audit = await adminGateway({
              'action': 'auditVendorSheets',
              'sheetIds': vendorSheetIds.keys.toList(),
            });
          } catch (_) {
            audit = const {};
          }
        }
        final audited = ((audit['sheets'] as List?) ?? const [])
            .whereType<Map>()
            .toList();
        String named(Map<dynamic, dynamic> a) =>
            vendorSheetIds['${a['id']}'] ?? '${a['id']}';

        // P3: the folder is documented as the control. Say, per vendor,
        // which control is actually letting the Gateway in — or that
        // nothing is.
        final unreachable =
            audited.where((a) => a['reachable'] != true).toList();
        put(
            'Gateway can reach the vendor sheets',
            audited.isNotEmpty && unreachable.isEmpty,
            audited.isEmpty
                ? 'Could not ask the Gateway — is it deployed?'
                : unreachable.isEmpty
                    ? audited
                        .map((a) => '${named(a)}: '
                            '${a['inFolder'] == true ? 'in Vendors folder' : 'allow-listed by ID'}')
                        .join('\n')
                    : 'REFUSED — the Gateway will not touch these:\n'
                        '${unreachable.map((a) => '  ${named(a)}  ${a['error'] ?? 'not in the Vendors folder and not allow-listed'}').join('\n')}');

        // P4: a sheet whose only account is the owner is a sheet the
        // supplier cannot open. One live vendor was in exactly that
        // state while the admin showed him active, healthy and on
        // WhatsApp.
        final noEditor = audited
            .where((a) => a['reachable'] == true &&
                a['hasVendorEditor'] != true)
            .toList();
        put(
            'Vendors can open their sheet',
            noEditor.isEmpty && audited.isNotEmpty,
            audited.isEmpty
                ? 'Not checked.'
                : noEditor.isEmpty
                    ? '${audited.length} sheet'
                        '${audited.length == 1 ? '' : 's'}, every one shared '
                        'with at least one vendor email'
                    : 'NO SHEET ACCESS — these suppliers cannot open the '
                        'sheet they are meant to quote in. Use "Re-share" '
                        'on the vendor:\n'
                        '${noEditor.map((a) => '  ${named(a)}').join('\n')}');

        // Link sharing on a vendor sheet.
        //
        // Each sheet holds ONE supplier's confidential rates and is
        // meant to be private, with vendors added by email. "Anyone
        // with the link" makes it readable — or editable — by everyone
        // who ever receives the URL, which includes every other
        // supplier. It gets switched on while chasing an unrelated
        // failure and nothing on the sheet says so afterwards, so it
        // is checked on every Diagnostics run and reported first.
        final exposed = sheets
            .whereType<Map>()
            .where((x) => (x['exposure'] as Map?)?['public'] != false)
            .toList();
        put(
            'Vendor sheet privacy',
            exposed.isEmpty,
            exposed.isEmpty
                ? '${sheets.length} sheet${sheets.length == 1 ? '' : 's'}, '
                    'every one private — reachable only by the vendors '
                    'added by email'
                : 'PUBLIC LINK on ${exposed.length} of ${sheets.length}. '
                    'Supplier rates are readable by anyone holding the '
                    'URL. Press "Make private" on the vendor, or in '
                    'Drive: Share › General access › Restricted. Named '
                    'vendors keep their access either way.\n'
                    '${exposed.map((s) {
                    final e = (s['exposure'] as Map?) ?? const {};
                    final how = e['public'] == null
                        ? 'could not be read — ${e['error'] ?? 'unknown'}'
                        : '${e['access']} / ${e['permission']}';
                    return '  ${s['name']}  $how';
                  }).join('\n')}');

        put(
            'Vendor sheets in Drive',
            orphans.isEmpty,
            orphans.isEmpty
                ? '${sheets.length} sheet${sheets.length == 1 ? '' : 's'}, '
                    'every one linked to a vendor'
                : '${orphans.length} ORPHAN'
                    '${orphans.length == 1 ? '' : 'S'} of ${sheets.length} '
                    '— shared, unmonitored, linked to no vendor. Delete '
                    'by hand in Drive:\n'
                    '${orphans.map((o) => '  ${o['name']}  ${o['id']}'
                        '${(o['editors'] as List?)?.isNotEmpty ?? false ? '  (shared: ${(o['editors'] as List).join(', ')})' : ''}').join('\n')}');
      } catch (e) {
        put('Vendor sheets in Drive', null, 'could not list — $e');
      }
    }();

    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          refresh = setLocal;
          return AlertDialog(
            // ── IT HAS TO SCROLL, AND IT HAS TO BE COPYABLE ──────
            //
            // Found on production at 1366×768: fourteen lines, taller
            // than the viewport, and the wheel did nothing over it. No
            // scrollbar, no drag. The line cut off was the one that
            // mattered — "9 ORPHANS of 11 … Delete by hand in Drive:"
            // followed by the filenames, of which one was visible and
            // eight were unreachable. The whole purpose of that report
            // is the list you go and act on.
            //
            // Two fixes, and the second is the real one: a bounded,
            // scrolling body so nothing is unreachable, and Copy report
            // so the text can leave the dialog entirely.
            title: Row(children: [
              const Expanded(child: Text('Diagnostics')),
              TextButton.icon(
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                label: const Text('Copy report'),
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: _diagnosticsText(rows)));
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Diagnostics report copied.')));
                },
              ),
            ]),
            content: SizedBox(
              width: dialogWidth(context, 560),
              // Bounded to the viewport with the title and the actions
              // pinned outside it, so the body scrolls rather than the
              // dialog growing past the screen. Tested at 1366×768 and
              // 1280×720.
              height: (MediaQuery.sizeOf(context).height * .6)
                  .clamp(240.0, 560.0),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Live answers from each integration — nothing here '
                      'is static text.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  for (final e in rows.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          e.value.$1 == null
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      strokeWidth: 2))
                              : Icon(
                                  e.value.$1 == true
                                      ? Icons.check_circle
                                      : Icons.error,
                                  size: 16,
                                  color: e.value.$1 == true
                                      ? cc.success
                                      : cc.error),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                            child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(e.key,
                                      style: AppType.h3()
                                          .copyWith(fontSize: 12.5)),
                                  const SizedBox(height: 2),
                                  Text(e.value.$2,
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 11.5)),
                                ]),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close')),
            ],
          );
        },
      ),
    );
    refresh = null;
  }

  /// The whole report as plain text, for the clipboard.
  ///
  /// This is the fix that actually serves the need. The orphan-sheets
  /// line exists so somebody can go to Drive and delete those files by
  /// hand; a list you can see but not copy is a list you retype, and a
  /// Drive file id retyped by hand is a Drive file id typed wrong.
  static String _diagnosticsText(Map<String, (bool?, String)> rows) {
    final out = StringBuffer()
      ..writeln('MavensFLY — Procurement Desk diagnostics')
      ..writeln(DateTime.now().toIso8601String())
      ..writeln();
    for (final e in rows.entries) {
      final mark = e.value.$1 == null
          ? '…'
          : (e.value.$1 == true ? 'OK  ' : 'FAIL');
      out.writeln('$mark  ${e.key}');
      for (final line in e.value.$2.split('\n')) {
        out.writeln('      $line');
      }
    }
    return out.toString();
  }

  /// The desk's shared, already-configured codes as a read-only list
  /// with one-tap copy. NOTHING here edits anything — the values come
  /// straight from settings/integrations and settings/payment, and the
  /// places that change them (Vendor pipeline dialog, Settings) are
  /// unchanged. The token displays masked; Copy copies the full value.
  Future<void> _showSheetCodes(BuildContext context) async {
    // AUDIT FIX (13 Aug): reading the PROVIDER SNAPSHOT here showed
    // "not configured" for every value whenever the stream had no
    // active listener — the desk's normal state. Load the documents
    // directly, awaited, so the dialog always shows the truth.
    Map<String, dynamic> integrations = const {};
    Map<String, dynamic> payment = const {};
    try {
      integrations = (await FirebaseFirestore.instance
                  .doc('settings/integrations')
                  .get())
              .data() ??
          const {};
      payment = (await FirebaseFirestore.instance
                  .doc('settings/payment')
                  .get())
              .data() ??
          const {};
    } catch (_) {/* offline: empty rows say so */}
    if (!context.mounted) return;
    String s(Map<dynamic, dynamic> m, String k) =>
        (m[k] as String? ?? '').trim();
    final pull = (integrations['pullMinutes'] as num?)?.toInt();

    // (label, full value for Copy, displayed value — masked when secret)
    final codes = <(String, String, String)>[
      (
        'Sheet Gateway URL',
        s(integrations, 'gatewayUrl'),
        s(integrations, 'gatewayUrl'),
      ),
      (
        'Sheet access token',
        s(integrations, 'sheetToken'),
        s(integrations, 'sheetToken').isEmpty
            ? ''
            : '${s(integrations, 'sheetToken').substring(0, s(integrations, 'sheetToken').length.clamp(0, 6))}••••••••',
      ),
      if (pull != null)
        ('Quote pull cadence', '$pull', 'every $pull min'),
      ('Bank name', s(payment, 'bankName'), s(payment, 'bankName')),
      (
        'Account title',
        s(payment, 'accountTitle'),
        s(payment, 'accountTitle'),
      ),
      ('IBAN / Account no.', s(payment, 'iban'), s(payment, 'iban')),
    ];

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sheet codes'),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'The codes shared by every vendor sheet, exactly as '
                'configured today. Copy what you need — changing them '
                'still happens in Vendor pipeline and Settings.',
                style: AppType.bodySmall(color: cc.textSecondary),
              ),
              const SizedBox(height: AppSpace.md),
              for (final (label, full, shown) in codes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(children: [
                    Flexible(
                      flex: 2,
                      child: Text(label,
                          style: AppType.bodySmall()
                              .copyWith(fontWeight: FontWeight.w600)),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                        shown.isEmpty ? 'not configured' : shown,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: shown.isEmpty
                            ? AppType.bodySmall(
                                color: cc.textTertiary)
                            : AppType.bodySmall(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy $label',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.copy_outlined, size: 16),
                      onPressed: full.isEmpty
                          ? null
                          : () {
                              Clipboard.setData(ClipboardData(text: full));
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text('$label copied'),
                                      duration:
                                          const Duration(seconds: 2)));
                            },
                    ),
                  ]),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// What MavensFly adds to a supplier's cost — ALL three tiers.
  ///
  /// Written to `settings/margins`, which the Firestore rules keep
  /// staff-only — it is the agency's markup structure. Resolution is
  /// most-specific-wins: a per-supplier deal beats the service rate
  /// card, which beats the house default (MarginPolicy.resolve).
  /// "Remove" writes the entry back with value 0, which resolve()
  /// treats as absent — deliberate, because saveSettings merges and a
  /// deleted key would otherwise survive the write.
  ///
  /// The currency rates are shown here read only. They live in
  /// Settings › Currencies and rates, which only the owner accounts can
  /// change; the desk's old table (`settings/currencyRates`) is kept as
  /// it is and nothing in the console writes it any more (design 3.5).
  /// Static, with the desk's [ref], so its test can open it.
  static void _editMargins(BuildContext context, WidgetRef ref) {
    final current =
        ref.read(marginPolicyProvider).value ?? const MarginPolicy();
    final vendors = ref.read(vendorsProvider).value ?? const <Vendor>[];
    var kind = current.fallback.kind;
    final value = TextEditingController(
        text: current.fallback.value == 0
            ? ''
            : current.fallback.value.toString());
    final roundTo = TextEditingController(
        text: current.fallback.roundTo == 0
            ? ''
            : '${current.fallback.roundTo}');
    // Per-service and per-vendor rows: {key: (kind, valueCtl, roundCtl)}.
    // Pre-populated from the saved policy; services always all shown,
    // vendors only when they have a rule (or are added below).
    final svcRows = <String, (MarginKind, TextEditingController,
        TextEditingController)>{
      for (final k in kServiceTabNames.keys)
        k: (
          (current.byService[k]?.kind) ?? MarginKind.percent,
          TextEditingController(
              text: (current.byService[k]?.value ?? 0) == 0
                  ? ''
                  : '${current.byService[k]!.value}'),
          TextEditingController(
              text: (current.byService[k]?.roundTo ?? 0) == 0
                  ? ''
                  : '${current.byService[k]!.roundTo}'),
        ),
    };
    final vendorRows = <String, (MarginKind, TextEditingController,
        TextEditingController)>{
      for (final e in current.byVendor.entries)
        if (!e.value.isZero)
          e.key: (
            e.value.kind,
            TextEditingController(text: '${e.value.value}'),
            TextEditingController(
                text: e.value.roundTo == 0 ? '' : '${e.value.roundTo}'),
          ),
    };
    final removedVendors = <String>{};
    // Set when Save is refused for an unreadable number. Shown inside
    // the dialog — a snackbar would render behind the modal barrier
    // and Save would look dead.
    String? marginError;
    // N-17: busy state for Save — the write is an idempotent merge,
    // but a button that looks dead during the save invites a second
    // press (vendor/hotel dialogs already guard this way).
    bool marginSaving = false;
    // T-M4: leaving with unsaved edits asks first. The snapshot is
    // a key→text map of everything Save would write.
    bool marginAllowPop = false;
    Map<String, String> marginSnapshot() => {
          'house': '${kind.id}\u0001${value.text}\u0001${roundTo.text}',
          for (final e in svcRows.entries)
            'svc:${e.key}':
                '${e.value.$1.id}\u0001${e.value.$2.text}\u0001${e.value.$3.text}',
          for (final e in vendorRows.entries)
            'ven:${e.key}':
                '${e.value.$1.id}\u0001${e.value.$2.text}\u0001${e.value.$3.text}',
          'removed': (removedVendors.toList()..sort()).join(','),
        };
    var marginBaseline = marginSnapshot();
    bool marginDirty() {
      final now = marginSnapshot();
      if (now.length != marginBaseline.length) return true;
      for (final e in now.entries) {
        if (marginBaseline[e.key] != e.value) return true;
      }
      return false;
    }
    String vendorName(String id) {
      for (final v in vendors) {
        if (v.id == id) return v.name.isEmpty ? id : v.name;
      }
      return id;
    }

    Widget ruleRow(
        String label,
        (MarginKind, TextEditingController, TextEditingController) row,
        void Function(MarginKind) onKind,
        {VoidCallback? onRemove}) {
      return Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.sm),
        // A Wrap, not a Row: label + unit + two money fields cannot
        // share 390px, and a Row answers by squeezing the fields to
        // slivers. The fields keep their controllers either way.
        child: Wrap(
            spacing: AppSpace.sm,
            runSpacing: AppSpace.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          SizedBox(
            width: 118,
            child: Text(label,
                style: AppType.bodySmall(), overflow: TextOverflow.ellipsis),
          ),
          SizedBox(
            width: 88,
            child: DropdownButtonFormField<MarginKind>(
              initialValue: row.$1,
              isDense: true,
              items: [
                for (final k in MarginKind.values)
                  DropdownMenuItem(
                      value: k,
                      child: Text(k == MarginKind.percent ? '%' : 'PKR',
                          style: const TextStyle(fontSize: 12))),
              ],
              onChanged: (v) => onKind(v ?? MarginKind.percent),
            ),
          ),
          SizedBox(
            width: 150,
            child: TextField(
              controller: row.$2,
              keyboardType: TextInputType.number,
              style: _tab(AppType.bodySmall(color: cc.textPrimary)
                  .copyWith(fontSize: 14)),
              decoration: const InputDecoration(
                  labelText: 'Margin', isDense: true),
            ),
          ),
          SizedBox(
            width: 150,
            child: TextField(
              controller: row.$3,
              keyboardType: TextInputType.number,
              style: _tab(AppType.bodySmall(color: cc.textPrimary)
                  .copyWith(fontSize: 14)),
              decoration: const InputDecoration(
                  labelText: 'Round up', isDense: true),
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove this deal',
              icon: const Icon(Icons.close, size: 16),
              onPressed: onRemove,
            ),
        ]),
      );
    }

    // Every number in this dialog goes through the shared parsers.
    // The old `tryParse(...) ?? 0` turned a typo'd margin into a live
    // 0% under a "saved" message. Blank keeps its documented meaning
    // (margin blank = use the house default); anything typed that
    // cannot be read refuses the save.
    Map<String, Object?> ruleMap(
            (MarginKind, TextEditingController, TextEditingController)
                row) =>
        {
          'kind': row.$1.id,
          'value': parseDecimalInput(row.$2.text).value ?? 0,
          'roundTo': parseMoneyInput(row.$3.text).value ?? 0,
        };

    String? ruleError(
        String label,
        (MarginKind, TextEditingController, TextEditingController) row) {
      final v = parseDecimalInput(row.$2.text);
      if (!v.isValid) return '$label margin: ${v.error} Nothing was saved.';
      final r = parseMoneyInput(row.$3.text);
      if (!r.isValid) {
        return '$label round-up: ${r.error} Nothing was saved.';
      }
      return null;
    }

    showDialog<void>(
      context: context,
      // T-M4: barrier tap must not discard margin edits.
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          // T-M4: leaving with unsaved edits asks first. Dirty is
          // judged at pop time against the snapshot, because
          // typing does not rebuild this dialog. A landed save
          // sets marginAllowPop, so it never asks about saved work.
          return PopScope(
            canPop: marginAllowPop,
            onPopInvokedWithResult: (didPop, _) async {
              if (didPop || marginSaving) return;
              if (!marginDirty()) {
                setLocal(() => marginAllowPop = true);
                Navigator.of(context).pop();
                return;
              }
              final ok = await confirmDialog(context,
                  title: 'Discard unsaved changes?',
                  message: 'Margins have been changed but not saved. '
                      'Close without saving them?',
                  confirmLabel: 'Discard changes');
              if (ok && context.mounted) {
                setLocal(() => marginAllowPop = true);
                Navigator.of(context).pop();
              }
            },
            child: AlertDialog(
            title: const Text('Margins'),
            content: SizedBox(
              width: dialogWidth(context, 560),
              // The refusal banner is pinned BELOW the scroll, above
              // the actions: at the scroll's foot it sat off-screen
              // exactly when Save had just been refused.
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(
                        'Added to whatever a supplier quotes, to produce '
                        'the price the customer is shown. The supplier '
                        'never sees it and neither does the customer. '
                        'Most specific wins: supplier deal › service '
                        'rate › house default.',
                        style: AppType.bodySmall()),
                    const SizedBox(height: AppSpace.md),
                    _premiumSection(
                      icon: Icons.home_outlined,
                      title: 'House default',
                      subtitle: 'Applies unless a service or supplier '
                          'rule below overrides it.',
                      children: [
                    // Premium selector tiles, not bare chips: the
                    // console chip theme sets no selectedColor, so the
                    // active chip read as muted grey.
                    AdaptiveRow(children: [
                      for (final k in MarginKind.values)
                        Expanded(
                          child: ConsoleSelectCard(
                            label: k.label,
                            leading: k == MarginKind.percent
                                ? Icons.percent
                                : Icons.payments_outlined,
                            selected: kind == k,
                            onSelected: (_) =>
                                setLocal(() => kind = k),
                          ),
                        ),
                    ]),
                    const SizedBox(height: AppSpace.md),
                    TextField(
                      controller: value,
                      keyboardType: TextInputType.number,
                      style: _tab(AppType.bodySmall(
                              color: cc.textPrimary)
                          .copyWith(fontSize: 14)),
                      decoration: InputDecoration(
                        labelText: kind == MarginKind.percent
                            ? 'Percent added to the supplier cost'
                            : 'Rupees added to the supplier cost',
                        helperText: kind == MarginKind.percent
                            ? 'e.g. 12 — a PKR 100,000 cost is quoted at '
                                '112,000'
                            : 'e.g. 20000 — a PKR 100,000 cost is quoted '
                                'at 120,000',
                      ),
                    ),
                    const SizedBox(height: AppSpace.md),
                    TextField(
                      controller: roundTo,
                      keyboardType: TextInputType.number,
                      style: _tab(AppType.bodySmall(
                              color: cc.textPrimary)
                          .copyWith(fontSize: 14)),
                      decoration: const InputDecoration(
                        labelText: 'Round up to the nearest (optional)',
                        helperText:
                            'e.g. 500. Always rounds UP — rounding a '
                            'selling price down comes out of your margin.',
                      ),
                    ),
                      ],
                    ),
                    _premiumSection(
                      icon: Icons.category_outlined,
                      title: 'Per service',
                      subtitle: 'Overrides the house default. Leave '
                          'the margin blank to use the house default.',
                      children: [
                    for (final k in svcRows.keys)
                      ruleRow(
                          kServiceTabNames[k] ?? k,
                          svcRows[k]!,
                          (v) => setLocal(() =>
                              svcRows[k] = (v, svcRows[k]!.$2, svcRows[k]!.$3))),
                      ],
                    ),
                    _premiumSection(
                      icon: Icons.handshake_outlined,
                      title: 'Per supplier',
                      subtitle: 'Negotiated deals — these beat '
                          'everything above.',
                      children: [
                    for (final id in vendorRows.keys.toList())
                      ruleRow(
                          vendorName(id),
                          vendorRows[id]!,
                          (v) => setLocal(() => vendorRows[id] =
                              (v, vendorRows[id]!.$2, vendorRows[id]!.$3)),
                          onRemove: () => setLocal(() {
                                vendorRows.remove(id);
                                removedVendors.add(id);
                              })),
                    if (vendors.any((v) => !vendorRows.containsKey(v.id)))
                      DropdownButtonFormField<String>(
                        isDense: true,
                        decoration: const InputDecoration(
                            labelText: 'Add a supplier deal…',
                            isDense: true),
                        items: [
                          for (final v in vendors)
                            if (!vendorRows.containsKey(v.id))
                              DropdownMenuItem(
                                  value: v.id,
                                  child: Text(
                                      v.name.isEmpty ? v.id : v.name,
                                      style:
                                          const TextStyle(fontSize: 13))),
                        ],
                        onChanged: (id) {
                          if (id == null) return;
                          setLocal(() {
                            removedVendors.remove(id);
                            vendorRows[id] = (
                              MarginKind.percent,
                              TextEditingController(),
                              TextEditingController(),
                            );
                          });
                        },
                      ),
                      ],
                    ),
                    // Read only (design 3.5): the rates live in Settings ›
                    // Currencies and rates, and the desk's old table has
                    // no console writer any more.
                    _premiumSection(
                      icon: Icons.currency_exchange_outlined,
                      title: 'Currency rates',
                      children: const [_DeskRatesBlock()],
                    ),
                      ],
                    ),
                  ),
                ),
                if (marginError != null) ...[
                  const SizedBox(height: AppSpace.smd),
                  _inlineBanner(
                      icon: Icons.error_outline,
                      text: marginError!,
                      color: cc.error),
                ],
              ]),
            ),
            actions: [
              TextButton(
                  onPressed: marginSaving
                      ? null
                      : () => Navigator.maybePop(context),
                  child: const Text('Cancel')),
              FilledButton(
                onPressed: marginSaving
                    ? null
                    : () async {
                  // Validate EVERYTHING before writing anything: one
                  // unreadable number refuses the whole save, so a
                  // typo can never land as a 0% margin under a "saved"
                  // message.
                  final house = parseDecimalInput(value.text);
                  final houseRound = parseMoneyInput(roundTo.text);
                  String? problem;
                  if (!house.isValid) {
                    problem =
                        'House default margin: ${house.error} Nothing was saved.';
                  } else if (!houseRound.isValid) {
                    problem =
                        'House default round-up: ${houseRound.error} Nothing was saved.';
                  }
                  if (problem == null) {
                    for (final e in svcRows.entries) {
                      problem = ruleError(
                          kServiceTabNames[e.key] ?? e.key, e.value);
                      if (problem != null) break;
                    }
                  }
                  if (problem == null) {
                    for (final e in vendorRows.entries) {
                      problem = ruleError(vendorName(e.key), e.value);
                      if (problem != null) break;
                    }
                  }
                  if (problem != null) {
                    setLocal(() => marginError = problem);
                    return;
                  }
                  setLocal(() => marginError = null);
                  setLocal(() => marginSaving = true);
                  final repo = ref.read(adminRepoProvider);
                  final ok = await runGuarded(context, () async {
                  await repo.saveSettings('margins', {
                    'default': {
                      'kind': kind.id,
                      'value': house.value ?? 0,
                      'roundTo': houseRound.value ?? 0,
                    },
                    'byService': {
                      for (final e in svcRows.entries) e.key: ruleMap(e.value),
                    },
                    'byVendor': {
                      for (final e in vendorRows.entries)
                        e.key: ruleMap(e.value),
                      // Zeroed, not deleted: saveSettings merges, and a
                      // zero rule is what resolve() treats as absent.
                      for (final id in removedVendors)
                        id: {'kind': 'percent', 'value': 0, 'roundTo': 0},
                    },
                  });
                  }, success: 'Margins saved.');
                  if (ok && context.mounted) {
                    // The save landed: clear dirty so the guard
                    // does not ask about saved work.
                    marginBaseline = marginSnapshot();
                    marginAllowPop = true;
                    Navigator.pop(context);
                  } else if (context.mounted) {
                    setLocal(() => marginSaving = false);
                  }
                },
                child: marginSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2))
                    : const Text('Save'),
              ),
            ],
          ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The desk queue is the subject of this screen, so it must not
    // render an empty queue while it is still loading — "no requests"
    // is the one answer a desk must never be told wrongly. Quotes and
    // vendors below stay flattened on purpose: they decorate a row
    // rather than decide whether the row exists.
    final requestsAsync = ref.watch(hotelRequestsProvider);
    if (!requestsAsync.hasValue) {
      return AsyncSection<List<HotelRequest>>(
          value: requestsAsync,
          what: 'the desk queue',
          onRetry: () => ref.invalidate(hotelRequestsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final requests = requestsAsync.value!;
    final quotes = ref.watch(hotelQuotesProvider).value ?? const [];
    final vendors = ref.watch(vendorsProvider).value ?? const [];
    final today = DateTime.now();
    bool isToday(DateTime? d) =>
        d != null &&
        d.year == today.year &&
        d.month == today.month &&
        d.day == today.day;

    final visible = [
      for (final r in requests)
        if (_inFilter(r) &&
            (_service == 'all' ||
                (_service == 'campaign'
                    ? r.campaignId.isNotEmpty
                    : r.service == _service)) &&
            (_search.isEmpty ||
                r.number.toLowerCase().contains(_search) ||
                r.customerName.toLowerCase().contains(_search) ||
                r.hotelName.toLowerCase().contains(_search) ||
                r.phone.contains(_search) ||
                r.city.toLowerCase().contains(_search)))
          r
    ];

    return DefaultTabController(
      length: 4,
      // The desk had no page padding at all: its title, its chips and
      // every row of its queue sat hard against the navigation rail,
      // while every other console screen breathes at AppSpace.lg. It
      // was the widest screen in the console and the only one that
      // looked unfinished.
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Title on its own line, toolbar in a Wrap. The old layout was
            // one Row with the title Expanded next to four chips and five
            // buttons: on any screen narrower than their combined width
            // the title collapsed to a one-letter-wide column of text and
            // the right-most buttons clipped off screen.
            Text('Procurement Desk',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.h2().copyWith(fontSize: 24)),
            const SizedBox(height: AppSpace.smd),
            Wrap(
                spacing: AppSpace.sm,
                runSpacing: AppSpace.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
              for (final (key, label, icon) in _serviceChips(requests))
                ChoiceChip(
                  avatar: Icon(icon,
                      size: 15,
                      color: _service == key ? Colors.white : null),
                  label: Text(label,
                      style: TextStyle(
                          fontSize: 12,
                          color:
                              _service == key ? Colors.white : null)),
                  selected: _service == key,
                  // Ice fill when selected — the same accent token
                  // the module tab bar uses. The console chip theme
                  // sets no selectedColor, so Material's muted
                  // default made the active desk read as grey.
                  // No checkmark: the desk icon stays the avatar.
                  selectedColor: cc.gold600,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _service = key),
                ),
              // P5 — ONE door, not five.
              //
              // This toolbar grew a button per panel: Margins, Vendor
              // pipeline, Sheet codes, Services registry, Pipelines. Five
              // peers with no grouping, and nothing on screen saying which
              // one holds the switch you came for — so the answer was to
              // open all of them in turn. The hub says what each panel
              // owns before it opens, and carries the glossary that stops
              // the desk, the sheet and the supplier meaning different
              // things by the same word.
              // Owner only: every panel in the hub writes /settings,
              // which firestore.rules reserves for the super admin.
              if (_isSuperAdmin)
                OutlinedButton.icon(
                  onPressed: () => showProcurementSettings(
                    context,
                    ref,
                    onMargins: () => _editMargins(context, ref),
                    onSheetCodes: () => _showSheetCodes(context),
                  ),
                  icon: const Icon(Icons.tune, size: 16),
                  label: const Text('Settings'),
                ),
              // The audit's answer to "is any of this actually working":
              // every integration asked live, in one place. It runs
              // testGateway, listVendorSheets and an allow-list audit —
              // three /admin/gateway actions, all on
              // `procurement.manage` — so without that key the report
              // comes back as three failures that say nothing about the
              // integrations and everything about the reader.
              if (canReach(ref, 'procurement.manage'))
                OutlinedButton.icon(
                  onPressed: () => _showDiagnostics(context),
                  icon: const Icon(Icons.monitor_heart_outlined, size: 16),
                  label: const Text('Diagnostics'),
                ),
              // The internal master register — every lead, one row each.
              //
              // Gated on `crm.edit`, which is what the SERVER requires:
              // server/app.js puts createCentralLeadsSheet,
              // setCentralLeadsSheet, appendCentralLead,
              // updateCentralLeads and syncLeadSheet in `crmActions` and
              // checks `perms["crm.edit"]`, while every other button on
              // this desk is checked against `procurement.manage`. The
              // register is a CRM artefact that happens to live on the
              // procurement screen, so the server gate is right and the
              // UI was the half that did not know: a hotels or transport
              // operator — `procurement.manage` yes, `crm.edit` no —
              // saw the button, pressed it, and got a refusal from the
              // API. A button that cannot work should not be offered.
              if (staffCan(ref.watch(staffSelfProvider).value, 'crm.edit'))
                OutlinedButton.icon(
                  onPressed: () => _showCentralLeads(context),
                  icon: const Icon(Icons.table_view_outlined, size: 16),
                  label: const Text('Central Leads'),
                ),
              // Its sibling on the other side of the sale: one row per
              // confirmed booking, for the booking's whole life — and
              // gated the same way, because createBookingSheet,
              // setBookingSheet and refreshBookingSheet sit in the
              // server's `crmActions` beside the Central Leads ones.
              // This sheet carries customer names and phone numbers;
              // `crm.edit` is the key that says you may hold those.
              if (canReach(ref, 'crm.edit'))
                OutlinedButton.icon(
                  onPressed: () => _showBookingSheet(context),
                  icon: const Icon(Icons.event_note_outlined, size: 16),
                  label: const Text('Booking Data'),
                ),
              // The desk's two manuals, generated on demand so they can
              // never drift from what the buttons actually do without the
              // code diff showing it. The supplier guide contains nothing
              // internal — it is written to be sent outside.
              MenuAnchor(
                menuChildren: [
                  MenuItemButton(
                    leadingIcon:
                        const Icon(Icons.admin_panel_settings_outlined,
                            size: 16),
                    onPressed: () => runPdfGuarded(printAdminGuidebook,
                        label: 'staff guide PDF'),
                    child: const Text('Staff guide (PDF)',
                        style: TextStyle(fontSize: 13)),
                  ),
                  MenuItemButton(
                    leadingIcon:
                        const Icon(Icons.storefront_outlined, size: 16),
                    onPressed: () => runPdfGuarded(printVendorGuidebook,
                        label: 'supplier guide PDF'),
                    child: const Text('Supplier guide (PDF)',
                        style: TextStyle(fontSize: 13)),
                  ),
                ],
                builder: (context, controller, _) => OutlinedButton.icon(
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  icon: const Icon(Icons.menu_book_outlined, size: 16),
                  label: const Text('Guides'),
                ),
              ),
              FilledButton.icon(
                onPressed: () {
                  // Published campaigns, so a hand-raised campaign lead
                  // rides the campaign's own vendor routing (§4).
                  final campaigns = [
                    for (final p
                        in ref.read(marketingPagesProvider).value ??
                            const <MarketingPage>[])
                      if (p.status == 'published')
                        (p.id, p.internalName.isEmpty ? p.id : p.internalName),
                  ];
                  showDialog<void>(
                      context: context,
                      builder: (_) => NewRequestDialog(
                          // 'campaign' is a VIEW, not a service — a new
                          // request typed here is an ordinary one.
                          initialService:
                              (_service == 'all' || _service == 'campaign')
                                  ? 'flight'
                                  : _service,
                          campaigns: campaigns));
                },
                icon: const Icon(Icons.add, size: 17),
                label: const Text('New request'),
              ),
              // Outlined, not filled: New request is this header's one
              // primary. Two filled buttons side by side made the desk
              // pick between them every time it opened the screen.
              OutlinedButton.icon(
                onPressed: _syncing ? null : _syncAll,
                icon: _syncing
                    ? SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: cc.gold600))
                    : const Icon(Icons.sync, size: 17),
                label: const Text('Sync vendor rates'),
              ),
            ]),
            const SizedBox(height: AppSpace.xl),
            // ── The board (§20) ───────────────────────────────────
            //
            // Computed from the requests and quotes already on screen,
            // never stored. A counter somebody increments drifts the first
            // time a write fails halfway, and a dashboard that is quietly
            // wrong is worse than one that is missing — it gets trusted.
            Builder(builder: (context) {
              // The band follows the desk chips above it. It once
              // read the global metrics whatever desk was picked, so
              // "Hotels" showed all-desks numbers over a hotels-only
              // table — two different truths on one screen. With a
              // desk selected, the same deskMetrics computation runs
              // over that desk's requests (and their quotes, linked
              // by request number); "all" keeps the shared provider.
              final deskRequests = _service == 'all'
                  ? requests
                  : [
                      for (final r in requests)
                        if (_service == 'campaign'
                            ? r.campaignId.isNotEmpty
                            : r.service == _service)
                          r
                    ];
              final deskNumbers = {
                for (final r in deskRequests) r.number
              };
              final m = _service == 'all'
                  ? ref.watch(deskMetricsProvider)
                  : deskMetrics(
                      requests: deskRequests,
                      quotes: [
                        for (final q in quotes)
                          if (deskNumbers.contains(q.requestNumber)) q
                      ],
                      rates: ref.watch(procurementFxProvider).value ??
                          FxRates.empty,
                    );
              // Vendors serving the selected desk, by the same
              // service-match rule the fan-out uses (legacy
              // match-all included). All/campaign = every enabled
              // vendor, as before.
              final vendorCount = (_service == 'all' ||
                      _service == 'campaign')
                  ? vendors.where((v) => v.enabled).length
                  : vendors.where((v) {
                      if (!v.enabled) return false;
                      if (v.servicesFieldPresent && v.services.isEmpty) {
                        return false;
                      }
                      final list = v.services.isNotEmpty
                          ? v.services
                          : (v.service.isEmpty
                              ? const <String>[]
                              : [v.service]);
                      return list.isEmpty || list.contains(_service);
                    }).length;
              String pct(double? v) =>
                  v == null ? '—' : '${(v * 100).round()}%';
              // Four headline numbers in one band; everything else is a
              // line of text under it. Thirteen identical tiles gave a
              // cancelled count the same weight as the queue the desk
              // actually works from, and pushed the tabs below the fold.
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.lg, vertical: AppSpace.md),
                      decoration: BoxDecoration(
                        color: cc.surface,
                        borderRadius:
                            BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: cc.line),
                        boxShadow: AppShadows.e1,
                      ),
                      child: LayoutBuilder(builder: (context, box) {
                        final numbers = <Widget>[
                          _bandNumber('Today',
                              deskRequests
                                  .where((r) => isToday(r.createdAt))
                                  .length),
                          _bandNumber(
                              'Awaiting vendors', m.awaitingVendors),
                          _bandNumber('Quotes in', m.quotesReceived),
                          _bandNumber(
                              'Confirmed',
                              m.byStatus[RequestStatus.confirmed] ?? 0),
                        ];
                        // Even columns at every width: 4 across on a
                        // desk screen, 2x2 on a phone — a loose Wrap
                        // left the fourth number stranded mid-row.
                        final cols = box.maxWidth >= 720 ? 4 : 2;
                        return Column(children: [
                          for (var r = 0; r < numbers.length; r += cols)
                            Padding(
                              padding: EdgeInsets.only(
                                  top: r == 0 ? 0 : AppSpace.md),
                              child: Row(children: [
                                for (var c = 0; c < cols; c++) ...[
                                  if (c > 0)
                                    const SizedBox(width: AppSpace.md),
                                  Expanded(
                                      child: r + c < numbers.length
                                          ? numbers[r + c]
                                          : const SizedBox.shrink()),
                                ],
                              ]),
                            ),
                        ]);
                      }),
                    ),
                    const SizedBox(height: AppSpace.smd),
                    // Text rather than tiles: a rate and a duration are
                    // not quantities, and rendering them in the same tile
                    // shape as "3 confirmed" invites them being read as
                    // one. The secondary counts ride along as text for
                    // the same reason — they inform, they do not headline.
                    // "Availability rate", because that is what the number
                    // IS (available quotes ÷ all quotes). "Reply rate"
                    // made a desk with honest "not available" answers
                    // read like suppliers were ignoring it.
                    Wrap(
                        spacing: AppSpace.md,
                        runSpacing: AppSpace.xs,
                        children: [
                          _inlineStat('Available', '${m.available}'),
                          _inlineStat(
                              'Not available', '${m.notAvailable}'),
                          _inlineStat('Under review',
                              '${m.byStatus[RequestStatus.underReview] ?? 0}'),
                          _inlineStat('Awaiting customer',
                              '${m.byStatus[RequestStatus.awaitingCustomer] ?? 0}'),
                          _inlineStat('Cancelled',
                              '${m.byStatus[RequestStatus.cancelled] ?? 0}'),
                          _inlineStat('Vendors', '$vendorCount'),
                          _inlineStat(
                              'Availability rate', pct(m.responseRate),
                              hint: 'Of the quotes that came back, how many '
                                  'said AVAILABLE. A supplier answering "not '
                                  'available" has still replied — this is '
                                  'about stock, not responsiveness.'),
                          _inlineStat(
                              'Typical reply',
                              humanDuration(m.medianResponse),
                              hint: 'Median time from sending a request to a '
                                  'supplier\'s quote landing. Median, not '
                                  'average — one three-week straggler does '
                                  'not move it.'),
                          if (m.hasQuotes)
                            _inlineStat('Quote range',
                                '${_rs(m.lowestQuotePkr)} – '
                                '${_rs(m.highestQuotePkr)}'),
                        ]),
                  ]);
            }),
            const SizedBox(height: AppSpace.xl),
            const ConsoleTabBar(
              tabs: ['Requests', 'Vendors', 'Delivery', 'Hotels'],
            ),
            const SizedBox(height: AppSpace.md),
            Expanded(
              child: TabBarView(children: [
                // ── Requests pipeline ─────────────────────────────────
                Column(children: [
                  // A Wrap, not a Row: chips + a 220px search + export
                  // icons cannot fit a 390px phone in one line, and a
                  // Row answers that by clipping the icons off screen.
                  Wrap(
                      spacing: AppSpace.smd,
                      runSpacing: AppSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                    for (final (key, label) in _filters)
                      ChoiceChip(
                        label: Text(label,
                            style: TextStyle(
                                color: _filter == key
                                    ? Colors.white
                                    : null)),
                        selected: _filter == key,
                        // Same ice selected state as the desk chips
                        // above — one chip grammar on this screen.
                        selectedColor: cc.gold600,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _filter = key),
                      ),
                    SizedBox(
                      width: 220,
                      child: TextField(
                        onChanged: _setSearch,
                        decoration: const InputDecoration(
                          hintText: 'Search number, name, hotel…',
                          prefixIcon: Icon(Icons.search, size: 18),
                          isDense: true,
                        ),
                      ),
                    ),
                    // Exports follow the FILTER and the SEARCH, not the
                    // whole collection. "Everything open for Makkah this
                    // week" is the thing anyone actually needs to send
                    // someone, and an export that silently ignores the
                    // filters above it produces a file nobody trusts twice.
                    if (visible.isNotEmpty) ...[
                      IconButton(
                        tooltip: 'Export these ${visible.length} to CSV',
                        onPressed: () => exportSheet(
                          'mavensfly-requests',
                          _requestHeaders,
                          [for (final r in visible) _requestRow(r, quotes)],
                        ),
                        icon: const Icon(Icons.table_view_outlined,
                            size: 19),
                      ),
                      IconButton(
                        tooltip: 'Export these ${visible.length} to PDF',
                        onPressed: () => runPdfGuarded(() => exportPdf(
                          'Procurement requests',
                          _requestHeaders,
                          [for (final r in visible) _requestRow(r, quotes)],
                          note: 'Filter: ${_filter.toUpperCase()}'
                              '${_service == 'all' ? '' : ' · desk: $_service'}'
                              '${_search.isEmpty ? '' : ' · search: "$_search"'}'
                              ' · ${visible.length} request(s).',
                        )),
                        icon: const Icon(Icons.picture_as_pdf_outlined,
                            size: 19),
                      ),
                    ],
                  ]),
                  // The board streams the newest 400. When the snapshot
                  // actually hits that cap, say so — otherwise an older
                  // still-open request silently vanishing from search
                  // reads as data loss.
                  if (requests.length >= 400)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                          'Showing the latest 400 requests — older ones '
                          'are not on this board or in its search.',
                          style: AppType.bodySmall(
                              color: cc.textTertiary)),
                    ),
                  const SizedBox(height: AppSpace.sm),
                  Expanded(
                    child: visible.isEmpty
                        ? (requests.isEmpty
                            ? EmptyState.noneExist(
                                icon: Icons.inbox_outlined,
                                title: 'No requests yet',
                                message: 'New enquiries land on this '
                                    'board as they are submitted. '
                                    'Raise the first one to start '
                                    'the pipeline.',
                                action: FilledButton.icon(
                                  onPressed: () {
                                    final campaigns = [
                                      for (final p in ref
                                              .read(marketingPagesProvider)
                                              .value ??
                                          const <MarketingPage>[])
                                        if (p.status == 'published')
                                          (p.id,
                                           p.internalName.isEmpty
                                               ? p.id
                                               : p.internalName),
                                    ];
                                    showDialog<void>(
                                        context: context,
                                        builder: (_) => NewRequestDialog(
                                            initialService:
                                                (_service == 'all' ||
                                                        _service ==
                                                            'campaign')
                                                    ? 'flight'
                                                    : _service,
                                            campaigns: campaigns));
                                  },
                                  icon: const Icon(Icons.add, size: 16),
                                  label: const Text('New request'),
                                ),
                              )
                            : const EmptyState.noMatch(
                                title: 'No requests match',
                                message: 'Nothing matches the current '
                                    'desk, status filter or search. '
                                    'Try a different combination.',
                              ))
                        : AppTable<HotelRequest>(
                            stateKey: 'desk-requests',
                            // The longest list in the console: the header
                            // and pager stay put while rows scroll
                            // between them, inside the table's own box.
                            stickyHeader: true,
                            rows: visible,
                            rowId: (r) => r.id,
                            columns: requestColumns(quotes),
                            // One search box: the screen's field above
                            // already filters this list (number, name,
                            // hotel, phone, city). The table's own
                            // would stack a second near-identical box
                            // filtering an already-filtered list.
                            showSearch: false,
                            // No export button: this board already has
                            // Excel and PDF above, driven by
                            // _requestHeaders/_requestRow so the two
                            // cannot drift. A second export producing a
                            // different file is worse than one.
                            onOpen: (r) => showDialog<void>(
                              context: context,
                              builder: (_) => _RequestDialog(requestId: r.id),
                            ),
                            quickView: (context, r) =>
                                _requestPeek(context, r, quotes),
                            rowActions: (context, r) => _requestRowActions(r),
                            emptyTitle: 'No requests here yet.',
                            emptyHint: 'New enquiries land on this board '
                                'as they are submitted.',
                          ),
                  ),
                ]),
                // ── Vendors ───────────────────────────────────────────
                _VendorsTab(requests: requests, desk: _service),
                // ── Did any of it actually arrive ─────────────────────
                const AdminDeliveryTab(),
                // ── Hotel directory content ───────────────────────────
                const _HotelsTab(),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  /// The §16 internal document: supplier names, costs and margins on
  /// paper, for the desk's own records. The comparison comes from the
  /// SAME compareQuotes call the review dialog uses.
  ///
  /// The approved figures come from TWO places while the estate
  /// migrates: `hotelRequests/{id}/private/costing`, where they belong
  /// (the customer can read the parent document, not its
  /// subcollections), and the parent itself for requests approved
  /// before the move. The private copy wins. The server sweep
  /// (runCostingPrivacySweep) empties the parent side over time; this
  /// reader needs no change when it finishes.
  Future<void> _internalCostingPdf(HotelRequest r) async {
    final quotes = (ref.read(hotelQuotesProvider).value ?? const [])
        .where((q) => q.requestNumber == r.number)
        .toList(growable: false);
    final vendors = ref.read(vendorsProvider).value ?? const [];
    final insights = compareQuotes(
      quotes,
      {for (final v in vendors) v.id: v},
      policy:
          ref.read(marginPolicyProvider).value ?? const MarginPolicy(),
      serviceKey: r.category.id,
      rates: ref.read(procurementFxProvider).value ?? FxRates.empty,
    );
    var raw = const <String, dynamic>{};
    try {
      final doc = FirebaseFirestore.instance
          .collection('hotelRequests')
          .doc(r.id);
      final both = await Future.wait([
        doc.get(),
        doc.collection('private').doc('costing').get(),
      ]);
      raw = {
        ...(both[0].data() ?? const <String, dynamic>{}),
        ...(both[1].data() ?? const <String, dynamic>{}),
      };
    } catch (_) {/* the sheet renders without the approved block */}
    Map<String, dynamic>? docSettings;
    try {
      docSettings =
          (await FirebaseFirestore.instance.doc('settings/docs').get())
              .data();
    } catch (_) {/* built-in footer lines */}
    await printInternalCostingPdf(
        request: r,
        insights: insights,
        raw: raw,
        docSettings: docSettings);
  }


  /// Everything the old row's trailing edge carried, kept.
  ///
  /// The pills moved to columns; these are the ACTIONS, which stay per
  /// row because that is what they act on. The conditional ones — send
  /// when nothing was delivered, repair when something was — are still
  /// conditional on exactly the same states, now read from the shared
  /// derivation rather than re-tested inline.
  /// firestore.rules: deleting a request (and its documents and
  /// fan-out ledger) and writing /settings are the owner's alone. The
  /// controls that do those things are offered on the same terms — a
  /// 'Delete request' that ends in a permission error is worse than no
  /// button.
  bool get _isSuperAdmin =>
      ref.read(staffSelfProvider).value?.department == Department.superAdmin;

  /// The row keeps ONE always-visible button — the conditional "send"
  /// when nothing was delivered, because that is the one that unblocks
  /// a request — and folds the rest into a menu. Eight icon buttons in
  /// a 76px slot were laid out from the left and the last three
  /// (Comms log, Delete, Open) were clipped off every row; a menu holds
  /// any number and names each action in words.
  List<Widget> _requestRowActions(HotelRequest r) {
    final pipeline = requestPipelineState(r);
    final visible = <Widget>[
      if (pipeline.label == 'NO VENDOR MATCHED' ||
          (r.fanoutHeld.isNotEmpty && r.fanoutHeld != 'pipeline off'))
        _sendToVendorsButton(r.id),
    ];
    final menu = _requestRowMenu(r);
    return [
      ...visible,
      PopupMenuButton<VoidCallback>(
        tooltip: 'More actions',
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 220),
        icon: const Icon(Icons.more_horiz, size: 17),
        onSelected: (go) => go(),
        itemBuilder: (_) => [
          for (final (icon, label, go) in menu)
            PopupMenuItem<VoidCallback>(
              value: go,
              height: 36,
              child: Row(children: [
                Icon(icon, size: 16, color: cc.textSecondary),
                const SizedBox(width: AppSpace.sm),
                Text(label, style: AppType.bodyDense()),
              ]),
            ),
        ],
      ),
    ];
  }

  /// The row's actions as (icon, label, action), in the order the old
  /// button strip had them. Kept as data so the menu and any future
  /// surface (a keyboard shortcut, a bulk bar) read the same list.
  List<(IconData, String, VoidCallback)> _requestRowMenu(HotelRequest r) {
    final actions = _legacyRequestRowActions(r);
    return [
      for (final w in actions)
        if (w is IconButton && w.onPressed != null)
          ((w.icon as Icon).icon ?? Icons.circle, w.tooltip ?? '',
              w.onPressed!),
    ];
  }

  List<Widget> _legacyRequestRowActions(HotelRequest r) {
    final pipeline = requestPipelineState(r);
    final delivery = requestDeliveryState(r);
    return [
      if (pipeline.label == 'NO VENDOR MATCHED' ||
          (r.fanoutHeld.isNotEmpty && r.fanoutHeld != 'pipeline off'))
        _sendToVendorsButton(r.id),
      // Available on a DELIVERED request: the row is there and a cell
      // in it is wrong, which is not a delivery problem and must not be
      // treated as one.
      if (r.fanoutDelivered > 0) _repairRowButton(r.id),
      if (delivery.tone == RequestTone.bad)
        IconButton(
          tooltip: 'Retry customer email + WhatsApp',
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.notifications_active_outlined, size: 17),
          // Awaited with feedback: the fire-and-forget version gave no
          // sign anything was queued, so a failed write read as a dead
          // button.
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            try {
              await FirebaseFirestore.instance
                  .collection('hotelRequests')
                  .doc(r.id)
                  .update({'notifyCustomerRetry': true})
                  .timeout(const Duration(seconds: 10));
              messenger.showSnackBar(const SnackBar(
                  content: Text('Queued — the server retries both '
                      'channels now.')));
            } catch (e) {
              messenger.showSnackBar(SnackBar(
                  content: Text('Could not queue the retry: $e')));
            }
          },
        ),
      IconButton(
        tooltip: r.fanoutDone && r.fanoutDelivered > 0
            ? 'Re-send to vendors'
            : 'Send to vendors',
        visualDensity: VisualDensity.compact,
        icon: Icon(
            r.fanoutDone && r.fanoutDelivered > 0
                ? Icons.outgoing_mail
                : Icons.send_outlined,
            size: 17),
        onPressed: () => showResendDialog(context, ref, r),
      ),
      IconButton(
        tooltip: 'Internal costing sheet (PDF) — supplier costs & '
            'margins. Never send to a customer',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.calculate_outlined, size: 17),
        onPressed: () => runPdfGuarded(() => _internalCostingPdf(r),
            label: 'internal costing PDF'),
      ),
      IconButton(
        tooltip: 'Communications log — every sheet, WhatsApp and email '
            'touch for this request',
        visualDensity: VisualDensity.compact,
        icon: const Icon(Icons.history, size: 17),
        onPressed: () => showCommsLogDialog(context, r),
      ),
      if (_isSuperAdmin)
        IconButton(
        tooltip: 'Delete request',
        visualDensity: VisualDensity.compact,
        icon: Icon(Icons.delete_outline,
            size: 17, color: cc.textTertiary),
        onPressed: () => _confirmDeleteRequest(context, r),
      ),
    ];
  }

  /// The peek: what the row could not fit, without opening the request.
  Widget _requestPeek(
      BuildContext context, HotelRequest r, List<VendorQuote> quotes) {
    final n = quotes.where((q) => q.requestNumber == r.number).length;
    final pipeline = requestPipelineState(r);
    final delivery = requestDeliveryState(r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(r.customerName.isEmpty ? r.number : r.customerName,
            style: AppType.h3().copyWith(fontSize: 15)),
        Text(r.number, style: AppType.labelSmall()),
        const SizedBox(height: AppSpace.sm),
        Wrap(spacing: 4, runSpacing: 4, children: [
          _statusPill(r.status),
          _deskPill(pipeline.label, _toneColour(pipeline.tone)),
          if (delivery.label != '—')
            _deskPill(delivery.label, _toneColour(delivery.tone)),
        ]),
        const SizedBox(height: AppSpace.sm),
        Text(_requestSummary(r), style: AppType.bodyDense()),
        const SizedBox(height: AppSpace.sm),
        DetailRow('Service', r.service),
        DetailRow('Phone', r.phone.isEmpty ? '—' : r.phone),
        DetailRow('City / route', r.city.isEmpty ? '—' : r.city),
        DetailRow('Quotes', n == 0 ? 'none yet' : '$n'),
        // Why the state is what it is, in words. The old board put this
        // in a tooltip, which is invisible to anybody not hovering the
        // exact pill.
        const SizedBox(height: AppSpace.sm),
        Text('To suppliers',
            style: AppType.labelSmall().copyWith(
                fontWeight: FontWeight.w700)),
        Text(pipeline.detail, style: AppType.bodyDense()),
        if (delivery.label != '—') ...[
          const SizedBox(height: AppSpace.xs),
          Text('To customer',
              style: AppType.labelSmall().copyWith(
                  fontWeight: FontWeight.w700)),
          Text(delivery.detail, style: AppType.bodyDense()),
        ],
      ],
    );
  }

  /// One of the board band's four headline numbers. No card of its own:
  /// the band is the surface, and four cards inside it would just be
  /// the old tile grid wearing a bigger coat.
  Widget _bandNumber(String label, int value) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$value', style: AppType.price().copyWith(fontSize: 30)),
          const SizedBox(height: AppSpace.xs),
          // 10 px, not 9: this label names the figure above it. The
          // tracking comes down with it so "AWAITING VENDORS" still
          // sits on one line in the two-column band of a 360 px phone
          // (about 116 of 123 px).
          Text(label.toUpperCase(),
              style: AppType.eyebrow(color: cc.textTertiary)
                  .copyWith(fontSize: 10, letterSpacing: 0.8)),
        ],
      );
}

/// The procurement board's columns.
///
/// The two derived states — did it reach a supplier, did it reach the
/// customer — are COLUMNS here rather than pills crammed into a row's
/// trailing edge. That is the whole point: a state you cannot sort by is
/// a state you have to hunt for, and "show me everything that failed"
/// was a scroll-and-squint across four hundred rows.
///
/// Both sort by RANK, not alphabetically: ascending puts what needs a
/// human at the top, which is what a board is for. Alphabetically,
/// "DELIVERED 3" sorts above "HELD".
List<AppColumn<HotelRequest>> requestColumns(List<VendorQuote> quotes) {
  int quoteCount(HotelRequest r) =>
      quotes.where((q) => q.requestNumber == r.number).length;

  return [
    AppColumn(
      id: 'number',
      label: 'Request',
      // Fixed, like the quotations list: a flex share ellipsised the
      // full request number (MF-REQ-20260813-0001) on laptop widths.
      width: 196,
      text: (r) => r.number,
    ),
    AppColumn(
      id: 'date',
      label: 'Date',
      width: 112,
      text: (r) {
        final d = r.createdAt;
        return d == null ? '—' : DateFormat('d MMM yyyy').format(d);
      },
      sortKey: (r) => r.createdAt?.millisecondsSinceEpoch ?? 0,
    ),
    AppColumn(
      id: 'customer',
      label: 'Customer',
      flex: 2,
      text: (r) => r.customerName,
    ),
    AppColumn(
      id: 'summary',
      label: 'What was asked for',
      flex: 4,
      text: _requestSummary,
    ),
    AppColumn(
      id: 'pipeline',
      label: 'To suppliers',
      width: 150,
      text: (r) => requestPipelineState(r).label,
      sortKey: (r) => requestPipelineState(r).rank,
      cell: (context, r) {
        final st = requestPipelineState(r);
        return Tooltip(
          message: st.detail,
          child: _deskPill(st.label, _toneColour(st.tone)),
        );
      },
    ),
    AppColumn(
      id: 'delivery',
      label: 'To customer',
      width: 150,
      text: (r) => requestDeliveryState(r).label,
      sortKey: (r) => requestDeliveryState(r).rank,
      cell: (context, r) {
        final st = requestDeliveryState(r);
        if (st.label == '—') {
          return Text('—',
              style: AppType.bodyDense(color: cc.textTertiary));
        }
        return Tooltip(
          message: st.detail,
          child: _deskPill(st.label, _toneColour(st.tone)),
        );
      },
    ),
    AppColumn(
      id: 'quotes',
      label: 'Quotes',
      width: 74,
      numeric: true,
      text: (r) => '${quoteCount(r)}',
      sortKey: quoteCount,
    ),
    AppColumn(
      id: 'status',
      label: 'Status',
      // Wide enough for the longest pill ("SENT TO VENDORS") on one
      // line; at 118 it wrapped to two and clipped the row menu.
      width: 152,
      text: (r) => r.status.label,
      cell: (context, r) => _statusPill(r.status),
    ),
    AppColumn(
      id: 'service',
      label: 'Service',
      flex: 2,
      hiddenByDefault: true,
      text: (r) => r.service,
    ),
    AppColumn(
      id: 'phone',
      label: 'Phone',
      flex: 2,
      hiddenByDefault: true,
      text: (r) => r.phone,
    ),
    AppColumn(
      id: 'city',
      label: 'City / route',
      flex: 2,
      hiddenByDefault: true,
      text: (r) => r.city,
    ),
    AppColumn(
      id: 'checkIn',
      label: 'Check-in',
      width: 104,
      hiddenByDefault: true,
      // A request with no check-in carries the model's DateTime(2000)
      // default; formatting it unconditionally printed "1 Jan 2000"
      // as though the customer had asked for it. Presence, not the
      // magic value, decides — same guard _requestSummary uses.
      text: (r) => r.hasCheckIn
          ? DateFormat('d MMM yyyy').format(r.checkIn)
          : '—',
      // A date rendered "3 Sep 2026" sorts alphabetically into
      // nonsense — April first, every year at once.
      sortKey: (r) => r.checkIn.millisecondsSinceEpoch,
    ),
  ];
}

Color _toneColour(RequestTone t) => switch (t) {
      RequestTone.bad => cc.error,
      RequestTone.warn => cc.gold700,
      RequestTone.good => cc.success,
      RequestTone.quiet => cc.ink500,
    };

/// Columns for the request exports — one definition for CSV and PDF, so
/// the two cannot drift.
const _requestHeaders = <String>[
  'Request No', 'Status', 'Service', 'Customer', 'Phone', 'City / route',
  'Hotel / option', 'Check-in', 'Check-out', 'Rooms', 'Pax', 'Quotes',
  'Received',
];

List<String> _requestRow(HotelRequest r, List<VendorQuote> quotes) => [
      r.number,
      r.status.label,
      r.service,
      r.customerName,
      r.phone,
      r.city,
      r.hotelName,
      // Absent fields export as a dash, not the model's defaults:
      // a dateless request exported "1 Jan 2000" check-in/out and a
      // phantom 1 room / default pax into files people forward.
      r.hasCheckIn ? DateFormat('d MMM yyyy').format(r.checkIn) : '—',
      r.hasCheckOut ? DateFormat('d MMM yyyy').format(r.checkOut) : '—',
      r.hasRooms ? '${r.rooms}' : '—',
      r.hasPax ? '${r.adults + r.children}' : '—',
      '${quotes.where((q) => q.requestNumber == r.number).length}',
      _dt(r.createdAt),
    ];

/// A secondary board figure as a line of text — label, then value. The
/// hint (where a figure needs its definition) rides as a tooltip, the
/// same as the tile it replaced.
Widget _inlineStat(String label, String value, {String? hint}) {
  final line = Text.rich(TextSpan(children: [
    TextSpan(
        text: '$label  ',
        style: AppType.bodySmall(color: cc.textTertiary)
            .copyWith(fontSize: 11.5)),
    TextSpan(
        text: value,
        style: _tab(AppType.bodySmall(color: cc.textPrimary)
            .copyWith(fontSize: 11.5, fontWeight: FontWeight.w700))),
  ]));
  if (hint == null) return line;
  return Tooltip(
      message: hint,
      waitDuration: const Duration(milliseconds: 250),
      constraints: const BoxConstraints(maxWidth: 340),
      child: line);
}

/// A small named-state pill for the request card's trailing row.
Widget _deskPill(String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: AppType.eyebrow(color: color).copyWith(fontSize: 9.5)),
    );

/// Per-request send / re-send (DEFECT 4): the one delivery control that
/// was missing. Shows WHICH vendors will be hit, asks for confirmation
/// when the request has already been sent, fires the same idempotent
/// fanoutRetry path the server already supports, and then reports the
/// PER-VENDOR result inline — delivered or failed with the reason — by
/// streaming the fan-out ledger, not with a snackbar.
Future<void> showResendDialog(
    BuildContext context, WidgetRef ref, HotelRequest r) async {
  final vendors = ref.read(vendorsProvider).value ?? const <Vendor>[];
  // MIRRORS functions/request-fanout.js selectVendors: a vendor whose
  // document predates the service chips (no `services` field, no
  // legacy `service`) is general-purpose and receives EVERYTHING; an
  // admin who unticked every chip (empty array PRESENT) matches
  // nothing. The old contains() check silently hid every legacy
  // match-all supplier from this preview while the server still sent
  // to them — the dialog and the fan-out disagreed about who gets hit.
  final matched = vendors.where((v) {
    if (!v.enabled || !v.includeInFanout) return false;
    if (v.servicesFieldPresent && v.services.isEmpty) return false;
    final list = v.services.isNotEmpty
        ? v.services
        : (v.service.isEmpty ? const <String>[] : [v.service]);
    if (list.isEmpty) return true; // legacy match-all
    return list.contains(r.service);
  }).toList();
  await showDialog<void>(
    context: context,
    builder: (dialogContext) =>
        _SendToVendorsDialog(request: r, matched: matched),
  );
}

/// The Send-to-vendors dialog, as its own widget so it can own a timer.
///
/// ── WHY IT USED TO HANG ────────────────────────────────────────────────
///
/// It decided the attempt had finished by comparing the fan-out ledger's
/// `at` against the moment the button was pressed. Those are two
/// different clocks: `at` is written by the server, `pressedAt` came
/// from the operator's browser. A machine running a few minutes fast —
/// entirely ordinary — made every freshly written ledger look OLDER than
/// the press, so a delivery that had demonstrably succeeded sat on
/// "Delivering…" until someone gave up and clicked again.
///
/// Two more ways it could stall, both real:
///   - a HELD outcome (pipeline off, service disabled, a missing
///     required field) wrote no ledger row at all, so there was nothing
///     to wait for. Fixed at the source too — see writeLedger in
///     request-fanout.js — but the dialog now also watches the request's
///     own `fanout` and says what it was held for;
///   - nothing running at all (API down, quota hold): an infinite
///     spinner told the operator nothing.
///
/// So: no clocks. The ledger's `at` is read ONCE before the retry flag
/// is written — before the server can possibly have acted — and any
/// change from that value is the completion signal. And the wait is
/// BOUNDED: after 45 seconds the spinner stops and says plainly what is
/// and is not known, because "I don't know yet" is information and a
/// spinner is not.
class _SendToVendorsDialog extends StatefulWidget {
  const _SendToVendorsDialog({required this.request, required this.matched});

  final HotelRequest request;
  final List<Vendor> matched;

  @override
  State<_SendToVendorsDialog> createState() => _SendToVendorsDialogState();
}

class _SendToVendorsDialogState extends State<_SendToVendorsDialog> {
  bool _sent = false;
  bool _timedOut = false;
  bool _sendFailed = false;
  /// The ledger's `at` BEFORE the send. Any different value is this
  /// attempt's result. Null = there was no ledger row yet, so the first
  /// row to appear is ours.
  String? _beforeAt;
  Timer? _deadline;

  static const _waitFor = Duration(seconds: 45);

  @override
  void dispose() {
    _deadline?.cancel();
    super.dispose();
  }

  HotelRequest get r => widget.request;
  DocumentReference<Map<String, dynamic>> get _ledger =>
      FirebaseFirestore.instance.doc('requestFanout/hotelRequests_${r.id}');

  Future<void> _send() async {
    final db = FirebaseFirestore.instance;
    // Read the baseline FIRST: the retry flag has not been written yet,
    // so the server cannot have moved this document underneath us.
    String? before;
    try {
      before = (await _ledger.get().timeout(const Duration(seconds: 10)))
          .data()?['at'] as String?;
    } on Exception {
      // Offline or a dropped channel. The stream's own first value
      // becomes the baseline instead — see the builder.
    }
    // Same 10-second verdict the sibling send buttons already use:
    // without it a refused flag write hung this dialog on
    // "Delivering…" forever with no verdict at all.
    try {
      await db
          .collection('hotelRequests')
          .doc(r.id)
          .update({'fanoutRetry': true})
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      if (mounted) setState(() => _sendFailed = true);
      return;
    }
    if (!mounted) return;
    setState(() {
      _sent = true;
      _sendFailed = false;
      _beforeAt = before;
    });
    _deadline = Timer(_waitFor, () {
      if (mounted) setState(() => _timedOut = true);
    });
  }

  @override
  Widget build(BuildContext dialogContext) {
    final matched = widget.matched;
    final alreadySent = r.fanoutDone && r.fanoutDelivered > 0;
    final sent = _sent;
    return _buildDialog(dialogContext, matched, alreadySent, sent);
  }

  /// What the operator sees while the result has not landed.
  ///
  /// It stops. A spinner that never resolves is the thing being fixed
  /// here: it says "wait" forever and gives a busy person no way to tell
  /// a slow delivery from a dead one, so they click again — and a second
  /// click is a second fan-out.
  ///
  /// After the deadline it says what is actually known: the request WAS
  /// queued (the flag write succeeded, or we would have thrown), the
  /// result is not visible yet, and where to look. Never "failed", which
  /// would be a claim nobody has verified.
  Widget _waiting(bool channelError) {
    if (_timedOut) {
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(Icons.schedule, size: 15, color: cc.gold700),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
              'No result after ${_waitFor.inSeconds}s. The send WAS '
              'queued — do not click again, a second click is a second '
              'fan-out. Check Recent distributions, or Diagnostics if '
              'the backend looks down; the result appears there when it '
              'lands.',
              style: AppType.bodySmall(color: cc.gold700)),
        ),
      ]);
    }
    return Row(children: [
      const SizedBox(
          width: 13, height: 13,
          child: CircularProgressIndicator(strokeWidth: 2)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
            channelError
                ? 'Still delivering — connection blip, result will '
                    'appear when it recovers. Do not re-click.'
                : 'Delivering…',
            style: AppType.bodySmall()),
      ),
    ]);
  }

  Widget _buildDialog(BuildContext dialogContext, List<Vendor> matched,
      bool alreadySent, bool sent) {
    return AlertDialog(
        title: Text(alreadySent
            ? 'Re-send ${r.number} to vendors?'
            : 'Send ${r.number} to vendors'),
        content: SizedBox(
          width: dialogWidth(context, 440),
          // Bounded + scrolling: a long matched-vendor list (or a
          // long delivery report) must not push the actions off a
          // short viewport.
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * .62),
            child: SingleChildScrollView(
              child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (matched.isEmpty)
                _inlineBanner(
                    icon: Icons.error_outline,
                    text: 'No enabled vendor covers "${r.service}". '
                        'Add one under Vendor pipeline, or tick the '
                        'service on an existing vendor, then send.',
                    color: cc.error)
              else ...[
                Text(
                    'This will deliver to '
                    '${matched.length} vendor${matched.length == 1 ? '' : 's'}:',
                    style: AppType.bodySmall()),
                const SizedBox(height: 6),
                for (final v in matched)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(children: [
                      const Icon(Icons.storefront_outlined, size: 14),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(v.name,
                              style: AppType.bodySmall()
                                  .copyWith(fontWeight: FontWeight.w600))),
                    ]),
                  ),
                if (alreadySent) ...[
                  const SizedBox(height: 8),
                  Text(
                      'This request was already sent. Sheets holding the '
                      'row are refreshed in place: the request columns '
                      'update, "Sent On" keeps the original time, the '
                      'change is stamped in "Last updated", and the '
                      'vendor\'s quote is untouched.',
                      style:
                          AppType.bodySmall(color: cc.textSecondary)),
                ],
              ],
              if (_sendFailed) ...[
                const SizedBox(height: AppSpace.md),
                _inlineBanner(
                    icon: Icons.error_outline,
                    text: 'Could not queue the send — nothing was '
                        'delivered. Check the connection and press '
                        'Send again.',
                    color: cc.error),
              ],
              if (sent) ...[
                const SizedBox(height: AppSpace.md),
                Text('Delivery result',
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: _ledger.snapshots(),
                  builder: (context, snap) {
                    // A dropped Firestore channel is NOT a failed
                    // delivery. The night this shipped, Listen channels
                    // answered 503 and every abort was rendered as
                    // DELIVERY FAILED while the rows sat in the vendor
                    // sheets. An error here reads as "still delivering"
                    // and the stream resumes when the channel recovers
                    // — the ledger document is the only truth.
                    final data = snap.data?.data();
                    final at = data?['at'] as String?;
                    // NO CLOCKS. `at` is the server's; anything we could
                    // compare it against here is the browser's, and a
                    // machine running a few minutes fast is what made a
                    // successful delivery look like an unfinished one.
                    // A value different from the pre-send baseline is
                    // this attempt's result, whatever either clock says.
                    final done = data != null && at != null &&
                        at != _beforeAt;
                    if (!done) {
                      return _waiting(snap.hasError);
                    }
                    final error = data['error'] as String? ?? '';
                    final held = data['held'] as String? ?? '';
                    if (held.isNotEmpty) {
                      // The server decided NOT to send, and said why.
                      // This used to write no ledger row at all, so the
                      // dialog waited forever for a delivery that was
                      // never going to be attempted.
                      final missing = [
                        for (final m in (data['missing'] as List? ?? const []))
                          m.toString(),
                      ];
                      return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Icons.pause_circle_outline,
                                size: 15, color: cc.gold700),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                  'HELD — not sent: $held'
                                  '${missing.isEmpty ? '' : ' '
                                      '(${missing.join(', ')})'}. '
                                  'Nothing reached any vendor.',
                                  style: AppType.bodySmall(
                                      color: cc.gold700)),
                            ),
                          ]);
                    }
                    final rows = [
                      for (final v in (data['vendors'] as List? ?? const []))
                        Map<String, dynamic>.from(v as Map),
                    ];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (error.isNotEmpty)
                          Text(
                              error == 'empty_requirement_payload'
                                  ? 'FAILED: the request has no '
                                      'requirement details to send — fill '
                                      'the request fields first.'
                                  : 'FAILED: $error',
                              style:
                                  AppType.bodySmall(color: cc.error)),
                        for (final v in rows)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(children: [
                              Icon(
                                  v['sheet'] == 'ok'
                                      ? Icons.check_circle
                                      : Icons.error_outline,
                                  size: 14,
                                  color: v['sheet'] == 'ok'
                                      ? cc.success
                                      : cc.error),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                    '${v['name']}: '
                                    '${v['sheet'] == 'ok' ? 'delivered' : v['sheet']}',
                                    style: AppType.bodySmall().copyWith(
                                        fontSize: 11.5)),
                              ),
                            ]),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(sent ? 'Close' : 'Cancel'),
          ),
          if (!sent)
            Tooltip(
              message: matched.isEmpty
                  ? 'No eligible vendor for ${r.service} — configure one '
                      'in Vendor pipeline first'
                  : '',
              child: FilledButton.icon(
                icon: const Icon(Icons.send, size: 16),
                label: Text(alreadySent ? 'Re-send' : 'Send'),
                onPressed: matched.isEmpty ? null : _send,
              ),
            ),
        ],
      );
  }
}

/// The communications log for ONE request (§14 of the vendor brief):
/// every sheet delivery, vendor WhatsApp, staff ping, customer email
/// and customer WhatsApp that touched this Request Number, with the
/// exact failure reason where one failed. Assembled read-only from the
/// ledgers the server already writes — this dialog invents nothing.
Future<void> showCommsLogDialog(BuildContext context, HotelRequest r) {
  final db = FirebaseFirestore.instance;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Communications — ${r.number}'),
      content: SizedBox(
        width: dialogWidth(context, 560),
        height: (MediaQuery.sizeOf(context).height * .62)
            .clamp(280.0, 520.0),
        child: FutureBuilder<List<dynamic>>(
          future: Future.wait([
            db.doc('requestFanout/hotelRequests_${r.id}').get(),
            db
                .collection('vendorMessages')
                .where('requestRef', isEqualTo: r.number)
                .get(),
            db
                .collection('hotelQuotes')
                .where('requestNumber', isEqualTo: r.number)
                .get(),
          ]),
          builder: (context, snap) {
            // An errored future has no data either — without this
            // branch a refused read spun forever and read as a
            // delivery log that never loads.
            if (snap.hasError) {
              return Center(
                child: Text(
                    'Could not load the communications log: '
                    '${snap.error}',
                    style: AppType.bodySmall(color: cc.error)),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final fanout =
                (snap.data![0] as DocumentSnapshot).data()
                        as Map<String, dynamic>? ??
                    const {};
            final messages = [
              for (final d
                  in (snap.data![1] as QuerySnapshot).docs)
                {'id': d.id, ...d.data() as Map<String, dynamic>}
            ]..sort((a, b) =>
                '${a['at'] ?? ''}'.compareTo('${b['at'] ?? ''}'));
            final quoteRows = [
              for (final d
                  in (snap.data![2] as QuerySnapshot).docs)
                {'id': d.id, ...d.data() as Map<String, dynamic>}
            ]..sort((a, b) => '${a['respondedAt'] ?? ''}'
                .compareTo('${b['respondedAt'] ?? ''}'));
            Widget line(bool ok, String text, [String detail = '']) =>
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                          ok
                              ? Icons.check_circle_outline
                              : Icons.error_outline,
                          size: 15,
                          color:
                              ok ? cc.success : cc.error),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(text,
                                style: AppType.bodySmall()
                                    .copyWith(fontSize: 12)),
                            if (detail.isNotEmpty)
                              Text(detail,
                                  style: AppType.bodySmall(
                                          color: ok
                                              ? cc.textTertiary
                                              : cc.error)
                                      .copyWith(fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
            Widget heading(String t) => Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 6),
                  child: Text(t,
                      style: AppType.eyebrow(color: cc.textTertiary)),
                );
            final sheetRows = [
              for (final v in (fanout['vendors'] as List? ?? const []))
                if (v is Map) Map<String, dynamic>.from(v),
            ];
            final waRows = [
              for (final v in (fanout['whatsapp'] as List? ?? const []))
                if (v is Map) Map<String, dynamic>.from(v),
            ];
            return ListView(children: [
              heading('GOOGLE SHEET DELIVERY'),
              if (fanout.isEmpty)
                line(false, 'No fan-out record yet',
                    'The request has not been sent to vendors.'),
              if (fanout['held'] != null)
                line(false, 'Held: ${fanout['held']}',
                    (fanout['missing'] as List? ?? const [])
                        .join(', ')),
              for (final v in sheetRows)
                line(v['sheet'] == 'ok',
                    '${v['name'] ?? v['vendor']}',
                    v['sheet'] == 'ok'
                        ? 'row delivered'
                        : '${v['sheet']}'),
              heading('VENDOR WHATSAPP'),
              if (waRows.isEmpty && messages.isEmpty)
                line(false, 'No vendor WhatsApp recorded',
                    'Quiet hours queueing or notifications off.'),
              for (final w in waRows)
                line(
                    w['ok'] == true || w['queued'] == true,
                    w['queued'] == true
                        // The server sends UTC text; the desk reads
                        // the release hour on its own clock.
                        ? 'Queued (quiet hours) until '
                            '${momentOfRaw(w['until'])}'
                        : w['ok'] == true
                            ? 'Sent'
                                '${w['template'] != null ? ' (approved template)' : ''}'
                            : w['skipped'] != null
                                ? 'Skipped: ${w['skipped']}'
                                : 'Failed',
                    w['error']?.toString() ?? ''),
              for (final m in messages)
                line(
                    m['sent'] == true,
                    '${m['kind'] ?? 'message'} › vendor '
                    '${m['vendorId'] ?? ''}'
                    '${m['sent'] == true ? ' — delivered' : m['sendAfter'] != null && m['deliveredAt'] == null ? ' — queued' : ' — failed'}',
                    m['error']?.toString() ?? ''),
              heading('QUOTATIONS RECEIVED'),
              if (quoteRows.isEmpty)
                line(true, 'No quotation yet',
                    'Vendors quote in their sheets; the pull imports '
                    'them here automatically.'),
              for (final q in quoteRows)
                line(
                    true,
                    '${q['vendorName'] ?? q['vendorId'] ?? 'vendor'} — '
                    '${q['available'] == false ? 'not available' : '${q['currency'] ?? 'PKR'} ${q['rate'] is num ? NumberFormat('#,##0').format((q['rate'] as num).toInt()) : (q['rate'] ?? '?')}'}',
                    [
                      if ('${q['validity'] ?? ''}'.isNotEmpty)
                        'valid until ${q['validity']}',
                      if ('${q['attachmentUrl'] ?? ''}'.isNotEmpty)
                        'attachment filed',
                      if ('${q['status'] ?? ''}'.isNotEmpty)
                        '${q['status']}',
                    ].join(' · ')),
              heading('CUSTOMER DELIVERY'),
              if (r.emailStatus.isEmpty && r.waStatus.isEmpty)
                line(true, 'Not yet delivered to the customer',
                    'Happens on quote approval, after your review.'),
              if (r.emailStatus.isNotEmpty)
                line(
                    r.emailStatus['ok'] == true,
                    r.emailStatus['ok'] == true
                        ? 'Quotation emailed via ${r.emailStatus['via']}'
                        : 'Email failed',
                    r.emailStatus['error']?.toString() ?? ''),
              if (r.waStatus.isNotEmpty)
                line(
                    r.waStatus['ok'] == true,
                    r.waStatus['ok'] == true
                        ? 'Quotation sent on WhatsApp'
                        : 'Customer WhatsApp failed',
                    r.waStatus['error']?.toString() ?? ''),
            ]);
          },
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    ),
  );
}

/// Rewrite this request's row in every supplier sheet it went to, and
/// message nobody.
///
/// The repair for a wrong CELL rather than a failed delivery — a Service
/// column reading "saudi-promo-tickets" because a campaign's display
/// name defaulted to its own URL slug (MF-REQ-20260815-9543, live).
/// "Send to vendors" would fix the cell too, and WhatsApp four suppliers
/// again to do it; correcting a label is not worth a second round of
/// notifications, and suppliers who are messaged twice for nothing start
/// ignoring the first message.
Widget _repairRowButton(String requestId) => Builder(
      builder: (context) => IconButton(
        tooltip: 'Refresh this row for vendors '
            '(no messages sent)',
        icon: const Icon(Icons.cleaning_services_outlined, size: 18),
        onPressed: () async {
          try {
            await FirebaseFirestore.instance
                .collection('hotelRequests')
                .doc(requestId)
                .update({'rowRepair': true})
                .timeout(const Duration(seconds: 10));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Refreshing the request columns for every '
                      'vendor this went to. No supplier is messaged, and '
                      'nothing a supplier has typed is touched.')));
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  backgroundColor: cc.error,
                  duration: const Duration(seconds: 10),
                  content: Text('NOT queued — $e')));
            }
          }
        },
      ),
    );

/// The desk's manual send: sets fanoutRetry, which the server treats as
/// a MANUAL fan-out — it releases held requests (auto fan-out off,
/// missing fields now filled) and re-runs failed or vendor-less ones.
Widget _sendToVendorsButton(String requestId) => Builder(
      builder: (context) => IconButton(
        tooltip: 'Send to vendors now',
        icon: const Icon(Icons.send_outlined, size: 18),
        onPressed: () async {
          // BOUNDED. On 14 Aug the desk sat on "Delivering…" for 45+
          // seconds because this write was waiting on a Firestore that
          // could not answer, and the operator was given no verdict at
          // all — not even "it failed". A request that cannot be handed
          // to the server must say so within ten seconds and name the
          // reason.
          try {
            await FirebaseFirestore.instance
                .collection('hotelRequests')
                .doc(requestId)
                .update({'fanoutRetry': true})
                .timeout(const Duration(seconds: 10));
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Sending — the server fans this out now. '
                      'Sheets already holding the row are updated in '
                      'place, never duplicated.')));
            }
          } on TimeoutException {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  backgroundColor: cc.error,
                  duration: Duration(seconds: 10),
                  content: Text('NOT sent — the database did not respond '
                      'within 10 seconds. Nothing was queued. Check '
                      'Diagnostics, then try again.')));
            }
          } catch (e) {
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  backgroundColor: cc.error,
                  duration: const Duration(seconds: 10),
                  content: Text('NOT sent — $e')));
            }
          }
        },
      ),
    );

/// The day the mailbox was last verified, on this computer's clock.
/// The server sends UTC text, and cutting the day out of that text named
/// the day before for a check made between midnight and 05:00 in Lahore.
/// Text that will not parse is cut as it always was.
String verifiedDayText(Object? raw) {
  final text = (raw ?? '').toString();
  final at = DateTime.tryParse(text);
  return at == null ? text.split('T').first : dayOf(at.toLocal());
}

final _isoMoment =
    RegExp(r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?');

/// Whether the numbers of a matched moment are a real day and a real
/// time. Dart does not refuse month 13 or hour 25: it rolls them forward
/// into another date, and a typed value would then be shown to staff as
/// a day nobody wrote.
bool _isRealMoment(RegExpMatch m) {
  final year = int.parse(m.group(1)!);
  final month = int.parse(m.group(2)!);
  final date = int.parse(m.group(3)!);
  final day = DateTime.utc(year, month, date);
  return day.year == year &&
      day.month == month &&
      day.day == date &&
      int.parse(m.group(4)!) < 24 &&
      int.parse(m.group(5)!) < 60 &&
      int.parse(m.group(6) ?? '0') < 60;
}

/// One stored value as the request box prints it.
///
/// A stored moment (Submitted, check-in, check-out, dates, updated) is
/// UTC text, and printed raw it read like `2026-12-09T19:00:00.000Z` for
/// a check-in picked as 10 Dec. It is printed on this computer's clock:
/// the day alone when the local time is exactly midnight, which is what
/// a date picked without an hour is, otherwise the day and the hour.
/// Anything that is not a full moment, or whose numbers are not a real
/// day and time, prints as it was typed.
String submittedValueText(dynamic v) {
  final s = '$v';
  if (s.startsWith('data:')) return '(attached file)';
  final m = _isoMoment.firstMatch(s);
  if (m != null && _isRealMoment(m)) {
    final at = DateTime.tryParse(s)?.toLocal();
    if (at != null) {
      final midnight = at.hour == 0 &&
          at.minute == 0 &&
          at.second == 0 &&
          at.millisecond == 0 &&
          at.microsecond == 0;
      return DateFormat(midnight ? 'd MMM yyyy' : 'd MMM yyyy, HH:mm')
          .format(at);
    }
  }
  return s.length > 500 ? '${s.substring(0, 500)}…' : s;
}

/// §5 + §6 of the Central Leads brief: the COMPLETE submission, and the
/// customer's documents, openable — not a summary.
///
/// Reads the raw request document (the desk's model keeps typed fields,
/// but a customer's submission can carry anything the form sent) and
/// the `documents` subcollection (passport scans and attachments from
/// the campaign form). Sections, not a wall: Customer, Request, every
/// submitted field, then documents with working previews.
Future<void> _showFullSubmission(
    BuildContext context, HotelRequest r) async {
  final db = FirebaseFirestore.instance;
  // Guarded: a refused or offline read used to die as an unhandled
  // async error — the button appeared dead and nobody was told why.
  final List<dynamic> results;
  try {
    results = await Future.wait([
      db.collection('hotelRequests').doc(r.id).get(),
      db.collection('hotelRequests').doc(r.id).collection('documents').get(),
    ]);
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          backgroundColor: cc.error,
          content: Text('Could not load the complete submission: $e')));
    }
    return;
  }
  if (!context.mounted) return;
  final raw = (results[0] as DocumentSnapshot).data()
          as Map<String, dynamic>? ??
      const {};
  final docs = (results[1] as QuerySnapshot).docs;

  const hidden = {
    'fanout', 'timeline', 'routing', 'centralLead', 'passports',
    'requestRef', 'number', 'details', 'formAnswers',
  };
  Widget section(String title, List<Widget> children) => children.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title.toUpperCase(),
                  style: AppType.eyebrow(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
              const SizedBox(height: 6),
              ...children,
            ],
          ),
        );
  Widget kv(String k, dynamic v) => ('$v'.trim().isEmpty)
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: LayoutBuilder(builder: (context, box) {
            final label = Text(k,
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5));
            final value = SelectableText(submittedValueText(v),
                style: AppType.bodySmall().copyWith(
                    fontSize: 12, color: cc.textPrimary));
            // Label over value on a phone: a fixed 150px label left
            // the value a sliver to wrap in.
            if (box.maxWidth < 480) {
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [label, value]);
            }
            return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 150, child: label),
                  Expanded(child: value),
                ]);
          }),
        );

  final answers =
      Map<String, dynamic>.from(raw['formAnswers'] as Map? ?? const {});
  final detailMap =
      Map<String, dynamic>.from(raw['details'] as Map? ?? const {});
  final shownKeys = <String>{
    'customerName', 'name', 'phone', 'email', 'city', 'source',
    'campaign', 'campaignId', 'service', 'status', 'createdAt',
    ...hidden,
  };

  await showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Row(children: [
              Expanded(
                  child: Text('${r.number} — complete submission',
                      style: AppType.h3().copyWith(fontSize: 16))),
              IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close)),
            ]),
            const SizedBox(height: AppSpace.sm),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      section('Customer information', [
                        kv('Name', raw['customerName'] ?? raw['name'] ?? ''),
                        kv('Phone / WhatsApp', raw['phone'] ?? ''),
                        kv('Email', raw['email'] ?? ''),
                        kv('City', raw['city'] ?? ''),
                        kv('Source', raw['source'] ?? ''),
                        kv('Campaign',
                            raw['campaign'] ?? raw['campaignId'] ?? ''),
                      ]),
                      section('Request', [
                        kv('Request number', r.number),
                        kv('Service', raw['service'] ?? ''),
                        kv('Status', raw['status'] ?? ''),
                        kv('Submitted', raw['createdAt'] ?? ''),
                      ]),
                      section('Everything submitted', [
                        for (final e in raw.entries)
                          if (!shownKeys.contains(e.key) &&
                              e.value is! Map &&
                              e.value is! List)
                            kv(e.key, e.value),
                        for (final e in detailMap.entries)
                          kv(e.key, e.value),
                        for (final e in answers.entries) kv(e.key, e.value),
                      ]),
                      section('Documents (${docs.length})', [
                        if (docs.isEmpty)
                          Text('None attached.',
                              style: AppType.bodySmall()),
                        for (final d in docs)
                          _documentTile(context,
                              Map<String, dynamic>.from(d.data() as Map)),
                      ]),
                    ]),
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// One attached document: what it is, whose it is, when it arrived —
/// and it OPENS. A reference that cannot be opened is a broken upload
/// state with a polite face.
Widget _documentTile(BuildContext context, Map<String, dynamic> d) {
  final kind = (d['kind'] as String?) ?? 'document';
  final traveller = (d['traveller'] as String?) ?? '';
  final gender = (d['gender'] as String?) ?? '';
  final name = (d['name'] as String?) ?? '';
  final uploadedAt = (d['uploadedAt'] as String?) ?? '';
  final dataUri = (d['dataUri'] as String?) ?? '';
  final kb = ((d['bytes'] as num?) ?? 0) / 1024;
  return ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: const Icon(Icons.badge_outlined, size: 20),
    title: Text(
        [
          kind,
          if (traveller.isNotEmpty) traveller,
          if (gender.isNotEmpty) gender,
        ].join(' · '),
        style: AppType.bodySmall().copyWith(
            fontSize: 12.5,
            color: cc.textPrimary,
            fontWeight: FontWeight.w600)),
    subtitle: Text(
        [
          if (name.isNotEmpty) name,
          if (kb > 0) '${kb.round()} KB',
          // Stored as UTC text; shown on this computer's clock.
          if (uploadedAt.isNotEmpty) momentOfRaw(uploadedAt),
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppType.bodySmall().copyWith(fontSize: 11)),
    trailing: dataUri.startsWith('data:image')
        ? TextButton(
            onPressed: () {
              final b64 = dataUri.substring(dataUri.indexOf(',') + 1);
              // Decode BEFORE the dialog: one corrupt stored blob
              // used to throw inside build and take the dialog down
              // with it instead of saying the copy is damaged.
              Uint8List? bytes;
              try {
                bytes = base64Decode(b64);
              } catch (_) {
                bytes = null;
              }
              if (bytes == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('The stored copy of this '
                            'attachment looks damaged and cannot be '
                            'opened.')));
                return;
              }
              showDialog<void>(
                context: context,
                builder: (context) => Dialog(
                  child: Stack(children: [
                    InteractiveViewer(
                      child: Image.memory(bytes!, fit: BoxFit.contain),
                    ),
                    Positioned(
                      top: 4,
                      right: 4,
                      child: IconButton.filledTonal(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ),
                  ]),
                ),
              );
            },
            child: const Text('Open'))
        : Text('unsupported type',
            style: AppType.bodySmall().copyWith(fontSize: 10.5)),
  );
}

/// Deletes a request and everything that hangs off it — the tracking
/// mirror, its quotes, and the fan-out ledger entry. Vendor sheets keep
/// their rows (a supplier's sheet is their record; the Gateway updates
/// in place and never needs the row gone). Super-admin only by rules.
Future<void> _confirmDeleteRequest(
    BuildContext context, HotelRequest r) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Delete ${r.number}?'),
      content: const Text(
          'Removes the request, its public tracking entry, its quotes, '
          'its delivery record and any customer-attached passport '
          'documents. Rows already on vendor sheets stay there. This '
          'cannot be undone.'),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cc.error),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (go != true || !context.mounted) return;
  try {
    final db = FirebaseFirestore.instance;
    final quotes = await db
        .collection('hotelQuotes')
        .where('requestNumber', isEqualTo: r.number)
        .get();
    // Passport scans the customer attached on the campaign form live in
    // a `documents` subcollection; Firestore never cascade-deletes, so
    // without this a deleted request leaves its passports orphaned in
    // the database — invisible, and worse than the request itself.
    final documents = await db
        .collection('hotelRequests')
        .doc(r.id)
        .collection('documents')
        .get();
    final batch = db.batch();
    for (final d in documents.docs) {
      batch.delete(d.reference);
    }
    batch.delete(db.collection('hotelRequests').doc(r.id));
    batch.delete(db.collection('hotelRequestStatus').doc(r.number));
    batch.delete(db.collection('requestFanout').doc('hotelRequests_${r.id}'));
    for (final d in quotes.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${r.number} deleted '
              '(${quotes.docs.length} quote(s) and '
              '${documents.docs.length} attached document(s) with it).')));
    }
  } catch (e) {
    // Deleting needs the Super Admin login; naming the signed-in
    // account turns "the button does nothing" into a diagnosis.
    final who = FirebaseAuth.instance.currentUser?.email ?? 'nobody';
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Delete failed: $e — you are signed in as $who; '
              'deleting requests needs the Super Admin account.')));
    }
  }
}

Widget _statusPill(RequestStatus s) {
  final (bg, fg) = switch (s) {
    RequestStatus.cancelled => (const Color(0x22B3442E), cc.error),
    RequestStatus.completed || RequestStatus.confirmed =>
      (const Color(0x221E8E5A), cc.success),
    _ => (cc.gold100, cc.gold700),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
        color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
    // 10 px with tighter tracking: at the old 8.5 px the capitals
    // were about 6 px tall. "PAYMENT PENDING" needs about 107 of the
    // 116 px the Status column leaves it.
    child: Text(s.label.toUpperCase(),
        softWrap: false,
        overflow: TextOverflow.ellipsis,
        style: AppType.eyebrow(color: fg)
            .copyWith(fontSize: 10, letterSpacing: 0.6)),
  );
}

/// The two asks made of a winning supplier, in order: hold it, then
/// issue it. Separate values rather than a bool because the second one
/// spends money and reading `pay: true` at a call site is not the same
/// as reading `_VendorAsk.pay`.
enum _VendorAsk { book, pay }

/// Full request view: details, quote comparison, approval, timeline.
class _RequestDialog extends ConsumerStatefulWidget {
  const _RequestDialog({required this.requestId});
  final String requestId;

  @override
  ConsumerState<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends ConsumerState<_RequestDialog> {
  String _sort = 'price';

  /// True while an approval chain is in flight. The chain posts a
  /// vendor bill to the ledger; a second tap mid-chain would run it
  /// again and post the bill twice. Same double-press guard the
  /// vendor dialog's _saveBusy already uses.
  bool _approving = false;

  /// True while a Revise/Reject/Reopen chain is in flight — a second
  /// tap would queue a second WhatsApp to the supplier.
  bool _reviewing = false;

  /// The quote whose quotation email is being sent, if any. A second
  /// tap mid-send would email the customer twice.
  String _emailBusyQuoteId = '';

  /// Quotes whose currency buttons are open after "Change".
  final Set<String> _changingCurrency = {};

  /// Quotes on which "Also make this the supplier's usual currency" is
  /// ticked.
  final Set<String> _rememberUsual = {};

  /// The same key /admin/gateway checks. Build-time only.
  bool _can(String perm) => canReach(ref, perm);

  @override
  Widget build(BuildContext context) {
    // Loading, denied and deleted all rendered the same blank panel,
    // so a desk staffer opening a request over a slow connection saw
    // exactly what they would see if the request had been deleted.
    final requestsAsync = ref.watch(hotelRequestsProvider);
    if (!requestsAsync.hasValue) {
      return AsyncSection<List<HotelRequest>>(
          value: requestsAsync,
          what: 'this request',
          onRetry: () => ref.invalidate(hotelRequestsProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final r = requestsAsync.value!
        .where((x) => x.id == widget.requestId)
        .firstOrNull;
    if (r == null) {
      return const EmptyState(
        icon: Icons.search_off_outlined,
        title: 'This request is no longer on the desk',
        message: 'It was deleted, or it belongs to a department your '
            'account cannot see. Go back to the queue to pick another.',
      );
    }
    final vendors = ref.watch(vendorsProvider).value ?? const [];
    final vendorById = {for (final v in vendors) v.id: v};
    var quotes = (ref.watch(hotelQuotesProvider).value ?? const [])
        .where((q) => q.requestNumber == r.number)
        .toList(growable: false);

    // Smart sorting: cheapest available first by default.
    //
    // On the CONVERTED rupee cost, never the supplier's raw figure:
    // a SAR 1,500 bid sorted numerically above a PKR 100,000 one and
    // read as the cheapest quote on the request. A quote whose rupee
    // cost is unknown sorts after every known one — it cannot win a
    // price race it has no price in — and a zero rate still goes last.
    final sortFx = ref.watch(procurementFxProvider).value ?? FxRates.empty;
    int? pkrOf(VendorQuote q) {
      final c = costOf(q, sortFx);
      return c is CostInPkr ? c.pkr : null;
    }

    int cmpPrice(VendorQuote a, VendorQuote b) {
      if (a.available != b.available) return a.available ? -1 : 1;
      if (a.rate == 0) return 1;
      if (b.rate == 0) return -1;
      final pa = pkrOf(a);
      final pb = pkrOf(b);
      if (pa == null && pb == null) return a.rate.compareTo(b.rate);
      if (pa == null) return 1;
      if (pb == null) return -1;
      return pa.compareTo(pb);
    }

    quotes = [...quotes]..sort(switch (_sort) {
        'vendor' => (a, b) => a.vendorName.compareTo(b.vendorName),
        'response' => (a, b) => (a.respondedAt ?? DateTime(2000))
            .compareTo(b.respondedAt ?? DateTime(2000)),
        _ => cmpPrice,
      });

    // Price against track record, with the reasoning attached and the
    // cautions a person should see before approving anything. See
    // quote_comparison.dart for what this replaces and why.
    final insights = {
      for (final i in compareQuotes(
        quotes,
        vendorById,
        policy: ref.watch(marginPolicyProvider).value ?? const MarginPolicy(),
        serviceKey: r.category.id,
        rates: ref.watch(procurementFxProvider).value ?? FxRates.empty,
      ))
        i.quote.id: i
    };

    return Dialog(
      insetPadding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900, maxHeight: 640),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // The pill is not a flexible child, so on its own it is laid
              // out at its full width and its ellipsis never applies:
              // the longest status at 1.3x browser text pushed the close
              // button off a 360 px phone. It is capped at the row less
              // the close button (48) and a sliver for the title (40),
              // which only bites when it would not fit. Not Flexible:
              // that would hand the pill half the row and leave what a
              // short status does not use as a gap right of the button.
              LayoutBuilder(
                builder: (context, box) => Row(children: [
                  Expanded(
                    child: Text('${r.number} — ${r.customerName}',
                        style: AppType.h3().copyWith(fontSize: 17)),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth:
                            (box.maxWidth - 88).clamp(0.0, double.infinity)),
                    child: _statusPill(r.status),
                  ),
                  IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close)),
                ]),
              ),
              // ── ONE SUMMARY, AND IT SPEAKS THE RIGHT SERVICE ──────
              //
              // This header hand-built a HOTEL-shaped line for every
              // service. The desk reuses one HotelRequest model across
              // all of them, so on an air ticket it read:
              //
              //   Economy · Lahore › Jeddah · 3 Sep – 3 Sep 2026
              //   (1 nights) · 1 rooms · 3A · 0331…
              //
              // "1 nights" and "1 rooms" are not the customer's data —
              // they are the model's defaults, printed because the line
              // asked for them unconditionally. `nights` and `rooms`
              // mean nothing on a flight, and the epoch-guarded date
              // fields were being formatted whether or not they had
              // been filled.
              //
              // _requestSummary already does this correctly — it is the
              // same function the LIST rows use, it switches on
              // r.service, it passes null for a field the request does
              // not have (hasCheckIn / hasRooms / hasPax) rather than a
              // default, and it gets the plurals right. The digest was
              // made service-aware once and this header kept its own
              // copy; there is now one.
              //
              // Stars and meal plan stay appended HERE rather than
              // moving into the shared function: they are genuinely
              // hotel-only, and both already render as nothing when
              // absent.
              Text(
                '${_requestSummary(r)}'
                '${r.service == 'hotel' && r.stars > 0
                    ? ' · ${r.stars}-star' : ''}'
                '${r.service == 'hotel' && r.mealPlan.isNotEmpty
                    ? ' · ${r.mealPlan}' : ''}'
                ' · ${r.phone}',
                style: AppType.bodySmall().copyWith(fontSize: 12.5),
              ),
              Row(children: [
                // §5+§6 of the Central Leads brief: the summary line
                // above is a digest — THIS is where the desk sees the
                // request exactly as the customer submitted it, and
                // every document they attached, openable.
                TextButton.icon(
                  onPressed: () => _showFullSubmission(context, r),
                  icon: const Icon(Icons.description_outlined, size: 15),
                  label: const Text('Complete submission & documents',
                      style: TextStyle(fontSize: 12)),
                ),
              ]),
              const Divider(height: AppSpace.lg),
              // A Row with a Spacer between a title-plus-dropdown and
              // two long-labelled buttons ("Copy for vendor sheets"):
              // the Spacer cannot go negative, so below about 900px the
              // right-hand buttons clipped off the panel entirely. Same
              // correction as the desk header above — the toolbar wraps
              // instead of overflowing.
              Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                Text('Quotations (${quotes.length})',
                    style: AppType.h3().copyWith(fontSize: 15)),
                SegmentedFilter(
                  options: const [
                    SegmentedOption('Lowest price'),
                    SegmentedOption('Vendor'),
                    SegmentedOption('Response time'),
                  ],
                  selectedIndex: switch (_sort) {
                    'vendor' => 1,
                    'response' => 2,
                    _ => 0,
                  },
                  onChanged: (i) => setState(() => _sort =
                      const ['price', 'vendor', 'response'][i]),
                ),
                TextButton.icon(
                  onPressed: () => showResendDialog(context, ref, r),
                  icon: const Icon(Icons.send_outlined, size: 15),
                  label: const Text('Send to vendors'),
                ),
                TextButton.icon(
                  onPressed: () {
                    // Built by the PII-tested function — see
                    // vendor_copy.dart for why this must not be inline.
                    final tsv = vendorCopyText(r);
                    Clipboard.setData(ClipboardData(text: tsv));
                    ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Request row copied — paste it for the '
                                'vendor.')));
                  },
                  icon: const Icon(Icons.copy, size: 15),
                  label: const Text('Copy for vendors'),
                ),
              ]),
              const SizedBox(height: AppSpace.xs),
              const _RatesInForceLine(),
              const SizedBox(height: AppSpace.sm),
              _bookingCard(r),
              Expanded(
                child: quotes.isEmpty
                    ? const EmptyState.noneExist(
                        icon: Icons.request_quote_outlined,
                        title: 'No quotations yet',
                        message: 'Sync vendor rates, or copy the '
                            'request to vendors — quotes land here as '
                            'suppliers reply.',
                      )
                    : ListView(children: [
                        for (final q in quotes)
                          _quoteTile(context, r, q,
                              insight: insights[q.id]),
                      ]),
              ),
              const Divider(height: AppSpace.lg),
              Wrap(
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                FilledButton.icon(
                  // Gated like its sibling buttons, and off entirely
                  // once the request is finished: confirming a rate
                  // moves the status to RATE_SELECTED, so on a
                  // completed or cancelled request this button quietly
                  // resurrected it — and left ungated, a staffer
                  // without procurement.manage got an unhandled async
                  // error instead of an answer.
                  onPressed: !_can('procurement.manage') ||
                          r.status.isTerminal
                      ? null
                      : () async {
                    final ctrl = TextEditingController();
                    String? rateError;
                    final rate = await showDialog<int>(
                      context: context,
                      builder: (dctx) => StatefulBuilder(
                        builder: (dctx, setDlg) => AlertDialog(
                          title: const Text('Final confirmed rate (PKR)'),
                          content: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              // The one money parser: "185,000"
                              // confirms as 185000 with a live
                              // preview. The old all-non-digit strip
                              // turned "185,000.50" into 18500050 —
                              // a 100x customer price (audit M-7).
                              MoneyField(
                                controller: ctrl,
                                label: 'Rate (PKR)',
                                hintText: 'e.g. 185,000',
                                onChanged: (_) =>
                                    setDlg(() => rateError = null),
                              ),
                              if (rateError != null)
                                Padding(
                                  padding:
                                      const EdgeInsets.only(top: 6),
                                  child: Text(rateError!,
                                      style: AppType.bodySmall(
                                          color: cc.error)),
                                ),
                            ],
                          ),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(dctx),
                                child: const Text('Cancel')),
                            FilledButton(
                                onPressed: () {
                                  final p =
                                      parseMoneyInput(ctrl.text);
                                  if (!p.isValid ||
                                      p.value == null ||
                                      p.value! <= 0) {
                                    setDlg(() => rateError =
                                        p.error ??
                                            'Enter the confirmed '
                                                'rate in rupees.');
                                    return;
                                  }
                                  Navigator.pop(dctx, p.value);
                                },
                                child: const Text('Confirm rate')),
                          ],
                        ),
                      ),
                    );
                    if (rate != null && rate > 0 && context.mounted) {
                      // Confirmed rate unlocks Book Now on the
                      // customer's tracker. Guarded, so a refused
                      // write says so instead of dying as an
                      // unhandled async error with the dialog closed
                      // and nothing saved.
                      await runGuarded(
                        context,
                        () => advanceHotelRequest(
                            r, RequestStatus.rateSelected,
                            note: 'Final rate confirmed: ${_rs(rate)}',
                            confirmedRatePkr: rate,
                            audit: ref.read(adminRepoProvider)),
                        success:
                            'Final rate confirmed: ${_rs(rate)}',
                        denied:
                            'Confirming a rate needs the '
                            'procurement.manage permission.',
                      );
                    }
                  },
                  style: FilledButton.styleFrom(
                      backgroundColor: cc.ink800,
                      visualDensity: VisualDensity.compact),
                  icon: const Icon(Icons.price_check, size: 15),
                  label: const Text('Set final rate',
                      style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: AppSpace.sm),
                // §5 — the client accepted the price but wants the room
                // or the seat HELD before paying. Disabled until a
                // quotation is approved: asking a supplier to block
                // inventory against a price nobody picked is how a
                // vendor ends up holding space for a sale that was never
                // ours to make.
                OutlinedButton.icon(
                  onPressed: r.selectedQuoteId.isEmpty ||
                          !_can('procurement.manage')
                      ? null
                      : () => _vendorAsk(context, r, ask: _VendorAsk.book),
                  icon: const Icon(Icons.event_available_outlined, size: 15),
                  label: const Text('Need booking',
                      style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
                const SizedBox(width: AppSpace.sm),
                // §9 — the one button that tells a supplier to spend
                // money. Disabled until a quotation is selected, and
                // confirmed with the vendor named, because "issue it"
                // sent to the wrong supplier is not recoverable.
                OutlinedButton.icon(
                  // `needBooking` and `paymentReceived` are gateway
                  // actions on `procurement.manage`. Left ungated, a
                  // staffer without it pressed "Payment received",
                  // watched "Telling the vendor to issue…" sit on screen
                  // for twenty seconds, and got a refusal — with no way
                  // to tell whether the supplier had been told or not.
                  onPressed: r.selectedQuoteId.isEmpty ||
                          !_can('procurement.manage')
                      ? null
                      : () => _vendorAsk(context, r, ask: _VendorAsk.pay),
                  icon: const Icon(Icons.payments_outlined, size: 15),
                  label: const Text('Payment received',
                      style: TextStyle(fontSize: 12)),
                  style: OutlinedButton.styleFrom(
                      visualDensity: VisualDensity.compact),
                ),
                const SizedBox(width: AppSpace.md),
                Text('Move to:',
                    style: AppType.bodySmall()
                        .copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(width: AppSpace.sm),
                Wrap(spacing: 6, runSpacing: 6, children: [
                    // sentToVendors / waitingForResponse /
                    // partialResponse are deliberately NOT offered here.
                    // Those three are claims about DELIVERY, and only the
                    // fan-out and the quote pull know whether a row
                    // actually landed — a chip that lets a person assert
                    // "sent to vendors" is how a request showed that
                    // badge over an empty supplier sheet.
                    for (final s in [
                      RequestStatus.underReview,
                      RequestStatus.rateSelected,
                      RequestStatus.awaitingCustomer,
                      RequestStatus.paymentPending,
                      RequestStatus.confirmed,
                      RequestStatus.completed,
                      RequestStatus.cancelled,
                    ])
                      ActionChip(
                        label: Text(s.label,
                            style: const TextStyle(fontSize: 11)),
                        onPressed: () async {
                          // Cancelled is destructive-by-effect: it
                          // writes straight to the customer's public
                          // tracker and appends to the timeline. One
                          // stray tap must not do that silently.
                          if (s == RequestStatus.cancelled) {
                            final sure = await confirmDialog(context,
                                title: 'Cancel ${r.number}?',
                                message:
                                    'The customer\'s tracker will '
                                    'immediately show CANCELLED. This '
                                    'does not notify vendors — release '
                                    'any held space separately.',
                                confirmLabel: 'Cancel request');
                            if (!sure) return;
                          }
                          if (!context.mounted) return;
                          await runGuarded(
                            context,
                            () => advanceHotelRequest(r, s,
                                audit: ref.read(adminRepoProvider)),
                            success: '${r.number} › ${s.label}',
                            denied:
                                'Moving a request needs the '
                                'procurement.manage permission.',
                          );
                        },
                      ),
                  ]),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  /// §6/§10 — what the supplier filed: the reservation, then the issued
  /// document. The card shows the LATEST of the two, because that is the
  /// state of the request; the reservation stays on the record.
  ///
  /// Shown on the request, not buried in a sheet: the reference and the
  /// document are the evidence for what was reserved, and the desk is
  /// where somebody decides whether to take payment against it. Renders
  /// nothing at all until a booking exists — an empty card would read as
  /// "no booking yet" on a request that was never asked for one.
  Widget _bookingCard(HotelRequest r) {
    final issued = r.issuedDocument;
    final b = issued.isNotEmpty ? issued : r.vendorBooking;
    if (b.isEmpty) return const SizedBox.shrink();
    final isIssued = issued.isNotEmpty;
    final ref = '${b['bookingRef'] ?? b['reference'] ?? ''}'.trim();
    final url = '${b['documentUrl'] ?? ''}'.trim();
    final who = '${b['vendorName'] ?? b['vendor'] ?? 'Vendor'}'.trim();
    // §7 — what the AI read off the document. `needs_review` is shown
    // as prominently as the facts themselves: a half-read voucher whose
    // status is hidden gets treated as a whole one.
    final ex = Map<String, dynamic>.from(b['extracted'] as Map? ?? const {});
    final exStatus = '${b['extractStatus'] ?? ''}';
    final summary = summariseBookingDocument(r.service, ex);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md, vertical: AppSpace.sm),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(isIssued ? Icons.verified : Icons.event_available, size: 16),
          const SizedBox(width: AppSpace.sm),
          Expanded(
            child: Text(
              [
                isIssued ? 'ISSUED by $who' : 'Booking filed by $who',
                if (ref.isNotEmpty) 'Ref $ref',
              ].join(' · '),
              style: AppType.bodySmall().copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          if (ref.isNotEmpty)
            IconButton(
              tooltip: 'Copy booking reference',
              icon: const Icon(Icons.copy, size: 15),
              visualDensity: VisualDensity.compact,
              onPressed: () => Clipboard.setData(ClipboardData(text: ref)),
            ),
          if (url.isNotEmpty)
            TextButton.icon(
              onPressed: () => openExternalWithFeedback(url),
              icon: const Icon(Icons.description_outlined, size: 15),
              label: const Text('Open document',
                  style: TextStyle(fontSize: 12)),
            ),
        ]),
        if (summary.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 2),
            child: Text(summary, style: AppType.bodySmall()),
          ),
        // §14 — the one action this card never had. Everything the
        // customer's voucher needs is already on this request: the
        // supplier's own confirmation, read by §7, plus the request's
        // customer and reference. Until now the desk retyped all of it
        // into a WhatsApp message.
        //
        // Only on an ISSUED document. A held reservation can still be
        // released, and a traveller holding a voucher for one has been
        // told something that is not true yet.
        if (isIssued)
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 4),
            child: _voucherRow(r),
          ),
        // The status is never implied by the presence of fields. A
        // half-read voucher whose "needs review" is hidden gets treated
        // as a whole one, and that is how a wrong date reaches a ticket.
        if (exStatus.isNotEmpty && exStatus != 'done')
          Padding(
            padding: const EdgeInsets.only(left: 24, top: 2),
            child: Text(
              switch (exStatus) {
                'needs_review' =>
                  'Read partially — check the document before issuing'
                      '${(b['extractMissing'] as List?)?.isNotEmpty == true
                          ? ' (missing: '
                              '${(b['extractMissing'] as List).join(', ')})'
                          : ''}',
                'unconfigured' =>
                  'Not read — no AI key configured (Admin › Email & AI Setup)',
                _ => 'Could not be read automatically — open it above',
              },
              style: AppType.bodySmall()
                  .copyWith(fontStyle: FontStyle.italic),
            ),
          ),
      ]),
    );
  }

  /// The voucher control: issue it, or open the one already issued.
  ///
  /// Reads the stored number rather than a local flag, so a voucher
  /// issued by a colleague on another screen shows here as issued the
  /// moment the request document updates.
  Widget _voucherRow(HotelRequest r) {
    final issued = r.voucherNumber.trim();
    final busy = _voucherBusy == r.id;
    final me = ref.watch(staffSelfProvider).value;
    return Row(children: [
      Icon(issued.isEmpty ? Icons.receipt_long_outlined : Icons.receipt_long,
          size: 15),
      const SizedBox(width: AppSpace.xs),
      Expanded(
        child: Text(
          issued.isEmpty
              ? 'No customer voucher issued yet'
              : 'Voucher $issued',
          style: AppType.bodySmall(),
        ),
      ),
      if (busy)
        const SizedBox(
            width: 15, height: 15,
            child: CircularProgressIndicator(strokeWidth: 2))
      else
        // The server accepts vouchers.issue OR procurement.manage; the
        // button asks the same question, so a staffer without either
        // does not press something that can only refuse them. Opening
        // an already-issued voucher needs neither — the link carries
        // its own key.
        if (issued.isNotEmpty ||
            staffCan(me, 'vouchers.issue') ||
            staffCan(me, 'procurement.manage'))
          TextButton.icon(
            onPressed: () => _issueVoucher(r),
            icon: Icon(
                issued.isEmpty ? Icons.post_add : Icons.open_in_new,
                size: 15),
            label: Text(issued.isEmpty ? 'Issue voucher' : 'Open voucher',
                style: const TextStyle(fontSize: 12)),
          ),
    ]);
  }

  /// Which request's voucher call is in flight. One at a time is enough:
  /// the desk presses one button, and a spinner on every card would be a
  /// lie about what is happening.
  String _voucherBusy = '';

  /// Issues the voucher (or re-fetches the existing link) and opens it.
  ///
  /// Idempotent on the server, so pressing this twice is not two
  /// vouchers — it is the same number and the same link, which is the
  /// only behaviour that makes "Open voucher" safe to press.
  ///
  /// The not-ready case is NOT an error dialog. The booking is fine; it
  /// is simply not far enough along, and the desk needs the list of what
  /// to fix rather than the word "failed".
  Future<void> _issueVoucher(HotelRequest r) async {
    setState(() => _voucherBusy = r.id);
    try {
      // Shared with the Booking CRM's per-component button: the 409
      // "not ready" case is a list of things to fix, not a failure, and
      // one copy of that decision is enough.
      await issueAndOpenVoucher(context,
          subject: r.number, issue: () => issueVoucher(r.id));
    } finally {
      if (mounted) setState(() => _voucherBusy = '');
    }
  }

  /// §5 and §9 — the two asks made of the SELECTED supplier after their
  /// quotation wins: hold a reservation, and then issue it.
  ///
  /// One code path, because they are the same transaction with different
  /// words, and two copies of it would drift on exactly the details that
  /// matter. The server picks the vendor (the one recorded at approval),
  /// writes their sheet row and sends the WhatsApp; the browser holds
  /// neither the sheet token nor the Twilio credential. All this screen
  /// does is take an optional instruction and then report BOTH legs
  /// honestly — "sheet updated, WhatsApp failed" is a different
  /// situation from "sent", and an operator told the second will not
  /// follow up.
  Future<void> _vendorAsk(BuildContext context, HotelRequest r,
      {required _VendorAsk ask}) async {
    final pay = ask == _VendorAsk.pay;
    final noteCtrl = TextEditingController();
    // Captured BEFORE the dialog await: the desk rebuilds on every quote
    // that lands, and reaching back through a stale context afterwards
    // is how a result ends up reported to nobody.
    final messenger = ScaffoldMessenger.of(context);
    final go = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(pay
            ? 'Tell the vendor to issue'
            : 'Ask the vendor to book'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _inlineBanner(
            icon: pay
                ? Icons.warning_amber_outlined
                : Icons.event_available_outlined,
            color: pay ? cc.error : cc.gold700,
            text: pay
                // Said plainly because it is not reversible: this is
                // the message that makes a supplier spend money.
                ? 'The selected supplier for ${r.number} will be told '
                    'payment has been received and asked to ISSUE now. '
                    'Their row moves to PAYMENT RECEIVED — PLEASE ISSUE '
                    'and the booking columns are handed back for the '
                    'issued document. Only do this once the money is in.'
                : 'The selected supplier for ${r.number} will be asked '
                    'to create the reservation and send back the '
                    'booking reference. Their sheet row moves to NEED '
                    'BOOKING and they get a WhatsApp. Nothing is issued '
                    'or charged.',
          ),
          const SizedBox(height: AppSpace.sm),
          TextField(
            controller: noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Extra instruction (optional)',
              hintText: pay
                  ? 'e.g. issue on the 15th sector only'
                  : 'e.g. hold until Friday 6pm, twin sharing',
            ),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dctx, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dctx, true),
              child: Text(pay ? 'Confirm payment & issue'
                  : 'Send booking request')),
        ],
      ),
    );
    if (go != true) return;
    messenger.showSnackBar(SnackBar(
        content: Text(pay
            ? 'Telling the vendor to issue…'
            : 'Asking the vendor to book…'),
        duration: const Duration(seconds: 20)));
    try {
      final res = await adminGateway({
        'action': pay ? 'paymentReceived' : 'needBooking',
        'requestId': r.id,
        if (noteCtrl.text.trim().isNotEmpty) 'note': noteCtrl.text.trim(),
      });
      final vendor = '${res['vendor'] ?? 'vendor'}';
      final waOk = res['whatsappSent'] == true;
      final waWhy = '${res['whatsappError'] ?? ''}';
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
        content: Text(waOk
            ? '$vendor ${pay ? 'told to issue' : 'asked to book'} — '
                'sheet updated and WhatsApp sent.'
            : '$vendor: sheet updated, but WhatsApp did NOT go out'
                '${waWhy.isEmpty ? '' : ' ($waWhy)'} — call them.'),
        backgroundColor: waOk ? null : cc.ink800,
        duration: Duration(seconds: waOk ? 5 : 12),
      ));
    } on Exception catch (e) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(
          content: Text('${pay ? 'Issue request' : 'Booking request'} '
              'failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          duration: const Duration(seconds: 12)));
    }
  }

  /// The last look before a supplier is chosen.
  ///
  /// [priced] is the figure approval writes, worked out from the rates
  /// as they stand at the press (design 3.6) — not the comparison's,
  /// which was worked out when the dialog last drew.
  ///
  /// Returns false on dismissal, so a stray tap outside the dialog
  /// cancels rather than approves.
  Future<bool> _confirmApproval(BuildContext context, VendorQuote q,
      QuoteInsight? insight, Quotation priced) async {
    final delta = insight?.deltaFromCheapestPkr ?? 0;
    final flags = insight?.flags ?? const <String>[];
    return await showDialog<bool>(
          context: context,
          builder: (dctx) => AlertDialog(
            title: const Text('Approve this quotation?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    '${q.vendorName} — '
                    '${_rs(priced.sellingPkr)} '
                    'to the customer',
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: _tab(
                        AppType.h3().copyWith(fontSize: 15))),
                if (priced.costPkr > 0)
                  Text(
                      'Supplier cost ${_rs(priced.costPkr)} · '
                      'your margin ${_rs(priced.marginPkr)}'
                      '${_cushionNote(priced)}'
                      '${priced.rule.source.isEmpty ? '' : ' (${priced.rule.source})'}',
                      style: _tab(
                          AppType.bodySmall(color: cc.textSecondary)
                              .copyWith(fontSize: 12))),
                const SizedBox(height: AppSpace.sm),
                if (delta > 0)
                  _inlineBanner(
                      icon: Icons.trending_up_outlined,
                      text: 'This is ${_rs(delta)} more than the '
                          'cheapest quote on this request.',
                      color: cc.error)
                else if (insight?.isCheapest == true)
                  _inlineBanner(
                      icon: Icons.check_circle_outline,
                      text: 'This is the cheapest quote on this request.',
                      color: cc.success),
                for (final f in flags) ...[
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(Icons.info_outline,
                        size: 14, color: cc.error),
                    const SizedBox(width: 6),
                    Expanded(
                        child: Text(f,
                            style:
                                AppType.bodySmall(color: cc.error))),
                  ]),
                ],
                const SizedBox(height: AppSpace.md),
                Text(
                    'Every other supplier on this request will be marked '
                    'rejected, and a bill will be posted to the ledger.',
                    style: AppType.bodySmall(color: cc.textSecondary)
                        .copyWith(fontSize: 12)),
                const SizedBox(height: 6),
                Text(
                    '${_rs(priced.sellingPkr)} will '
                    'show on the customer\'s tracker. The supplier\'s '
                    'cost and your margin stay internal.',
                    style: _tab(AppType.bodySmall(color: cc.gold700)
                        .copyWith(
                            fontSize: 12, fontWeight: FontWeight.w700))),
              ],
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(dctx, true),
                  style: FilledButton.styleFrom(
                      backgroundColor: cc.ink800),
                  child: const Text('Approve')),
            ],
          ),
        ) ??
        false;
  }

  /// Rejects a quote, or asks the supplier to send a new one.
  ///
  /// A revision request is written into `vendorMessages`, which the
  /// deployed Cloud Function drains to the supplier's WhatsApp. That is
  /// why the note field says "the supplier will read this": an internal
  /// aside typed here is delivered verbatim to a third party.
  Future<void> _review(
      BuildContext context, VendorQuote q, ReviewDecision to) async {
    final revising = to == ReviewDecision.revision;
    final note = TextEditingController(text: q.reviewNote);
    final ok = await showDialog<bool>(
          context: context,
          builder: (dctx) => AlertDialog(
            title: Text(switch (to) {
              ReviewDecision.revision => 'Ask ${q.vendorName} to re-quote',
              ReviewDecision.rejected => 'Reject this quote',
              _ => 'Reopen this quote',
            }),
            content: SizedBox(
              width: dialogWidth(context, 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (to != ReviewDecision.pending)
                    TextField(
                      controller: note,
                      maxLines: 3,
                      decoration: InputDecoration(
                        labelText: revising
                            ? 'What should they change?'
                            : 'Why (internal)',
                        helperText: revising
                            ? 'The supplier will read this, word for word, '
                                'on WhatsApp.'
                            : 'Kept on the record. Not sent anywhere.',
                      ),
                    ),
                  if (revising) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(
                        'Their existing quote stays on the record until a '
                        'new one arrives, and they drop out of the '
                        'comparison in the meantime.',
                        style: AppType.bodySmall(color: cc.textSecondary)
                            .copyWith(fontSize: 12)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(dctx, true),
                  style: FilledButton.styleFrom(
                      backgroundColor: to == ReviewDecision.rejected
                          ? cc.error
                          : cc.ink800),
                  child: Text(switch (to) {
                    ReviewDecision.revision => 'Send request',
                    ReviewDecision.rejected => 'Reject',
                    _ => 'Reopen',
                  })),
            ],
          ),
        ) ??
        false;
    if (!ok) return;
    // A revision with no words queues an empty WhatsApp to the
    // supplier. Refuse it here, before anything is written.
    if (revising && note.text.trim().isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: const Text('Write what they should change first — '
                'the supplier reads that note on WhatsApp. '
                'Nothing was sent.')));
      }
      return;
    }
    if (_reviewing) return;
    setState(() => _reviewing = true);
    final me = ref.read(staffSelfProvider).value;
    final db = FirebaseFirestore.instance;
    // Three writes, one verdict. A failure midway used to surface as
    // nothing at all — status changed, supplier never messaged, desk
    // none the wiser. Each stage is named so the message can say
    // exactly how far it got.
    var statusDone = false;
    var messageDone = false;
    try {
      await db.collection('hotelQuotes').doc(q.id).update({
        'status': to.id,
        'reviewNote': note.text.trim(),
        'reviewedBy': me?.email ?? '',
        'reviewedAt': DateTime.now().toUtc().toIso8601String(),
      });
      statusDone = true;
      if (revising) {
        // Queued, not sent from here: WhatsApp goes through Twilio, whose
        // credentials only the Cloud Function holds. Writing the intent
        // and letting the server deliver it is also what makes the attempt
        // recoverable if delivery fails.
        await db.collection('vendorMessages').add({
          'vendorId': q.vendorId,
          'requestRef': q.requestNumber,
          'kind': 'revision',
          'body': note.text.trim(),
          'at': DateTime.now().toUtc().toIso8601String(),
          'sent': false,
        });
        messageDone = true;
      }
      await ref.read(adminRepoProvider).logChange(
            action: 'quote',
            summary: '${q.vendorName} — ${to.label}',
            requestRef: q.requestNumber,
            field: 'quote.status',
            from: ReviewDecision.byId(q.status).label,
            to: to.label,
          );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(!statusDone
                ? 'Could not save this decision — nothing was changed. '
                    'Please try again.'
                : revising && !messageDone
                    ? 'The quote is marked "${to.label}", but '
                        '${q.vendorName} could NOT be messaged. '
                        'Please tell them directly, or reopen and '
                        'revise again.'
                    : 'Saved, but the change could not be written to '
                        'the activity log.')));
      }
      return;
    } finally {
      if (mounted) setState(() => _reviewing = false);
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(revising
              ? 'Revision requested — ${q.vendorName} will be messaged.'
              : '${q.vendorName}: ${to.label.toLowerCase()}.')));
    }
  }

  /// Decision 8: the four currencies a quote can be priced in, the
  /// supplier's usual one first and filled. Pressing one asks first.
  Widget _currencyButtons(BuildContext context, VendorQuote q) {
    final vendors = ref.watch(vendorsProvider).value ?? const <Vendor>[];
    final usual = vendors
            .where((v) => v.id == q.vendorId)
            .firstOrNull
            ?.usualCurrency ??
        '';
    const codes = ['PKR', 'SAR', 'USD', 'AED'];
    final order = [
      if (codes.contains(usual)) usual,
      for (final c in codes)
        if (c != usual) c,
    ];
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
          for (final c in order)
            c == usual
                ? FilledButton(
                    onPressed: () => _pickCurrency(context, q, c),
                    style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact),
                    child: Text('$c (usual)',
                        style: const TextStyle(fontSize: 12)))
                : OutlinedButton(
                    onPressed: () => _pickCurrency(context, q, c),
                    style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact),
                    child: Text(c, style: const TextStyle(fontSize: 12))),
        ]),
        if (_can('procurement.vendors'))
          Row(children: [
            Checkbox(
              value: _rememberUsual.contains(q.id),
              visualDensity: VisualDensity.compact,
              onChanged: (v) => setState(() => v == true
                  ? _rememberUsual.add(q.id)
                  : _rememberUsual.remove(q.id)),
            ),
            Flexible(
              child: Text("Also make this the supplier's usual currency",
                  style: AppType.bodySmall().copyWith(fontSize: 11.5)),
            ),
          ]),
      ]),
    );
  }

  /// W6 (and W5 when ticked): the desk names the currency of one quote
  /// whose cell was empty, or changes the one it named. The desk then
  /// converts it at the rates in force; a server stamp taken in another
  /// currency no longer counts (lib/data/models/fx.dart).
  Future<void> _pickCurrency(
      BuildContext context, VendorQuote q, String code) async {
    final ok = await showDialog<bool>(
          context: context,
          builder: (dctx) => AlertDialog(
            title: Text('Price this quote in $code?'),
            content: Text(
                '$code ${NumberFormat('#,##0').format(q.rate)} from '
                '${q.vendorName}. The desk converts it at the rates in '
                'force.'),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(dctx, false),
                  child: const Text('Cancel')),
              FilledButton(
                  onPressed: () => Navigator.pop(dctx, true),
                  child: Text('Use $code')),
            ],
          ),
        ) ??
        false;
    if (!ok || !context.mounted) return;
    final me = ref.read(staffSelfProvider).value;
    final writes = ref.read(deskCurrencyWritesProvider);
    final remember = _rememberUsual.contains(q.id) &&
        staffCan(me, 'procurement.vendors');
    final from = quoteCurrency(q);
    final picked = await runGuarded(
      context,
      () => writes.pickCurrency(q.id, {
        'currencyPick': code,
        'currencyPickByName': me?.name ?? '',
        'currencyPickAt': DateTime.now().toUtc().toIso8601String(),
      }),
      denied: 'Nothing was saved — your account cannot change this quote.',
    );
    if (!picked) return;
    try {
      await ref.read(adminRepoProvider).logChange(
            action: 'procurement',
            summary: 'Quote currency picked',
            requestRef: q.requestNumber,
            field: 'currency',
            from: from,
            to: code,
          );
    } catch (_) {
      // The pick landed; only its activity line is missing.
    }
    if (remember && context.mounted) {
      await runGuarded(
        context,
        () => writes.setUsualCurrency(q.vendorId, code),
        denied: 'Nothing was saved — your account cannot change this '
            'supplier.',
      );
    }
    if (mounted) {
      setState(() {
        _changingCurrency.remove(q.id);
        _rememberUsual.remove(q.id);
      });
    }
  }

  Widget _quoteTile(BuildContext context, HotelRequest r, VendorQuote q,
      {QuoteInsight? insight}) {
    final approved = q.status == 'approved';
    final recommended = insight?.isBestValue ?? false;
    // ── THE QUOTE THE REQUEST WAS APPROVED ON KEEPS ITS PRICE ──────────
    //
    // Every figure below is worked out again on each build, at the rates
    // in force. For the request's selected quote that would move the
    // customer's price after approval: a desk-picked quote is never read
    // again and converts live, and the legacy reader and "Sync all" set
    // an approved quote back to pending. So the price this tile shows,
    // prints and sends for it is the request's own `sellingPkr` — the
    // figure the Email and the automatic messages send (design 3.6).
    final selected = q.id == r.selectedQuoteId;
    final customerPkr = deskCustomerPkr(r, q, insight);
    final fx = ref.watch(procurementFxProvider).value ?? FxRates.empty;
    final cost = costOf(q, fx);
    final working = deskWorkingLine(cost, priceBaseOf(q, fx), fx);
    final pending = q.status == ReviewDecision.pending.id;
    // The currency buttons and "Change" act on a pending quote that is
    // not the one the request was approved on, for a login that may
    // change quotes.
    final canPick = pending && !selected && _can('procurement.manage');
    final effective = quoteCurrency(q);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: approved
            ? const Color(0x111E8E5A)
            : recommended
                ? cc.gold100.withValues(alpha: .5)
                : cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
            color: approved
                ? cc.success
                : recommended
                    ? cc.gold500
                    : cc.line),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Flexible(
                  child: Text(q.vendorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.h3().copyWith(fontSize: 14)),
                ),
                if (recommended && !approved) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: cc.gold600,
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    // Was "AI RECOMMENDED". It was a weighted sum, not
                    // AI, and a machine's verdict with no reason attached
                    // trains a person to defer to it — which is the thing
                    // the brief is guarding against when it says the
                    // cheapest quote must not select itself.
                    child: const Text('BEST VALUE',
                        style: TextStyle(
                            fontSize: 8.5,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ),
                ],
                if (insight?.isCheapest == true && !recommended) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: cc.ink100,
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    // Shown separately from BEST VALUE, and only when
                    // they disagree — that disagreement is the whole
                    // point of comparing, and hiding it would be picking
                    // for them.
                    child: Text('CHEAPEST',
                        style: TextStyle(
                            fontSize: 8.5,
                            letterSpacing: 1.1,
                            fontWeight: FontWeight.w800,
                            color: cc.ink700)),
                  ),
                ],
                if (approved) ...[
                  const SizedBox(width: 8),
                  Icon(Icons.verified,
                      size: 15, color: cc.success),
                ],
              ]),
              const SizedBox(height: 3),
              Text(
                '${q.available ? 'Available' : 'NOT available'}'
                '${q.roomType.isEmpty ? '' : ' · ${q.roomType}'}'
                '${q.mealPlan.isEmpty ? '' : ' · ${q.mealPlan}'}'
                '${q.validity.isEmpty ? '' : ' · valid ${q.validity}'}'
                '${q.notes.isEmpty ? '' : ' · ${q.notes}'}'
                ' · synced ${_dt(q.syncedAt)}',
                style: AppType.bodySmall().copyWith(fontSize: 11.5),
              ),
              // Where the currency came from, when it was not the
              // supplier's own cell (decision 8).
              if (q.currency.trim().isEmpty && effective.isNotEmpty)
                Wrap(
                    spacing: AppSpace.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                  Text(
                      q.currencyPick.trim().isNotEmpty
                          ? '$effective (picked by ${q.currencyPickByName})'
                          : "$effective (the supplier's usual currency)",
                      style: AppType.bodySmall(color: cc.textSecondary)
                          .copyWith(fontSize: 11.5)),
                  if (canPick)
                    TextButton(
                      style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact),
                      onPressed: () => setState(() =>
                          _changingCurrency.contains(q.id)
                              ? _changingCurrency.remove(q.id)
                              : _changingCurrency.add(q.id)),
                      child: const Text('Change',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                ]),
              // Why this one is marked best value, in words, for whoever
              // has to defend the decision to a customer later.
              if ((insight?.reason ?? '').isNotEmpty)
                Text(insight!.reason,
                    style: AppType.bodySmall(color: cc.gold700)
                        .copyWith(
                            fontSize: 11.5, fontWeight: FontWeight.w700)),
              // What a person should look at before approving. Never
              // blocking — a supplier really can be cheaper — but never
              // hidden either.
              for (final f in insight?.flags ?? const <String>[])
                Row(children: [
                  Icon(Icons.info_outline,
                      size: 12, color: cc.error),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(f,
                        style: AppType.bodySmall(color: cc.error)
                            .copyWith(fontSize: 11)),
                  ),
                ]),
              // Decision 8: an empty Currency cell is never rupees. The
              // desk names the currency before the quote can be priced.
              if (cost is CostUnknown &&
                  cost.why == UnknownCost.noCurrency &&
                  pending)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text('Currency not given by the supplier.',
                      style: AppType.bodySmall(color: cc.warning)
                          .copyWith(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600)),
                ),
              if (canPick &&
                  ((cost is CostUnknown &&
                          cost.why == UnknownCost.noCurrency) ||
                      _changingCurrency.contains(q.id)))
                _currencyButtons(context, q),
              // The tariff or contract the supplier linked in their own
              // sheet. It was part of the sheet contract from the start
              // and dropped on the way in, so a supplier who attached
              // their rate sheet had it silently discarded and the desk
              // compared rates without the document behind them.
              // The Gateway's marker for a screenshot pasted FLOATING
              // over the sheet: nothing can read its bytes, so instead
              // of a dead link the desk states the fix the supplier
              // must make. Keep in step with FLOATING_IMAGE_MARKER in
              // functions/drive-url.js.
              if (q.attachmentUrl == 'floating-image')
                Row(children: [
                  Icon(Icons.image_not_supported_outlined,
                      size: 14, color: cc.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                        'Supplier pasted the screenshot FLOATING over '
                        'the sheet — unreadable. Ask them to use '
                        "Insert > Image > 'in cell' on the Attachment "
                        'link cell, then sync again.',
                        style: AppType.bodySmall(color: cc.error)
                            .copyWith(fontSize: 11)),
                  ),
                ])
              else if (q.attachmentUrl.isNotEmpty)
                Row(children: [
                  // Flexible, so the label gives way before the remove
                  // control on the far right does. Nothing in this Row
                  // could shrink, so in a narrow quote card the Spacer
                  // pushed that control off the card — and it is the
                  // one that takes a vendor-branded screenshot out
                  // before approval can mirror it to the customer.
                  Flexible(
                    child: TextButton.icon(
                      // The archived copy when we have one — a
                      // supplier's own link is the thing that stops
                      // resolving.
                      onPressed: () => openExternalWithFeedback(
                          q.archivedUrl.isNotEmpty
                              ? q.archivedUrl
                              : q.attachmentUrl),
                      style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact),
                      icon: Icon(
                          q.archivedUrl.isNotEmpty
                              ? Icons.cloud_done_outlined
                              : Icons.attachment,
                          size: 14),
                      label: Text(
                          q.archivedUrl.isNotEmpty
                              ? 'Attachment (filed in Drive)'
                              : 'Supplier attachment',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  if (q.archivedUrl.isEmpty) ...[
                    const SizedBox(width: 6),
                    Text('not filed yet',
                        style: AppType.bodySmall(color: cc.textTertiary)
                            .copyWith(fontSize: 10.5)),
                  ],
                  const Spacer(),
                  // Review-stage control (§11): a wrong or vendor-branded
                  // screenshot is removed HERE, before approval can ever
                  // mirror anything from it to the customer.
                  IconButton(
                    tooltip: 'Remove this media from the quote',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.hide_image_outlined, size: 15),
                    onPressed: () async {
                      final yes = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Remove media?'),
                          content: const Text(
                              'Detaches the supplier\'s file and any '
                              'AI-extracted details from this quote. '
                              'The supplier\'s sheet keeps its own '
                              'copy. This cannot be undone here.'),
                          actions: [
                            TextButton(
                                onPressed: () =>
                                    Navigator.pop(context, false),
                                child: const Text('Keep')),
                            FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: cc.error),
                                onPressed: () =>
                                    Navigator.pop(context, true),
                                child: const Text('Remove')),
                          ],
                        ),
                      );
                      if (yes == true) {
                        await runGuarded(context, () async {
                          await FirebaseFirestore.instance
                              .collection('hotelQuotes')
                              .doc(q.id)
                              .update({
                            'attachmentUrl': '',
                            'archivedUrl': '',
                            'ticket': FieldValue.delete(),
                            'extractStatus': 'removed',
                            'extractNote':
                                'media removed by admin at review',
                          });
                        }, success: 'Media removed from this quote.');
                      }
                    },
                  ),
                ]),
              // AI-read flight details from the screenshot, with the
              // desk in charge: the badge says how the extraction went,
              // the summary shows what was read, and "Ticket details"
              // opens the editor where a person corrects anything
              // before it can reach a customer.
              if (q.attachmentUrl.isNotEmpty || q.extractStatus.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Row(children: [
                    _extractBadge(q),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _ticketSummary(q.ticket),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall().copyWith(fontSize: 11),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          visualDensity: VisualDensity.compact),
                      onPressed: () => _editTicketDialog(context, q),
                      child: const Text('Ticket details',
                          style: TextStyle(fontSize: 11.5)),
                    ),
                  ]),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.md),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            // The customer's price, in the big type — it is the number
            // that wins or loses the booking. The supplier's cost and
            // our margin sit under it in small, because they are
            // internal and must never be the figure someone reads out
            // to a customer by accident.
            Text(
                customerPkr > 0 ? _rs(customerPkr) : '—',
                softWrap: false,
                style: AppType.price().copyWith(fontSize: 17)),
            // The desk's own working at the rates in force — internal.
            // The approved cost and margin are in the private costing.
            if (insight != null && insight.quotation.costPkr > 0)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Text(
                    'cost ${_rs(insight.quotation.costPkr)}'
                    ' · margin ${_rs(insight.quotation.marginPkr)}'
                    '${_cushionNote(insight.quotation)}',
                    textAlign: TextAlign.end,
                    style: _tab(AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 10.5))),
              ),
            // What choosing this one instead of the cheapest costs, in
            // rupees. A percentage is easier to wave away than a number
            // somebody has to pay.
            if ((insight?.deltaFromCheapestPkr ?? 0) > 0)
              Text('+${_rs(insight!.deltaFromCheapestPkr)} for the customer',
                  softWrap: false,
                  style: _tab(AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 11))),
          ],
        ),
          ]),
          // How the supplier's figure became rupees (decision 7), under
          // the cost line, full width so it can wrap on a phone.
          if (working != null)
            Align(
              alignment: Alignment.centerRight,
              child: Text(working,
                  textAlign: TextAlign.end,
                  style: _tab(AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5))),
            ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
        // Quotation builder: the desk's number as a branded customer
        // document, and the same figure straight into the customer's
        // WhatsApp. Both carry the SELLING price only — the PDF module
        // has no code path to the vendor's cost or name.
        if (customerPkr > 0) ...[
          IconButton(
            tooltip: 'Quotation PDF (customer price only)',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
            onPressed: () => runPdfGuarded(() async {
              Map<String, dynamic>? bank;
              try {
                bank = (await FirebaseFirestore.instance
                        .doc('settings/payment')
                        .get())
                    .data();
              } catch (_) {/* renders without the bank block */}
              await printQuotationPdf(
                request: r,
                quote: q,
                sellingPkr: customerPkr,
                docSettings: ref.read(docSettingsProvider).value,
                bankDetails: bank,
              );
            }, label: 'quotation PDF'),
          ),
          if (approved || q.status == ReviewDecision.approved.id)
            IconButton(
              tooltip: r.email.trim().isEmpty
                  ? 'No customer email on this request'
                  : !_can('procurement.manage')
                      ? 'Sending mail from the company account needs '
                          'the Procurement · Manage permission'
                      : 'Email the quotation to ${r.email}',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.mail_outline, size: 18),
              // `emailQuote` sends from the company Google account, so
              // the server holds it to `procurement.manage` like every
              // other Gateway action. Disabled rather than hidden: the
              // colleague who CAN send is the point of the tooltip.
              onPressed: r.email.trim().isEmpty ||
                      !_can('procurement.manage') ||
                      _emailBusyQuoteId == q.id
                  ? null
                  : () async {
                      // Server-composed, server-addressed: the API reads
                      // the request's own stored email and the approved
                      // selling rate, builds the same email the
                      // automatic approval notice uses, and sends it
                      // through the Gateway's Google account.
                      // Busy-guarded: a second tap mid-send would email
                      // the customer the same quotation twice.
                      setState(() => _emailBusyQuoteId = q.id);
                      try {
                        await adminGateway({
                          'action': 'emailQuote',
                          'requestId': r.id,
                        });
                        if (context.mounted) {
                          showDialog<void>(
                            context: context,
                            builder: (dctx) => AlertDialog(
                              title: Row(children: [
                                Icon(Icons.mark_email_read_outlined,
                                    size: 20, color: cc.success),
                                const SizedBox(width: AppSpace.sm),
                                const Expanded(
                                    child: Text('Quotation emailed')),
                              ]),
                              content: Text('Sent to ${r.email} from the '
                                  'company Google account.'),
                              actions: [
                                TextButton(
                                    onPressed: () =>
                                        Navigator.of(dctx).pop(),
                                    child: const Text('Close')),
                              ],
                            ),
                          );
                        }
                      } catch (e) {
                        if (context.mounted) {
                          showDialog<void>(
                            context: context,
                            builder: (dctx) => AlertDialog(
                              title: Row(children: [
                                Icon(Icons.error_outline,
                                    size: 20, color: cc.error),
                                const SizedBox(width: AppSpace.sm),
                                const Expanded(
                                    child: Text('Email not sent')),
                              ]),
                              content: Text(e
                                  .toString()
                                  .replaceFirst('Exception: ', '')),
                              actions: [
                                TextButton(
                                    onPressed: () =>
                                        Navigator.of(dctx).pop(),
                                    child: const Text('Close')),
                              ],
                            ),
                          );
                        }
                      } finally {
                        if (mounted) {
                          setState(() => _emailBusyQuoteId = '');
                        }
                      }
                    },
            ),
          IconButton(
            tooltip: 'WhatsApp this quote to the customer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.chat_outlined, size: 18),
            onPressed: r.phone.trim().isEmpty
                ? null
                : () {
                    final digits =
                        r.phone.replaceAll(RegExp(r'[^0-9]'), '');
                    final intl = digits.startsWith('0')
                        ? '92${digits.substring(1)}'
                        : digits;
                    final text = quotationWhatsAppMessage(
                      request: r,
                      quote: q,
                      sellingPkr: customerPkr,
                    );
                    openExternalWithFeedback('https://wa.me/$intl?text='
                        '${Uri.encodeComponent(text)}',
                        failureMessage: 'Could not open WhatsApp — '
                            'your browser may have blocked the new '
                            'tab. Allow popups for this site and '
                            'try again.');
                  },
          ),
        ],
        // §12/§15: a reviewer has three answers, not one. Rejecting a
        // quote and asking a supplier to re-quote are different acts with
        // different consequences, and a desk that can only approve ends
        // up approving something it does not like because there is no
        // other button.
        if (!approved && q.status == ReviewDecision.pending.id) ...[
          TextButton(
            onPressed: () => _review(context, q, ReviewDecision.revision),
            child: const Text('Revise', style: TextStyle(fontSize: 12)),
          ),
          TextButton(
            onPressed: () => _review(context, q, ReviewDecision.rejected),
            style: TextButton.styleFrom(foregroundColor: cc.error),
            child: const Text('Reject', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 4),
        ],
        if (!approved && q.status != ReviewDecision.pending.id)
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.sm),
            child: TextButton(
              onPressed: () => _review(context, q, ReviewDecision.pending),
              child: const Text('Reopen', style: TextStyle(fontSize: 12)),
            ),
          ),
        if (!approved && q.status == ReviewDecision.pending.id)
          FilledButton(
            onPressed: (q.available && !_approving)
                ? () async {
                    if (_approving) return;
                    setState(() => _approving = true);
                    try {
                    // Approving is the decision the whole desk exists to
                    // make: it rejects every other supplier, publishes a
                    // rate to the customer's tracker and posts a bill to
                    // the ledger. It fired on one click, with the
                    // comparison scrolled off screen above.
                    //
                    // The confirmation repeats what is being chosen and
                    // what it costs against the cheapest — the brief's
                    // "do not auto-select the cheapest" is only real if
                    // the person is told when they are not choosing it.
                    // ── A QUOTE WHOSE RUPEE COST IS UNKNOWN CANNOT BE
                    //    APPROVED ──────────────────────────────────────
                    //
                    // Approving is the single moment the customer's
                    // price and the supplier's bill are both written.
                    // Refusing here is what makes "the two always
                    // agree" a property of the program: there is no
                    // path that publishes one without the other.
                    //
                    // Before this, a SAR 1,500 quote was approved as if
                    // it were PKR 1,500 — the customer was quoted
                    // PKR 1,650 for a PKR 111,000 stay and Accounts
                    // Payable was short PKR 109,500.
                    //
                    // The rates are read once, here, and everything
                    // below uses that one snapshot. While they are still
                    // loading the answer is "not yet", never a price
                    // worked out against an empty table.
                    final fx = ref.read(procurementFxProvider).value;
                    final refusal = approvalRefusal(q, fx);
                    if (refusal != null) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                          content: Text(refusal),
                          duration: const Duration(seconds: 8)));
                      return;
                    }
                    final rates = fx!;
                    final cost = costOf(q, rates) as CostInPkr;
                    final base = priceBaseOf(q, rates) as CostInPkr;
                    final costPkr = cost.pkr;
                    // Decision 7: the cost at the market rate, the margin
                    // on the price base at the agency ROE.
                    final priced = priceWithCushion(
                        costPkr: cost.pkr,
                        priceBasePkr: base.pkr,
                        rule: insight?.quotation.rule ?? const MarginRule());
                    final ok =
                        await _confirmApproval(context, q, insight, priced);
                    if (!ok || !context.mounted) return;
                    // The most consequential chain on the desk used to
                    // be seven sequential unguarded writes: a failure
                    // halfway left two approved suppliers, or approved
                    // a quote and silently skipped the vendor bill —
                    // and nobody was told either way.
                    final messenger = ScaffoldMessenger.of(context);
                    // Best-effort steps that fail without stopping the
                    // approval (the vendor tally) land here and are
                    // named in the final message — a statistic must
                    // not undo an approval, but it must not vanish
                    // silently either.
                    final warnings = <String>[];
                    messenger.showSnackBar(const SnackBar(
                        content: Text('Approving…'),
                        duration: Duration(seconds: 30)));
                    // The customer's tracker gets the SELLING price
                    // (cost and margin stay on the staff-only request
                    // document; only sellingPkr crosses the mirror) —
                    // `priced`, worked out above in rupees, never on
                    // whatever number the supplier typed.
                    try {
                      final db = FirebaseFirestore.instance;
                      // Winner and every loser flip in ONE batch, with
                      // the vendor tally: all of it lands or none does.
                      // set-merge on the vendor doc — a legacy supplier
                      // missing from `vendors` must not fail the batch
                      // (plain update() throwing here is what used to
                      // kill the rest of the chain unseen).
                      final others = await db
                          .collection('hotelQuotes')
                          .where('requestNumber',
                              isEqualTo: q.requestNumber)
                          .get();
                      final batch = db.batch();
                      batch.update(
                          db.collection('hotelQuotes').doc(q.id),
                          {'status': 'approved'});
                      for (final d in others.docs) {
                        if (d.id != q.id) {
                          batch.update(
                              d.reference, {'status': 'rejected'});
                        }
                      }
                      await batch.commit();
                      // The vendor's acceptance tally, AFTER the batch
                      // and best-effort: it is a statistic, and a
                      // refused statistic must not undo an approval.
                      // (firestore.rules admits this key on
                      // procurement.manage — vendorTallyOnly — but a
                      // supplier still only in `hotelVendors` has no
                      // `vendors` document to update at all.)
                      try {
                        await db
                            .collection('vendors')
                            .doc(q.vendorId)
                            .set({'acceptedCount': FieldValue.increment(1)},
                                SetOptions(merge: true));
                      } catch (e) {
                        warnings.add(
                            'the vendor acceptance tally was not '
                            'updated ($e)');
                      }
                      // Approval publishes the TENTATIVE rate to the
                      // customer's tracker; Book Now stays locked until
                      // the final rate is confirmed.
                      await advanceHotelRequest(
                          r, RequestStatus.rateSelected,
                          note: '${q.vendorName} approved — cost '
                              '${_rs(priced.costPkr)}, selling '
                              '${_rs(priced.sellingPkr)}',
                          selectedQuoteId: q.id,
                          mirrorExtra: {
                            'tentativeRatePkr': priced.sellingPkr
                          },
                          audit: ref.read(adminRepoProvider));
                      // Supplier cost and margin live in the PRIVATE
                      // subcollection. They used to sit on the request
                      // itself under a comment claiming they were
                      // "nowhere a customer can" see — but
                      // firestore.rules lets a signed-in customer read
                      // their OWN request (ownsEmail()), and the account
                      // screen already streams the whole document to
                      // them. Subcollections do not inherit that read,
                      // so this is genuinely out of reach.
                      //
                      // `sellingPkr` stays on the parent: it is the
                      // price the customer is being quoted, and the
                      // public mirror carries it already.
                      //
                      // Neither write below swallows its failure any
                      // more: if the costing or the selling price is
                      // refused, the vendor bill must NOT post on
                      // numbers the request does not carry. The throw
                      // lands in the catch below, which reports the
                      // midway state and stops the chain here.
                      await db
                          .collection('hotelRequests')
                          .doc(r.id)
                          .collection('private')
                          .doc('costing')
                          .set({
                        'costPkr': priced.costPkr,
                        'marginPkr': priced.marginPkr,
                        'marginSource': priced.rule.source,
                        'at': DateTime.now().toIso8601String(),
                        ...approvalCostingKeys(
                            cost: cost,
                            base: base,
                            priced: priced,
                            rates: rates),
                      }, SetOptions(merge: true));
                      await db
                          .collection('hotelRequests')
                          .doc(r.id)
                          .update({
                        'sellingPkr': priced.sellingPkr,
                      });
                      // Procurement → Finance: the approved quote IS
                      // the vendor bill. Cost of sales goes to the
                      // SEEDED per-department cos_* account; the credit
                      // goes to Accounts Payable AGAINST THE VENDOR'S
                      // PARTY. It used to credit a name-created
                      // 'Payable – <vendor>' account with no partyId,
                      // which every vendor statement, balance and aging
                      // selects on — so the bill was invisible to all
                      // of them, the AP control account never carried
                      // it, and the payment posted later drove the
                      // vendor's balance negative.
                      final dept = switch (r.service) {
                        'transport' => 'transport',
                        'flight' || 'groupTicket' => 'ticketing',
                        'umrah' || 'hajj' => 'umrah',
                        'visa' => 'visas',
                        'tour' => 'tours',
                        _ => 'hotels',
                      };
                      final vendorParty = await ref
                          .read(adminRepoProvider)
                          .partyIdFor(name: q.vendorName, type: 'vendor');
                      // The SAME rupee figure the customer's price was
                      // derived from, one line above. Two fields of one
                      // decision, written in one code path — after this
                      // they cannot disagree, because there is no second
                      // source for either.
                      //
                      // The supplier's own number rides along in the
                      // description rather than being recomputed later:
                      // an admin editing the rate table next month must
                      // not silently restate what this booking cost. The
                      // books already work this way for foreign money —
                      // see FinTxn's currency/fxRate/amountFx and
                      // fxAgreesPkr in finance_models.dart.
                      final nativeNote = billConversionNote(cost, rates);
                      await ref.read(adminRepoProvider).autoPost(
                            voucher: VoucherType.bill,
                            refNo: q.requestNumber,
                            amountPkr: costPkr,
                            debitAccountId: cosAccountFor(dept),
                            creditAccountId: kAccountsPayableId,
                            description:
                                '${q.vendorName} — ${q.requestNumber} '
                                '(${r.city})$nativeNote',
                            dept: dept,
                            partyId: vendorParty,
                          );
                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(SnackBar(
                          content: Text(
                              '${q.vendorName} approved — selling '
                              '${_rs(priced.sellingPkr)} published to '
                              'the customer tracker, vendor bill '
                              'posted.'
                              '${warnings.isEmpty ? '' : ' Note: ${warnings.join('; ')}.'}')));
                    } catch (e) {
                      messenger.hideCurrentSnackBar();
                      messenger.showSnackBar(SnackBar(
                          backgroundColor: cc.error,
                          content: Text(e
                                  .toString()
                                  .contains('permission-denied')
                              ? 'Approving needs the procurement.manage '
                                  'permission — nothing was changed.'
                              : 'Approve failed midway: $e — check the '
                                  'quote status before retrying.')));
                    }
                    } finally {
                      if (mounted) {
                        setState(() => _approving = false);
                      }
                    }
                  }
                : null,
            style: FilledButton.styleFrom(
                backgroundColor: cc.ink800,
                visualDensity: VisualDensity.compact),
            child: Text(_approving ? 'Approving…' : 'Approve',
                style: const TextStyle(fontSize: 12)),
          ),
          ]),
        ]),
    );
  }
}

/// One line of the extracted ticket, for the quote tile.
String _ticketSummary(Map<String, dynamic> t) {
  if (t.isEmpty) return 'no flight details yet';
  final bits = <String>[];
  void add(dynamic v) {
    final s = '${v ?? ''}'.trim();
    if (s.isNotEmpty && s != 'null') bits.add(s);
  }

  add(t['airline']);
  add(t['flightNumber']);
  if ('${t['fromAirport'] ?? ''}'.isNotEmpty &&
      '${t['toAirport'] ?? ''}'.isNotEmpty) {
    add('${t['fromAirport']} › ${t['toAirport']}');
  }
  add(t['departDate']);
  if (t['stops'] == 0) add('direct');
  add(t['cabin']);
  return bits.isEmpty ? 'no flight details yet' : bits.join(' · ');
}

Widget _extractBadge(VendorQuote q) {
  // NEEDS REVIEW was gold700 — a blue, one step from the blue that
  // means "raised, untouched", so the one badge asking for a person
  // looked like every other badge. It takes `warning` now, the token
  // added for exactly this and until now used by nothing.
  final (label, tone) = switch (q.extractStatus) {
    'done' => ('AI EXTRACTED', StatusTone.good),
    'reviewed' => ('REVIEWED', StatusTone.good),
    'needs_review' => ('NEEDS REVIEW', StatusTone.needsReview),
    'failed' => ('EXTRACT FAILED', StatusTone.bad),
    'unconfigured' => ('AI OFF', StatusTone.idle),
    'removed' => ('MEDIA REMOVED', StatusTone.idle),
    _ => ('PROCESSING', StatusTone.idle),
  };
  final color = tone.color;
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: color.withValues(alpha: 0.5)),
    ),
    // 10 px, with the tracking taken down so that no badge is wider
    // than it was at 8.5 px: it shares a row with the ticket summary
    // and the "Ticket details" button and cannot shrink.
    child: Text(label,
        style: AppType.eyebrow(color: color)
            .copyWith(fontSize: 10, letterSpacing: 0.2)),
  );
}

/// The human in charge of the AI: every customer-facing field is
/// editable here, and saving marks the extraction REVIEWED. "Re-run"
/// clears the status, which makes the server extract the screenshot
/// again. Nothing reaches a customer that a person has not had the
/// chance to correct.
Future<void> _editTicketDialog(BuildContext context, VendorQuote q) async {
  const fields = <(String, String)>[
    ('airline', 'Airline'),
    ('flightNumber', 'Flight number'),
    ('fromAirport', 'From (airport)'),
    ('toAirport', 'To (airport)'),
    ('departDate', 'Depart date (YYYY-MM-DD)'),
    ('departTime', 'Depart time (HH:MM)'),
    ('arriveDate', 'Arrive date'),
    ('arriveTime', 'Arrive time'),
    ('duration', 'Duration'),
    ('stops', 'Stops (0 = direct)'),
    ('stopCities', 'Via (stop cities)'),
    ('returnFlightNumber', 'Return flight number'),
    ('returnDepartDate', 'Return depart date'),
    ('returnDepartTime', 'Return depart time'),
    ('returnArriveDate', 'Return arrive date'),
    ('returnArriveTime', 'Return arrive time'),
    ('cabin', 'Cabin'),
    ('baggage', 'Baggage'),
    ('notes', 'Notes (customer-visible)'),
  ];
  final ctrls = {
    for (final (key, _) in fields)
      key: TextEditingController(
          text: '${q.ticket[key] ?? ''}' == 'null'
              ? ''
              : '${q.ticket[key] ?? ''}'),
  };
  String? stopsError;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setDlg) => AlertDialog(
      title: Text('Ticket details — ${q.requestNumber}'),
      content: SizedBox(
        width: dialogWidth(context, 520),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (q.extractNote.isNotEmpty)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm),
                      child: _inlineBanner(
                          icon: Icons.info_outline,
                          text: q.extractNote,
                          color: cc.gold700),
                    ),
                  for (final (title, icon, range) in const [
                    ('Flight', Icons.flight_takeoff, (0, 11)),
                    ('Return', Icons.flight_land, (11, 16)),
                    ('Cabin & notes', Icons.luggage_outlined, (16, 19)),
                  ])
                    _premiumSection(
                      icon: icon,
                      title: title,
                      children: [
                        for (var i = range.$1; i < range.$2; i += 2)
                          Padding(
                            padding:
                                const EdgeInsets.only(bottom: AppSpace.sm),
                            child: AdaptiveRow(children: [
                              Expanded(
                                child: TextField(
                                  controller: ctrls[fields[i].$1],
                                  decoration: InputDecoration(
                                      labelText: fields[i].$2,
                                      isDense: true),
                                ),
                              ),
                              Expanded(
                                child: i + 1 < range.$2
                                    ? TextField(
                                        controller:
                                            ctrls[fields[i + 1].$1],
                                        decoration: InputDecoration(
                                            labelText: fields[i + 1].$2,
                                            isDense: true),
                                      )
                                    : const SizedBox(),
                              ),
                            ]),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if (stopsError != null) ...[
            const SizedBox(height: AppSpace.smd),
            _inlineBanner(
                icon: Icons.error_outline,
                text: stopsError!,
                color: cc.error),
          ],
        ]),
      ),
      actions: [
        if (q.attachmentUrl.isNotEmpty)
          TextButton(
            onPressed: () async {
              // extractRequestedAt is the flag the server's second
              // extraction listener watches: the fresh-quote listener
              // is windowed on syncedAt, so a re-run on an old quote
              // would otherwise re-trigger nothing.
              final ok = await runGuarded(dialogContext, () async {
                await FirebaseFirestore.instance
                    .collection('hotelQuotes')
                    .doc(q.id)
                    .update({
                  'extractStatus': FieldValue.delete(),
                  'extractRequestedAt':
                      DateTime.now().toUtc().toIso8601String(),
                });
              });
              if (ok && dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
              }
            },
            child: const Text('Re-run extraction'),
          ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            // A typed-but-unreadable stops value used to save as null
            // — "direct vs 1-stop" silently vanished from the
            // corrected ticket. Refuse it instead.
            final stopsText = ctrls['stops']?.text.trim() ?? '';
            if (stopsText.isNotEmpty &&
                int.tryParse(stopsText) == null) {
              setDlg(() => stopsError = 'Stops must be a whole '
                  'number (0 = direct). Nothing was saved.');
              return;
            }
            setDlg(() => stopsError = null);
            final ticket = <String, dynamic>{
              for (final e in ctrls.entries)
                e.key: e.key == 'stops'
                    ? int.tryParse(e.value.text.trim())
                    : (e.value.text.trim().isEmpty
                        ? null
                        : e.value.text.trim()),
            };
            final ok = await runGuarded(dialogContext, () async {
              await FirebaseFirestore.instance
                  .collection('hotelQuotes')
                  .doc(q.id)
                  .update({'ticket': ticket, 'extractStatus': 'reviewed'});
            });
            if (ok && dialogContext.mounted) {
              Navigator.of(dialogContext).pop();
            }
          },
          child: const Text('Save (mark reviewed)'),
        ),
      ],
      ),
    ),
  );
}

/// "You have N suppliers that have not been moved across yet."
///
/// The desk reads `vendors`; the old collection is `hotelVendors`. Without
/// this the first person to open the tab after the rename sees an empty
/// vendor list and reasonably concludes the supplier book has been lost —
/// and the pipeline really would be distributing to nobody until someone
/// noticed. An empty state that explains itself and offers the fix costs
/// one banner.
class _MigrateVendorsBanner extends ConsumerStatefulWidget {
  const _MigrateVendorsBanner({required this.count});
  final int count;

  @override
  ConsumerState<_MigrateVendorsBanner> createState() =>
      _MigrateVendorsBannerState();
}

class _MigrateVendorsBannerState
    extends ConsumerState<_MigrateVendorsBanner> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    try {
      final (copied, skipped) =
          await ref.read(adminRepoProvider).migrateVendors();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('$copied supplier(s) moved across'
            '${skipped > 0 ? ', $skipped already there' : ''}. '
            'The old list is untouched.'),
        backgroundColor: cc.success,
        duration: const Duration(seconds: 8),
      ));
    } catch (e) {
      if (!mounted) return;
      // Named, not swallowed: the likely cause is a permission the
      // signed-in staff member does not have, and "nothing happened" is
      // the least useful thing to show them.
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Could not migrate: $e'),
        backgroundColor: cc.error,
        duration: const Duration(seconds: 10),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
      ),
      child: Row(children: [
        Icon(Icons.move_down, size: 20, color: cc.gold700),
        const SizedBox(width: AppSpace.sm + 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${widget.count} supplier(s) still in the old list',
                  style: AppType.h3().copyWith(fontSize: 14)),
              Text(
                  'Suppliers moved from "hotelVendors" to "vendors" — the '
                  'same people also supply transport, tickets and ground '
                  'handling, so the name no longer fits. Nothing is '
                  'deleted and the old list stays exactly as it is.',
                  style: AppType.bodySmall().copyWith(fontSize: 11.5)),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        FilledButton.icon(
          onPressed: _busy ? null : _run,
          style: FilledButton.styleFrom(
              backgroundColor: cc.ink800,
              visualDensity: VisualDensity.compact),
          icon: _busy
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: cc.onAccent))
              : const Icon(Icons.move_down, size: 15),
          label: Text(_busy ? 'Moving…' : 'Move them across',
              style: const TextStyle(fontSize: 12)),
        ),
      ]),
    );
  }
}

/// Vendor management: CRUD + per-vendor sheet sync + performance.
class _VendorsTab extends ConsumerWidget {
  const _VendorsTab({required this.requests, this.desk = 'all'});

  /// The desk chip from the header. 'all' shows everybody; otherwise
  /// only suppliers who serve that desk — an untagged vendor serves
  /// every desk (the fan-out's own rule) and so appears under all of
  /// them.
  final String desk;
  final List<HotelRequest> requests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canManageVendors =
        staffCan(ref.watch(staffSelfProvider).value, 'procurement.vendors');
    final all = ref.watch(vendorsProvider).value ?? const [];
    // 'campaign' is a view over requests, not a service tag — campaign
    // routing picks suppliers explicitly, so narrowing this list by it
    // would show only untagged vendors and hide the very suppliers an
    // operator is about to assign.
    final vendors = (desk == 'all' || desk == 'campaign')
        ? all
        : [
            for (final v in all)
              if (v.serviceKeys.isEmpty || v.serviceKeys.contains(desk)) v
          ];
    final legacy = ref.watch(legacyVendorsProvider).value ?? const [];
    // Suppliers that exist in the old collection and not the new one.
    final unmigrated =
        legacy.where((v) => !vendors.any((n) => n.id == v.id)).toList();
    return Column(children: [
      if (unmigrated.isNotEmpty) ...[
        _MigrateVendorsBanner(count: unmigrated.length),
        const SizedBox(height: AppSpace.md),
      ],
      Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
              // The old text listed Room Type and Meal Plan for every
              // vendor — wrong for air-ticket, transport, visa and tour
              // suppliers, whose sheets carry no such columns.
              'Each vendor works in their own Google Sheet — one shared '
              'layout for every service; suppliers fill the tinted '
              'answer columns for the services they quote.',
              style: AppType.bodySmall().copyWith(fontSize: 12)),
        ),
        // Export the supplier list. A procurement desk is asked "who do
        // we buy from and how reliable are they" often enough that
        // reading it off a screen and retyping it is not a workflow.
        if (vendors.isNotEmpty) ...[
          OutlinedButton.icon(
            onPressed: () => exportSheet(
              'mavensfly-vendors',
              _vendorHeaders,
              [for (final v in vendors) _vendorRow(v)],
            ),
            icon: const Icon(Icons.table_view_outlined, size: 16),
            label: const Text('Excel'),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: () => runPdfGuarded(() => exportPdf(
              'Vendor list',
              _vendorHeaders,
              [for (final v in vendors) _vendorRow(v)],
              note: 'Acceptance rate is quotes accepted ÷ quotes '
                  'received, over the lifetime of the vendor.',
            )),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
            label: const Text('PDF'),
          ),
          const SizedBox(width: 6),
        ],
        // Vendor records are gated on procurement.vendors in the
        // rules; a form that fills in and then refuses is not a
        // control, so the same permission decides whether it shows.
        if (canManageVendors)
          FilledButton.icon(
            onPressed: () => showDialog<void>(
                context: context,
                // T-M4: a stray barrier tap must not discard a
                // long vendor form (the dialog asks on Cancel).
                barrierDismissible: false,
                builder: (_) => const _VendorDialog()),
            style:
                FilledButton.styleFrom(backgroundColor: cc.ink800),
            icon: const Icon(Icons.add, size: 16),
            label: const Text('Add vendor'),
          ),
      ]),
      const SizedBox(height: AppSpace.sm),
      Expanded(
        child: vendors.isEmpty
            ? EmptyState.noneExist(
                icon: Icons.storefront_outlined,
                title: 'No vendors yet',
                message: 'Add your first supplier and requests for '
                    'their services fan out to their sheet '
                    'automatically.',
                action: canManageVendors
                    ? FilledButton.icon(
                        onPressed: () => showDialog<void>(
                            context: context,
                            barrierDismissible: false,
                            builder: (_) => const _VendorDialog()),
                        style: FilledButton.styleFrom(
                            backgroundColor: cc.ink800),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('Add vendor'),
                      )
                    : null,
              )
            : ListView.separated(
                itemCount: vendors.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final v = vendors[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          v.enabled ? cc.ink50 : cc.mist,
                      child: Text(v.name.isEmpty ? '?' : v.name[0],
                          style: AppType.h3().copyWith(fontSize: 15)),
                    ),
                    title: Row(children: [
                      Flexible(
                          child: Text(v.name,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  AppType.h3().copyWith(fontSize: 14.5))),
                      // Health, NOT activity. A vendor whose sync is
                      // broken is still an active supplier who still
                      // receives requests — it simply says what broke.
                      // Conflating the two silently removed a real
                      // supplier from every fan-out.
                      if (!v.syncHealthy) ...[
                        const SizedBox(width: 6),
                        Tooltip(
                          message: v.lastSyncError.isEmpty
                              ? 'The last tab sync failed.'
                              : v.lastSyncError,
                          child:
                              _deskPill('SYNC FAILING', cc.error),
                        ),
                      ],
                    ]),
                    subtitle: _VendorSubtitle(
                      facts: '${v.quotesCount} quotes · '
                          '${(v.acceptanceRate * 100).toStringAsFixed(0)}% '
                          // Two different facts. The list showed only
                          // the reply-PULL, so a vendor whose tabs had
                          // just been synced by hand read "—" and
                          // looked stale.
                          'accepted · pull ${_dt(v.lastSyncAt)}'
                          ' · tabs ${_dt(v.lastTabSyncAt)}'
                          // A gateway call that was STARTED but never
                          // came back leaves an attempt stamp newer
                          // than every result. The difference between
                          // "the button did nothing" and "the button
                          // did something that has not finished".
                          '${_unfinishedGateway(v)}'
                          '${v.tokenOk ? '' : ' · token not updated in sheet'}',
                      // A transport abort is OUR wire flaking, not the
                      // supplier's sheet: neutral wording, never
                      // rendered as the vendor's error.
                      error: v.lastError.isEmpty
                          ? ''
                          : isTransientVendorError(v.lastError)
                              ? 'unknown — retrying on the next pull'
                              : v.lastError,
                    ),
                    trailing: Row(mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Test connection',
                            onPressed: () =>
                                _testVendorConnection(context, ref, v),
                            icon: Icon(Icons.network_check,
                                size: 19,
                                color: v.tokenOk
                                    ? null
                                    : cc.error),
                          ),
                          IconButton(
                            tooltip: 'Sync this sheet now',
                            onPressed: () async {
                              final sheets =
                                  ref.read(sheetsSyncProvider);
                              final (n, err) = await syncVendorSheet(
                                  v, requests, sheets);
                              if (context.mounted) {
                                ScaffoldMessenger.of(context)
                                    .showSnackBar(SnackBar(
                                        content: Text(err == null
                                            ? 'Synced $n quotation'
                                                '${n == 1 ? '' : 's'} from '
                                                '${v.name}.'
                                            : n > 0
                                                ? 'Synced $n. $err'
                                                : err)));
                              }
                            },
                            icon: const Icon(Icons.sync, size: 19),
                          ),
                          IconButton(
                            tooltip: 'View details',
                            onPressed: () => showDialog<void>(
                                context: context,
                                builder: (_) => _VendorDetailDialog(
                                    vendor: v, requests: requests)),
                            icon: const Icon(
                                Icons.visibility_outlined, size: 19),
                          ),
                          if (canManageVendors)
                            IconButton(
                              tooltip: 'Edit',
                              onPressed: () => showDialog<void>(
                                  context: context,
                                  barrierDismissible: false,
                                  builder: (_) =>
                                      _VendorDialog(existing: v)),
                              icon: const Icon(Icons.edit_outlined,
                                  size: 19),
                            ),
                          if (canManageVendors)
                            IconButton(
                              tooltip: 'Delete vendor',
                              onPressed: () => _confirmDeleteVendor(
                                  context, ref, v),
                              icon: Icon(Icons.delete_outline,
                                  size: 19, color: cc.error),
                            ),
                        ]),
                  );
                },
              ),
      ),
    ]);
  }
}

/// Columns for the vendor exports. One definition so the CSV and the PDF
/// can never drift apart — which is the usual way an export becomes
/// untrustworthy.
const _vendorHeaders = <String>[
  'Vendor', 'Services', 'Contact', 'Phone', 'Active',
  'Quotes', 'Accepted %', 'Sheet endpoint', 'Last pull', 'Last tab sync',
  'Sync health', 'Last error',
];

List<String> _vendorRow(Vendor v) => [
      v.name,
      v.serviceKeys.join(', '),
      v.contact,
      v.phone,
      v.enabled ? 'yes' : 'no',
      '${v.quotesCount}',
      (v.acceptanceRate * 100).toStringAsFixed(0),
      // The URL itself is a bearer credential — anyone holding it can
      // append to that supplier's sheet — so an export that leaves the
      // building carries only whether it is set.
      v.sheetWebhookUrl.isEmpty ? 'not configured' : 'configured',
      _dt(v.lastSyncAt),
      _dt(v.lastTabSyncAt),
      v.syncHealthy ? 'ok' : 'failing',
      v.lastError,
    ];

/// One authorised read against the vendor's endpoint, from the browser.
///
/// Three verdicts, matching what the operator can actually act on:
/// authorised (token matches), unauthorised (their sheet's SHARED_TOKEN
/// is stale — the rotate checklist), or unreachable (deployment or
/// access problem). A browser sometimes cannot read a cross-origin Apps
/// Script response at all, so "unreachable" names that caveat and points
/// at the server-side sync, which checks the same thing authoritatively
/// every 15 minutes and stamps lastError.
Future<void> _testVendorConnection(
    BuildContext context, WidgetRef ref, Vendor v) async {
  final hook = v.sheetWebhookUrl.trim();
  if (hook.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No endpoint URL saved for this vendor.')));
    return;
  }
  final settings = await FirebaseFirestore.instance
      .doc('settings/integrations')
      .get();
  final token = (settings.data()?['sheetToken'] as String? ?? '').trim();
  String verdict;
  try {
    final r = await http
        .get(Uri.parse(
            '$hook${hook.contains('?') ? '&' : '?'}action=rows'
            '&token=${Uri.encodeComponent(token)}'))
        .timeout(const Duration(seconds: 8));
    final body = r.body.trimLeft();
    if (body.startsWith('<')) {
      verdict = 'Reachable, but it answered a sign-in PAGE — redeploy '
          'the Apps Script with "Who has access: Anyone".';
    } else if (body.contains('unauthorised')) {
      verdict = 'Reachable but UNAUTHORISED — the sheet\'s SHARED_TOKEN '
          'does not match. Open the sheet\'s Apps Script and paste the '
          'current token.';
    } else if (body.contains('"ok"')) {
      verdict = 'Connected and authorised.';
      await FirebaseFirestore.instance
          .collection('vendors')
          .doc(v.id)
          .update({'tokenOk': true});
    } else {
      verdict = 'Unexpected answer: ${body.substring(0, body.length.clamp(0, 120))}';
    }
  } catch (e) {
    verdict = 'Unreachable from this browser ($e). This can be a '
        'cross-origin limit rather than a real fault — the server-side '
        'sync verifies it properly every 15 minutes; check "last sync" '
        'and "last error" on this row after the next run.';
  }
  if (context.mounted) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Connection test — ${v.name}'),
        content: Text(verdict),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      ),
    );
  }
}

/// Deleting a supplier is not the same as switching one off.
///
/// The quotes they have already given stay in hotelQuotes and are still
/// referenced by past requests, so removing the vendor record leaves those
/// quotes pointing at a name that no longer exists. Almost every time, the
/// intent is "stop sending them requests" — which is what Active does.
Future<void> _confirmDeleteVendor(
  BuildContext context,
  WidgetRef ref,
  Vendor v,
) async {
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Delete ${v.name}?'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(
          v.quotesCount > 0
              ? 'This supplier has given ${v.quotesCount} quotation'
                  '${v.quotesCount == 1 ? '' : 's'}. Those stay on the '
                  'requests they belong to, but will show a supplier that '
                  'no longer exists.'
              : 'This supplier has given no quotations yet.',
        ),
        const SizedBox(height: AppSpace.md),
        const Text(
          'If you only want them to stop receiving new requests, close '
          'this and switch Active off instead — the history stays intact '
          'and you can switch them back on later.',
          style: TextStyle(fontSize: 12.5),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: cc.error),
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete permanently'),
        ),
      ],
    ),
  );
  if (go != true) return;
  try {
    await ref
        .read(adminRepoProvider)
        .deleteDoc('vendors', v.id, logAs: 'Deleted vendor ${v.name}');
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${v.name} deleted.')));
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not delete: $e')));
    }
  }
}

/// Checks a vendor's wiring step by step and says which step failed.
///
/// "Vendor sheets not working" was impossible to act on, because the two
/// directions fail for different reasons and neither said so:
///
///   OUTBOUND  requests → their sheet, via the Apps Script endpoint.
///             Needs sheetWebhookUrl, and the Cloud Function deployed.
///   INBOUND   their quotes → the CRM, read from the sheet.
///             Needs sheetUrl, link-sharing, and a "Request No" column.
///
/// A vendor can be perfectly configured one way and dead the other. This
/// reports each leg separately rather than one verdict for both.
Future<List<(bool, String)>> _diagnoseVendor(
  Vendor v,
  List<HotelRequest> requests,
  SheetsSyncService sheets,
) async {
  final out = <(bool, String)>[];

  // ── Outbound ──
  final hook = v.sheetWebhookUrl.trim();
  if (hook.isEmpty) {
    out.add((false,
        'Outbound: no sheet endpoint. New requests will NOT reach this '
        'vendor. Deploy tool/sheets/mavensfly-sheet-endpoint.gs on their '
        'sheet and paste the /exec URL into Edit.'));
  } else if (!hook.startsWith('https://script.google.com/') ||
      !hook.contains('/exec')) {
    out.add((false,
        'Outbound: that endpoint does not look like a published Apps '
        'Script Web App. It should start https://script.google.com/ and '
        'end in /exec.'));
  } else {
    out.add((true, 'Outbound: endpoint configured.'));
  }

  // ── Inbound ──
  if (v.sheetUrl.trim().isEmpty) {
    out.add((false,
        'Inbound: no quote sheet URL, so their quotations cannot be '
        'read back into the CRM.'));
    return out;
  }
  if (SheetConnection.parseSheetId(v.sheetUrl).isEmpty) {
    out.add((false,
        'Inbound: that sheet URL has no document id in it. Copy the URL '
        'from the browser address bar while the sheet is open.'));
    return out;
  }
  try {
    final rows = await sheets.fetchRows(SheetConnection(
      name: v.name,
      sheetUrl: v.sheetUrl,
      sheetId: v.sheetId,
      gid: v.gid,
    ));
    if (rows.isEmpty) {
      out.add((false, 'Inbound: the sheet opened but has no rows at all.'));
      return out;
    }
    final headers = [for (final h in rows.first) h.trim().toLowerCase()];
    final hasReq = headers.any((h) => h.contains('request'));
    out.add((true, 'Inbound: sheet reachable, ${rows.length - 1} data row(s).'));
    if (!hasReq) {
      out.add((false,
          'Inbound: no "Request No" column, so nothing can be matched to '
          'a request. Found: ${headers.where((h) => h.isNotEmpty).take(8).join(', ')}'));
    } else {
      final numbers = {for (final r in requests) r.number};
      final matched = rows.skip(1).where((row) {
        final i = headers.indexWhere((h) => h.contains('request'));
        return i >= 0 && i < row.length &&
            numbers.contains(row[i].trim().toUpperCase());
      }).length;
      out.add((matched > 0 || requests.isEmpty,
          matched > 0
              ? 'Inbound: $matched row(s) match a live request.'
              : 'Inbound: the columns are right, but no row matches any '
                  'current request number. The vendor has not filled it '
                  'in yet, or is quoting against old references.'));
    }
  } catch (e) {
    out.add((false, 'Inbound: $e'));
  }
  return out;
}

/// Everything known about one supplier, on one screen.
///
/// The list row carried a name and a sync timestamp, so answering "is this
/// vendor actually wired up, and are they any good" meant opening the edit
/// form and reading fields intended for typing into. This reads instead of
/// edits, and shows the two things the edit form cannot: whether the sheet
/// endpoint is configured, and what happened on the last deliveries.
class _VendorDetailDialog extends ConsumerWidget {
  const _VendorDetailDialog(
      {required this.vendor, this.requests = const []});
  final Vendor vendor;
  final List<HotelRequest> requests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = (ref.watch(vendorsProvider).value ?? const [])
            .where((x) => x.id == vendor.id)
            .firstOrNull ??
        vendor;
    final quotes = (ref.watch(hotelQuotesProvider).value ?? const [])
        .where((q) => q.vendorId == v.id)
        .toList();
    return AlertDialog(
      title: Row(children: [
        Expanded(child: Text(v.name)),
        if (!v.enabled)
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
                color: cc.mist,
                borderRadius: BorderRadius.circular(AppRadius.pill)),
            child: Text('INACTIVE',
                style: AppType.eyebrow(color: cc.textTertiary)
                    .copyWith(fontSize: 10)),
          ),
      ]),
      content: SizedBox(
        width: dialogWidth(context, 520),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _kv('Services', v.serviceKeys.isEmpty
                  ? 'every service (nothing selected)'
                  : v.serviceKeys.join(', ')),
              _kv('Contact', v.contact.isEmpty ? '—' : v.contact),
              _kv('Phone', v.phone.isEmpty ? '—' : v.phone),
              // Stored from the editor and shown nowhere until now —
              // the paper trail the field describes had to be found by
              // hand.
              if (v.driveFolderUrl.trim().isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    SizedBox(
                        width: 110,
                        child: Text('Drive folder',
                            style: AppType.bodySmall(
                                color: cc.textTertiary))),
                    Expanded(
                      child: InkWell(
                        onTap: () => openExternalWithFeedback(v.driveFolderUrl.trim()),
                        child: Text(v.driveFolderUrl.trim(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.bodySmall(color: cc.info)
                                .copyWith(
                                    decoration: TextDecoration.underline)),
                      ),
                    ),
                  ]),
                ),
              _kv('WhatsApp on new request',
                  v.notifyWhatsApp ? 'yes' : 'no'),
              const Divider(height: AppSpace.xl),
              _kv('Quote sheet',
                  v.sheetUrl.isEmpty ? 'not set' : v.sheetUrl),
              // The single most useful line here: a supplier with no
              // endpoint silently receives nothing, and until now the
              // only way to discover that was to notice they never quote.
              _kv(
                'Sheet endpoint',
                v.sheetWebhookUrl.isEmpty
                    ? 'NOT CONFIGURED — new requests will not reach them'
                    : 'configured',
                warn: v.sheetWebhookUrl.isEmpty,
              ),
              _kv('Last sync', _dt(v.lastSyncAt)),
              if (v.lastError.isNotEmpty)
                _kv('Last error', v.lastError, warn: true),
              const Divider(height: AppSpace.xl),
              _kv('Quotations received', '${v.quotesCount}'),
              _kv('Accepted',
                  '${v.acceptedCount} '
                  '(${(v.acceptanceRate * 100).toStringAsFixed(0)}%)'),
              if (quotes.isNotEmpty) ...[
                const SizedBox(height: AppSpace.sm),
                Text('RECENT QUOTES',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10, letterSpacing: 1.4)),
                const SizedBox(height: 4),
                for (final q in quotes.take(8))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      '${q.requestNumber} · '
                      // The supplier's own figure in their own
                      // currency: _rs() on a SAR bid printed
                      // "Rs 1,500" for a SAR 1,500 quote. A blank
                      // currency is not rupees (decision 8).
                      '${q.available ? switch (quoteCurrency(q)) {
                          'PKR' => _rs(q.rate),
                          '' => '${NumberFormat('#,##0').format(q.rate)} '
                              '(currency not given)',
                          final code =>
                            '$code ${NumberFormat('#,##0').format(q.rate)}',
                        } : 'not available'}'
                      '${q.roomType.isEmpty ? '' : ' · ${q.roomType}'}',
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: _tab(AppType.bodySmall()
                          .copyWith(fontSize: 12)),
                    ),
                  ),
              ],
              const SizedBox(height: AppSpace.md),
              Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
        TextButton.icon(
          onPressed: () async {
            final messenger = ScaffoldMessenger.of(context);
            final results = await _diagnoseVendor(
                v, requests, ref.read(sheetsSyncProvider));
            if (!context.mounted) return;
            messenger.hideCurrentSnackBar();
            showDialog<void>(
              context: context,
              builder: (c) => AlertDialog(
                title: Text('${v.name} — connection test'),
                content: SizedBox(
                  width: dialogWidth(context, 520),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (ok, msg) in results)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                  ok
                                      ? Icons.check_circle_outline
                                      : Icons.error_outline,
                                  size: 18,
                                  color: ok
                                      ? cc.success
                                      : cc.error),
                              const SizedBox(width: 8),
                              Expanded(
                                  child: SelectableText(msg,
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 12.5))),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(c),
                      child: const Text('Close')),
                ],
              ),
            );
          },
          icon: const Icon(Icons.network_check, size: 16),
          label: const Text('Test connection'),
        ),
        if (v.sheetUrl.isNotEmpty)
          TextButton.icon(
            onPressed: () => openExternalWithFeedback(v.sheetUrl),
            icon: const Icon(Icons.open_in_new, size: 16),
            label: const Text('Open sheet'),
          ),
              ]),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        FilledButton.icon(
          onPressed: () {
            Navigator.pop(context);
            showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => _VendorDialog(existing: v));
          },
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Edit'),
        ),
      ],
    );
  }

  Widget _kv(String k, String v, {bool warn = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: LayoutBuilder(builder: (context, box) {
          final label = Text(k,
              style: AppType.bodySmall(color: cc.textTertiary)
                  .copyWith(fontSize: 12));
          final value = SelectableText(
            v,
            style: AppType.bodySmall(
                    color: warn ? cc.error : cc.textPrimary)
                .copyWith(
                    fontSize: 12.5,
                    fontWeight:
                        warn ? FontWeight.w700 : FontWeight.w500),
          );
          if (box.maxWidth < 480) {
            return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [label, value]);
          }
          return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 170, child: label),
                Expanded(child: value),
              ]);
        }),
      );
}

class _VendorDialog extends ConsumerStatefulWidget {
  const _VendorDialog({this.existing});
  final Vendor? existing;

  @override
  ConsumerState<_VendorDialog> createState() => _VendorDialogState();
}

class _VendorDialogState extends ConsumerState<_VendorDialog> {
  /// Every button in the Gateway panel — create, sync, verify, migrate,
  /// re-share, revoke, test — is an /admin/gateway action outside the
  /// server's `crmActions`, so all of them need `procurement.manage`.
  /// So does the WhatsApp OTP pair, which sends through the same door.
  /// Build-time only: it watches.
  bool get _canUseGateway => canReach(ref, 'procurement.manage');

  late final _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final _contact =
      TextEditingController(text: widget.existing?.contact ?? '');
  late final _phone =
      TextEditingController(text: widget.existing?.phone ?? '');
  late final _sheet =
      TextEditingController(text: widget.existing?.sheetUrl ?? '');
  late final _hook =
      TextEditingController(text: widget.existing?.sheetWebhookUrl ?? '');
  late final _email =
      TextEditingController(text: widget.existing?.email ?? '');
  late final _drive =
      TextEditingController(text: widget.existing?.driveFolderUrl ?? '');
  late final _priority = TextEditingController(
      text: (widget.existing?.priority ?? 0) == 0
          ? ''
          : '${widget.existing?.priority}');
  late String _dept = widget.existing?.dept ?? '';
  late bool? _notifyOnQuote = widget.existing?.notifyOnQuote;
  late bool _enabled = widget.existing?.enabled ?? true;

  /// Whether a HUMAN moved the Active switch in this dialog session.
  ///
  /// ── WHY THIS EXISTS ────────────────────────────────────────────────
  ///
  /// `_enabled` is seeded once when the dialog opens and was written back
  /// on every save. So a dialog opened against a stale snapshot — one
  /// taken before somebody else, or an earlier save, turned the vendor
  /// on — re-asserted the OLD value the next time anything was saved.
  /// A supplier that had just been activated silently went inactive
  /// again, and the only evidence was a counter inside a diagnostics
  /// dialog.
  ///
  /// Active is a commercial decision. It is now written ONLY when a
  /// person actually moved this switch, or when the vendor is being
  /// created. Everything else the dialog saves leaves it untouched, so a
  /// stale dialog is incapable of changing it.
  bool _enabledTouched = false;
  late bool _notify = widget.existing?.notifyWhatsApp ?? true;
  late bool _waVerified = widget.existing?.whatsappVerified ?? false;
  bool _otpBusy = false;
  late String _tier = widget.existing?.tier ?? 'standard';
  late bool _includeInFanout = widget.existing?.includeInFanout ?? true;

  /// Decision 8: the currency this supplier quotes in when they leave the
  /// Currency cell empty — `''` (not set), PKR, SAR, USD or AED.
  late String _usualCurrency = widget.existing?.usualCurrency ?? '';

  /// Whether a person changed [_usualCurrency] in this dialog. Like
  /// [_enabledTouched]: an existing supplier's usual currency is written
  /// only when it was changed here, so a dialog opened before the desk
  /// set it ("Also make this the supplier's usual currency") cannot wipe
  /// it on an unrelated save (design 1.5).
  bool _usualCurrencyTouched = false;
  late final _sheetId =
      TextEditingController(text: widget.existing?.sheetId ?? '');
  bool _gwBusy = false;
  bool _saveBusy = false;

  /// T-M4: set once a save has landed (or a discard was confirmed)
  /// so the PopScope in build lets that one pop through.
  bool _allowPop = false;

  /// T-M4 baseline: every controller text + key state as the
  /// dialog opened. A landed save re-baselines it, so saved work
  /// never reads as unsaved.
  late String _baseline = _snapshot();

  /// Everything Save would write, as one comparable string: the
  /// field controllers, the department/tier selections, the
  /// switches and the ticked services. Gateway actions that fill
  /// fields (sheet id, urls) correctly read as edits until Save.
  String _snapshot() {
    final parts = <String>[
      for (final c in [
        _name, _contact, _phone, _sheet, _hook, _email, _drive,
        _priority, _sheetId,
      ])
        c.text,
      '$_dept|$_tier|$_vService|$_usualCurrency',
      '$_notifyOnQuote|$_enabled|$_notify|$_waVerified|'
          '$_includeInFanout',
      (_vServices.toList()..sort()).join(','),
    ];
    return parts.join('\u0001');
  }

  bool get _isDirty => _snapshot() != _baseline;

  /// What the in-progress line says we are doing. "Working…" tells an
  /// operator nothing; "Syncing tabs on 1aS_ktjh…" tells them which
  /// button they pressed and against what.
  String _gwOperation = '';

  /// Inline result of the last Gateway action taken from THIS dialog
  /// (DEFECT 6): a bottom-anchored snackbar clips off short viewports,
  /// so the operator clicked Sync tabs repeatedly, never seeing the 200.
  String _gwResult = '';
  bool _gwResultOk = true;

  /// When the running Gateway call started, and a one-second tick.
  ///
  /// ── WHY THERE IS A CLOCK ───────────────────────────────────────────
  ///
  /// On 16 August the dry run and Sync tabs both showed NOTHING for 84
  /// and 95 seconds, and the operator gave up before either timeout
  /// fired. A spinner alone cannot answer the only question being asked
  /// at that moment — is this slow, or is it dead? A number climbing
  /// once a second answers it. Without one the operator's instinct is
  /// to press again, and pressing Create sheet again is what left five
  /// orphaned spreadsheets in Drive.
  DateTime? _gwStartedAt;
  Timer? _gwTicker;

  int get _gwSeconds => _gwStartedAt == null
      ? 0
      : DateTime.now().difference(_gwStartedAt!).inSeconds;
  late final String _vService = widget.existing?.service ?? 'hotel';

  /// Every service this vendor can quote for.
  ///
  /// The desk shipped with three, and the site now takes requests for
  /// Umrah, Hajj, visas, tours and group tickets too. A supplier is
  /// rarely a supplier of exactly one thing — the transport vendor who
  /// also runs Ziyarat, the ticketing agent who also does group fares —
  /// and expressing that with one dropdown meant duplicate vendor
  /// records, which means the same person gets the same WhatsApp twice.
  late final Set<String> _vServices = {
    ...?widget.existing?.serviceKeys,
  }..removeWhere((s) => s.isEmpty);

  static const _allServices = <String, String>{
    'hotel': 'Hotels',
    'transport': 'Transport & Ziyarat',
    'flight': 'Air tickets',
    'umrah': 'Umrah',
    'hajj': 'Hajj',
    'visa': 'Visas',
    'tour': 'Tours & holidays',
    'groupTicket': 'Group tickets',
  };

  @override
  void dispose() {
    _gwTicker?.cancel();
    _name.dispose();
    _contact.dispose();
    _phone.dispose();
    _sheet.dispose();
    _hook.dispose();
    _sheetId.dispose();
    super.dispose();
  }

  /// Start a Gateway call: name it, start the clock, and leave a trace
  /// that survives this dialog.
  ///
  /// The trace matters. When the two buttons appeared to do nothing, the
  /// vendor record showed nothing either, so there was no way to tell
  /// "the handler never ran" from "the call is still in flight". An
  /// attempt stamp separates those: no stamp means the press did not
  /// reach the code; a stamp with no later result means the call went
  /// out and never came back.
  void _gwBegin(String operation) {
    setState(() {
      _gwBusy = true;
      _gwOperation = operation;
      _gwResult = '';
      _gwStartedAt = DateTime.now();
    });
    _gwTicker?.cancel();
    _gwTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _gwBusy) {
        setState(() {});
      } else {
        _gwTicker?.cancel();
      }
    });
    final id = widget.existing?.id ?? '';
    if (id.isNotEmpty) {
      // Fire and forget: a failure to record the attempt must never be
      // the reason the attempt does not happen. But "fire and forget"
      // used to mean the failure vanished too — and a missing stamp
      // reads as "the press never reached the code", which is the one
      // thing this trace exists to disprove. So the failure is named
      // in the result line instead of swallowed.
      FirebaseFirestore.instance.collection('vendors').doc(id).set({
        'lastGatewayAttemptAt': FieldValue.serverTimestamp(),
        'lastGatewayAction': operation,
      }, SetOptions(merge: true)).then((_) {}, onError: (Object e) {
        if (mounted && _gwBusy && _gwResult.isEmpty) {
          setState(() {
            _gwResult = 'Attempt stamp failed: $e';
            _gwResultOk = false;
          });
        }
      });
    }
  }

  void _gwEnd() {
    _gwTicker?.cancel();
    _gwTicker = null;
    if (!mounted) return;
    setState(() {
      _gwBusy = false;
      _gwOperation = '';
      _gwStartedAt = null;
    });
  }

  Future<void> _save() async {
    // A swapped pair of URLs breaks sync SILENTLY — the fan-out POSTs at
    // a spreadsheet page that answers 200 with HTML. Hard-stop the swap;
    // everything softer is a warning the operator can override.
    final url = normalizeVendorUrl(_sheet.text);
    final hook = normalizeVendorUrl(_hook.text);
    // The Sheet ID is validated with the same hard-stop as the two URLs:
    // a token pasted here silently killed distribution for hours, and a
    // field that accepts the wrong value and fails later is worse than
    // one that refuses it now.
    final hardError = (_name.text.trim().isEmpty
            ? 'The vendor needs a name — nothing was saved.'
            : null) ??
        sheetUrlError(url) ??
        endpointUrlError(hook) ??
        _sheetIdProblem(_sheetId.text) ??
        // A typo'd priority used to save as 0 silently (sort order
        // only, but the desk reads it as "preferred supplier").
        (parseMoneyInput(_priority.text).isValid
            ? null
            : 'Priority must be a whole number — nothing was saved.');
    if (hardError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(hardError)));
      return;
    }
    // No browser-side reachability probe (DEFECT 7). It could not tell a
    // real fault from a CORS limit — its own dialog text admitted as
    // much — and a warning that is wrong most of the time trains
    // operators to click through warnings. Verification is server-side:
    // the status line in this dialog shows the vendor's last VERIFIED
    // state (every sync stamps lastSyncAt/lastError), and "Test now"
    // asks the API to run the Gateway health check with the real token.
    if (!mounted) return;
    final vendor = Vendor(
      service: _vServices.isEmpty ? _vService : _vServices.first,
      services: _vServices.toList()..sort(),
      name: _name.text.trim(),
      contact: _contact.text.trim(),
      phone: _phone.text.trim(),
      email: _email.text.trim(),
      driveFolderUrl: _drive.text.trim(),
      dept: _dept,
      priority: parseMoneyInput(_priority.text).value ?? 0,
      sheetUrl: url,
      sheetWebhookUrl: hook,
      notifyWhatsApp: _notify,
      whatsappVerified: _waVerified,
      notifyOnQuote: _notifyOnQuote,
      tier: _tier,
      includeInFanout: _includeInFanout,
      usualCurrency: _usualCurrency,
      sheetId: _sheetIdNow(),
      gid: SheetConnection.parseGid(url),
      enabled: _enabled,
      quotesCount: widget.existing?.quotesCount ?? 0,
      acceptedCount: widget.existing?.acceptedCount ?? 0,
    );
    final doc = vendor.toMap();
    // `enabled` is a commercial decision, so it is written only when a
    // human moved the switch — or when the vendor is being created and
    // there is no prior value to preserve. Saving it unconditionally is
    // how a stale dialog reverted a supplier that had just been
    // activated. See _enabledTouched.
    if (widget.existing != null && !_enabledTouched) {
      doc.remove('enabled');
    }
    // The same for the usual currency: written when a person changed it
    // here, or for a new supplier (design 1.5).
    if (widget.existing != null && !_usualCurrencyTouched) {
      doc.remove('usualCurrency');
    }
    // Double-press guard + a named failure: two rapid Saves on a NEW
    // vendor called saveDoc twice with a null id — two vendor
    // documents, each with sheet credentials, both fanned out to.
    if (_saveBusy) return;
    setState(() => _saveBusy = true);
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'vendors', widget.existing?.id, doc,
          logAs: 'Hotel vendor ${vendor.name}');
      if (mounted) {
        // The save landed: clear dirty so the guard does not ask
        // about changes already on the server.
        _baseline = _snapshot();
        _allowPop = true;
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Nothing was saved: $e')));
      }
    } finally {
      if (mounted) setState(() => _saveBusy = false);
    }
  }

  /// The sheet id as the dialog currently knows it: the explicit field
  /// wins, then the Google Sheet URL, then what was already stored. The
  /// explicit field exists because a legacy vendor may have ONLY an
  /// /exec endpoint saved — with no sheet URL there was previously
  /// nothing on this dialog that could set a sheetId at all.
  String _sheetIdNow() {
    if (_sheetId.text.trim().isNotEmpty) return _sheetId.text.trim();
    final fromUrl = SheetConnection.parseSheetId(
        normalizeVendorUrl(_sheet.text));
    if (fromUrl.isNotEmpty) return fromUrl;
    return widget.existing?.sheetId ?? '';
  }

  /// Ticked service keys as Gateway tab names.
  List<String> _tabsForServices() => [
        for (final k in (_vServices.isEmpty
            ? kServiceTabNames.keys
            : _vServices))
          if (kServiceTabNames.containsKey(k)) kServiceTabNames[k]!,
      ];

  void _otpSnack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _sendOtp() async {
    setState(() => _otpBusy = true);
    try {
      await adminGateway({
        'action': 'vendorOtpSend',
        'vendorId': widget.existing!.id,
      });
      _otpSnack('Code sent to the vendor\'s WhatsApp. Ask them for the '
          '6 digits, then press "Enter code". It expires in 10 minutes.');
    } catch (e) {
      _otpSnack('Could not send the code: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _otpBusy = false);
    }
  }

  Future<void> _checkOtp() async {
    final ctl = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Vendor\'s code'),
        content: TextField(
          controller: ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: _tab(AppType.h3().copyWith(fontSize: 20)),
          decoration: const InputDecoration(
              labelText: '6-digit code the vendor received',
              helperText: 'Ask the vendor for the code from their '
                  'WhatsApp. It expires in 10 minutes.'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, ctl.text.trim()),
              child: const Text('Verify')),
        ],
      ),
    );
    if (code == null || code.isEmpty) return;
    setState(() => _otpBusy = true);
    try {
      await adminGateway({
        'action': 'vendorOtpCheck',
        'vendorId': widget.existing!.id,
        'code': code,
      });
      // The server already stamped whatsappVerified on the vendor doc;
      // mirroring it locally keeps this dialog's Save from undoing it.
      setState(() => _waVerified = true);
      _otpSnack('Verified — this vendor\'s WhatsApp is confirmed '
          'reachable.');
    } catch (e) {
      _otpSnack('Not verified: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _otpBusy = false);
    }
  }

  /// What a migration WOULD do to each tab, applying nothing.
  ///
  /// Qasim's sheet carries three real requests and real fares. The
  /// previous migration attempt failed halfway and left the tab in a
  /// worse state than it found it, so the plan is reviewed by a human
  /// before it runs — the operations, the header before, the header
  /// after, and whether the grid needs growing.
  Future<void> _planMigration() async {
    _gwBegin('Planning the migration');
    try {
      // `planMigration` IS `syncVendorTabs` with apply:false on the
      // Gateway — one function, so the preview cannot describe a
      // migration different from the one the next button runs.
      //
      // It is deliberately NOT called as syncVendorTabs+apply:false from
      // here: a Gateway older than v15 does not know the flag and would
      // ignore it, turning the safe button into the destructive one. An
      // old deployment answers "unknown action" to this instead, which
      // is the failure we want.
      final r = await adminGateway({
        'action': 'planMigration',
        'sheetId': _sheetIdNow(),
        'services': _tabsForServices(),
      }).timeout(const Duration(minutes: 5));
      final tabs = (r['tabs'] as List?) ?? const [];
      final out = <String>[];
      for (final t in tabs.whereType<Map>()) {
        if (t['error'] != null) {
          out.add('${t['tab']}: ERROR ${t['error']}');
          continue;
        }
        final ops = (t['ops'] as List?) ?? const [];
        out.add('${t['tab']}  '
            '(width ${t['widthNow']} › needs ${t['widthNeeded']})');
        if (ops.isEmpty) {
          out.add('  nothing to do — already in registry order');
        } else {
          for (final o in ops.whereType<Map>()) {
            out.add(switch (o['op']) {
              'rename' => '  rename col ${o['at']}: '
                  '${o['from']} › ${o['to']}',
              'insert' => '  insert "${o['name']}" at col ${o['at']}',
              'move' => '  move "${o['name']}" '
                  '${o['from']} › ${o['to']}',
              _ => '  ${o['op']} ${o['name'] ?? ''}',
            });
          }
        }
        out.add('  after: ${(t['after'] as List?)?.join(' | ') ?? '?'}');
      }
      setState(() {
        _gwResultOk = true;
        _gwResult = out.isEmpty
            ? 'No service tabs found on this sheet.'
            : 'DRY RUN — nothing was changed.\n${out.join('\n')}';
      });
    } catch (e) {
      setState(() {
        _gwResult = 'Dry run failed: '
            '${e.toString().replaceFirst('Exception: ', '')}';
        _gwResultOk = false;
      });
    } finally {
      _gwEnd();
    }
  }

  /// Close link sharing on this vendor's sheet, keeping every editor.
  ///
  /// A vendor sheet holds ONE supplier's confidential rates. It is
  /// private by design and each vendor is added by email. Setting it to
  /// "anyone with the link" publishes those rates to everyone who ever
  /// receives the URL — which includes every other supplier — and the
  /// sheet itself gives no sign that it happened.
  ///
  /// This is the one-press undo. It changes the LINK only: named
  /// editors keep exactly the access they had.
  Future<void> _makePrivate() async {
    _gwBegin('Closing link sharing');
    try {
      final r = await adminGateway({
        'action': 'makeSheetPrivate',
        'sheetId': _sheetIdNow(),
      }).timeout(const Duration(seconds: 45));
      final editors =
          ((r['editors'] as List?) ?? const []).join(', ');
      setState(() {
        _gwResultOk = true;
        _gwResult = r['changed'] == true
            ? 'Link sharing is OFF. The sheet is private again.'
                '${editors.isEmpty ? '' : '\nStill shared with: $editors'}'
            : 'Already private — no link sharing was on.';
      });
    } catch (e) {
      setState(() {
        _gwResult = 'Could not change sharing: '
            '${e.toString().replaceFirst('Exception: ', '')}\n'
            'Do it in Drive: Share › General access › Restricted.';
        _gwResultOk = false;
      });
    } finally {
      _gwEnd();
    }
  }

  /// Sync every ticked tab, and report what happened to each one.
  ///
  /// The old version said "Tabs synced to the ticked services" whatever
  /// the server returned — which was true of the CALL, not of the tabs.
  /// A tab that threw took the whole sync down and every later tab kept
  /// its old layout, and the only signal was a snackbar rendered behind
  /// this dialog's own action bar. That is how a vendor-facing column
  /// stayed stranded behind the hidden system block through repeated
  /// presses of this button.
  Future<void> _syncTabs({bool force = false}) async {
    _gwBegin(force ? 'Repairing formatting' : 'Syncing tabs');
    try {
      final r = await adminGateway({
        'action': 'syncVendorTabs',
        'sheetId': _sheetIdNow(),
        'services': _tabsForServices(),
        // Repaint every tab, including the ones already correct. Only
        // "Repair formatting" asks for this: it is roughly six times
        // the round trips of an ordinary sync.
        if (force) 'force': true,
      }).timeout(const Duration(minutes: 7));
      final tabs = (r['tabs'] as List?) ?? const [];
      final failed = tabs
          .whereType<Map>()
          .where((t) => t['ok'] != true)
          .map((t) => '${t['tab']}: ${t['error'] ?? 'failed'}')
          .toList();
      final okCount = tabs.length - failed.length;
      final layout = _layoutProblems((r['layout'] as List?) ?? const []);
      setState(() {
        _gwResultOk = failed.isEmpty && layout.isEmpty;
        _gwResult = [
          if (failed.isEmpty)
            'Synced $okCount tab${okCount == 1 ? '' : 's'}.'
          else
            'Synced $okCount, FAILED ${failed.length}:\n'
                '${failed.join('\n')}',
          if (layout.isEmpty)
            'Layout matches the registry on every tab.'
          else
            'Layout problems remain:\n${layout.join('\n')}',
        ].join('\n');
      });
      await _rememberVerify(_gwResultOk, _gwResult);
    } on TimeoutException {
      // An abort here is the CLIENT giving up, not the script failing.
      // Reporting it as "Sync failed" was actively misleading: on 16
      // August the script kept running after the fetch aborted. Each
      // tab is now its own transaction and every migrated tab leaves a
      // timestamped backup, so the honest answer is that we do not know
      // yet — and Verify layout is how to find out.
      const msg = 'STILL RUNNING after seven minutes — '
          'this is the browser giving up, NOT the script failing. '
          'Each tab commits on its own '
          'and keeps a timestamped backup tab, so nothing is left '
          'half-written. Wait a minute, then press "Verify layout" to see '
          'where it got to. Do NOT press Sync tabs again yet.';
      setState(() {
        _gwResult = msg;
        _gwResultOk = false;
      });
      await _rememberVerify(false, msg);
    } catch (e) {
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _gwResult = 'Sync failed: $msg';
        _gwResultOk = false;
      });
      // A transport or script failure is a SYSTEM health fact, recorded
      // as one. It must never touch `enabled`, which is a commercial
      // decision only a human makes — a failed sync used to be
      // indistinguishable from a supplier being switched off, and a real
      // supplier vanished from every fan-out because of it.
      await _rememberVerify(false, 'Sync failed: $msg');
    } finally {
      _gwEnd();
    }
  }

  /// One readable line per tab that disagrees with the registry.
  List<String> _layoutProblems(List<dynamic> tabs) {
    final out = <String>[];
    for (final t in tabs.whereType<Map>()) {
      final bits = <String>[];
      void add(String label, String key) {
        final v = (t[key] as List?) ?? const [];
        if (v.isNotEmpty) bits.add('$label ${v.join(', ')}');
      }

      add('missing', 'missing');
      // The one that matters most: present, correct, and invisible to
      // the supplier because it sits behind the hidden block.
      add('UNREACHABLE (behind the hidden columns):', 'stranded');
      add('out of order', 'misordered');
      if (bits.isNotEmpty) out.add('  ${t['tab']} — ${bits.join('; ')}');
    }
    return out;
  }

  /// Keep the last verdict on the vendor record, so the desk can read it
  /// tomorrow without re-running a 20-second call.
  Future<void> _rememberVerify(bool ok, String detail) async {
    final id = widget.existing?.id;
    if (id == null || id.isEmpty) return;
    // The verdict IS the point of the check — the desk reads it
    // tomorrow instead of re-running a 20-second call. A refused
    // write used to vanish into catchError, leaving yesterday's
    // verdict on the record dressed as today's. Surface it instead;
    // the check's own result line above is unaffected either way.
    try {
      await FirebaseFirestore.instance.collection('vendors').doc(id).set({
        'lastLayoutCheck': {
          'at': DateTime.now().toUtc().toIso8601String(),
          'ok': ok,
          'detail': detail,
        },
        // Health, deliberately NOT `enabled`. A vendor with
        // syncHealthy:false still appears in every list and still receives
        // requests; it simply carries a visible red badge saying what
        // broke and when. Suppressing a supplier is a commercial act and
        // belongs to a person.
        'syncHealthy': ok,
        'lastSyncError': ok ? '' : detail,
        'lastTabSyncAt': DateTime.now().toUtc().toIso8601String(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            backgroundColor: cc.error,
            content: Text(
                'Could not save the layout verdict on the vendor '
                'record: $e')));
      }
    }
  }

  /// Compare the live sheet's headers with the registry — by name AND
  /// by position — and say precisely what is wrong with each tab.
  ///
  /// Reported inline rather than as a tick: "layout ok" tells an
  /// operator nothing they can act on, and the interesting answer is
  /// always the list of columns and why each one is a problem.
  Future<void> _verifyLayout() async {
    _gwBegin('Verifying layout');
    try {
      final r = await adminGateway(
          {'action': 'verifyLayout', 'sheetId': _sheetIdNow()});
      final tabs = (r['tabs'] as List?) ?? const [];
      final problems = <String>[];
      for (final t in tabs.whereType<Map>()) {
        final bits = <String>[];
        void add(String label, String key) {
          final v = (t[key] as List?) ?? const [];
          if (v.isNotEmpty) bits.add('$label ${v.join(', ')}');
        }

        add('missing', 'missing');
        // The one that matters most: present, correct, and invisible to
        // the supplier because it sits behind the hidden block.
        add('unreachable (behind the hidden columns):', 'stranded');
        add('out of order', 'misordered');
        if (bits.isNotEmpty) problems.add('${t['tab']} — ${bits.join('; ')}');
      }
      if (mounted) {
        setState(() {
          _gwResult = problems.isEmpty
              ? 'Layout matches the registry on all ${tabs.length} tabs — '
                  'every column present, in order, and reachable.'
              : 'Layout problems:\n${problems.join('\n')}\n'
                  'Press "Sync tabs" to repair.';
          _gwResultOk = problems.isEmpty;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _gwResult = 'verifyLayout failed: '
              '${e.toString().replaceFirst('Exception: ', '')}';
          _gwResultOk = false;
        });
      }
    } finally {
      _gwEnd();
    }
  }

  Future<void> _gwCall(String action, Map<String, dynamic> params,
      String successMessage) async {
    _gwBegin('Working');
    try {
      await adminGateway({'action': action, ...params});
      // Inline, next to the button — never a snackbar: a 1536x639
      // viewport clipped the snackbar entirely, so a succeeding Sync
      // tabs looked like a dead button (DEFECT 6).
      if (mounted) {
        setState(() {
          _gwResult = successMessage;
          _gwResultOk = true;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _gwResult =
              '$action failed: ${e.toString().replaceFirst('Exception: ', '')}';
          _gwResultOk = false;
        });
      }
    } finally {
      _gwEnd();
    }
  }

  /// Server-side endpoint verification (DEFECT 7): the SERVER can always
  /// reach Apps Script — the browser often cannot (CORS), which is why
  /// the old save-time probe cried wolf on every save. This asks the API
  /// to run the Gateway health check with the server-held token.
  Future<void> _testNow() async {
    _gwBegin('Working');
    try {
      final r = await adminGateway({'action': 'testGateway'});
      final reachable = r['reachable'] == true;
      final auth = '${r['auth'] ?? 'unknown'}';
      if (mounted) {
        setState(() {
          _gwResultOk = reachable && auth == 'valid';
          _gwResult = reachable
              ? (auth == 'valid'
                  ? 'Verified just now: Gateway reachable, token valid '
                      '(version ${r['version'] ?? '?'}).'
                  : 'Gateway reachable but the token is $auth — rotate '
                      'or re-save the token in Vendor pipeline.')
              : 'The server could not reach the Gateway: '
                  '${r['error'] ?? 'no response'}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _gwResultOk = false;
          _gwResult =
              'Test failed: ${e.toString().replaceFirst('Exception: ', '')}';
        });
      }
    } finally {
      _gwEnd();
    }
  }

  /// Legacy /exec vendor -> Gateway: allow-list their existing sheet
  /// (it lives outside MavensFLY Procurement/Vendors, so the folder
  /// guard refuses it otherwise), then verify the Gateway can be
  /// reached with the server token. The sheetId itself is stored when
  /// the vendor is SAVED - the button never half-migrates a record.
  Future<void> _migrateToGateway() async {
    final id = _sheetIdNow();
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Paste the vendor\'s Google Sheet URL (or its '
              'Sheet ID) first - the id migrates, the /exec does not.')));
      return;
    }
    _gwBegin('Migrating to the Gateway');
    try {
      await adminGateway({'action': 'allowSheet', 'sheetId': id});
      final t = await adminGateway({'action': 'testGateway'});
      _sheetId.text = id;
      if (mounted) {
        setState(() {});
        final auth = t['auth'] ?? 'unknown';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(auth == 'valid'
                ? 'Migrated: sheet allow-listed and the Gateway '
                    'verified (token valid). Save the vendor to finish - '
                    'deliveries then use the Gateway with dedupe and '
                    'per-service tabs; the old per-sheet script is no '
                    'longer used.'
                : 'Sheet allow-listed, but the Gateway test says the '
                    'token is $auth - fix that before relying on it.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Migrate failed: '
                '${e.toString().replaceFirst('Exception: ', '')}\n'
                'If it says the sheet cannot be opened, share the sheet '
                'with mavensflytravelandtours@gmail.com first.')));
      }
    } finally {
      _gwEnd();
    }
  }

  /// Why this Sheet ID is not a Drive file id — or null when it looks
  /// right. Empty is allowed: the factory fills it in.
  static String? _sheetIdProblem(String raw) {
    final v = raw.trim();
    if (v.isEmpty) return null;
    if (v.toUpperCase().startsWith('MF-')) {
      return 'That is the Gateway TOKEN, not a Sheet ID. The Sheet ID '
          'is the long id in the sheet URL between /d/ and /edit.';
    }
    if (v.startsWith('http')) {
      return 'Paste the id only — the part of the URL between /d/ and '
          '/edit, not the whole link.';
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{25,}$').hasMatch(v)) {
      return 'A Drive file id is ~44 characters of letters, digits, '
          'dashes and underscores.';
    }
    return null;
  }

  Future<void> _createSheet() async {
    final email = _email.text.trim().isNotEmpty
        ? _email.text.trim()
        : _contact.text.trim();
    if (_name.text.trim().isEmpty ||
        !email.contains('@') ||
        _vServices.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Name, a vendor email, and at least one ticked '
              'service are needed first — the invite goes to that '
              'email.')));
      return;
    }
    _gwBegin('Creating the sheet');
    try {
      final r = await adminGateway({
        'action': 'createVendorSheet',
        'vendorName': _name.text.trim(),
        'services': _tabsForServices(),
        'email': email,
      });
      final id = (r['sheetId'] as String?) ?? '';
      final url = (r['sheetUrl'] as String?) ?? '';
      if (id.isEmpty) {
        setState(() {
          _gwResult = 'The server returned no sheet id. Nothing has been '
              'shared with the vendor. Do NOT press again — check the '
              'Vendors folder in Drive before retrying.';
          _gwResultOk = false;
        });
        return;
      }
      // Write the ID field, not just the URL.
      //
      // This used to set only `_sheet` (the URL), while the button's
      // own visibility is driven by the ID field — so the dialog still
      // read "No sheet yet" after a successful create, the operator
      // pressed again, and each press minted another spreadsheet AND
      // emailed the vendor another Editor invite. Five presses, five
      // orphaned sheets, five invites.
      _sheetId.text = id;
      _sheet.text = url;

      // Persist BEFORE sharing. The id is the cheap, reversible thing;
      // granting a third party Editor access to a file of supplier
      // rates is not. If this write fails the sheet is an orphan
      // nobody was told about, which is recoverable — the other order
      // is not.
      final vid = widget.existing?.id;
      if (vid != null && vid.isNotEmpty) {
        await FirebaseFirestore.instance
            .collection('vendors')
            .doc(vid)
            .set({
              'sheetId': id,
              'sheetUrl': url,
              // Creating the sheet IS a tab build — the Gateway lays
              // every ticked service's tab out to the registry in this
              // one call. Stamping nothing left a brand new, perfectly
              // correct sheet reading "tabs —" in the vendor list for
              // ever, indistinguishable from one that had never been
              // synced. All four live vendors read that way.
              'lastTabSyncAt': DateTime.now().toUtc().toIso8601String(),
              'syncHealthy': true,
              'lastSyncError': '',
            }, SetOptions(merge: true))
            .timeout(const Duration(seconds: 10));
      }

      // Only now does the vendor hear about it.
      var shared = false;
      String shareError = '';
      try {
        await adminGateway({
          'action': 'reshareVendorSheet',
          'sheetId': id,
          'email': email,
        });
        shared = true;
      } catch (e) {
        shareError = e.toString().replaceFirst('Exception: ', '');
      }

      if (mounted) {
        final adopted = r['adopted'] == true;
        final dupes = (r['duplicatesInFolder'] as num?)?.toInt() ?? 0;
        setState(() {
          _gwResultOk = shared;
          _gwResult = [
            adopted
                ? 'Adopted the existing sheet for this vendor — nothing '
                    'new was created.'
                : 'Sheet created.',
            'ID $id — saved on the vendor record.',
            if (shared)
              'Shared with $email as Editor.'
            else
              'NOT shared: $shareError — the sheet exists and is saved; '
                  'press "Re-share" to grant access.',
            if (dupes > 0)
              'WARNING: $dupes other sheet(s) with this exact title are '
                  'in the Vendors folder. They are orphans — check '
                  'Diagnostics and delete them by hand.',
          ].join('\n');
        });
      }
    } catch (e) {
      if (mounted) {
        // Inline, not a snackbar. A snackbar renders behind this
        // dialog's own action bar on a short viewport, which is exactly
        // how a failing button came to look like a button that did
        // nothing — and got pressed five more times.
        setState(() {
          _gwResult = 'Create sheet FAILED: '
              '${e.toString().replaceFirst('Exception: ', '')}\n'
              'Check the Vendors folder in Drive before pressing again — '
              'the sheet may exist even though this failed.';
          _gwResultOk = false;
        });
      }
    } finally {
      _gwEnd();
    }
  }

  Future<void> _reshare() async {
    final email = _email.text.trim().isNotEmpty
        ? _email.text.trim()
        : _contact.text.trim();
    if (!email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Add the vendor\'s email first.')));
      return;
    }
    await _gwCall('reshareVendorSheet',
        {'sheetId': _sheetIdNow(), 'email': email},
        'Invite re-sent to $email.');
  }

  Future<void> _revoke() async {
    final email = _email.text.trim().isNotEmpty
        ? _email.text.trim()
        : _contact.text.trim();
    final go = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Revoke this vendor\'s access?'),
        content: Text('$email loses the sheet immediately. The sheet and '
            'its full history stay with MavensFly.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: cc.error),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Revoke')),
        ],
      ),
    );
    if (go != true) return;
    await _gwCall('revokeVendorAccess',
        {'sheetId': _sheetIdNow(), 'email': email}, 'Access revoked.');
  }

  /// Ask before switching a live supplier off. Never before switching on.
  Future<bool> _confirmStop(String what, String consequence) async {
    final name = _name.text.trim().isEmpty
        ? 'this vendor'
        : _name.text.trim();
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('Turn off "$what" for $name?'),
            content: Text(consequence),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Keep it on')),
              FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  style: FilledButton.styleFrom(
                      backgroundColor: cc.error),
                  child: const Text('Turn it off')),
            ],
          ),
        ) ??
        false;
  }

  /// What the Gateway is doing right now, and what it last said.
  ///
  /// Pinned above the form so it cannot be scrolled out of view, and
  /// carrying a second-by-second clock. Both of those are the answer to
  /// the same failure: on 16 August the dry run and Sync tabs showed
  /// nothing at all for 84 and 95 seconds, the operator concluded the
  /// buttons were dead, and gave up before either call's own timeout
  /// had even fired. A spinner says "something is happening"; only a
  /// number climbing says "and it is still happening".
  Widget _gwStatusStrip() {
    // ── THE SPACE IS RESERVED, EVEN WHEN THERE IS NOTHING TO SAY ──────
    //
    // Two wrong-button incidents came from this dialog re-flowing under
    // a cursor. Aiming at "Plan migration (dry run)" the click landed on
    // "Sync tabs" and migrated a live supplier sheet; aiming at
    // "Include in auto fan-out" it landed on "Active vendor" and
    // switched a real supplier off. Both were a row of vertical drift
    // between deciding to click and clicking.
    //
    // A strip that appears when a result arrives pushes everything below
    // it down by exactly that much. So it always occupies its space and
    // only its CONTENT changes — the buttons never move.
    if (!_gwBusy && _gwResult.isEmpty) {
      return const SizedBox(height: 48, width: double.infinity);
    }
    final sheet = _sheetIdNow();
    final where = sheet.isEmpty
        ? 'this vendor'
        : (sheet.length > 14 ? '${sheet.substring(0, 12)}…' : sheet);
    final bg = _gwBusy
        ? cc.ink800.withValues(alpha: 0.06)
        : (_gwResultOk
            ? cc.success.withValues(alpha: 0.10)
            : cc.error.withValues(alpha: 0.10));
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 48),
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: _gwBusy
          ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    '$_gwOperation on $where — running, '
                    '${_gwSeconds}s elapsed.\n'
                    'Apps Script can take up to two minutes. Do not '
                    'press again; the seconds above are still counting, '
                    'so it has not stopped.',
                    style: AppType.bodySmall()
                        .copyWith(fontSize: 11.5, height: 1.35)),
              ),
            ])
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(_gwResultOk ? Icons.check_circle : Icons.error_outline,
                  size: 15,
                  color:
                      _gwResultOk ? cc.success : cc.error),
              const SizedBox(width: 8),
              Expanded(
                // Bounded, and scrollable inside its own box: a
                // per-tab migration report is long, and a long report
                // must not push the form off the screen.
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 170),
                  child: SingleChildScrollView(
                    // Selectable: an operator asked to send us a
                    // gateway error cannot retype a stack trace.
                    child: SelectableText(_gwResult,
                        style: AppType.bodySmall(
                                color: _gwResultOk
                                    ? cc.success
                                    : cc.error)
                            .copyWith(
                                fontSize: 11.5,
                                height: 1.35,
                                fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
            ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    // T-M4: leaving with unsaved edits asks first. Dirty is judged
    // at pop time against the open-time snapshot, because typing
    // does not rebuild this dialog. A landed save sets _allowPop,
    // so it never asks about saved work; closing mid-save keeps
    // the old behaviour (the save finishes behind the scenes).
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_saveBusy || !_isDirty) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
          return;
        }
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This vendor has changes that have not been '
                'saved. Close without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: AlertDialog(
      // Never service-specific: one vendor can supply several services,
      // and "Add hotel vendor" on the air-ticket desk reads as a bug.
      title: Text(widget.existing == null
          ? 'Add vendor'
          : 'Edit vendor — ${widget.existing!.name}'),
      content: SizedBox(
        width: dialogWidth(context, 460),
        // ── THE STATUS STRIP IS PINNED, NOT SCROLLED ──────────────────
        //
        // It used to sit inside the scroll view, directly under the
        // gateway buttons — which are near the BOTTOM of a long form. An
        // operator who has scrolled down far enough to press Sync tabs
        // has the feedback line one row below the fold, so a call that
        // was running perfectly well looked exactly like a dead button
        // for 95 seconds. Feedback that can be scrolled out of sight is
        // not feedback. It lives outside the scroll view now, above the
        // form, where nothing can push it off.
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _gwStatusStrip(),
          Flexible(
            child: SingleChildScrollView(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          _premiumSection(
            icon: Icons.category_outlined,
            title: 'Supplies which services?',
            children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final e in _allServices.entries)
                FilterChip(
                  label: Text(e.value,
                      style: TextStyle(
                          color: _vServices.contains(e.key)
                              ? Colors.white
                              : null)),
                  selected: _vServices.contains(e.key),
                  // Ice fill when selected: the console chip theme
                  // sets no selectedColor, so ticked services read
                  // as muted grey (the R2-4 defect, dialog edition).
                  selectedColor: cc.gold600,
                  checkmarkColor: Colors.white,
                  onSelected: (on) => setState(() {
                    if (on) {
                      _vServices.add(e.key);
                    } else {
                      _vServices.remove(e.key);
                    }
                  }),
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 8),
              child: Text(
                'Leave all unticked and this vendor hears about every '
                'request. A vendor who receives too much is a nuisance; '
                'one who receives nothing is a hole in the pipeline.\n'
                '${columnsHintFor(_vServices)}',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
          ),
            ],
          ),
          _premiumSection(
            icon: Icons.storefront_outlined,
            title: 'Vendor details',
            children: [
          TextField(
              controller: _name,
              decoration:
                  const InputDecoration(labelText: 'Vendor name')),
          TextField(
              controller: _contact,
              decoration: const InputDecoration(
                  labelText: 'Contact person / email')),
          TextField(
              controller: _phone,
              decoration:
                  const InputDecoration(labelText: 'WhatsApp / phone')),
          TextField(
              controller: _email,
              decoration: const InputDecoration(
                  labelText: 'Email (contracts, rate cards)',
                  helperText: 'Requests and reminders go by WhatsApp; this '
                      'is for the paper trail')),
          AdaptiveRow(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _dept,
                decoration:
                    const InputDecoration(labelText: 'Owned by'),
                items: [
                  const DropdownMenuItem(value: '', child: Text('No owner')),
                  for (final d in Department.values)
                    DropdownMenuItem(value: d.id, child: Text(d.label)),
                ],
                onChanged: (v) => setState(() => _dept = v ?? ''),
              ),
            ),
            SizedBox(
              width: 150,
              child: TextField(
                controller: _priority,
                keyboardType: TextInputType.number,
                style: _tab(AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 14)),
                decoration: const InputDecoration(
                    labelText: 'Priority',
                    helperText: 'Higher first. Blank = unranked'),
              ),
            ),
          ]),
          TextField(
              controller: _drive,
              decoration: const InputDecoration(
                  labelText: 'Their Drive folder (optional)',
                  helperText: 'Per-request attachments are filed '
                      'automatically; this is for their own documents')),
            ],
          ),
          _premiumSection(
            icon: Icons.table_view_outlined,
            title: 'Quote sheet & endpoint',
            children: [
          TextField(
              controller: _sheet,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: 'Google Sheet URL (their quote sheet)',
                  errorText: sheetUrlError(_sheet.text),
                  errorMaxLines: 4,
                  // This field's helper text used to read "Share the
                  // sheet as ...can view", and a sheet of supplier
                  // rates was published to the open internet on that
                  // advice. The security model is per-email Editor
                  // access plus the server-side Gateway pull; these
                  // sheets stay Restricted. tool/build/check_sharing.mjs
                  // fails the build if the old wording comes back.
                  helperText: 'Private sheet. Share it with the '
                      "vendor's email as Editor — use the Re-share "
                      'button. Never set it to '
                      '"Anyone with the link".')),
          TextField(
              controller: _hook,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                  labelText: 'Sheet endpoint URL (…/exec)',
                  errorText: endpointUrlError(_hook.text),
                  errorMaxLines: 4,
                  helperText:
                      'Apps Script Web App — new requests append '
                      'themselves. Setup: tool/sheets/'
                      'mavensfly-sheet-endpoint.gs')),
            ],
          ),
          _premiumSection(
            icon: Icons.notifications_outlined,
            title: 'Notifications & tier',
            children: [
          SwitchListTile(
            value: _notify,
            onChanged: (v) => setState(() => _notify = v),
            title: const Text('WhatsApp on every new request'),
            subtitle: const Text(
                'Off = their sheet fills silently, no message'),
            contentPadding: EdgeInsets.zero,
          ),
          // WhatsApp verification: OTP through the real channel, or an
          // admin's manual attestation for a supplier they already talk
          // to daily. Saved vendors only — the OTP actions look the
          // vendor up server-side by id.
          Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
            Icon(
                _waVerified
                    ? Icons.verified_outlined
                    : Icons.shield_outlined,
                size: 16,
                color: _waVerified
                    ? cc.success
                    : cc.textTertiary),
            // The state was shown; its CONSEQUENCE was not, so nobody
            // could tell whether an unverified number meant "messages
            // are dropped" or "nothing at all". It means neither: the
            // send path never consults this flag, so messages go
            // either way. Verification is our own proof that the
            // number is a real WhatsApp account and reaches the right
            // person — worth having, and not a gate. Say exactly that.
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Text(
                  _waVerified
                      ? 'WhatsApp number verified'
                      : 'Not verified — messages will still be SENT to '
                          'this number. Verifying only proves it is a '
                          'live WhatsApp account and reaches this '
                          'supplier.',
                  style: AppType.bodySmall(
                      color: _waVerified
                          ? cc.success
                          : cc.textTertiary)),
            ),
            if (widget.existing != null && !_waVerified) ...[
              TextButton(
                onPressed: _otpBusy || !_canUseGateway ? null : _sendOtp,
                child: Text(_otpBusy ? 'Working…' : 'Send code'),
              ),
              TextButton(
                onPressed: _otpBusy || !_canUseGateway ? null : _checkOtp,
                child: const Text('Enter code'),
              ),
              TextButton(
                onPressed: () => setState(() => _waVerified = true),
                child: const Text('Mark verified'),
              ),
            ],
            if (_waVerified)
              TextButton(
                onPressed: () => setState(() => _waVerified = false),
                child: const Text('Clear'),
              ),
          ]),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Tell us when this vendor quotes',
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          SegmentedFilter(
            options: const [
              SegmentedOption('Default'),
              SegmentedOption('Always notify'),
              SegmentedOption('Never notify'),
            ],
            selectedIndex: _notifyOnQuote == null
                ? 0
                : (_notifyOnQuote! ? 1 : 2),
            onChanged: (i) => setState(
                () => _notifyOnQuote = i == 0 ? null : i == 1),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'WhatsApp to the internal number set in Procurement '
                'Desk › Vendor pipeline. "Default" follows the global '
                'switch there.',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Tier',
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          SegmentedFilter(
            options: const [
              SegmentedOption('Preferred'),
              SegmentedOption('Standard'),
              SegmentedOption('Backup'),
            ],
            selectedIndex: switch (_tier) {
              'preferred' => 0,
              'backup' => 2,
              _ => 1,
            },
            onChanged: (i) => setState(() => _tier =
                const ['preferred', 'standard', 'backup'][i]),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Preferred fills first; Backup is only reached when '
                'the reply-by time passes with no quote.',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Usual currency',
                style: AppType.bodySmall(color: cc.textPrimary)
                    .copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
          ),
          const SizedBox(height: 6),
          SegmentedFilter(
            options: const [
              SegmentedOption('Not set'),
              SegmentedOption('PKR'),
              SegmentedOption('SAR'),
              SegmentedOption('USD'),
              SegmentedOption('AED'),
            ],
            selectedIndex: switch (_usualCurrency) {
              'PKR' => 1,
              'SAR' => 2,
              'USD' => 3,
              'AED' => 4,
              _ => 0,
            },
            onChanged: (i) => setState(() {
              _usualCurrency = const ['', 'PKR', 'SAR', 'USD', 'AED'][i];
              _usualCurrencyTouched = true;
            }),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
                'Used when the supplier leaves the Currency cell empty. '
                'Not set: the desk asks before pricing.',
                style: AppType.bodySmall(color: cc.textTertiary)
                    .copyWith(fontSize: 11.5)),
          ),
            ],
          ),
          // ── THE TWO THAT STOP A SUPPLIER RECEIVING WORK ────────────
          //
          // Kept together, boxed, and confirmed on the way OFF. A
          // mis-aimed click on this pair switched a live supplier off
          // mid-season; it was caught before Save, and one row of drift
          // is all it takes for it not to be. Turning either ON is
          // harmless and asks nothing.
          Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border.all(color: cc.line),
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Column(children: [
              SwitchListTile(
                value: _includeInFanout,
                onChanged: (v) async {
                  if (!v && !await _confirmStop('Include in auto fan-out',
                      'They stay on the books but stop receiving new '
                      'requests automatically.')) {
                    return;
                  }
                  setState(() => _includeInFanout = v);
                },
                title: const Text('Include in auto fan-out'),
                subtitle: const Text(
                    'Off keeps them on the books without sending them '
                    'anything'),
                contentPadding: EdgeInsets.zero,
              ),
              SwitchListTile(
                value: _enabled,
                onChanged: (v) async {
                  if (!v && !await _confirmStop('Active vendor',
                      'They will stop receiving requests entirely.')) {
                    return;
                  }
                  setState(() {
                    _enabled = v;
                    _enabledTouched = true;
                  });
                },
                title: const Text('Active vendor'),
                contentPadding: EdgeInsets.zero,
              ),
            ]),
          ),
          _premiumSection(
            icon: Icons.cloud_outlined,
            title: 'Sheet Gateway',
            children: [
          TextField(
            controller: _sheetId,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Vendor Sheet ID',
              helperText: 'The ~44-character Drive file id from the '
                  'sheet URL, between /d/ and /edit. NOT the Gateway '
                  'token.',
              helperMaxLines: 3,
              // One wrong paste killed the pipeline for hours: the
              // Gateway token went into this field, the Gateway then
              // answered errors, and nothing said why. The two values
              // sit in look-alike dialogs, so the field itself has to
              // refuse the wrong one.
              errorText: _sheetIdProblem(_sheetId.text),
              isDense: true,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 6),
              child: Text(
                _sheetIdNow().isEmpty
                    ? 'No sheet yet. "Create sheet" builds one with a '
                        'tab per ticked service, files it in the company '
                        'Drive and emails this vendor an Editor invite - '
                        'no Apps Script, no copying. For a LEGACY vendor, '
                        'paste their Google Sheet URL above (or the id '
                        'here) and press "Migrate to Gateway".'
                    : 'Gateway will deliver to sheet ${_sheetIdNow()}.',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
          ),
          // Why they are all greyed out, said once, instead of ten
          // buttons that look broken.
          if (!_canUseGateway)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                  'Read-only: creating, syncing and re-sharing a vendor '
                  'sheet needs the Procurement · Manage permission. Ask '
                  'an admin, or ask a colleague who has it to run it.',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ),
          Wrap(spacing: 6, runSpacing: 4, children: [
            if (_sheetIdNow().isEmpty)
              FilledButton.tonalIcon(
                icon: const Icon(Icons.add_chart, size: 16),
                label: const Text('Create sheet'),
                onPressed: _gwBusy || !_canUseGateway ? null : _createSheet,
              ),
            if (_sheetIdNow().isNotEmpty) ...[
              OutlinedButton.icon(
                icon: const Icon(Icons.sync, size: 16),
                label: const Text('Sync tabs'),
                onPressed: _gwBusy || !_canUseGateway ? null : _syncTabs,
              ),
              // "Every header is present" was true of the Group Tickets
              // tab the whole time "Fare type" sat behind the hidden
              // system block, where the supplier could neither see nor
              // fill it. Presence was never the question — position was.
              OutlinedButton.icon(
                icon: const Icon(Icons.rule, size: 16),
                label: const Text('Verify layout'),
                onPressed: _gwBusy || !_canUseGateway ? null : _verifyLayout,
              ),
              // Sync tabs skips the paint on a tab whose layout is
              // already right — that is what took it from ~240 round
              // trips to ~42. This is the way back: repaint the
              // colours, dropdowns and protections whether or not
              // anything changed, for a sheet somebody has edited by
              // hand. Slow on purpose.
              OutlinedButton.icon(
                icon: const Icon(Icons.format_paint_outlined, size: 16),
                label: const Text('Repair formatting'),
                onPressed: _gwBusy || !_canUseGateway ? null : () => _syncTabs(force: true),
              ),
              // A live supplier sheet holding real quoted fares is not
              // a place to discover that a migration plan was wrong.
              // This applies nothing.
              OutlinedButton.icon(
                icon: const Icon(Icons.preview_outlined, size: 16),
                label: const Text('Plan migration (dry run)'),
                onPressed: _gwBusy || !_canUseGateway ? null : _planMigration,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.person_add_alt, size: 16),
                label: const Text('Re-share'),
                onPressed: _gwBusy || !_canUseGateway ? null : _reshare,
              ),
              // The undo for "anyone with the link". It closes the link
              // and nothing else: every vendor added by email keeps the
              // access they had, so it cannot lock a supplier out of
              // work in progress.
              OutlinedButton.icon(
                icon: const Icon(Icons.lock_outline, size: 16),
                label: const Text('Make private'),
                onPressed: _gwBusy || !_canUseGateway ? null : _makePrivate,
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.person_off_outlined, size: 16),
                label: const Text('Revoke access'),
                onPressed: _gwBusy || !_canUseGateway ? null : _revoke,
              ),
              if (_hook.text.trim().isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.merge_type, size: 16),
                  label: const Text('Migrate to Gateway'),
                  onPressed: _gwBusy || !_canUseGateway ? null : _migrateToGateway,
                ),
              OutlinedButton.icon(
                icon: const Icon(Icons.network_check, size: 16),
                label: const Text('Test now'),
                onPressed: _gwBusy || !_canUseGateway ? null : _testNow,
              ),
            ],
          ]),
          // The last SERVER-side verification of this vendor. A
          // different fact from "what did the button I just pressed
          // do" — that one lives in the pinned strip above, where it
          // cannot be scrolled away.
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.sm),
            child: Builder(builder: (context) {
              final v = widget.existing;
              if (v == null || v.lastSyncAt == null) {
                return const SizedBox.shrink();
              }
              // A transport abort is not a confirmed failure — the
              // status line stays green rather than blaming the
              // supplier for our connection blip.
              final ok = v.lastError.isEmpty ||
                  isTransientVendorError(v.lastError);
              return Row(children: [
                Icon(ok ? Icons.check_circle : Icons.error_outline,
                    size: 14,
                    color: ok ? cc.success : cc.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    ok
                        ? 'Last verified by the server: '
                            '${DateFormat('d MMM, HH:mm').format(v.lastSyncAt!)}'
                        : 'Last server sync failed '
                            '(${DateFormat('d MMM, HH:mm').format(v.lastSyncAt!)}): '
                            '${v.lastError}',
                    style: AppType.bodySmall(
                            color: ok ? cc.success : cc.error)
                        .copyWith(fontSize: 11.5),
                  ),
                ),
              ]);
            }),
          ),
            ],
          ),
        ]),
        ),
          ),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saveBusy ? null : _save,
          child: _saveBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
      ),
    );
  }
}

/// A vendor's status line, with an error you can actually read.
///
/// ── WHY THIS IS A WIDGET NOW ───────────────────────────────────────────
///
/// The row rendered one ellipsised line, and a real error arrived
/// truncated mid-sentence with no tooltip, no expand and no copy:
///
///   "· error: Gateway-managed sheet — quotes arrive through the server
///    pull automatically; this manual sync does not …"
///
/// An operator cannot act on an error they cannot finish reading, and
/// cannot send us one they cannot select. So the facts stay on one
/// clipped line — they are short and uniform — and the error becomes a
/// tappable line that expands in place and can be copied.
class _VendorSubtitle extends StatefulWidget {
  const _VendorSubtitle({required this.facts, required this.error});

  final String facts;
  final String error;

  @override
  State<_VendorSubtitle> createState() => _VendorSubtitleState();
}

class _VendorSubtitleState extends State<_VendorSubtitle> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final small = AppType.bodySmall().copyWith(fontSize: 11.5);
    if (widget.error.isEmpty) {
      return Text(widget.facts,
          maxLines: 1, overflow: TextOverflow.ellipsis, style: small);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(widget.facts,
            maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_open ? Icons.expand_less : Icons.expand_more,
                  size: 14, color: cc.error),
              Expanded(
                child: _open
                    // Selectable once open: an operator asked to send us
                    // the error cannot retype a stack trace.
                    ? SelectableText(widget.error,
                        style: small.copyWith(color: cc.error))
                    : Text('error: ${widget.error}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: small.copyWith(color: cc.error)),
              ),
              if (_open)
                IconButton(
                  tooltip: 'Copy',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_all_outlined, size: 14),
                  onPressed: () => Clipboard.setData(
                      ClipboardData(text: widget.error)),
                ),
            ]),
        ),
      ],
    );
  }
}

/// " · started Sync tabs 14:02, no result yet" — or nothing at all.
///
/// Only says anything when the last attempt is NEWER than the last
/// outcome, which is exactly the state that had no words for it: on 16
/// August two buttons ran for a minute and a half each and the vendor
/// row carried no trace of either.
String _unfinishedGateway(Vendor v) {
  final started = v.lastGatewayAttemptAt;
  if (started == null) return '';
  final done = v.lastTabSyncAt;
  if (done != null && !done.isBefore(started)) return '';
  // An attempt from days ago is history, not a call in flight.
  if (DateTime.now().difference(started) > const Duration(hours: 6)) {
    return '';
  }
  final what = v.lastGatewayAction.isEmpty ? 'a gateway call'
      : v.lastGatewayAction;
  return ' · started $what ${DateFormat('HH:mm').format(started)}, '
      'no result recorded';
}

/// Admin CRUD for the public hotel directory.
final adminHotelsProvider = StreamProvider<List<HotelProfile>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('hotels')
      .orderBy('order')
      .snapshots()
      .map((s) => [
            for (final d in s.docs) HotelProfile.fromMap(d.id, d.data())
          ]);
});

class _HotelsTab extends ConsumerWidget {
  const _HotelsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hotels = ref.watch(adminHotelsProvider).value ?? const [];
    return Column(children: [
      Wrap(
          spacing: AppSpace.sm,
          runSpacing: AppSpace.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Text(
              'Published hotels appear in the public directory on '
              '/hotels with a one-tap availability request.',
              style: AppType.bodySmall().copyWith(fontSize: 12)),
        ),
        FilledButton.icon(
          onPressed: () => showDialog<void>(
              context: context,
              // T-M4: barrier tap must not discard the form.
              barrierDismissible: false,
              builder: (_) => const _HotelDialog()),
          style:
              FilledButton.styleFrom(backgroundColor: cc.ink800),
          icon: const Icon(Icons.add, size: 16),
          label: const Text('Add hotel'),
        ),
      ]),
      const SizedBox(height: AppSpace.sm),
      Expanded(
        child: hotels.isEmpty
            ? EmptyState.noneExist(
                icon: Icons.hotel_outlined,
                title: 'No hotels published yet',
                message: 'Publish a hotel and it appears in the '
                    'public directory with a one-tap availability '
                    'request.',
                action: FilledButton.icon(
                  onPressed: () => showDialog<void>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const _HotelDialog()),
                  style:
                      FilledButton.styleFrom(backgroundColor: cc.ink800),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Add hotel'),
                ),
              )
            : ListView.separated(
                itemCount: hotels.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final h = hotels[i];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          h.enabled ? cc.ink50 : cc.mist,
                      child: Icon(Icons.hotel_outlined,
                          size: 18, color: cc.ink700),
                    ),
                    title: Text(
                        '${h.name}${h.stars > 0 ? ' · ${h.stars}-star' : ''}',
                        style: AppType.h3().copyWith(fontSize: 14.5)),
                    subtitle: Text(
                        '${h.city}, ${h.country}'
                        '${h.distance.isEmpty ? '' : ' · ${h.distance}'}'
                        '${h.enabled ? '' : ' · HIDDEN'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall()
                            .copyWith(fontSize: 11.5)),
                    trailing: IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 19),
                      onPressed: () => showDialog<void>(
                          context: context,
                          barrierDismissible: false,
                          builder: (_) => _HotelDialog(existing: h)),
                    ),
                  );
                },
              ),
      ),
    ]);
  }
}

class _HotelDialog extends ConsumerStatefulWidget {
  const _HotelDialog({this.existing});
  final HotelProfile? existing;

  @override
  ConsumerState<_HotelDialog> createState() => _HotelDialogState();
}

class _HotelDialogState extends ConsumerState<_HotelDialog> {
  bool _saveBusy = false;

  /// T-M4: set once a save has landed (or a discard was confirmed)
  /// so the PopScope in build lets that one pop through.
  bool _allowPop = false;

  /// T-M4 baseline: every controller text + key state as the
  /// dialog opened. A landed save re-baselines it, so saved work
  /// never reads as unsaved.
  late String _baseline = _snapshot();

  /// Everything Save would write, as one comparable string: the
  /// field controllers, the star rating and the visibility switch.
  String _snapshot() {
    final parts = <String>[
      for (final c in [
        _name, _country, _city, _area, _distance, _category,
        _image, _desc, _facilities, _rooms,
      ])
        c.text,
      '$_stars|$_enabled',
    ];
    return parts.join('\u0001');
  }

  bool get _isDirty => _snapshot() != _baseline;
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _country =
      TextEditingController(text: widget.existing?.country ?? 'Saudi Arabia');
  late final _city = TextEditingController(text: widget.existing?.city);
  late final _area = TextEditingController(text: widget.existing?.area);
  late final _distance =
      TextEditingController(text: widget.existing?.distance);
  late final _category =
      TextEditingController(text: widget.existing?.category);
  late final _image =
      TextEditingController(text: widget.existing?.imageUrl ?? '');
  late final _desc =
      TextEditingController(text: widget.existing?.description);
  late final _facilities = TextEditingController(
      text: widget.existing?.facilities.join(', ') ?? '');
  late final _rooms = TextEditingController(
      text: widget.existing?.roomTypes.join(', ') ?? '');
  late int _stars = widget.existing?.stars ?? 4;
  late bool _enabled = widget.existing?.enabled ?? true;

  @override
  void dispose() {
    for (final c in [
      _name, _country, _city, _area, _distance, _category, _image,
      _desc, _facilities, _rooms
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _split(String s) => [
        for (final p in s.split(','))
          if (p.trim().isNotEmpty) p.trim()
      ];

  Future<void> _save() async {
    // A nameless hotel published to the public directory is a blank
    // card with a one-tap request button. Refuse it here.
    if (_name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The hotel needs a name — nothing was saved.')));
      return;
    }
    final hotel = HotelProfile(
      name: _name.text.trim(),
      country: _country.text.trim(),
      city: _city.text.trim(),
      area: _area.text.trim(),
      stars: _stars,
      distance: _distance.text.trim(),
      description: _desc.text.trim(),
      facilities: _split(_facilities.text),
      roomTypes: _split(_rooms.text),
      imageUrl: _image.text.trim().isEmpty ? null : _image.text.trim(),
      category: _category.text.trim(),
      enabled: _enabled,
      order: widget.existing?.order ?? 0,
    );
    // Same double-press guard as the vendor dialog: two rapid Saves on
    // a new hotel wrote two directory entries.
    if (_saveBusy) return;
    setState(() => _saveBusy = true);
    try {
      await ref.read(adminRepoProvider).saveDoc(
          'hotels', widget.existing?.id, hotel.toMap(),
          logAs: 'Hotel ${hotel.name}');
      if (mounted) {
        // The save landed: clear dirty so the guard does not ask
        // about changes already on the server.
        _baseline = _snapshot();
        _allowPop = true;
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Nothing was saved: $e')));
      }
    } finally {
      if (mounted) setState(() => _saveBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget f(TextEditingController c, String label, {int lines = 1}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TextField(
              controller: c,
              maxLines: lines,
              decoration: InputDecoration(labelText: label, isDense: true)),
        );
    // T-M4: leaving with unsaved edits asks first. Dirty is judged
    // at pop time against the open-time snapshot, because typing
    // does not rebuild this dialog. A landed save sets _allowPop,
    // so it never asks about saved work; closing mid-save keeps
    // the old behaviour (the save finishes behind the scenes).
    return PopScope(
      canPop: _allowPop,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (_saveBusy || !_isDirty) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
          return;
        }
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This hotel has changes that have not been '
                'saved. Close without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: AlertDialog(
      title: Text(widget.existing == null
          ? 'Add hotel'
          : 'Edit ${widget.existing!.name}'),
      content: SizedBox(
        width: dialogWidth(context, 460),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _premiumSection(
              icon: Icons.hotel_outlined,
              title: 'Hotel',
              children: [
                f(_name, 'Hotel name'),
                f(_category, 'Category (Economy / Premium / 5-Star)'),
              ],
            ),
            _premiumSection(
              icon: Icons.place_outlined,
              title: 'Location',
              children: [
                AdaptiveRow(children: [
                  Expanded(child: f(_country, 'Country')),
                  Expanded(child: f(_city, 'City')),
                ]),
                AdaptiveRow(children: [
                  Expanded(
                      child: f(_area, 'Area (e.g. Ajyad, Central Zone)')),
                  Expanded(
                      child:
                          f(_distance, 'Distance (e.g. 450m from Haram)')),
                ]),
              ],
            ),
            _premiumSection(
              icon: Icons.photo_outlined,
              title: 'Presentation',
              children: [
                f(_image, 'Main image URL'),
                f(_facilities, 'Facilities (comma separated)'),
                f(_rooms, 'Room types (comma separated)'),
                f(_desc, 'Description', lines: 3),
              ],
            ),
            _premiumSection(
              icon: Icons.star_outline,
              title: 'Rating & visibility',
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Stars',
                      style: AppType.bodySmall(color: cc.textPrimary)
                          .copyWith(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 6),
                SegmentedFilter(
                  options: const [
                    SegmentedOption('Unrated'),
                    SegmentedOption('2-star'),
                    SegmentedOption('3-star'),
                    SegmentedOption('4-star'),
                    SegmentedOption('5-star'),
                  ],
                  selectedIndex:
                      const [0, 2, 3, 4, 5].indexOf(_stars),
                  onChanged: (i) => setState(
                      () => _stars = const [0, 2, 3, 4, 5][i]),
                ),
                const SizedBox(height: AppSpace.sm),
                Row(children: [
                  Switch(
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v)),
                  Text(_enabled ? 'Visible' : 'Hidden',
                      style: AppType.bodySmall()),
                ]),
              ],
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saveBusy ? null : _save,
          child: _saveBusy
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Save'),
        ),
      ],
      ),
    );
  }
}

/// The booking mirror's failures, most recent first.
///
/// Silence here is the answer you want, and it is stated rather than
/// implied: an empty panel that says nothing is indistinguishable from
/// one that failed to load.
class _BookingSyncFailures extends ConsumerWidget {
  const _BookingSyncFailures();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(bookingMirrorFailuresProvider);
    final rows = async.value ?? const <Map<String, dynamic>>[];
    if (async.isLoading) {
      return Text('Checking recent syncs…', style: AppType.bodySmall());
    }
    if (rows.isEmpty) {
      return Row(children: [
        Icon(Icons.check_circle_outline,
            size: 15, color: cc.success),
        const SizedBox(width: 6),
        Expanded(
          child: Text('No sync failures recorded.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('RECENT SYNC FAILURES',
          style: AppType.eyebrow(color: cc.error)),
      const SizedBox(height: 4),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 3),
          child: Text(
              '${r['booking'] ?? ''} · attempt ${r['attempts'] ?? 1} · '
              '${r['error'] ?? ''}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall().copyWith(fontSize: 11)),
        ),
      Text(
          'These are retried automatically every five minutes. A booking '
          'that keeps failing is still safe — the CRM is the record.',
          style: AppType.bodySmall(color: cc.textTertiary)),
    ]);
  }
}

/// The last few booking-mirror failures.
///
/// A one-shot read, not a stream: this is a diagnostic panel opened by
/// hand, and a live listener on a log collection is a read bill that
/// runs whether anybody is looking or not.
final bookingMirrorFailuresProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (!FirebaseBootstrap.initialized) return const [];
  final snap = await FirebaseFirestore.instance
      .collection('bookingMirrorLog')
      .orderBy('at', descending: true)
      .limit(5)
      .get();
  return [for (final d in snap.docs) d.data()];
});
