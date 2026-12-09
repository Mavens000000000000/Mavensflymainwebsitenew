/// Quotation builder — the quotation form for one quotation.
///
/// Field inventory (exact, from the study):
/// Header: Client Type (B2C/B2B), Quotation No, Date, Status, Document
/// Title (per type), Readiness check, Proforma theme (per-quotation
/// override of the admin-only DocumentSettings.documentTheme).
/// Customer & trip: Customer, Contact, WhatsApp, Email, Nationality, City,
/// Adults/Children/Infants/Total Pax, Take-off/Return dates, Trip Days,
/// Type, Prepared By, Valid Until, Remarks, Agent/Agency + Agent Code (B2B).
/// Blocks (per type's H/V/T/O sections): Hotel (City, Hotel, Stars, Meters
/// from Haram, Room Type, Rooms, Pax, Check-in/out, Nights auto, Rate,
/// Total SAR, Basis, extra beds count + bed/night rate); Visa (Visa Type,
/// Duration, Category one line per Adult/Child/Infant, Pax, Rate,
/// Total SAR); Transport & Ziyarat (Service, Route, Vehicle, Date, Basis,
/// Qty, Rate, Currency, Total, Category); Flights/Tours/Other (Service,
/// Route, Details, Class, Type, Date, Basis, Qty, Rate, Currency, Total,
/// Category).
/// Price summary: subtotals (SAR) → GROSS TOTAL (SAR) → ROE (1 SAR = PKR,
/// default 77, per quotation) → SAR-in-PKR + PKR items → GROSS TOTAL (PKR)
/// → Discount (None/Percentage/SAR Amount/PKR Amount/Round To Total) →
/// NET TOTAL (PKR) + NET (SAR) + Adult package rate + per-person rate.
/// Payments: Date/Method/Reference/Amount (PKR), Total Received vs
/// Remaining Balance. Terms 1–6 + payment note (from company settings).
/// Actions: New / Save / Open / Duplicate / Update Status / Prepare for
/// Print / Export PDF / Add service from catalog / Print voucher /
/// Bookings & search.
///
/// This screen is presentation + client-side assembly. Saves and
/// numbering stay with the system of record (the adapter); PDFs render
/// locally from the same draft.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderScope;

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/utils/export/pdf_branding.dart' show mfDocSettings;
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/pdf_deliver.dart';
import '../../../core/utils/export/print_language.dart';
import '../../../data/admin_api.dart' show quotationShareLink;
import '../../../data/models/cms_models.dart';
import '../../../data/models/permissions.dart' show staffCan;
import '../../../data/models/rate_table.dart'
    show
        RateRow,
        RateTable,
        RateTableSource,
        formatRate,
        isRateStale,
        parseRateUnits,
        pkDay,
        rateToUnits,
        unitsToRate;
import '../../../data/rate_table_repo.dart' show remindIfRatesStale;
import '../admin_invoices.dart' show showInvoiceEditor;
import '../portal/department_portal.dart' show Workspace, canEnterWorkspace;
import '../widgets/admin_ui.dart';
import '../widgets/console_components.dart';
import 'admin_quotation_models.dart';
import 'document/document_models.dart';
import 'document/document_pdf.dart';
import 'document/document_pdf_fonts.dart';
import 'document/document_wiring.dart';
import 'quotation_adapter.dart';
import 'quotation_draft_store.dart';
import 'quotation_pdf_actions.dart';
import 'quotation_step_validity.dart';
import 'quotation_to_invoice.dart';

/// One row of the workspace recent-quotations strip — the fields
/// the strip renders, mapped from the adapter's list rows. A local
/// record (not the list screen's row type) so this file does not
/// import the list screen that imports it.
typedef _RecentQuotation = ({
  String number,
  String customer,
  QuotationType type,
  QuotationStatus status,
  String preparedBy,
  double netTotalPkr,
  DateTime date,
});

/// Builder for one quotation. `type` selects the visible blocks (H/V/T/O);
/// `header` carries the customer's trip data; `viewer` is for scope notes.
/// `adapter` is the data seam (Phase 1): masters and save go through
/// it. It defaults to [LiveQuotationAdapter] (gateway transport +
/// Firestore list + mock masters, labelled as samples until the live
/// masters read lands). [UnconnectedQuotationAdapter]
/// stays for tests / offline use: every call fails honestly — the wizard
/// never pretends a save happened.
class AdminQuotationBuilder extends StatefulWidget {
  // The adapter is not const (its transport holds state), so the
  // default is applied in the initializer, not the parameter list.
  AdminQuotationBuilder({
    required this.viewer,
    required this.header,
    this.type = QuotationType.umrahFullPackage,
    QuotationAdapter? adapter,
    this.initialDraft,
    this.initialStep = 0,
    this.onSaved,
    this.draftStore,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  final StaffMember viewer;
  final QuotationHeader header;
  final QuotationType type;
  final QuotationAdapter adapter;

  /// Phase 2: a draft to open with (autosave restore, or Duplicate
  /// from the list). Applied once in initState; the quotation number
  /// in its header is whatever the caller set ('' for restore and
  /// duplicate — a duplicate earns its own number on save).
  final QuotationDraft? initialDraft;

  /// Step to land on when [initialDraft] is given (autosave restore
  /// returns to the step the user left).
  final int initialStep;

  /// Phase 2 (item 7, optimistic list): called on every successful
  /// save with the saved draft + result, so the list can update its
  /// row immediately instead of blanking to a spinner.
  final void Function(QuotationDraft draft, QuotationSaveResult result)?
      onSaved;

  /// Autosave store (Phase 2, item 9). Injectable for tests; defaults
  /// to the localStorage-backed store.
  final QuotationDraftStore? draftStore;

  @override
  State<AdminQuotationBuilder> createState() => _AdminQuotationBuilderState();
}

class _AdminQuotationBuilderState extends State<AdminQuotationBuilder> {
  late QuotationType _type;
  late QuotationHeader _header;
  late QuotationClientType _clientType;
  late QuotationStatus _status;
  late double _roe;
  late DiscountType _discountType;

  /// Discount VALUE (Phase 1): the amount the discount type applies.
  /// Percentage = percent off the total; SAR/PKR Amount = that amount;
  /// Round To Total = the target NET TOTAL (PKR). Was always 0 before.
  /// Null while the field is BLANK — blank applies no discount (the
  /// sheet's `discBlank` guard, V-19 D1; picking "Round To Total"
  /// before typing must not read as a target of 0 → NET 0).
  late double? _discountValue;

  // Step 1 text fields keep controllers (not initialValue) so typing
  // survives the rebuilds every keystroke causes.
  late final TextEditingController _customerCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _whatsappCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _nationalityCtrl;
  late final TextEditingController _cityCtrl;
  late final TextEditingController _remarksCtrl;
  late final TextEditingController _agentCtrl;
  late final TextEditingController _agentCodeCtrl;
  late final TextEditingController _docTitleCtrl;

  // Save state (Phase 1): never claim a save that did not happen.
  bool _saving = false;
  String? _saveError;
  QuotationSaveResult? _saved;

  // Numeric-field validity (functional audit H-1/H-2/M-6): keys of
  // line fields whose typed text does not parse, plus the ROE and
  // discount flags. A flagged field shows an inline error and Save
  // (and every document action) stays off while any flag is set, so
  // a stale rate or count can never price a saved/PDF'd quotation
  // silently. The model keeps the last good value while flagged.
  final Set<String> _invalidNumFields = {};
  bool _roeInvalid = false;
  bool _discountInvalid = false;

  // ── Multi-currency step 1 (design 2.4-2.7) ─────────────────────────
  //
  // Every rate below is used only when the adapter is a rate-table
  // source (the live adapter). Any other adapter (the test fakes, the
  // unconnected adapter) keeps today's rates exactly: start at 77, no
  // rate checks, no new readiness rows, a box of SAR and PKR.

  /// The ROE of each dollar or dirham code the lines use (USD, AED).
  Map<String, double> _currencyRoe = {};

  /// The agency ROE in force when each ROE was set (SAR, USD, AED).
  Map<String, AgencyRoeSnapshot> _agencyRoe = {};

  /// The owner's OK for an ROE below the agency ROE (decision 5).
  BelowAgencyOk? _belowOk;

  /// `settings/fxRates` as last read, or null before the first answer.
  RateTable? _rateTable;
  bool _ratesLoading = false;

  /// The plain cause of a failed read (never the error's own text).
  String? _ratesError;

  /// The riyal ROE was set by a person or a restore: a read that lands
  /// later never overwrites it.
  bool _roeTouched = false;

  /// An ROE was typed in this builder: from then on a numbered
  /// quotation needs today's rates too (readiness item 1).
  bool _roeTypedHere = false;

  /// Reopen only: the codes the saved lines priced as riyals (a dollar
  /// or dirham code without an ROE, and any code outside the four).
  Set<String> _oldLineCodes = {};

  /// Old-line codes whose exemption ended: a line was added in, or
  /// changed into, that code (design 2.7).
  Set<String> _oldCodesChanged = {};

  /// USD / AED fields whose text does not parse (red ring).
  final Set<String> _currencyRoeInvalid = {};

  /// Bumped whenever an ROE is set by the builder rather than typed, so
  /// the fields show it (their initial value is read once).
  int _roeFieldEpoch = 0;

  bool get _numericBlocked =>
      _invalidNumFields.isNotEmpty || _roeInvalid || _discountInvalid;

  // Draft autosave (Console UX Phase 2, item 9). Only NEW quotations
  // (no MFLY number yet) autosave — see quotation_draft_store.dart
  // for why a saved record is never shadowed by a local copy. A
  // 4-second tick serialises the draft and writes only on change,
  // so typing is never taxed and an idle tab writes nothing.
  late final QuotationDraftStore _draftStore;
  Timer? _autosaveTimer;
  String? _lastAutosaveJson;
  DateTime? _autosavedAt;

  /// E-10: the last autosave write failed (blocked/full storage).
  /// The chip must stop promising "Autosave on" when nothing is
  /// being written.
  bool _autosaveUnavailable = false;

  /// E-13: serialised draft as last loaded/saved — the baseline the
  /// unsaved-changes guard compares against. Same serialisation
  /// the autosave tick already uses for change detection.
  String? _baselineJson;

  /// E-13: set once the operator confirms discarding edits, so the
  /// confirmed pop is allowed through.
  bool _allowPop = false;

  /// S1-05: a local document render (export/preview/print/voucher)
  /// is in flight — further document taps no-op instead of
  /// double-rendering.
  bool _pdfBusy = false;

  /// A draft found in the store when this builder opened fresh —
  /// offered via the restore banner, never applied silently.
  AutosavedQuotationDraft? _restoreOffer;

  bool get _autosaveEnabled => widget.header.quotationNo.isEmpty;

  void _startAutosave() {
    if (!_autosaveEnabled) return;
    _autosaveTimer = Timer.periodic(
      const Duration(seconds: 4),
      (_) => _autosaveTick(),
    );
  }

  /// E-13: remember the current draft as "nothing unsaved".
  void _markClean() {
    _baselineJson = _draft().toJson().toString();
  }

  /// E-13: saved-quotation edits not yet saved. Scoped to saved
  /// quotations — new ones are protected by autosave instead.
  bool get _hasUnsavedEdits =>
      _header.quotationNo.isNotEmpty &&
      _baselineJson != null &&
      _draft().toJson().toString() != _baselineJson;

  /// Returns true when a write actually landed (S1-15 feedback).
  bool _autosaveTick({bool updateUi = true}) {
    if (!mounted || _saving) return false;
    // E-1: while a restore offer is pending, the offered draft
    // still lives in the single autosave slot. Writing the fresh
    // (blank/new) draft now would silently destroy the very draft
    // the banner is offering. Pause until Restore/Discard decides.
    if (_restoreOffer != null) return false;
    final draft = _draft();
    final json = draft.toJson().toString();
    if (json == _lastAutosaveJson) return false;
    if (_draftStore.save(widget.viewer.name, draft, step: _step)) {
      _lastAutosaveJson = json;
      _autosaveUnavailable = false;
      // No setState on the dispose path — the element is defunct.
      if (updateUi) {
        setState(() => _autosavedAt = DateTime.now());
      } else {
        _autosavedAt = DateTime.now();
      }
      return true;
    }
    // E-10: storage refused the write — the chip must say so
    // instead of still reading "Autosave on".
    if (updateUi && !_autosaveUnavailable) {
      setState(() => _autosaveUnavailable = true);
    } else {
      _autosaveUnavailable = true;
    }
    return false;
  }

  /// Autosave is done once the quotation is real: clear the slot so
  /// the list never offers to "continue" a saved quotation.
  void _finishAutosave() {
    _autosaveTimer?.cancel();
    _autosaveTimer = null;
    _draftStore.clear(widget.viewer.name);
  }

  // Staged save progress (Console UX Phase 1, item 3): which stage
  // the adapter is in, and how long the current busy operation has
  // been running, so "Saving…" is never an anonymous spinner.
  QuotationSaveStage? _saveStage;
  Timer? _busyTimer;
  int _busyElapsed = 0;

  /// Plain-words label for a save stage.
  static String _stageLabel(QuotationSaveStage stage) => switch (stage) {
        QuotationSaveStage.saving => 'Saving quotation…',
        QuotationSaveStage.rendering => 'Rendering PDF…',
        QuotationSaveStage.storing => 'Preparing PDF…',
      };

  /// Stage + elapsed for a busy button/line, e.g.
  /// "Rendering PDF… (12s)". Seconds show once they mean something.
  String _busyLabel(QuotationSaveStage? stage) {
    final label = stage == null ? 'Working…' : _stageLabel(stage);
    return _busyElapsed >= 2 ? '$label (${_busyElapsed}s)' : label;
  }

  void _startBusyTimer() {
    _busyTimer?.cancel();
    _busyElapsed = 0;
    _busyTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _busyElapsed++);
    });
  }

  void _stopBusyTimer() {
    _busyTimer?.cancel();
    _busyTimer = null;
    _busyElapsed = 0;
  }

  /// Set when a save failed AFTER the number was issued
  /// (`upsert_failed`): the retry must reuse THIS number, never mint
  /// a second one (contract M-4).
  String? _retryNumber;

  // Status change state (Phase 1, contract M-1): a confirmed status
  // creates the booking.
  late QuotationStatus _newStatus;
  bool _statusBusy = false;
  String? _statusError;
  QuotationStatusResult? _statusResult;

  // Reopen hydration (Step E follow-up, 2026-11-28): when the
  // builder opens an EXISTING quotation, the saved record loads
  // through the adapter and populates every field — before this,
  // reopening showed blank lines and a Rs 0 total, and a re-save
  // would have gutted the record. [_existingSummaryOnly] is set when
  // the stored document is a summary-only mirror (sheet engine):
  // its lines live in the Sheets system and cannot load here, and
  // the banner says so instead of pretending blank means empty.
  bool _loadingExisting = false;
  String? _existingError;
  bool _existingSummaryOnly = false;

  // Stored PDF pointer from the reopened document — feeds the
  // download/share actions before any fresh save in this session.
  String _storedPdfUrl = '';
  String _storedDriveFileId = '';

  // Masters from the adapter (Phase 1). A failed load never blocks
  // typing: every line can still be filled in by hand.
  bool _mastersLoading = true;
  String? _mastersError;
  final Map<MasterKind, List<MasterRow>> _masters = {};

  // The recent-quotations strip lives on this same page.
  // Display/navigation state only — pricing, numbering and save
  // flows never read these.

  bool _recentLoading = true;
  String? _recentError;
  List<_RecentQuotation> _recent = const [];

  // Stable keys per line, so a field's typed text survives rebuilds and
  // stays with its line when another line is deleted (indices shift).
  int _nextLineKey = 0;
  final List<int> _hotelKeys = [];
  final List<int> _visaKeys = [];
  final List<int> _transportKeys = [];
  final List<int> _serviceKeys = [];

  // Step 7 "add payment" form state.
  DateTime? _payDate;
  String _payMethod = 'Bank transfer';
  late final TextEditingController _payRefCtrl;
  late final TextEditingController _payAmountCtrl;
  String? _payError;

  /// Bumped after a payment is added so the MoneyField (B5) rebuilds
  /// with a fresh parse state — clearing the controller alone would
  /// leave its "Will be saved as …" preview describing a payment
  /// that was already recorded.
  int _payFieldEpoch = 0;

  /// Per-quotation proforma theme override. Defaults to the backend's
  /// admin-only `DocumentSettings.documentTheme` (premium); the wired-up
  /// backend passes the setting in and this is only the local override.
  late DocumentTheme _theme;

  /// Per-quotation language override. Defaults to English; Urdu renders
  /// the full document right-to-left in Noto Naskh Arabic (shaped).
  /// The wired-up backend passes this to
  /// `QuotationDocument.fromBuilder(language: ...)` on Export PDF.
  late DocumentLanguage _language;
  int _step = 0;

  // Layout restructure (slice-09 §2.3): shell scroll/key handles so
  // the action bar's save hint can jump to the first missing item
  // and scroll it into view. Display/navigation only — no state,
  // pricing or save logic reads these.
  final ScrollController _contentScrollCtrl = ScrollController();
  final GlobalKey _stepContentKey = GlobalKey();

  // Line blocks (client-side working copies; masters pre-fill in the
  // wired-up backend, overrides recorded in LINE ITEMS + AUDIT LOG).
  final List<HotelLine> _hotels = [];
  final List<VisaLine> _visas = [];
  final List<TransportLine> _transport = [];
  final List<ServiceLine> _services = [];
  final List<QuotationPayment> _payments = [];

  @override
  void initState() {
    super.initState();
    _type = widget.type;
    _header = widget.header;
    _clientType = widget.header.clientType;
    _status = widget.header.status;
    _roe = QuotationPricing.defaultRoe;
    _discountType = DiscountType.none;
    _discountValue = null;
    _newStatus = widget.header.status;
    _theme = DocumentTheme.premium;
    _language = DocumentLanguage.english;
    _customerCtrl = TextEditingController(text: _header.customer);
    _contactCtrl = TextEditingController(text: _header.contact);
    _whatsappCtrl = TextEditingController(text: _header.whatsapp);
    _emailCtrl = TextEditingController(text: _header.email);
    _nationalityCtrl = TextEditingController(text: _header.nationality);
    _cityCtrl = TextEditingController(text: _header.city);
    _remarksCtrl = TextEditingController(text: _header.remarks);
    _agentCtrl = TextEditingController(text: _header.agentOrAgency);
    _agentCodeCtrl = TextEditingController(text: _header.agentCode);
    _docTitleCtrl = TextEditingController(text: _header.documentTitle);
    _payRefCtrl = TextEditingController();
    _payAmountCtrl = TextEditingController();
    _draftStore = widget.draftStore ?? QuotationDraftStore();
    _ratesLoading = widget.adapter is RateTableSource;
    _loadMasters();
    _loadRecent();
    if (widget.initialDraft != null) {
      // Autosave restore / Duplicate: open with the given draft.
      // No server load — the draft IS the starting state.
      _applyDraft(widget.initialDraft!);
      _step = widget.initialStep;
    } else if (widget.header.quotationNo.isNotEmpty) {
      _loadExisting();
    } else if (_autosaveEnabled) {
      // Fresh new quotation: if a previous session left an autosaved
      // draft, offer it (never apply silently — the user may have
      // started this one on purpose, e.g. via the popup flow).
      _restoreOffer = _draftStore.load(widget.viewer.name);
    }
    // Multi-currency step 1 (design 2.4): today's rates, read once.
    _loadRates();
    _startAutosave();
    // E-13 baseline: whatever the builder opened with. Hydration
    // and saves re-mark as they land.
    _markClean();
  }

  @override
  void dispose() {
    _autosaveTimer?.cancel();
    // One last autosave write on the way out (best effort): closing
    // the tab mid-quotation is exactly the case item 9 exists for.
    if (_autosaveEnabled && _saved == null) {
      _autosaveTick(updateUi: false);
    }
    _busyTimer?.cancel();
    _customerCtrl.dispose();
    _contactCtrl.dispose();
    _whatsappCtrl.dispose();
    _emailCtrl.dispose();
    _nationalityCtrl.dispose();
    _cityCtrl.dispose();
    _remarksCtrl.dispose();
    _agentCtrl.dispose();
    _agentCodeCtrl.dispose();
    _docTitleCtrl.dispose();
    _payRefCtrl.dispose();
    _payAmountCtrl.dispose();
    _contentScrollCtrl.dispose();
    super.dispose();
  }

  /// Masters for the line pickers. Loads all four kinds in parallel
  /// (Console UX Phase 1, item 5); a kind that fails leaves its
  /// picker as a hand-typed field instead. Each fetch keeps its own
  /// error and the first error in MasterKind order is reported —
  /// exactly as the sequential load behaved.
  Future<void> _loadMasters() async {
    final results = await Future.wait([
      for (final kind in MasterKind.values) _fetchMaster(kind),
    ]);
    if (!mounted) return;
    String? firstError;
    for (final (kind, rows, error) in results) {
      if (rows != null) _masters[kind] = rows;
      firstError ??= error;
    }
    setState(() {
      _mastersLoading = false;
      _mastersError = firstError;
    });
  }

  Future<(MasterKind, List<MasterRow>?, String?)> _fetchMaster(
      MasterKind kind) async {
    try {
      final rows = await widget.adapter.getMasters(kind);
      return (kind, rows, null);
    } on QuotationAdapterException catch (e) {
      return (kind, null, e.message);
    } catch (_) {
      return (
        kind,
        null,
        'Could not load the rate masters. You can still type each line by hand.'
      );
    }
  }

  // ── Quotation Workspace (owner order 2026-12-05) ─────────────────
  //
  // The masters and the recent quotations live on this same page.
  // Everything below is display + navigation over the SAME adapter
  // calls and the SAME master-to-line mapping the in-line pickers
  // already use — no pricing, numbering or save logic is added or
  // changed.

  String _kindLabel(MasterKind kind) => switch (kind) {
        MasterKind.hotel => 'Hotels',
        MasterKind.visa => 'Visa',
        MasterKind.transport => 'Transport & Ziyarat',
        MasterKind.service => 'Services',
      };

  IconData _kindIcon(MasterKind kind) => switch (kind) {
        MasterKind.hotel => Icons.hotel_outlined,
        MasterKind.visa => Icons.badge_outlined,
        MasterKind.transport => Icons.directions_bus_outlined,
        MasterKind.service => Icons.flight_outlined,
      };

  /// The master's own detail line — the same composition the
  /// masters screen shows (city · stars · room / duration /
  /// route · vehicle / route). Empty parts are dropped, never
  /// rendered as dangling separators.
  String _masterDetail(MasterRow m) => switch (m.kind) {
        MasterKind.hotel => [
            if (m.city.isNotEmpty) m.city,
            if (m.stars.isNotEmpty) m.stars,
            if (m.roomType.isNotEmpty) m.roomType,
          ].join(' · '),
        MasterKind.visa => m.duration,
        MasterKind.transport => [
            if (m.route.isNotEmpty) m.route,
            if (m.vehicle.isNotEmpty) m.vehicle,
          ].join(' · '),
        MasterKind.service => m.route,
      };

  /// Recent quotations for the workspace strip — the same adapter
  /// call and the same viewer scope as the list screen (ADMIN sees
  /// all, STAFF sees their own). A failure only empties the strip;
  /// the builder itself never waits on it.
  Future<void> _loadRecent() async {
    try {
      final rows = await widget.adapter.listQuotations();
      if (!mounted) return;
      final isAdmin = widget.viewer.department == Department.superAdmin;
      final scoped = rows
          .where((r) => isAdmin || r.preparedBy == widget.viewer.name)
          .toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      setState(() {
        _recentLoading = false;
        _recentError = null;
        _recent = [
          for (final r in scoped.take(5))
            (
              number: r.number,
              customer: r.customer,
              type: r.type,
              status: r.status,
              preparedBy: r.preparedBy,
              netTotalPkr: r.netTotalPkr,
              date: r.date,
            ),
        ];
      });
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _recentLoading = false;
        _recentError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recentLoading = false;
        _recentError = 'Recent quotations could not load.';
      });
    }
  }

  /// Opens a recent quotation in its own builder — the same push
  /// the list screen makes (header from the row; the builder
  /// hydrates the saved record itself). Returning refreshes the
  /// strip so a save over there shows here.
  Future<void> _openRecent(_RecentQuotation r) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminQuotationBuilder(
          viewer: widget.viewer,
          adapter: widget.adapter,
          type: r.type,
          header: QuotationHeader(
            quotationNo: r.number,
            status: r.status,
            customer: r.customer,
            preparedBy: r.preparedBy,
          ),
          onSaved: widget.onSaved,
          draftStore: widget.draftStore,
        ),
      ),
    );
    if (mounted) _loadRecent();
  }

  /// Status chip for the recent strip — the list screen's exact
  /// mapping onto the console's one status grammar.
  Widget _recentStatusChip(QuotationStatus s) {
    switch (s) {
      case QuotationStatus.draft:
        return StatusChip.draft(s.label);
      case QuotationStatus.sent:
        return StatusChip.sent(s.label);
      case QuotationStatus.followUp:
        return StatusChip.followUp(s.label);
      case QuotationStatus.confirmed:
      case QuotationStatus.partiallyPaid:
      case QuotationStatus.fullyPaid:
      case QuotationStatus.paidClosed:
        return StatusChip.confirmed(s.label);
      case QuotationStatus.cancelled:
        return StatusChip.cancelled(s.label);
      case QuotationStatus.expired:
        return StatusChip.custom(
          s.label,
          foreground: cc.error,
          background: cc.error.withValues(alpha: .09),
        );
    }
  }

  /// Reopen hydration: load the saved record for the header's
  /// quotation number and populate every field from it. A failed
  /// load never blocks the screen — it shows an honest banner and
  /// the fields stay as the list passed them. A summary-only
  /// document (sheet engine) sets [_existingSummaryOnly]: the lines
  /// exist in the Sheets system, not here, and the banner warns that
  /// saving from this screen would replace them.
  Future<void> _loadExisting() async {
    final number = widget.header.quotationNo;
    setState(() {
      _loadingExisting = true;
      _existingError = null;
    });
    try {
      final saved = await widget.adapter.getQuotation(number);
      if (!mounted) return;
      if (saved == null) {
        setState(() {
          _loadingExisting = false;
          _existingError =
              'Quotation $number was not found in the console records. '
              'The fields below start blank — check the number before '
              'saving.';
        });
        _markClean();
        return;
      }
      setState(() {
        _loadingExisting = false;
        _storedPdfUrl = saved.pdfUrl;
        _storedDriveFileId = saved.driveFileId;
        _theme = saved.theme;
        if (saved.draft != null) {
          final d = saved.draft!;
          _applyDraft(d);
          // Design 2.7: the codes the saved lines priced as riyals — a
          // dollar or dirham code without an ROE, and any code outside
          // SAR, USD, AED, PKR. They stay counted that way, also when
          // saved again, until someone types the rate.
          _oldLineCodes = {
            ...currenciesWithoutRoe(
              transport: d.transport,
              services: d.services,
              currencyRoe: d.currencyRoe,
            ),
            for (final c in foreignCurrenciesInUse(
                transport: d.transport, services: d.services))
              if (!kQuotationLineCurrencies.contains(c)) c,
          };
        } else {
          _existingSummaryOnly = true;
          _status = saved.status;
          _newStatus = saved.status;
          _header = _header.copyWith(status: saved.status);
        }
      });
      // E-13: the loaded record is the clean baseline.
      _markClean();
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingExisting = false;
        _existingError =
            'Could not load the saved quotation: ${e.message} '
            'The fields below may be incomplete — do not save over '
            'this quotation until it loads.';
      });
      _markClean();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingExisting = false;
        _existingError =
            'Could not load the saved quotation. Check the connection '
            'and reopen it — do not save over it until it loads.';
      });
      _markClean();
    }
  }

  /// Populate every working field from a hydrated draft. Controllers
  /// keep their identity (typing state survives); only their text is
  /// replaced. Line keys are regenerated in step with the lines.
  void _applyDraft(QuotationDraft draft) {
    // E-14: the applied draft replaces every line (and its keys) —
    // validity flags from the previous content would block Save
    // behind fields that no longer exist, with nothing on screen
    // highlighted. Start clean; the applied values re-validate as
    // they render.
    _invalidNumFields.clear();
    _roeInvalid = false;
    _discountInvalid = false;
    _type = draft.type;
    _clientType = draft.clientType;
    _status = draft.status;
    _newStatus = draft.status;
    _header = draft.header;
    _roe = draft.roe;
    // Multi-currency step 1 (design 2.5): the saved rates come with the
    // draft (as fromJson filtered them) and a later read never
    // overwrites them.
    _currencyRoe = {...draft.currencyRoe};
    _agencyRoe = {...draft.agencyRoe};
    _belowOk = draft.belowAgencyOk;
    _roeTouched = true;
    _roeTypedHere = false;
    _currencyRoeInvalid.clear();
    _oldLineCodes = {};
    _oldCodesChanged = {};
    _roeFieldEpoch++;
    _discountType = draft.discountType;
    _discountValue = draft.discountValue;
    _theme = draft.theme;
    _language = draft.language;
    _customerCtrl.text = draft.header.customer;
    _contactCtrl.text = draft.header.contact;
    _whatsappCtrl.text = draft.header.whatsapp;
    _emailCtrl.text = draft.header.email;
    _nationalityCtrl.text = draft.header.nationality;
    _cityCtrl.text = draft.header.city;
    _remarksCtrl.text = draft.header.remarks;
    _agentCtrl.text = draft.header.agentOrAgency;
    _agentCodeCtrl.text = draft.header.agentCode;
    _docTitleCtrl.text = draft.header.documentTitle;
    _hotels
      ..clear()
      ..addAll(draft.hotels);
    _visas
      ..clear()
      ..addAll(draft.visas);
    _transport
      ..clear()
      ..addAll(draft.transport);
    _services
      ..clear()
      ..addAll(draft.services);
    _payments
      ..clear()
      ..addAll(draft.payments);
    _hotelKeys
      ..clear()
      ..addAll([for (var i = 0; i < _hotels.length; i++) _nextLineKey++]);
    _visaKeys
      ..clear()
      ..addAll([for (var i = 0; i < _visas.length; i++) _nextLineKey++]);
    _transportKeys
      ..clear()
      ..addAll(
          [for (var i = 0; i < _transport.length; i++) _nextLineKey++]);
    _serviceKeys
      ..clear()
      ..addAll([for (var i = 0; i < _services.length; i++) _nextLineKey++]);
    // A quotation with no number compares with TODAY's agency ROE
    // (design 2.4): a draft restored after the rates were read takes its
    // snapshots from the table already loaded.
    if (draft.header.quotationNo.isEmpty) _retakeSnapshots();
  }

  // ── Multi-currency step 1: rates (design 2.4-2.7) ─────────────────

  /// The adapter reads the rate table (the live adapter does; the test
  /// fakes and the unconnected adapter do not).
  bool get _rateSource => widget.adapter is RateTableSource;

  /// An owner login (the rules' owner list), the only one whose OK an
  /// ROE below the agency ROE takes (design 2.6).
  bool get _isOwner => canEnterWorkspace(widget.viewer, Workspace.ceo);

  /// The sheet engine answers: masters loaded and labelled sample. Its
  /// save passes one riyal ROE, so dollar and dirham lines are not
  /// offered there and keep the riyal counting (design 2.2).
  bool get _sheetEngine =>
      _rateSource &&
      !_mastersLoading &&
      _mastersError == null &&
      widget.adapter.mastersIsMock;

  /// The codes the popup's currency box offers (design 2.2): all four
  /// only when the native masters answered live, SAR and PKR otherwise.
  List<String> get _offeredCodes => _rateSource &&
          !_mastersLoading &&
          _mastersError == null &&
          !widget.adapter.mastersIsMock
      ? kQuotationLineCurrencies
      : const ['SAR', 'PKR'];

  /// Readiness item 3 counts the four codes as offered while the
  /// masters load or after they failed (design 2.5).
  bool _countsAsOffered(String code) =>
      _mastersLoading || _mastersError != null
          ? kQuotationLineCurrencies.contains(code)
          : _offeredCodes.contains(code);

  /// Dollar and dirham ROE fields exist (not in the sheet engine).
  bool get _ownRoeFields => _rateSource && !_sheetEngine;

  static String _norm(String currency) => currency.trim().toUpperCase();

  /// Codes outside SAR and PKR that the named lines use.
  List<String> get _foreignInUse =>
      foreignCurrenciesInUse(transport: _transport, services: _services);

  /// USD and AED, where a named line uses them.
  List<String> get _ownCodesInUse => [
        for (final c in _foreignInUse)
          if (kOwnRoeCurrencies.contains(c)) c,
      ];

  /// The ROEs the money uses: the dollar and dirham codes in use with an
  /// ROE above 0, none in the sheet engine or for an adapter that is
  /// not a rate source (design 2.2).
  Map<String, double> get _activeCurrencyRoe {
    if (!_ownRoeFields) return const {};
    return {
      for (final c in _ownCodesInUse)
        if ((_currencyRoe[c] ?? 0) > 0) c: _currencyRoe[c]!,
    };
  }

  /// An old line's code that still prices as riyals (design 2.7).
  bool _isExempt(String code) =>
      _oldLineCodes.contains(code) && !_oldCodesChanged.contains(code);

  /// Dollar and dirham codes in use that wait for a typed ROE.
  List<String> get _codesWaitingForRoe => !_ownRoeFields
      ? const []
      : [
          for (final c in _ownCodesInUse)
            if (!_isExempt(c) && !((_currencyRoe[c] ?? 0) > 0)) c,
        ];

  /// Codes in use the box does not offer, outside an exempt old line.
  List<String> get _codesNotOffered => !_rateSource
      ? const []
      : [
          for (final c in _foreignInUse)
            if (!_isExempt(c) && !_countsAsOffered(c)) c,
        ];

  /// The waiting state (design 2.10): a total would add a line that has
  /// no ROE yet, or a line in a code the box does not offer.
  bool get _ratesWaiting =>
      _codesWaitingForRoe.isNotEmpty || _codesNotOffered.isNotEmpty;

  /// Whether one line (of a transport or service block) waits.
  bool _lineWaits(String name, String currency) {
    if (name.trim().isEmpty) return false;
    final c = _norm(currency);
    return _codesWaitingForRoe.contains(c) || _codesNotOffered.contains(c);
  }

  bool get _transportWaits =>
      _transport.any((t) => _lineWaits(t.service, t.currency));
  bool get _servicesWait =>
      _services.any((s) => _lineWaits(s.service, s.currency));

  /// The sentences shown in place of the totals while they wait.
  List<String> get _waitingSentences => [
        for (final c in _codesWaitingForRoe) 'Totals wait for the $c ROE.',
        for (final c in _codesNotOffered)
          'Totals wait until the $c line is changed to SAR, USD, AED or PKR.',
      ];

  /// The ROE a code is priced at now: the riyal ROE for SAR, else its
  /// own (null when it has none).
  double? _roeOf(String code) =>
      code == 'SAR' ? _roe : _activeCurrencyRoe[code];

  /// Today's row for [code] when the table is live and has it.
  RateRow? _liveRow(String code) {
    final t = _rateTable;
    if (t == null || !t.isLive) return null;
    return t.rows[code];
  }

  AgencyRoeSnapshot _snapshotOf(RateRow row) =>
      AgencyRoeSnapshot(roe: row.agency, since: row.agencySet.at);

  /// Takes the snapshot of [code] from the loaded table (design 2.5):
  /// today's agency ROE, or none when the live table has no such code.
  void _snapshotFromTable(String code) {
    final t = _rateTable;
    if (t == null || !t.isLive) return;
    final row = t.rows[code];
    if (row == null) {
      _agencyRoe.remove(code);
    } else {
      _agencyRoe[code] = _snapshotOf(row);
    }
  }

  /// A quotation with no number always compares with today's agency
  /// ROE (design 2.4): SAR and every code in use, from the loaded live
  /// table, whatever the ROEs say. Nothing happens without one.
  void _retakeSnapshots() {
    final t = _rateTable;
    if (t == null || !t.isLive) return;
    for (final c in ['SAR', ..._ownCodesInUse]) {
      _snapshotFromTable(c);
    }
  }

  /// The codes priced below the agency ROE they are compared with
  /// (design 2.5). A numbered quotation keeps its saved snapshots; a
  /// code without one (saved before step 1), or one the table has no
  /// agency ROE for, is never below. Quoting above is always allowed.
  List<String> get _belowCodes {
    if (!_rateSource) return const [];
    final numbered = _header.quotationNo.isNotEmpty;
    final t = _rateTable;
    return [
      for (final c in ['SAR', ..._activeCurrencyRoe.keys])
        if (_agencyRoe[c] != null &&
            _roeOf(c) != null &&
            !(numbered && t != null && t.agencyFor(c) == null) &&
            rateToUnits(_roeOf(c)!) < rateToUnits(_agencyRoe[c]!.roe))
          c,
    ];
  }

  /// The owner's OK covers every code below at its current ROE.
  bool get _belowOkMatches {
    final ok = _belowOk;
    final below = _belowCodes;
    if (ok == null || below.isEmpty) return false;
    return below.every((c) {
      final approved = ok.roes[c];
      final now = _roeOf(c);
      return approved != null &&
          now != null &&
          rateToUnits(approved) == rateToUnits(now);
    });
  }

  static const _ratesLoadedLabel = 'Rates finished loading';
  static const _everyRoeLabel = 'An ROE for every currency used';
  static const _offeredLabel = 'Every line in a currency this console offers';
  static const _ownerOkLabel = "Owner's OK for an ROE below the agency ROE";
  static const _ownerOkOwnLabel =
      'Your approval for an ROE below the agency ROE';

  /// The four rate items of the save gate (design 2.5), only for a
  /// rate-table source, so every other adapter keeps today's rows.
  List<({String label, bool ok})> get _rateChecks {
    if (!_rateSource) return const [];
    final numbered = _header.quotationNo.isNotEmpty;
    final below = _belowCodes;
    return [
      (
        label: _ratesLoadedLabel,
        // A numbered quotation prices from its saved ROEs and snapshots
        // until an ROE is typed there, so a failed read stops nothing.
        ok: (numbered && !_roeTypedHere) ||
            (!_ratesLoading && _ratesError == null),
      ),
      (label: _everyRoeLabel, ok: _codesWaitingForRoe.isEmpty),
      (label: _offeredLabel, ok: _codesNotOffered.isEmpty),
      (
        label: _isOwner ? _ownerOkOwnLabel : _ownerOkLabel,
        ok: below.isEmpty || _belowOkMatches,
      ),
    ];
  }

  /// One of three plain causes of a failed read (design 4.2), never the
  /// error's own text.
  static String _rateReadReason(Object e) {
    if (e is FirebaseException) {
      switch (e.code) {
        case 'unavailable':
        case 'deadline-exceeded':
          return 'no connection';
        case 'permission-denied':
          return 'your account cannot read them';
      }
      return 'an unexpected error';
    }
    if (e is TimeoutException) return 'no connection';
    return 'an unexpected error';
  }

  /// Reads `settings/fxRates` through the adapter (design 2.4). A
  /// failed read leaves no rate behind: the builder waits for
  /// "Try again".
  Future<void> _loadRates() async {
    final adapter = widget.adapter;
    if (adapter is! RateTableSource) return;
    try {
      final table = await (adapter as RateTableSource).readRateTable();
      if (!mounted) return;
      setState(() {
        _ratesLoading = false;
        _ratesError = null;
        _rateTable = table;
        _applyRateTable(table);
      });
      // Design 4.6: the weekly bell item when a currency is review due
      // (best effort; nothing happens with Firebase off).
      unawaited(remindIfRatesStale(table));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ratesLoading = false;
        _ratesError = _rateReadReason(e);
      });
    }
  }

  void _retryRates() {
    setState(() {
      _ratesLoading = true;
      _ratesError = null;
    });
    _loadRates();
  }

  /// What a successful read changes (design 2.4). A new quotation starts
  /// at the agency ROE once the first rates exist, unless the user or a
  /// restore already set it; a quotation with no number takes today's
  /// snapshots. A numbered quotation keeps every saved rate: loading the
  /// table never changes it.
  void _applyRateTable(RateTable table) {
    if (_header.quotationNo.isNotEmpty || !table.isLive) return;
    final sar = table.rows['SAR'];
    if (!_roeTouched && sar != null) {
      _roe = sar.agency;
      _roeInvalid = false;
      _roeFieldEpoch++;
    }
    _retakeSnapshots();
  }

  /// A line saved from its popup in [currency] (design 2.4, 2.7). A new
  /// code ends an old line's exemption; a dollar or dirham code the
  /// quotation has no ROE for starts at today's agency ROE, except a
  /// code an old line uses: that one waits for a typed rate.
  ///
  /// [inUseBefore] is the codes the quotation used before this save: a
  /// code that comes back after its last line was removed starts afresh,
  /// never at a rate left over from the line that went.
  void _noteLineCurrency(
    String currency, {
    String? was,
    required List<String> inUseBefore,
  }) {
    final c = _norm(currency);
    if (was != null && _norm(was) == c) return;
    if (_oldLineCodes.contains(c)) _oldCodesChanged.add(c);
    if (!_ownRoeFields || !kOwnRoeCurrencies.contains(c)) return;
    if (_oldLineCodes.contains(c)) return;
    final stillHasRoe =
        inUseBefore.contains(c) && (_currencyRoe[c] ?? 0) > 0;
    if (stillHasRoe) return;
    _currencyRoe.remove(c);
    _agencyRoe.remove(c);
    _roeFieldEpoch++;
    final row = _liveRow(c);
    if (row == null) return;
    _currencyRoe[c] = row.agency;
    _agencyRoe[c] = _snapshotOf(row);
    _currencyRoeInvalid.remove(c);
  }

  /// "Use today's rates" is offered when the table is live and a
  /// currency in use is not at today's agency ROE (design 2.4).
  bool get _canUseTodaysRates {
    if (!_rateSource) return false;
    final t = _rateTable;
    if (t == null || !t.isLive) return false;
    bool differs(String c, double? roe) {
      final agency = t.agencyFor(c);
      if (agency == null) return false;
      return roe == null || rateToUnits(roe) != rateToUnits(agency);
    }

    if (differs('SAR', _roe)) return true;
    if (!_ownRoeFields) return false;
    return _ownCodesInUse.any((c) => differs(
        c, (_currencyRoe[c] ?? 0) > 0 ? _currencyRoe[c] : null));
  }

  /// "Today's agency ROE: SAR 76.50 · USD 286.50."
  String get _todaysRatesText {
    final t = _rateTable!;
    final parts = [
      for (final c in ['SAR', if (_ownRoeFields) ..._ownCodesInUse])
        if (t.agencyFor(c) != null) '$c ${formatRate(t.agencyFor(c)!)}',
    ];
    return "Today's agency ROE: ${parts.join(' · ')}. "
        'This re-prices the quotation.';
  }

  /// Sets SAR and every currency in use to today's agency ROE, takes
  /// fresh snapshots, and clears the owner's OK and the old-line state
  /// of every code it re-priced (design 2.4). Never runs by itself.
  void _useTodaysRates() {
    final t = _rateTable;
    if (t == null || !t.isLive) return;
    setState(() {
      final sar = t.rows['SAR'];
      if (sar != null) {
        _roe = sar.agency;
        _roeInvalid = false;
        _agencyRoe['SAR'] = _snapshotOf(sar);
      }
      if (_ownRoeFields) {
        for (final c in _ownCodesInUse) {
          final row = t.rows[c];
          if (row == null) continue;
          _currencyRoe[c] = row.agency;
          _agencyRoe[c] = _snapshotOf(row);
          _currencyRoeInvalid.remove(c);
          _oldLineCodes.remove(c);
          _oldCodesChanged.remove(c);
        }
      }
      _belowOk = null;
      _roeTouched = true;
      _roeTypedHere = true;
      _roeFieldEpoch++;
    });
  }

  /// The reopen banner: loading / failed / summary-only states, in
  /// plain words, above every step so it cannot be missed.
  Widget _existingBanner() {
    if (_loadingExisting) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
        child: LinearProgressIndicator(),
      );
    }
    final String? message = _existingError ??
        (_existingSummaryOnly
            ? 'This is an older record whose lines were not migrated '
                'into this system — only its summary is here, so the '
                'fields below start blank. Do not save from this '
                'screen unless you mean to replace the saved quotation.'
            : null);
    if (message == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.sm, AppSpace.md, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cc.warning.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cc.warning.withValues(alpha: .45)),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 16, color: cc.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppType.bodySmall(color: cc.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  /// The pre-fill rate for a master row: B2B quotations use the B2B rate.
  double _masterRate(MasterRow m) =>
      _clientType == QuotationClientType.b2b ? m.rateB2BAdult : m.rateB2CAdult;

  /// H2 (2026-12-06): the visa pre-fill rate for the line's own
  /// traveller kind. _masterRate always read the ADULT rate, so a
  /// Child/Infant line silently prefilled the adult price. Kind
  /// rates come from the master row (rateB2CChild etc., already
  /// loaded by the adapter); a 0/absent kind rate prefills 0 for
  /// staff to type — never a silent adult substitute. The master's
  /// child/infant rule, when set, wins over the kind field:
  /// "Free" prefills 0, "Same as adult" prefills the adult rate.
  /// "Own rate" (and an empty/unknown rule, incl. "Not available")
  /// uses the kind field as stored.
  double _visaMasterRate(MasterRow m, String category) {
    final isB2b = _clientType == QuotationClientType.b2b;
    final adult = isB2b ? m.rateB2BAdult : m.rateB2CAdult;
    final cat = category.trim().toLowerCase();
    if (cat != 'child' && cat != 'infant') return adult;
    final rule = m.childInfantRule.trim().toLowerCase();
    if (rule == 'free') return 0;
    if (rule == 'same as adult') return adult;
    if (cat == 'child') return isB2b ? m.rateB2BChild : m.rateB2CChild;
    return isB2b ? m.rateB2BInfant : m.rateB2CInfant;
  }

  /// Live pricing: the on-screen summary uses the same line-total
  /// functions as the PDF path (Phase 1 — was an all-zero pricing object).
  QuotationPricing get _pricing => liveQuotationPricing(
    hotels: _hotels,
    visas: _visas,
    transport: _transport,
    services: _services,
    roe: _roe,
    discountType: _discountType,
    discountValue: _discountValue,
    currencyRoe: _activeCurrencyRoe,
  );

  double get _received => _payments.fold(0.0, (s, p) => s + p.amountPkr);

  /// Readiness check — the checks the QUOTATION tab shows before save.
  /// Pure function in document_wiring (testable): a blank line totals 0
  /// and does NOT count as priced.
  List<({String label, bool ok})> get _readiness => [
    ...quotationReadinessChecks(
      header: _header,
      clientType: _clientType,
      hotels: _hotels,
      visas: _visas,
      transport: _transport,
      services: _services,
    ),
    // H-1/H-2/M-6: a number field holding unparseable text keeps
    // the last good value in the model — Save must stay off until
    // the operator fixes the highlighted field, never price off
    // the stale value silently.
    (
      label: 'Valid numbers (fix highlighted fields)',
      ok: !_numericBlocked,
    ),
    // Multi-currency step 1 (design 2.5): today's rates, an ROE for
    // every currency used, a currency this console offers, and the
    // owner's OK below the agency ROE — for a rate-table source only.
    ..._rateChecks,
    // S1-01: the reopen banner always SAID "do not save over this
    // quotation until it loads" — now the gate enforces it. While
    // an existing quotation is still loading, after its load
    // failed, or when only a Sheets summary exists (lines not
    // loaded here), Save stays off so one tap cannot gut the
    // saved record with blank/partial lines.
    (
      label: 'Saved quotation finished loading',
      ok: !_loadingExisting &&
          _existingError == null &&
          !_existingSummaryOnly,
    ),
    // H1 (2026-12-06): a hotel stay whose check-out is not after
    // check-in must never save. Nights clamp to 0 in the model so
    // money can no longer go negative, but the dates themselves
    // are still wrong — Save stays off until staff fix the stay.
    (
      label: 'Hotel line: check-out must be after check-in',
      ok: !_hotels.any(hotelLineDatesInvalid),
    ),
  ];

  bool get _ready => _readiness.every((r) => r.ok);

  /// Plain-words reason Save is off, or null when it is on.
  String? get _saveHint {
    if (_ready) return null;
    final missing = _readiness
        .where((r) => !r.ok)
        .map((r) => r.label)
        .join(', ');
    return 'To save, still needed: $missing.';
  }

  /// M4 (2026-12-06): the Valid Until carried when the header has
  /// none yet — quotation date + 3 days, matching the server
  /// expiry derivation (quotationValidUntil in
  /// functions/quotation-native.js). An existing value (a reopened
  /// quotation) always wins. Server expiry behaviour is unchanged.
  DateTime _defaultValidUntil() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 3));
  }

  /// The draft Save sends to the adapter (contract JSON shape).
  /// C1 fix (2026-12-06): pass the live [_status] — omitting it made
  /// every save send "Draft", silently resetting Sent/Confirmed
  /// quotations on any edit-and-save. New quotations start at Draft
  /// (header default), so they still save as Draft.
  /// M4 (2026-12-06): carry Valid Until on the header — the
  /// existing value when the quotation already has one, else
  /// [_defaultValidUntil]. Without it the draft never carried the
  /// field and every PDF printed a dash for VALID UNTIL.
  QuotationDraft _draft() => QuotationDraft(
    type: _type,
    clientType: _clientType,
    header: _header.copyWith(
      validUntil: _header.validUntil ?? _defaultValidUntil(),
    ),
    hotels: List.of(_hotels),
    visas: List.of(_visas),
    transport: List.of(_transport),
    services: List.of(_services),
    payments: List.of(_payments),
    roe: _roe,
    discountType: _discountType,
    discountValue: _discountValue,
    theme: _theme,
    language: _language,
    preparedBy: widget.viewer.name,
    status: _status,
    // Multi-currency step 1 (design 2.5): the codes in use only (none
    // in the sheet engine), the snapshots of SAR and the codes in use,
    // and the owner's OK.
    currencyRoe: _activeCurrencyRoe,
    agencyRoe: {
      for (final c in ['SAR', ..._activeCurrencyRoe.keys])
        if (_agencyRoe[c] != null) c: _agencyRoe[c]!,
    },
    belowAgencyOk: _belowOk,
  );

  /// Save through the adapter. On success the real MFLY- number shows;
  /// on failure the honest error shows and nothing is claimed saved.
  /// Save through the adapter. On success the real MFLY- number shows;
  /// on failure the honest error shows and nothing is claimed saved.
  /// [retryNo] reuses a number issued by a failed save (contract M-4):
  /// the adapter skips `next` and upserts with the SAME number.
  Future<void> _save({String? retryNo}) async {
    if (!_ready || _saving) return;
    setState(() {
      _saving = true;
      _saveStage = QuotationSaveStage.saving;
      _saveError = null;
      _retryNumber = null;
    });
    _startBusyTimer();
    try {
      // Multi-currency step 1 (design 2.4): a quotation with no number
      // reads the rates again first. When they changed since the
      // builder read them, the snapshots are re-taken and the gate is
      // checked again before anything is sent; if this read fails, the
      // table already loaded is used.
      final adapter = widget.adapter;
      if (adapter is RateTableSource && _header.quotationNo.isEmpty) {
        RateTable? fresh;
        try {
          fresh = await (adapter as RateTableSource).readRateTable();
        } catch (_) {
          fresh = null;
        }
        if (!mounted) return;
        final had = _rateTable;
        if (fresh != null &&
            (had == null ||
                fresh.version != had.version ||
                fresh.firstRatesAt != had.firstRatesAt)) {
          final table = fresh;
          setState(() {
            _rateTable = table;
            _ratesError = null;
            _retakeSnapshots();
          });
        }
        if (!_ready) {
          setState(() {
            _saving = false;
            _saveStage = null;
          });
          await _showSaveBlockedDialog();
          return;
        }
      }
      final result = await widget.adapter.saveQuotation(
        _draft(),
        // Edit-in-place (2026-12-06): when this builder holds an
        // already-numbered quotation (reopened, or saved once this
        // session — _header.quotationNo is stamped on save), pass its
        // number so the server upserts the SAME record. Without it
        // every edit-save issued a fresh number and forked the
        // quotation (0374 → 0375 in staging verification).
        retryQuotationNo: retryNo ??
            (_header.quotationNo.isNotEmpty ? _header.quotationNo : null),
        onStage: (stage) {
          if (mounted) setState(() => _saveStage = stage);
        },
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveStage = null;
        _saved = result;
        _retryNumber = null;
        _header = _header.copyWith(quotationNo: result.quotationNo);
      });
      // E-13: what is on screen is now what is saved.
      _markClean();
      // The draft is a real quotation now: drop the autosave slot
      // and tell the list so its row updates without a blank reload
      // (Phase 2, item 7).
      _finishAutosave();
      widget.onSaved?.call(_draft(), result);
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveStage = null;
        _saveError = e.message;
        // Only an `upsert_failed` failure carries a number to retry.
        _retryNumber = e.code == 'upsert_failed' ? e.issuedNumber : null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveStage = null;
        // M-12: keep the real reason — "nothing was saved" alone
        // leaves the desk (and support) with nothing to act on.
        _saveError =
            'Could not save this quotation. Nothing was saved. '
            'Reason: ${_plainReason(e)}';
        _retryNumber = null;
      });
    } finally {
      _stopBusyTimer();
    }
  }

  /// Save entry point for every Save control (sticky bar, app-bar
  /// menu, Ctrl+S / Ctrl+Enter). Owner order 2026-12-07: a blocked
  /// save must ALWAYS answer — a greyed-out button that does
  /// nothing on tap is not an answer. When the quotation is not
  /// ready this shows the popup naming exactly what is missing
  /// instead of saving; only a save actually in flight stays
  /// untappable. The gates themselves are unchanged — [_save] still
  /// refuses a not-ready quotation.
  Future<void> _saveOrExplain() async {
    if (_saving) return;
    if (!_ready) {
      await _showSaveBlockedDialog();
      return;
    }
    await _save();
  }

  /// Popup shown when Save is tapped but the quotation is not ready
  /// yet. Lists EVERY missing/invalid item from the same [_readiness]
  /// list the amber hint is built from, so the dialog and the hint
  /// can never disagree. Each item is tappable and jumps to the
  /// step/field that owns it; the one item with nowhere to jump to
  /// (a quotation still loading) says so instead of pretending.
  Future<void> _showSaveBlockedDialog() async {
    final missing = _readiness.where((r) => !r.ok).toList();
    if (missing.isEmpty) return;
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: cc.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: cc.warning.withValues(alpha: .14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.warning_amber_outlined,
                        size: 22,
                        color: cc.warning,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Cannot save yet',
                        style: AppType.h2(color: cc.textPrimary).copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'These are still missing — tap one to go to it.',
                  style: AppType.body(color: cc.textSecondary),
                ),
                const SizedBox(height: 12),
                for (final item in missing)
                  _blockedSaveRow(dlgCtx, item.label),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => Navigator.of(dlgCtx).pop(),
                    child: const Text('Close'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// One row of the blocked-save popup. Tappable when the item has
  /// a field to jump to; the loading item has none, so it shows its
  /// wait note instead of an arrow.
  Widget _blockedSaveRow(BuildContext dlgCtx, String label) {
    final jumpable = label != 'Saved quotation finished loading';
    final row = Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cc.warning.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.warning.withValues(alpha: .30)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline, size: 18, color: cc.warning),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
                if (!jumpable)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Wait a moment, then tap Save again.',
                      style: AppType.bodySmall(color: cc.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
          if (jumpable) ...[
            const SizedBox(width: 8),
            Icon(Icons.arrow_forward, size: 16, color: cc.warning),
          ],
        ],
      ),
    );
    if (!jumpable) return row;
    return InkWell(
      onTap: () {
        Navigator.of(dlgCtx).pop();
        _jumpToMissing(label);
      },
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: row,
    );
  }

  /// H3 (2026-12-07): create an invoice from this quotation.
  /// Only for a SAVED quotation with nothing unsaved on screen —
  /// the invoice must carry the saved figures (frozen rates + ROE),
  /// never half-typed edits the desk has not committed. Opens the
  /// existing invoice editor prefilled; staff review and press
  /// Save there. Nothing posts from here.
  Future<void> _createInvoice() async {
    final no = _header.quotationNo;
    if (no.isEmpty) {
      showRootSnack(
          'Save the quotation first — an invoice is built from the '
          'saved quotation.',
          error: true);
      return;
    }
    if (_loadingExisting || _saving) {
      showRootSnack('Wait for the quotation to finish loading first.',
          error: true);
      return;
    }
    if (_numericBlocked) {
      showRootSnack(
          'Fix the highlighted amounts first — an invoice cannot be '
          'built from figures that do not parse.',
          error: true);
      return;
    }
    if (_hasUnsavedEdits) {
      showRootSnack(
          'You have unsaved changes. Save the quotation first, then '
          'create the invoice so the amounts match the saved '
          'quotation.',
          error: true);
      return;
    }
    final prefill =
        quotationToInvoicePrefill(_draft(), quotationNo: no);
    if (prefill.items.isEmpty) {
      showRootSnack(
          'This quotation has no priced lines — there is nothing '
          'to invoice.',
          error: true);
      return;
    }
    await showInvoiceEditor(
      context,
      ProviderScope.containerOf(context),
      partyType: prefill.partyType,
      prefillName: prefill.customerName,
      prefillPhone: prefill.phone,
      prefillDept: prefill.dept,
      prefillEmail: prefill.email,
      prefillAgency: prefill.agencyName,
      prefillCategory: prefill.serviceCategory,
      prefillDiscountPkr: prefill.discountPkr,
      prefillNotes: prefill.notes,
      prefillItems: prefill.items,
    );
  }

  /// Change the quotation's status through the adapter. A confirmed
  /// status creates the booking (MFLY-BKG-…); the result carries it.
  Future<void> _changeStatus() async {
    final no = _header.quotationNo;
    if (no.isEmpty) {
      setState(() => _statusError =
          'Save the quotation first — a status needs its MFLY number.');
      return;
    }
    if (_statusBusy) return;
    // S1-01: the loaded status lands with hydration — changing it
    // mid-load would act on a stale value.
    if (_loadingExisting) {
      setState(() => _statusError =
          'Wait for the saved quotation to finish loading first.');
      return;
    }
    // S1-08: re-submitting the current status does nothing useful.
    if (_newStatus == _status) {
      setState(() => _statusError =
          'This quotation is already ${_status.label}.');
      return;
    }
    // S1-08: name the consequence before it happens — a confirmed
    // status creates the booking, a cancellation ends the quotation.
    if (_newStatus.isConfirmedFamily && !_status.isConfirmedFamily) {
      final ok = await confirmDialog(context,
          title: 'Create booking?',
          message: 'Setting this quotation to ${_newStatus.label} '
              'creates its booking (MFLY-BKG-…) for '
              '${_header.customer.isEmpty ? 'this customer' : _header.customer}. '
              'Continue?',
          confirmLabel: 'Create booking',
          destructive: false);
      if (!ok || !mounted) return;
    } else if (_newStatus == QuotationStatus.cancelled) {
      final ok = await confirmDialog(context,
          title: 'Cancel quotation?',
          message: 'Cancel quotation $no? It will no longer be a '
              'live quotation for '
              '${_header.customer.isEmpty ? 'this customer' : _header.customer}.',
          confirmLabel: 'Cancel quotation');
      if (!ok || !mounted) return;
    }
    setState(() {
      _statusBusy = true;
      _statusError = null;
      _statusResult = null;
    });
    try {
      final result = await widget.adapter.changeStatus(
        quotationNo: no,
        status: _newStatus,
      );
      if (!mounted) return;
      setState(() {
        _statusBusy = false;
        _statusResult = result;
        _status = result.status;
        _newStatus = result.status;
        _header = _header.copyWith(status: result.status);
      });
      // The status leg is saved server-side — it is not an unsaved
      // edit for the E-13 guard.
      _markClean();
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      setState(() {
        _statusBusy = false;
        _statusError = e.message;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusBusy = false;
        _statusError =
            'Could not change the status. Nothing changed. '
            'Reason: ${_plainReason(e)}';
      });
    }
  }

  /// Ensures the document renderers' fonts + logos are loaded, then
  /// applies the settings-driven logo override when the admin set a
  /// `logoUrl`. Called once per export; `DocPdfFonts.init` is idempotent
  /// in practice (re-init reloads — cheap enough for a per-export call,
  /// and it keeps the override fresh if the admin changed the URL).
  static bool _fontsReady = false;

  Future<void> _ensurePdfFonts(Map<String, dynamic>? settings) async {
    if (!_fontsReady) {
      try {
        await DocPdfFonts.init(
          (name) => rootBundle
              .load('assets/pdf/$name')
              .then((d) => d.buffer.asUint8List()),
        );
      } catch (_) {
        // The brand font assets ARE bundled (pubspec lists
        // assets/pdf/), but init can still fail on a given device
        // or deploy. Fall back to the pdf package's built-in fonts
        // exactly like the adapter's save path does
        // (_ensureRenderFonts): a failed font load must never fail
        // a document action, and preview/print/download then render
        // with the same fonts as the stored PDF.
        //
        // Said once per session, like the adapter: a silent
        // fallback renders Urdu in Helvetica (no Arabic glyphs)
        // and nobody finds out until a customer does (audit M-9).
        if (!DocPdfFonts.fallbackWarned) {
          DocPdfFonts.markFallbackWarned();
          showRootSnack(
              'Brand fonts could not be loaded, so PDFs are using '
              'fallback fonts. Urdu text may not render correctly.',
              error: true);
        }
      }
      _fontsReady = true;
    }
    // Note: live DocPdfFonts has no logo-override API; the bundled
    // lockups loaded by init() are used. (A settings-driven logoUrl
    // override needs a DocPdfFonts API that does not exist on live.)
  }

  /// Renders the current draft's quotation PDF locally and returns
  /// (bytes, title). ONE language source of truth (Console UX Phase
  /// 1, item 2): the Step 7 picker ([_language]) — the same language
  /// the stored PDF uses, so previewed, printed, downloaded and
  /// stored documents can never silently differ. The choice is also
  /// remembered for the other screens' print-language dialogs.
  Future<(Uint8List, String)> _renderQuotationBytes() async {
    PrintLanguagePreference.remember(_language);
    final settings = await mfDocSettings();
    await _ensurePdfFonts(settings);
    final company = const DocumentCompany();
    final sections = buildQuotationSections(
      hotels: _hotels,
      visas: _visas,
      transport: _transport,
      services: _services,
      roe: _roe,
      currencyRoe: _activeCurrencyRoe,
    );
    final pricing = buildQuotationPricing(
      hotels: _hotels,
      visas: _visas,
      transport: _transport,
      services: _services,
      roe: _roe,
      discountType: _discountType,
      discountValue: _discountValue,
      payments: _payments,
      currencyRoe: _activeCurrencyRoe,
    );
    final doc = QuotationDocument.fromBuilder(
      theme: _theme,
      language: _language,
      company: company,
      type: _type,
      // M4 (2026-12-06): same Valid Until the save carries, so a
      // preview/download before saving prints the date too.
      header: _header.copyWith(
        validUntil: _header.validUntil ?? _defaultValidUntil(),
      ),
      pricing: pricing,
      sections: sections,
      terms: loadQuotationTerms(settings, _language),
      included: loadIncluded(settings),
      excluded: loadExcluded(settings),
      journeyTitle: _journeyTitle(),
      journeyRoute: _journeyRoute(),
    );
    final bytes = await renderQuotationPdf(doc);
    final title =
        '${doc.quotationNo.isEmpty ? 'quotation' : doc.quotationNo}-${_header.customer}';
    return (bytes, title);
  }

  /// Renders the price-free voucher preview locally and returns
  /// (bytes, title). The voucher carries no issued number yet, so
  /// the document is a preview by construction and renders with the
  /// "PREVIEW — NOT ISSUED" band (item 17). Same language truth as
  /// the quotation (item 2).
  Future<(Uint8List, String)> _renderVoucherBytes() async {
    PrintLanguagePreference.remember(_language);
    final settings = await mfDocSettings();
    await _ensurePdfFonts(settings);
    final company = const DocumentCompany();
    final sections = buildVoucherSections(
      hotels: _hotels,
      visas: _visas,
      transport: _transport,
      services: _services,
      roe: _roe,
    );
    final doc = VoucherDocument.issue(
      theme: _theme,
      language: _language,
      company: company,
      // Voucher numbers are issued by the web app under its lock; a
      // builder preview carries no number yet.
      voucherNo: '',
      scope: _voucherScope(),
      customer: _header.customer,
      adults: _header.adults,
      children: _header.children,
      infants: _header.infants,
      takeOff: _header.takeOff,
      returnDate: _header.returnDate,
      preparedBy: _header.preparedBy,
      sections: sections,
    );
    final bytes = await renderVoucherPdf(doc);
    final title =
        'voucher-${_header.customer.isEmpty ? 'draft' : _header.customer}';
    return (bytes, title);
  }

  /// H-1: while a number field holds unparseable text, the model
  /// still carries the last good value — a document rendered now
  /// would silently price off it. Every document action checks
  /// this first and says why it stopped.
  ///
  /// S1-01: the same gate covers hydration — a document rendered
  /// from a half-loaded (or summary-only) reopen would print
  /// blank lines as if they were the quotation.
  bool _documentBlocked(ScaffoldMessengerState messenger) {
    if (_loadingExisting ||
        _existingError != null ||
        _existingSummaryOnly) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Wait for the saved quotation to finish loading — a '
            'document made now would not be the saved quotation.',
          ),
        ),
      );
      return true;
    }
    if (!_numericBlocked) return false;
    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Fix the highlighted number fields first — the document '
          'would use the old values.',
        ),
      ),
    );
    return true;
  }

  /// Multi-currency step 1 (design 2.5): the quotation documents render
  /// the live builder state and print a reopened quotation with its
  /// number, so they wait for the same rate items as Save, each with its
  /// own sentence. Vouchers carry no amounts and never wait for them.
  bool _quotationRatesBlocked(ScaffoldMessengerState messenger) {
    final missing = {
      for (final r in _rateChecks)
        if (!r.ok) r.label,
    };
    final String? reason;
    if (missing.contains(_ratesLoadedLabel)) {
      reason = "Wait for today's rates to load — until then the ROE "
          'cannot be set or checked against the agency ROE.';
    } else if (missing.contains(_everyRoeLabel) ||
        missing.contains(_offeredLabel)) {
      reason = 'Type the ROE for every currency first — the document '
          'would count those lines as riyals.';
    } else if (missing.contains(_ownerOkLabel)) {
      reason = 'This ROE is below the agency ROE and the owner has not '
          'approved it — the document would quote it. Use the agency '
          'ROE, or ask the owner to approve it.';
    } else if (missing.contains(_ownerOkOwnLabel)) {
      reason = 'Tick the approval under the ROE first — the document '
          'would quote an ROE below the agency ROE.';
    } else {
      reason = null;
    }
    if (reason == null) return false;
    messenger.showSnackBar(SnackBar(content: Text(reason)));
    return true;
  }

  /// S1-05: one render at a time. A second document tap while a
  /// render is running no-ops (the "Preparing…" snack is already
  /// explaining) instead of double-rendering and double-downloading.
  Future<void> _runDocument(Future<void> Function() body) async {
    if (_pdfBusy) return;
    _pdfBusy = true;
    try {
      await body();
    } finally {
      _pdfBusy = false;
    }
  }

  /// Export PDF — the wired path the audit found missing. Renders the
  /// current draft locally and downloads the file. Routed through
  /// the one guarded runner: "Preparing…" while it renders, one
  /// plain-words message on failure — the old local catch
  /// double-reported with deliverPdf's own message and mislabelled
  /// a download failure as a build failure.
  Future<void> _exportPdf() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_documentBlocked(messenger)) return;
    if (_quotationRatesBlocked(messenger)) return;
    await _runDocument(() => runPdfGuarded(() async {
          final (bytes, title) = await _renderQuotationBytes();
          await deliverPdf(bytes, title);
        }));
  }

  /// Preview PDF — renders the current draft locally and opens it in
  /// a new tab (Console UX Phase 1, item 1: `previewPdf` existed but
  /// no console screen called it).
  Future<void> _previewPdf() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_documentBlocked(messenger)) return;
    if (_quotationRatesBlocked(messenger)) return;
    await _runDocument(() => runPdfGuarded(() async {
          final (bytes, title) = await _renderQuotationBytes();
          await previewPdf(bytes, title);
        }));
  }

  /// Print PDF — renders the current draft locally and sends it to
  /// the print dialog (item 1: `printPdf` had zero callers).
  Future<void> _printPdf() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_documentBlocked(messenger)) return;
    if (_quotationRatesBlocked(messenger)) return;
    await _runDocument(() => runPdfGuarded(() async {
          final (bytes, title) = await _renderQuotationBytes();
          await printPdf(bytes, title);
        }));
  }

  /// Preview voucher — price-free by construction. Builds the
  /// voucher from the builder's lines with amounts stripped (the
  /// issue guard throws if any amount slips through) and opens the
  /// preview in a new tab.
  Future<void> _previewVoucher() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_documentBlocked(messenger)) return;
    await _runDocument(() => runPdfGuarded(() async {
          final (bytes, title) = await _renderVoucherBytes();
          await previewPdf(bytes, title);
        }, label: 'voucher'));
  }

  /// Print voucher — same price-free preview document, sent to the
  /// print dialog. (Before Phase 1 this button downloaded the file;
  /// the label now says what it does, and Preview covers the
  /// open-in-tab path.)
  Future<void> _printVoucher() async {
    final messenger = ScaffoldMessenger.of(context);
    if (_documentBlocked(messenger)) return;
    await _runDocument(() => runPdfGuarded(() async {
          final (bytes, title) = await _renderVoucherBytes();
          await printPdf(bytes, title);
        }, label: 'voucher'));
  }

  /// The voucher scope follows the quotation type: a full package gets a
  /// FULL voucher; single-block types map to their block's scope.
  VoucherScope _voucherScope() {
    switch (_type) {
      case QuotationType.umrahFullPackage:
      case QuotationType.tourPackage:
      case QuotationType.customOther:
        return VoucherScope.full;
      case QuotationType.hotel:
        return VoucherScope.hotel;
      case QuotationType.umrahVisa:
      case QuotationType.visitVisa:
        return VoucherScope.visa;
      case QuotationType.transportZiyarat:
        return VoucherScope.transport;
      case QuotationType.airTicket:
        return VoucherScope.flight;
    }
  }

  String _journeyTitle() {
    final days = _header.tripDays;
    final pax = _header.totalPax;
    final bits = <String>[];
    if (days != null) bits.add('$days days');
    if (pax > 0) bits.add('$pax travellers');
    return bits.join(' · ');
  }

  String _journeyRoute() {
    // Route is derived from the transport lines when present.
    final routes = _transport
        .map((t) => t.route)
        .where((r) => r.isNotEmpty)
        .toList();
    return routes.isEmpty ? '' : routes.first;
  }

  /// Per-step rail states (Phase 2, item 10) — display only; the
  /// save gate ([_readiness]) is untouched. Aligned with [_steps]:
  /// customer, then each visible block, then price, then review.
  List<QuotationStepState> _stepStates() => [
        customerStepState(header: _header, clientType: _clientType),
        if (_type.showsHotels) hotelsStepState(_hotels),
        if (_type.showsVisas) visasStepState(_visas),
        if (_type.showsTransport) transportStepState(_transport),
        if (_type.showsOther) servicesStepState(_services),
        priceStepState(
          hotels: _hotels,
          visas: _visas,
          transport: _transport,
          services: _services,
        ),
        reviewStepState(_readiness),
      ];

  /// Step index of a line block in [_steps] order (customer first,
  /// then each visible block, then price, then review). Used only
  /// to aim the save-hint jump at the step that owns a field.
  int _stepIndexForBlock(String block) {
    var i = 1; // after Type & customer
    if (_type.showsHotels) {
      if (block == 'hotel') return i;
      i++;
    }
    if (_type.showsVisas) {
      if (block == 'visa') return i;
      i++;
    }
    if (_type.showsTransport) {
      if (block == 'trn') return i;
      i++;
    }
    if (_type.showsOther) {
      if (block == 'svc') return i;
      i++;
    }
    return i; // Price summary
  }

  /// Save-hint tap (slice-09 §2.3 change 3): jump to the step that
  /// owns the first missing/invalid item. Navigation only —
  /// validity and the save gate are read, never changed.
  void _jumpToFirstMissing() {
    final missing =
        _readiness.where((r) => !r.ok).map((r) => r.label).toList();
    if (missing.isEmpty) return;
    _jumpToMissing(missing.first);
  }

  /// Jump to the step/field that owns one readiness [label] — the
  /// same target the blocked-save popup uses for its tappable rows,
  /// so hint tap and popup tap always land in the same place.
  /// Customer name, pax, dates and the B2B agent fields all live on
  /// the first step. A line field lives in that line's popup, so the
  /// bad number (or the bad hotel dates) opens right in front of
  /// staff. 'Saved quotation finished loading' has nowhere to jump
  /// to — the operator waits, then taps Save again.
  void _jumpToMissing(String label) {
    if (label == 'Saved quotation finished loading') return;
    int? target;
    String? fieldKey;
    if (label == 'Valid numbers (fix highlighted fields)') {
      if (_invalidNumFields.isNotEmpty) {
        fieldKey = _invalidNumFields.first;
        target = _stepIndexForBlock(fieldKey.split('-').first);
      } else if (_roeInvalid || _discountInvalid) {
        target = _stepIndexForBlock('price');
      } else {
        target = _stepIndexForBlock('price');
      }
    } else if (label == 'Hotel line: check-out must be after check-in') {
      target = _stepIndexForBlock('hotel');
      final bad = _hotels.indexWhere(hotelLineDatesInvalid);
      if (bad >= 0 && bad < _hotelKeys.length) {
        fieldKey = 'hotel-${_hotelKeys[bad]}';
      }
    } else if (label == _ratesLoadedLabel ||
        label == _everyRoeLabel ||
        label == _offeredLabel ||
        label == _ownerOkLabel ||
        label == _ownerOkOwnLabel) {
      // Multi-currency step 1: the ROE fields, their sentences, "Try
      // again" and the owner's tick live on the price summary.
      target = _stepIndexForBlock('price');
    } else if (label == 'At least one priced line') {
      // First visible line block owns "priced line".
      target = _stepIndexForBlock(_type.showsHotels
          ? 'hotel'
          : _type.showsVisas
              ? 'visa'
              : _type.showsTransport
                  ? 'trn'
                  : 'svc');
    } else {
      target = 0;
    }
    if (target != null && target != _step) {
      setState(() => _step = target!);
    }
    // A line field lives in that line's popup now: open it so the
    // bad number is right in front of staff.
    if (fieldKey != null) {
      final parts = fieldKey.split('-');
      if (parts.length >= 2) {
        final key = int.tryParse(parts[1]);
        if (key != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            switch (parts[0]) {
              case 'hotel':
                final hi = _hotelKeys.indexOf(key);
                if (hi >= 0) _editHotelLine(hi);
              case 'visa':
                final vi = _visaKeys.indexOf(key);
                if (vi >= 0) _editVisaLine(vi);
              case 'trn':
                final ti = _transportKeys.indexOf(key);
                if (ti >= 0) _editTransportLine(ti);
              case 'svc':
                final si = _serviceKeys.indexOf(key);
                if (si >= 0) _editServiceLine(si);
            }
          });
          return;
        }
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_contentScrollCtrl.hasClients) {
        _contentScrollCtrl.animateTo(
          0,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// "Autosaved 14:32" chip for the app bar (mock: "Saved just now ·
  /// Autosave on"). Only on new quotations — a saved record needs no
  /// autosave promise.
  Widget _autosaveChip() {
    if (!_autosaveEnabled) return const SizedBox.shrink();
    final at = _autosavedAt;
    // E-10: after a refused write the chip stops promising.
    final label = _autosaveUnavailable
        ? 'Autosave unavailable'
        : at == null
            ? 'Autosave on'
            : 'Autosaved ${at.hour.toString().padLeft(2, '0')}:'
                '${at.minute.toString().padLeft(2, '0')}';
    // The chip rides the builder's quiet bar (cc.surface), so it is
    // a mist pill with the palette's own tones: dark green/amber on
    // the light bar by day, the lightened pair on the dark bar at
    // night. White lettering here would vanish on the light bed.
    final chipTone = _autosaveUnavailable ? cc.warning : cc.success;
    return Padding(
      padding: const EdgeInsets.only(right: AppSpace.sm),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.pill),
            border: Border.all(color: cc.line),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                  _autosaveUnavailable
                      ? Icons.cloud_off_outlined
                      : Icons.cloud_done_outlined,
                  size: 14,
                  color: chipTone),
              const SizedBox(width: 5),
              Text(
                label,
                style: AppType.bodySmall(color: cc.textSecondary)
                    .copyWith(fontWeight: FontWeight.w600, fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// B5 sticky summary (spec §4.3): the quotation at a glance —
  /// service, customer, pax, validity, NET TOTAL, autosave state —
  /// beside the step content on wide screens, after it on narrow
  /// ones. Display + navigation only: Continue mirrors the action
  /// bar's Next, Save draft forces the autosave tick now. Nothing
  /// is priced, numbered or saved from here.
  ///
  /// Layout restructure (slice-09 §2.3 change 1): the panel is a
  /// raised (e2) sticky surface. In [pinned] mode (wide layout)
  /// only the title/KV block may scroll, and only when the panel
  /// is too short for it — the NET TOTAL block and actions below
  /// the divider never scroll away. In flow mode (narrow layout,
  /// inside the page scroll) the same two blocks stack plainly.
  Widget _summaryPanel({required bool isLast, bool pinned = false}) {
    // Premium v2: the summary is the screen's signature surface —
    // a dark receipt in the logo's own navy→blue gradient
    // (AppColors, so it stays navy in both brightnesses, exactly
    // like the NET band it replaces). White on its lightest stop
    // (ink500) measures 9.92:1; the gold300 eyebrow 5.05:1.
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: AppColors.lineOnDark),
        boxShadow: AppShadows.e3,
      ),
      child: pinned
          ? Column(
              // Actions pin at the foot; only the facts + money
              // scroll when the rail is short — Continue / Save
              // draft can never hide below a fold (2026-12-06).
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _summaryTop(),
                        _summaryMoney(),
                      ],
                    ),
                  ),
                ),
                _summaryActions(isLast: isLast),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _summaryTop(),
                _summaryBottom(isLast: isLast),
              ],
            ),
    );
  }

  /// Summary title + label/value rows (the only part allowed to
  /// scroll inside a pinned panel, and only on overflow).
  Widget _summaryTop() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.receipt_long_outlined,
                size: 18, color: AppColors.gold300),
            const SizedBox(width: 8),
            Text('Summary',
                style: AppType.h3(color: Colors.white)
                    .copyWith(fontSize: 17, fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: AppSpace.smd),
        _summaryKv('Service', _type.label),
        _summaryKv(
          'Customer',
          _header.customer.trim().isEmpty
              ? '—'
              : _header.customer.trim(),
        ),
        _summaryKv(
          'Pax',
          '${_header.totalPax} (${_header.adults}A / '
          '${_header.children}C / ${_header.infants}I)',
        ),
        _summaryKv('Valid until', '3 days from the save date'),
      ],
    );
  }

  /// Summary NET TOTAL block + autosave state — the money staff
  /// watch while pricing. Actions live in [_summaryActions].
  Widget _summaryMoney() {
    final p = _pricing;
    final at = _autosavedAt;
    // Design 2.10: no NET while a total waits for an ROE.
    final waiting = _ratesWaiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpace.md),
        // Receipt divider: a dashed-feel rule between the facts
        // and the money, the way a printed receipt separates them.
        Row(
          children: [
            for (var i = 0; i < 24; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Container(
                  height: 1.5,
                  color: Colors.white.withValues(alpha: .28),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppSpace.md),
        // The one bold moment of the screen: the money staff watch
        // while pricing, set huge in white tabular type on the
        // receipt's navy gradient (the card IS the band now —
        // premium v2). Eyebrow gold300: 5.05:1 at the gradient's
        // lightest stop (ink500), 7.6:1 on ink800.
        Text(
          'NET TOTAL',
          style: AppType.eyebrow(color: AppColors.gold300)
              .copyWith(fontSize: 11, letterSpacing: 1.6),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            waiting ? '—' : rs(p.netTotalPkr.round()),
            softWrap: false,
            style: AppType.price(color: Colors.white).copyWith(fontSize: 36),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          waiting
              ? _waitingSentences.first
              : 'NET (SAR) ${_grouped(p.netTotalSar)} · ROE $_roe',
          style: AppType.bodySmall(
              color: Colors.white.withValues(alpha: .78)),
        ),
        if (_autosaveEnabled) ...[
          const SizedBox(height: AppSpace.smd),
          Row(
            children: [
              Icon(Icons.cloud_done_outlined,
                  size: 14,
                  color: _autosaveUnavailable
                      ? ConsoleDark.warning
                      : ConsoleDark.success),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  _autosaveUnavailable
                      ? 'Draft autosave unavailable on this device'
                      : at == null
                          ? 'Draft autosave on'
                          : 'Draft autosaved · '
                              '${at.hour.toString().padLeft(2, '0')}:'
                              '${at.minute.toString().padLeft(2, '0')}',
                  style: AppType.bodySmall(
                          color: _autosaveUnavailable
                              ? ConsoleDark.warning
                              : ConsoleDark.success)
                      .copyWith(fontWeight: FontWeight.w600, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.sm),
        Text(
          'Rates + ROE freeze on save — later master changes never '
          're-price this quotation.',
          style: AppType.bodySmall(
              color: Colors.white.withValues(alpha: .62)),
        ),
      ],
    );
  }

  /// Continue + Save draft — pinned at the panel foot in the rail so
  /// the actions are always reachable however short the rail is
  /// (2026-12-06: whole-panel scroll hid them below the fold).
  Widget _summaryActions({required bool isLast}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: AppSpace.md),
        if (!isLast)
          SizedBox(
            width: double.infinity,
            child: GradientPrimaryButton(
              label: 'Continue',
              icon: Icons.arrow_forward,
              expand: true,
              onPressed: () => setState(() => _step++),
            ),
          ),
        if (_autosaveEnabled) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: BorderSide(
                    color: Colors.white.withValues(alpha: .55), width: 1.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
              ),
              // S1-15: an explicit press always answers — saved,
              // nothing new, blocked by the restore offer, or
              // storage refused.
              onPressed: _saving
                  ? null
                  : () {
                      if (_restoreOffer != null) {
                        showRootSnack(
                            'Restore or discard the autosaved draft '
                            'offered above first — saving now would '
                            'replace it.',
                            error: true);
                        return;
                      }
                      final wrote = _autosaveTick();
                      if (wrote) {
                        showRootSnack('Draft saved.');
                      } else if (_autosaveUnavailable) {
                        showRootSnack(
                            'Draft could not be stored on this '
                            'device — browser storage is unavailable.',
                            error: true);
                      } else {
                        showRootSnack(
                            'Nothing new to save — the draft is '
                            'unchanged.');
                      }
                    },
              icon: const Icon(Icons.save_outlined, size: 16),
              label: const Text('Save draft'),
            ),
          ),
        ],
      ],
    );
  }

  /// Money block + actions as one column (stacked layout, where the
  /// page itself scrolls).
  Widget _summaryBottom({required bool isLast}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _summaryMoney(),
        _summaryActions(isLast: isLast),
      ],
    );
  }

  /// Label/value row sized for the 320px summary panel (the step
  /// forms' _kv reserves 170px for its label, which would starve
  /// the value here). Painted for the dark receipt card: label in
  /// white at 62% (5.9:1 on the gradient's lightest stop), value
  /// full white.
  Widget _summaryKv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: AppType.bodySmall(
                  color: Colors.white.withValues(alpha: .62)),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: AppType.bodySmall(color: Colors.white)
                  .copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  /// Restore offer for an autosaved draft found on open (item 9).
  /// Restore applies it (and its step); Discard drops the slot. The
  /// offer is never applied silently.
  Widget _restoreBanner() {
    final offer = _restoreOffer;
    if (offer == null) return const SizedBox.shrink();
    final d = offer.draft;
    final who = d.header.customer.trim().isEmpty
        ? 'an unnamed customer'
        : d.header.customer.trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.smd, AppSpace.md, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.gold300, width: 1.5),
        boxShadow: AppShadows.e1,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: cc.gold100,
              shape: BoxShape.circle,
              border: Border.all(color: cc.gold200),
            ),
            child: Icon(Icons.history_outlined, size: 19, color: cc.gold700),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'You have an autosaved draft for $who '
              '(${d.type.label}, saved '
              '${autosaveAgeLabel(offer.savedAt, DateTime.now())}). '
              'Restore it, or discard it and start fresh.',
              style: AppType.bodySmall(color: cc.textPrimary)
                  .copyWith(height: 1.35),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => setState(() {
              _restoreOffer = null;
              _draftStore.clear(widget.viewer.name);
            }),
            child: const Text('Discard'),
          ),
          const SizedBox(width: 6),
          GradientPrimaryButton(
            label: 'Restore',
            height: 44,
            // E-15: restoring over typing already done in this
            // fresh builder asks first — the restore replaces it.
            onPressed: () async {
              final hasTyping = _header.customer.trim().isNotEmpty ||
                  _hotels.isNotEmpty ||
                  _visas.isNotEmpty ||
                  _transport.isNotEmpty ||
                  _services.isNotEmpty ||
                  _payments.isNotEmpty;
              if (hasTyping) {
                final ok = await confirmDialog(context,
                    title: 'Replace what you typed?',
                    message: 'Restoring the autosaved draft replaces '
                        'what you have typed in this builder so far.',
                    confirmLabel: 'Restore draft',
                    destructive: false);
                if (!ok || !mounted) return;
              }
              setState(() {
                _restoreOffer = null;
                _applyDraft(offer.draft);
                _step = offer.step;
                _lastAutosaveJson = null;
              });
              _markClean();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps();
    final step = steps[_step.clamp(0, steps.length - 1)];
    final isLast = _step == steps.length - 1;
    // E-13: leaving a saved quotation with unsaved edits asks
    // first. New quotations skip this — autosave protects them.
    return PopScope(
      canPop: _allowPop || !_hasUnsavedEdits,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final ok = await confirmDialog(context,
            title: 'Discard unsaved changes?',
            message: 'This quotation has changes that have not been '
                'saved. Leave without saving them?',
            confirmLabel: 'Discard changes');
        if (ok && mounted) {
          setState(() => _allowPop = true);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
      backgroundColor: cc.paper,
      appBar: AppBar(
        // The console's quiet bar: surface, heading ink and a
        // hairline, like the top bar of every other console screen.
        // The colours are set here and not left to the theme because
        // this screen is pushed on the root navigator, whose
        // AppBarTheme is a fixed white: at night that would be a
        // white bar on a dark page. The NET TOTAL receipt keeps the
        // navy, as this screen's one navy band.
        backgroundColor: cc.surface,
        foregroundColor: cc.ink800,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        shape: Border(bottom: BorderSide(color: cc.line)),
        title: Text(
          _header.quotationNo.isEmpty
              ? 'New quotation — ${_type.label}'
              : '${_header.quotationNo} — ${_type.label}',
          style: AppType.h3(color: cc.ink800),
        ),
        actions: [_autosaveChip(), _actionMenu()],
      ),
      // Keyboard shortcuts (Phase 2, item 15): Ctrl+S save,
      // Ctrl+Enter next/save, Ctrl+P print, Esc back. The save
      // shortcut answers the same way as the button — it saves when
      // ready, otherwise it shows what is missing. A shortcut can
      // never save what the button would refuse, and it never
      // stays silent either.
      body: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
            _saveOrExplain();
          },
          const SingleActivator(LogicalKeyboardKey.enter, control: true): () {
            if (isLast) {
              _saveOrExplain();
            } else {
              setState(() => _step++);
            }
          },
          const SingleActivator(LogicalKeyboardKey.keyP, control: true):
              _printPdf,
          const SingleActivator(LogicalKeyboardKey.escape): () {
            if (_step > 0) {
              setState(() => _step--);
            } else {
              Navigator.of(context).maybePop();
            }
          },
        },
        child: Focus(
          autofocus: true,
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    // B5 (spec §4.3): on wide screens the builder is
                    // a three-column flow — vertical step rail, step
                    // content, sticky summary. Below the breakpoint
                    // it keeps its stacked shape: horizontal rail on
                    // top, summary card after the step content. The
                    // step logic, shortcuts and action bar are the
                    // same in both shapes.
                    final wide = constraints.maxWidth >= 1150;
                    final contentScroll = SingleChildScrollView(
                      controller: _contentScrollCtrl,
                      padding: const EdgeInsets.all(AppSpace.lg),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 960),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // E2: the working surface is the raised
                              // layer of the screen — rail and page
                              // sit flat beneath it, so the eye lands
                              // on the step being worked.
                              Container(
                                key: _stepContentKey,
                                padding: const EdgeInsets.all(28),
                                decoration: BoxDecoration(
                                  color: cc.surface,
                                  borderRadius:
                                      BorderRadius.circular(AppRadius.xl),
                                  border: Border.all(color: cc.line),
                                  // e2 is the console's raised-card
                                  // shadow; the heavier rest shadow
                                  // belongs to the public pages.
                                  boxShadow: AppShadows.e2,
                                ),
                                // S1-01: while the saved record is
                                // still loading, fields do not take
                                // input — typing now would be silently
                                // overwritten when hydration lands.
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Sheet header: which step this
                                    // is, in the card itself — the
                                    // rail says it too, but the
                                    // working surface should name
                                    // its own job.
                                    Row(children: [
                                      Container(
                                        width: 46,
                                        height: 46,
                                        decoration: BoxDecoration(
                                          gradient:
                                              AppColors.inkGradient,
                                          borderRadius:
                                              BorderRadius.circular(
                                                  AppRadius.sm),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: Color(0x2E102748),
                                              blurRadius: 10,
                                              offset: Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: Icon(step.icon,
                                            size: 22,
                                            color: AppColors.gold300),
                                      ),
                                      const SizedBox(width: AppSpace.smd),
                                      Expanded(
                                        child: Text(step.title,
                                            style: AppType.h3(
                                                    color:
                                                        cc.textPrimary)
                                                .copyWith(
                                                    fontSize: 22,
                                                    fontWeight:
                                                        FontWeight.w800,
                                                    letterSpacing: -0.3)),
                                      ),
                                      Container(
                                        padding:
                                            const EdgeInsets.symmetric(
                                                horizontal: 12,
                                                vertical: 6),
                                        decoration: BoxDecoration(
                                          color: cc.gold100,
                                          borderRadius:
                                              BorderRadius.circular(
                                                  AppRadius.pill),
                                          border: Border.all(
                                              color: cc.gold200),
                                        ),
                                        child: Text(
                                          'Step ${_step + 1} of '
                                          '${steps.length}',
                                          style: AppType.bodySmall(
                                                  color: cc.gold700)
                                              .copyWith(
                                                  fontSize: 11.5,
                                                  fontWeight:
                                                      FontWeight.w700),
                                        ),
                                      ),
                                    ]),
                                    const SizedBox(height: AppSpace.md),
                                    // Gradient rule instead of a
                                    // hairline: the brand sweep
                                    // fading out is the card's one
                                    // decorative line.
                                    Container(
                                      height: 3,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            cc.gold500,
                                            cc.gold500
                                                .withValues(alpha: 0),
                                          ],
                                        ),
                                        borderRadius:
                                            BorderRadius.circular(2),
                                      ),
                                    ),
                                    const SizedBox(height: AppSpace.md),
                                    AbsorbPointer(
                                      absorbing: _loadingExisting,
                                      // Step-enter transition: fade
                                      // + 8px rise at the console's
                                      // UI token. The child is built
                                      // once per build — no second
                                      // copy of the fields is ever
                                      // mounted, so controllers and
                                      // focus are untouched.
                                      child: TweenAnimationBuilder<double>(
                                        key: ValueKey(_step),
                                        tween: Tween(begin: 0, end: 1),
                                        duration: AppMotion.uiBase,
                                        curve: Curves.easeOutCubic,
                                        builder: (context, t, child) =>
                                            Opacity(
                                          opacity: t,
                                          child: Transform.translate(
                                            offset:
                                                Offset(0, 8 * (1 - t)),
                                            child: child,
                                          ),
                                        ),
                                        child: step.content,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!wide) ...[
                                const SizedBox(height: AppSpace.md),
                                _summaryPanel(isLast: isLast),
                                const SizedBox(height: AppSpace.md),
                                // Quotation Workspace: recent work
                                // sits under the summary on narrow
                                // screens (right column on wide).
                                _recentQuotationsStrip(),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                    if (!wide) {
                      return Column(
                        children: [
                          // Custom step rail — the builder's signature.
                          // Numbered markers are legitimate here: the
                          // quotation flow is a genuine sequence where
                          // order carries information.
                          _StepRail(
                            steps: steps,
                            states: _stepStates(),
                            current: _step,
                            onTap: (i) => setState(() => _step = i),
                          ),
                          _restoreBanner(),
                          _existingBanner(),
                          Expanded(child: contentScroll),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _StepRail(
                          steps: steps,
                          states: _stepStates(),
                          current: _step,
                          onTap: (i) => setState(() => _step = i),
                          vertical: true,
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              _restoreBanner(),
                              _existingBanner(),
                              Expanded(child: contentScroll),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            0,
                            AppSpace.lg,
                            AppSpace.lg,
                            AppSpace.lg,
                          ),
                          // Slice-09 §2.3 change 1: no independent
                          // scroll around the summary — the panel
                          // pins its NET TOTAL block itself and
                          // only its KV block may scroll on
                          // overflow (see _summaryPanel pinned).
                          // Quotation Workspace: the recent strip
                          // shares this column under the summary;
                          // the summary keeps its pinned NET block
                          // because it still gets bounded height.
                          child: SizedBox(
                            width: 320,
                            child: Column(
                              children: [
                                Expanded(
                                  child: _summaryPanel(
                                      isLast: isLast, pinned: true),
                                ),
                                const SizedBox(height: AppSpace.md),
                                // Capped so the strip can never
                                // squeeze the Summary panel to zero
                                // on short rails (2026-12-06).
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxHeight: 260),
                                  child: _recentQuotationsStrip(capped: true),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
          // Slice-09 §2.3 change 2: below the wide breakpoint the
          // summary card sits after the form, so on long steps the
          // NET TOTAL scrolls out of sight exactly while pricing
          // lines are edited. This compact bar keeps the same
          // _pricing values pinned above the action bar instead.
          // Display-only — it computes nothing of its own.
          if (MediaQuery.sizeOf(context).width < 1150)
            _NetTotalBar(
              // Design 2.10: null ("—") while a total waits for an ROE.
              netTotalPkr:
                  _ratesWaiting ? null : _pricing.netTotalPkr.round(),
              netTotalSar: _pricing.netTotalSar,
              roe: _roe,
              waiting: _ratesWaiting ? _waitingSentences.first : null,
            ),
          // Sticky action bar (E2): the quotation's actions are always
          // one tap away, never scrolled out of reach.
          _ActionBar(
            canGoBack: _step > 0,
            onBack: () => setState(() => _step--),
            isLast: isLast,
            onNext: () => setState(() => _step++),
            saving: _saving,
            savingLabel: _busyLabel(_saveStage),
            // Item 10: the hint shows on EVERY step, not only the
            // last — staff learn what is missing while they can
            // still fix it in place.
            saveHint: _saveHint,
            // Slice-09 §2.3 change 3: tapping the hint jumps to
            // the step/field that is missing (navigation only).
            onSaveHintTap: _saveHint == null ? null : _jumpToFirstMissing,
            // H-3: save outcome rides the sticky bar too — a
            // Ctrl+S / app-bar save from any step must report
            // where the operator is looking, not only on the
            // last step's panel.
            saveError: _saveError,
            savedNumber: _saved?.quotationNo,
            onRetrySave: _retryNumber == null
                ? null
                : () => _save(retryNo: _retryNumber),
            // 2026-12-07: every Save tap answers — ready saves,
            // not-ready shows the popup naming what is missing.
            onSave: _saveOrExplain,
            onPreviewPdf: _previewPdf,
            onPrintPdf: _printPdf,
            onExportPdf: _exportPdf,
            onPreviewVoucher: _previewVoucher,
            onPrintVoucher: _printVoucher,
            // H3: shown only once the quotation is saved (has its
            // MFLY number) and the viewer may raise invoices.
            onCreateInvoice: _header.quotationNo.isNotEmpty &&
                    staffCan(widget.viewer, 'invoices.create')
                ? _createInvoice
                : null,
          ),
        ],
          ),
        ),
      ),
      ),
    );
  }

  /// The MavensFLY menu actions — only actions that DO something are
  /// listed. Each one calls a real handler: Save goes to the adapter;
  /// Preview opens the locally rendered document in a new tab, Print
  /// sends it to the print dialog, Download saves the file (the
  /// downloaded quotation PDF is rendered locally from this draft).
  /// The other menu items (New / Open / Duplicate / Update Status /
  /// Prepare for Print / Add service / Bookings & search) were snackbars
  /// promising a connection that does not exist; they are removed, not
  /// relabelled — a dead menu item is worse than no menu item.
  Widget _actionMenu() {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert),
      tooltip: 'Quotation actions',
      onSelected: (a) {
        switch (a) {
          case 'save':
            // S1-14 (extended 2026-12-07): the menu tap itself must
            // answer when Save is gated — it saves when ready,
            // otherwise it shows the popup naming what is missing.
            _saveOrExplain();
          case 'previewPdf':
            _previewPdf();
          case 'printPdf':
            _printPdf();
          case 'downloadPdf':
            _exportPdf();
          case 'previewVoucher':
            _previewVoucher();
          case 'printVoucher':
            _printVoucher();
        }
      },
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'save', child: Text('Save quotation')),
        PopupMenuItem(
          value: 'previewPdf',
          child: Text('Preview PDF'),
        ),
        PopupMenuItem(
          value: 'printPdf',
          child: Text('Print PDF'),
        ),
        PopupMenuItem(
          value: 'downloadPdf',
          child: Text('Download PDF'),
        ),
        PopupMenuItem(
          value: 'previewVoucher',
          child: Text('Preview voucher'),
        ),
        PopupMenuItem(
          value: 'printVoucher',
          child: Text('Print voucher'),
        ),
      ],
    );
  }

  /// The builder's steps as (title, icon, content) — the rail renders
  /// the titles + icons, the panel renders the content.
  List<({String title, IconData icon, Widget content})> _steps() {
    return [
      (
        title: 'Type & customer',
        icon: Icons.person_outline,
        content: _typeAndCustomer(),
      ),
      if (_type.showsHotels)
        (title: 'Hotels', icon: Icons.hotel_outlined, content: _hotelBlock()),
      if (_type.showsVisas)
        (title: 'Visas', icon: Icons.badge_outlined, content: _visaBlock()),
      if (_type.showsTransport)
        (
          title: 'Transport & Ziyarat',
          icon: Icons.directions_bus_outlined,
          content: _transportBlock(),
        ),
      if (_type.showsOther)
        (
          title: 'Flights / Tours / Other',
          icon: Icons.flight_outlined,
          content: _serviceBlock(),
        ),
      (
        title: 'Price summary',
        icon: Icons.payments_outlined,
        content: _priceSummary(),
      ),
      (
        title: 'Payments & review',
        icon: Icons.receipt_long_outlined,
        content: _paymentsAndReview(),
      ),
    ];
  }

  // ── Step 1: type & customer ──────────────────────────────────────────

  /// Step 1 — every customer/trip field is a real input now (Phase 1).
  /// Names, phone, pax, and dates can all be entered here; the readiness
  /// card on step 7 reads from this state.
  Widget _typeAndCustomer() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _typeBar(),
        const SizedBox(height: AppSpace.smd),
        _metaStrip(),
        const SizedBox(height: AppSpace.md),
        _textField(
          label: 'Document title',
          controller: _docTitleCtrl,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(documentTitle: v)),
          helper: 'Shown on the PDF. Leave blank for the default title.',
        ),
        _fieldLabel('Client type'),
        SegmentedFilter(
          options: [
            for (final c in QuotationClientType.values) SegmentedOption(c.label),
          ],
          selectedIndex: QuotationClientType.values.indexOf(_clientType),
          onChanged: (i) =>
              setState(() => _clientType = QuotationClientType.values[i]),
        ),
        _helperText(
          _clientType == QuotationClientType.b2b
              ? 'Agent booking — B2B rates apply. Agent details are needed below.'
              : 'Direct customer — B2C rates apply.',
        ),
        const SizedBox(height: 16),
        _sectionHeader(Icons.person_outline, 'Customer',
            subtitle: 'Who this price is for'),
        _textField(
          label: 'Customer name',
          controller: _customerCtrl,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(customer: v)),
          helper: 'Full name of the person this price is for.',
        ),
        _fieldRow([
          _textField(
            label: 'Phone',
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            onChanged: (v) =>
                setState(() => _header = _header.copyWith(contact: v)),
            helper: "Customer's phone number.",
          ),
          _textField(
            label: 'WhatsApp',
            controller: _whatsappCtrl,
            keyboardType: TextInputType.phone,
            onChanged: (v) =>
                setState(() => _header = _header.copyWith(whatsapp: v)),
            helper: 'For sending the quotation and updates.',
          ),
        ]),
        _fieldRow([
          _textField(
            label: 'Email',
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            onChanged: (v) =>
                setState(() => _header = _header.copyWith(email: v)),
            helper: 'For sending the quotation PDF.',
          ),
          _textField(
            label: 'Nationality',
            controller: _nationalityCtrl,
            onChanged: (v) =>
                setState(() => _header = _header.copyWith(nationality: v)),
            helper: 'e.g. Pakistani.',
          ),
        ]),
        _textField(
          label: 'City',
          controller: _cityCtrl,
          onChanged: (v) => setState(() => _header = _header.copyWith(city: v)),
          helper: 'The customer\u2019s home city.',
        ),
        _sectionHeader(Icons.groups_outlined, 'Travellers',
            subtitle: 'How many people are travelling'),
        _stepper(
          label: 'Adults',
          sub: '12+ years',
          value: _header.adults,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(adults: v)),
        ),
        _stepper(
          label: 'Children',
          sub: '2–11 years',
          value: _header.children,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(children: v)),
        ),
        _stepper(
          label: 'Infants',
          sub: 'under 2 years',
          value: _header.infants,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(infants: v)),
        ),
        _kv('Total travellers', '${_header.totalPax}'),
        _sectionHeader(Icons.flight_takeoff_outlined, 'Trip dates',
            subtitle: 'When they fly out and back'),
        _fieldRow([
          _dateButton(
            label: 'Take-off date',
            value: _header.takeOff,
            onPick: (d) =>
                setState(() => _header = _header.copyWith(takeOff: d)),
          ),
          _dateButton(
            label: 'Return date',
            value: _header.returnDate,
            onPick: (d) =>
                setState(() => _header = _header.copyWith(returnDate: d)),
          ),
        ]),
        _kv('Trip days', '${_header.tripDays ?? '—'}'),
        _sectionHeader(Icons.notes_outlined, 'Notes',
            subtitle: 'Anything the desk should remember'),
        _textField(
          label: 'Remarks',
          controller: _remarksCtrl,
          onChanged: (v) =>
              setState(() => _header = _header.copyWith(remarks: v)),
          helper: 'Anything the desk should remember. Optional.',
        ),
        if (_clientType == QuotationClientType.b2b) ...[
          _sectionHeader(Icons.storefront_outlined, 'B2B agent',
              subtitle: 'The agency this quotation is for'),
          _fieldRow([
            _textField(
              label: 'Agent / Agency',
              controller: _agentCtrl,
              onChanged: (v) =>
                  setState(() => _header = _header.copyWith(agentOrAgency: v)),
              helper: 'Agency name for this B2B quotation.',
            ),
            _textField(
              label: 'Agent code',
              controller: _agentCodeCtrl,
              onChanged: (v) =>
                  setState(() => _header = _header.copyWith(agentCode: v)),
              helper: 'Required for B2B quotations.',
            ),
          ]),
        ],
      ],
    );
  }

  // ── Blocks ───────────────────────────────────────────────────────────

  // ── Line blocks: summary rows + popup editors (2026-12-06) ──────
  // Owner redesign: each line is a compact summary row; tapping it
  // opens a popup card with ONLY that line's fields (Save applies,
  // Cancel discards — the editor works on a copy, so a cancelled
  // edit never touches the quotation). The name field is
  // type-to-search (owner orders 2026-12-06 00:40/00:41): matching
  // masters appear as options while typing; no match shows nothing
  // and the typed name stands as the name (free-text fallback, no
  // error, no forced pick). Pricing, numbering, field keys and the
  // invalid-number save gate keep their exact semantics — the
  // dialog holds its own invalid set and blocks its own Save, so
  // an unparseable number can never reach a line.

  Widget _hotelBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Hotel lines'),
        _blockNote(
          'Tap a line to edit it. When adding: type the hotel name — '
          'matching masters appear; no match, the typed name is used.',
        ),
        _mastersNote(),
        if (_hotels.isEmpty)
          _emptyState(
            icon: Icons.hotel_outlined,
            line: 'No hotel lines yet',
            sub: 'Add the first hotel to price the stay.',
            actionLabel: 'Add hotel line',
            onAction: () => _editHotelLine(null),
          ),
        for (var i = 0; i < _hotels.length; i++) _hotelSummaryRow(_hotels[i], i),
        if (_hotels.isNotEmpty)
          _addLineButton('Add hotel line', () => _editHotelLine(null)),
      ],
    );
  }

  Widget _hotelSummaryRow(HotelLine h, int i) {
    final total = hotelLineTotalSar(h);
    final nights = h.nights;
    final digest = [
      if (h.city.isNotEmpty) h.city,
      if (h.roomType.isNotEmpty) h.roomType,
      if (h.checkIn != null && h.checkOut != null)
        '${_fmtDate(h.checkIn)} › ${_fmtDate(h.checkOut)}',
      if (nights != null) '$nights ${_plural(nights, 'night', 'nights')}',
    ].join(' · ');
    return _lineSummaryRow(
      icon: Icons.hotel_outlined,
      title:
          '${i + 1}. ${h.hotel.trim().isEmpty ? 'New hotel line' : h.hotel.trim()}',
      digest: digest,
      totalText: 'SAR ${_grouped(total)}',
      priced: hotelLineIsPriced(h),
      started: h.hotel.trim().isNotEmpty || h.rateSar > 0,
      onTap: () => _editHotelLine(i),
      onDelete: () => _deleteLineWithUndo(
        lines: _hotels,
        keys: _hotelKeys,
        index: i,
        keyPrefix: 'hotel-${_hotelKeys[i]}-',
        label: 'Hotel line',
      ),
    );
  }

  Future<void> _editHotelLine(int? index) async {
    final isNew = index == null;
    final idx = index ?? -1;
    final k = isNew ? _nextLineKey++ : _hotelKeys[idx];
    // A NEW line starts at 1 room / 1 traveller, not 0: the model
    // default (0) prices a fresh line to SAR 0 and reads as broken
    // in the popup. The model default itself is untouched — the
    // adapter's deserialization still uses it — and the pricing
    // formula is unchanged; only this new-draft seed differs.
    var draft = isNew ? const HotelLine(rooms: 1, pax: 1) : _hotels[idx];
    final nameCtrl = TextEditingController(text: draft.hotel);
    final dlgInvalid = <String>{};
    var moreOpen = draft.extraBeds > 0;
    var showOptions = false;
    String? pickedName;
    var pickEpoch = 0;

    void applyPick(MasterRow m, void Function(VoidCallback) setDlg) {
      setDlg(() {
        draft = draft.copyWith(
          hotel: m.name,
          city: m.city,
          stars: m.stars,
          roomType: m.roomType.isNotEmpty ? m.roomType : draft.roomType,
          rateSar: _masterRate(m),
          extraBedRatePerNightSar: m.extraBedRateSar,
        );
        pickEpoch++;
        nameCtrl.text = m.name;
        nameCtrl.selection =
            TextSelection.collapsed(offset: nameCtrl.text.length);
        pickedName = m.name;
        showOptions = false;
        dlgInvalid.remove('hotel-$k-rate');
        dlgInvalid.remove('hotel-$k-bedrate');
      });
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) {
          final total = hotelLineTotalSar(draft);
          final perRoom = draft.basis == RateBasis.perRoom;
          final nights = draft.nights;
          final digest = total > 0 && nights != null
              ? 'SAR ${_grouped(draft.rateSar)} × '
                  '${perRoom ? '${draft.rooms} ${_plural(draft.rooms, 'room', 'rooms')}' : '${draft.pax} ${_plural(draft.pax, 'traveller', 'travellers')}'}'
                  ' × $nights ${_plural(nights, 'night', 'nights')}'
                  '${draft.extraBeds > 0 ? ' + ${draft.extraBeds} ${_plural(draft.extraBeds, 'extra bed', 'extra beds')}' : ''}'
              : '';
          final moreDigest = [
            if (draft.city.isNotEmpty) draft.city,
            if (draft.roomType.isNotEmpty) draft.roomType,
            if (draft.stars.isNotEmpty) draft.stars,
            if (draft.metersFromHaram.isNotEmpty) draft.metersFromHaram,
            if (draft.extraBeds > 0)
              '${draft.extraBeds} ${_plural(draft.extraBeds, 'extra bed', 'extra beds')}',
          ].join(' · ');
          Widget roomsField() => _dlgIntField(
                fieldKey: 'hotel-$k-rooms',
                label: 'Rooms',
                initialValue: draft.rooms,
                invalid: dlgInvalid,
                setDlg: setDlg,
                onChanged: (v) => draft = draft.copyWith(rooms: v),
                helper: 'Rooms booked.',
              );
          Widget paxField() => _dlgIntField(
                fieldKey: 'hotel-$k-pax',
                label: 'Travellers in room',
                initialValue: draft.pax,
                invalid: dlgInvalid,
                setDlg: setDlg,
                onChanged: (v) => draft = draft.copyWith(pax: v),
                helper: 'Prices the line when basis is not Per Room.',
              );
          return _lineDialogShell(
            dlgCtx: dlgCtx,
            title: isNew ? 'Add hotel line' : 'Edit hotel line',
            icon: Icons.hotel_outlined,
            totalText: 'SAR ${_grouped(total)}',
            digest: digest,
            canSave: dlgInvalid.isEmpty,
            onCancel: () => Navigator.of(dlgCtx).pop(),
            onSave: () {
              setState(() {
                if (isNew) {
                  _hotels.add(draft);
                  _hotelKeys.add(k);
                } else {
                  _hotels[idx] = draft;
                }
              });
              Navigator.of(dlgCtx).pop();
            },
            fields: [
              _masterTypeAhead(
                label: 'Hotel',
                kind: MasterKind.hotel,
                controller: nameCtrl,
                showOptions: showOptions,
                picked: pickedName != null,
                autofocus: isNew,
                onTextChanged: (v) => setDlg(() {
                  draft = draft.copyWith(hotel: v);
                  showOptions = v.trim().isNotEmpty;
                  if (pickedName != null && v != pickedName) {
                    pickedName = null;
                  }
                }),
                onPick: (m) => applyPick(m, setDlg),
                onBrowse: () async {
                  final m = await _browseMasters(MasterKind.hotel);
                  if (m != null) applyPick(m, setDlg);
                },
              ),
              _miniHeader('Stay'),
              _fieldRow([
                _dateButton(
                  label: 'Check-in date',
                  value: draft.checkIn,
                  onPick: (d) =>
                      setDlg(() => draft = draft.copyWith(checkIn: d)),
                ),
                _dateButton(
                  label: 'Check-out date',
                  value: draft.checkOut,
                  onPick: (d) =>
                      setDlg(() => draft = draft.copyWith(checkOut: d)),
                ),
              ]),
              _kv('Nights (auto)', '${draft.nights ?? '—'}'),
              // H1: reversed/same-day stay — nights clamp to 0 so
              // the total cannot go negative, and quotation Save
              // stays blocked (see _readiness) until dates are fixed.
              if (hotelLineDatesInvalid(draft))
                _errorText('Check-out must be after check-in.'),
              _moreToggle(
                expanded: moreOpen,
                digest: moreDigest,
                onToggle: () => setDlg(() => moreOpen = !moreOpen),
              ),
              if (moreOpen) ...[
                _fieldRow([
                  _keyedTextField(
                    fieldKey: 'hotel-$k-city',
                    epoch: pickEpoch,
                    label: 'City',
                    initialValue: draft.city,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(city: v)),
                    helper: 'Makkah, Madinah, or another city.',
                  ),
                  _keyedTextField(
                    fieldKey: 'hotel-$k-room',
                    epoch: pickEpoch,
                    label: 'Room type',
                    initialValue: draft.roomType,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(roomType: v)),
                    helper: 'e.g. Double, Triple, Quad.',
                  ),
                ]),
                _fieldRow([
                  _keyedTextField(
                    fieldKey: 'hotel-$k-stars',
                    epoch: pickEpoch,
                    label: 'Stars',
                    initialValue: draft.stars,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(stars: v)),
                    helper: 'e.g. 5 star.',
                  ),
                  _keyedTextField(
                    fieldKey: 'hotel-$k-meters',
                    label: 'Meters from Haram',
                    initialValue: draft.metersFromHaram,
                    onChanged: (v) => setDlg(
                        () => draft = draft.copyWith(metersFromHaram: v)),
                    helper: 'Distance from Haram, e.g. 300 m.',
                  ),
                ]),
                _fieldRow([
                  if (perRoom) paxField() else roomsField(),
                  _dlgIntField(
                    fieldKey: 'hotel-$k-beds',
                    label: 'Extra beds',
                    initialValue: draft.extraBeds,
                    invalid: dlgInvalid,
                    setDlg: setDlg,
                    onChanged: (v) => draft = draft.copyWith(extraBeds: v),
                    helper: 'Extra beds in the room.',
                  ),
                ]),
                _dlgNumField(
                  fieldKey: 'hotel-$k-bedrate',
                  epoch: pickEpoch,
                  label: 'Extra-bed rate / night (SAR)',
                  initialValue: draft.extraBedRatePerNightSar,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) =>
                      draft = draft.copyWith(extraBedRatePerNightSar: v),
                  helper: 'SAR per extra bed, per night.',
                ),
              ],
              _miniHeader('Price'),
              _fieldRow([
                // Rate basis as a segmented tap control, not a
                // dropdown: hotel pricing has exactly two behaviours
                // (perRoom → rooms × nights; every other basis →
                // pax × nights, document_wiring), so the control
                // offers exactly those two. An existing line on
                // another basis (perAdult, perNight…) shows
                // Per Person selected — same pricing — and keeps
                // its stored basis unless the user taps a segment
                // (SegmentedFilter ignores taps on the selected one).
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _fieldLabel('Rate basis'),
                      SegmentedFilter(
                        options: const [
                          SegmentedOption('Per Room'),
                          SegmentedOption('Per Person'),
                        ],
                        selectedIndex: perRoom ? 0 : 1,
                        onChanged: (i) => setDlg(() => draft =
                            draft.copyWith(
                              basis: i == 0
                                  ? RateBasis.perRoom
                                  : RateBasis.perPerson,
                            )),
                      ),
                      _helperText(
                        'Per Room prices by rooms; Per Person by '
                        'travellers.',
                      ),
                    ],
                  ),
                ),
                if (perRoom) roomsField() else paxField(),
              ]),
              _dlgNumField(
                fieldKey: 'hotel-$k-rate',
                epoch: pickEpoch,
                label: 'Rate (SAR)',
                initialValue: draft.rateSar,
                invalid: dlgInvalid,
                setDlg: setDlg,
                onChanged: (v) => draft = draft.copyWith(rateSar: v),
                helper: 'SAR per night.',
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
  }

  Widget _visaBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Visa lines'),
        _blockNote(
          'One line per group: Adult, Child, or Infant. Tap a line to '
          'edit it — type the visa type and matching masters appear.',
        ),
        _mastersNote(),
        if (_visas.isEmpty)
          _emptyState(
            icon: Icons.badge_outlined,
            line: 'No visa lines yet',
            sub: 'Add a line for each traveller group below.',
          ),
        for (var i = 0; i < _visas.length; i++) _visaSummaryRow(_visas[i], i),
        Wrap(
          spacing: 8,
          children: [
            for (final cat in ['Adult', 'Child', 'Infant'])
              OutlinedButton(
                onPressed: () => _editVisaLine(null, category: cat),
                child: Text('Add $cat line'),
              ),
          ],
        ),
      ],
    );
  }

  Widget _visaSummaryRow(VisaLine v, int i) {
    final total = visaLineTotalSar(v);
    final digest = [
      if (v.duration.isNotEmpty) v.duration,
      '${v.pax} ${_plural(v.pax, 'traveller', 'travellers')}',
    ].join(' · ');
    return _lineSummaryRow(
      icon: Icons.badge_outlined,
      title:
          '${i + 1}. ${v.visaType.trim().isEmpty ? 'New ${v.category} visa line' : '${v.visaType.trim()} — ${v.category}'}',
      digest: digest,
      totalText: 'SAR ${_grouped(total)}',
      priced: visaLineIsPriced(v),
      started: v.visaType.trim().isNotEmpty || v.rateSar > 0,
      onTap: () => _editVisaLine(i),
      onDelete: () => _deleteLineWithUndo(
        lines: _visas,
        keys: _visaKeys,
        index: i,
        keyPrefix: 'visa-${_visaKeys[i]}-',
        label: 'Visa line',
      ),
    );
  }

  Future<void> _editVisaLine(int? index, {String category = 'Adult'}) async {
    final isNew = index == null;
    final idx = index ?? -1;
    final k = isNew ? _nextLineKey++ : _visaKeys[idx];
    // M2 (2026-12-06): a NEW line starts at 1 traveller, mirroring
    // the hotel seed (rooms: 1, pax: 1) — the model default (0)
    // priced a fresh line to SAR 0 until staff typed a quantity.
    // Model defaults stay 0; only this new-draft seed differs.
    var draft = isNew ? VisaLine(category: category, pax: 1) : _visas[idx];
    final nameCtrl = TextEditingController(text: draft.visaType);
    final dlgInvalid = <String>{};
    var showOptions = false;
    String? pickedName;
    var pickEpoch = 0;
    // M1: set when a non-SAR visa master is picked (rate not filled).
    String? pickWarning;

    void applyPick(MasterRow m, void Function(VoidCallback) setDlg) {
      // M1 (2026-12-06): visa lines are SAR-only (VisaLine.rateSar,
      // no currency field). A non-SAR master must never price as
      // SAR, so its rate is NOT filled — name + duration only,
      // with a plain-words warning. Empty currency reads as SAR
      // (the wire default, same fallback as transport lines).
      final cur = m.currency.trim().toUpperCase();
      final isSar = cur.isEmpty || cur == 'SAR';
      // H2: the rate matches the line's traveller kind (see
      // _visaMasterRate). Captured before setDlg per house rule.
      final pickedRate = _visaMasterRate(m, draft.category);
      setDlg(() {
        if (isSar) {
          draft = draft.copyWith(
            visaType: m.name,
            duration: m.duration,
            rateSar: pickedRate,
          );
          pickWarning = null;
          dlgInvalid.remove('visa-$k-rate');
        } else {
          draft = draft.copyWith(
            visaType: m.name,
            duration: m.duration,
          );
          pickWarning =
              'This visa master is priced in $cur — visa lines are SAR '
              'only; add it as a Service line or fix the master.';
        }
        pickEpoch++;
        nameCtrl.text = m.name;
        nameCtrl.selection =
            TextSelection.collapsed(offset: nameCtrl.text.length);
        pickedName = m.name;
        showOptions = false;
      });
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) {
          final total = visaLineTotalSar(draft);
          final warning = pickWarning;
          final digest = total > 0
              ? 'SAR ${_grouped(draft.rateSar)} × ${draft.pax} '
                  '${_plural(draft.pax, 'traveller', 'travellers')}'
              : '';
          return _lineDialogShell(
            dlgCtx: dlgCtx,
            title: isNew
                ? 'Add ${draft.category} visa line'
                : 'Edit ${draft.category} visa line',
            icon: Icons.badge_outlined,
            totalText: 'SAR ${_grouped(total)}',
            digest: digest,
            canSave: dlgInvalid.isEmpty,
            onCancel: () => Navigator.of(dlgCtx).pop(),
            onSave: () {
              setState(() {
                if (isNew) {
                  _visas.add(draft);
                  _visaKeys.add(k);
                } else {
                  _visas[idx] = draft;
                }
              });
              Navigator.of(dlgCtx).pop();
            },
            fields: [
              _masterTypeAhead(
                label: 'Visa type',
                kind: MasterKind.visa,
                controller: nameCtrl,
                showOptions: showOptions,
                picked: pickedName != null,
                autofocus: isNew,
                onTextChanged: (v) => setDlg(() {
                  draft = draft.copyWith(visaType: v);
                  showOptions = v.trim().isNotEmpty;
                  if (pickedName != null && v != pickedName) {
                    pickedName = null;
                    pickWarning = null;
                  }
                }),
                onPick: (m) => applyPick(m, setDlg),
                onBrowse: () async {
                  final m = await _browseMasters(MasterKind.visa);
                  if (m != null) applyPick(m, setDlg);
                },
              ),
              if (warning != null) _errorText(warning),
              _keyedTextField(
                fieldKey: 'visa-$k-duration',
                epoch: pickEpoch,
                label: 'Duration',
                initialValue: draft.duration,
                onChanged: (v) =>
                    setDlg(() => draft = draft.copyWith(duration: v)),
                helper: 'e.g. 90 days — shown on the quotation.',
              ),
              _miniHeader('Price'),
              _fieldRow([
                _dlgIntField(
                  fieldKey: 'visa-$k-pax',
                  label: 'Travellers',
                  initialValue: draft.pax,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(pax: v),
                  helper: 'People on this visa line.',
                ),
                _dlgNumField(
                  fieldKey: 'visa-$k-rate',
                  epoch: pickEpoch,
                  label: 'Rate (SAR)',
                  initialValue: draft.rateSar,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(rateSar: v),
                  helper: 'SAR per traveller.',
                ),
              ]),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
  }

  Widget _transportBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Transport & Ziyarat lines'),
        _blockNote(
          'Tap a line to edit it. Type the service name — matching '
          'masters appear; no match, the typed name is used.',
        ),
        _mastersNote(),
        if (_transport.isEmpty)
          _emptyState(
            icon: Icons.directions_bus_outlined,
            line: 'No transport lines yet',
            sub: 'Add the first transfer or ziyarat.',
            actionLabel: 'Add transport line',
            onAction: () => _editTransportLine(null),
          ),
        for (var i = 0; i < _transport.length; i++)
          _transportSummaryRow(_transport[i], i),
        if (_transport.isNotEmpty)
          _addLineButton(
              'Add transport line', () => _editTransportLine(null)),
      ],
    );
  }

  Widget _transportSummaryRow(TransportLine t, int i) {
    final total = lineTotal(t);
    final digest = [
      if (t.route.isNotEmpty) t.route,
      if (t.vehicle.isNotEmpty) t.vehicle,
      if (t.date != null) _fmtDate(t.date),
    ].join(' · ');
    return _lineSummaryRow(
      icon: Icons.directions_bus_outlined,
      title:
          '${i + 1}. ${t.service.trim().isEmpty ? 'New transport line' : t.service.trim()}',
      digest: digest,
      totalText: '${t.currency} ${_grouped(total)}',
      note: _lineRupeesNote(t.currency, total),
      warning:
          t.service.trim().isEmpty ? null : _lineWarning(t.currency),
      priced: transportLineIsPriced(t),
      started:
          t.service.trim().isNotEmpty || t.route.trim().isNotEmpty || t.rate > 0,
      onTap: () => _editTransportLine(i),
      onDelete: () => _deleteLineWithUndo(
        lines: _transport,
        keys: _transportKeys,
        index: i,
        keyPrefix: 'trn-${_transportKeys[i]}-',
        label: 'Transport line',
      ),
    );
  }

  Future<void> _editTransportLine(int? index) async {
    final isNew = index == null;
    final idx = index ?? -1;
    final k = isNew ? _nextLineKey++ : _transportKeys[idx];
    // M2: new lines seed qty 1 (see _editVisaLine note). Multi-currency
    // step 1 (design 2.2): and no currency until one is picked.
    var draft =
        isNew ? const TransportLine(qty: 1, currency: '') : _transport[idx];
    final was = isNew ? null : _transport[idx].currency;
    final nameCtrl = TextEditingController(text: draft.service);
    final dlgInvalid = <String>{};
    var moreOpen = false;
    var showOptions = false;
    String? pickedName;
    var pickEpoch = 0;
    // Design 2.2: set when a price-list row is priced in a code the box
    // does not offer (no rate filled).
    String? pickWarning;

    void applyPick(MasterRow m, void Function(VoidCallback) setDlg) {
      // Design 2.2: a price-list row keeps its currency when the box
      // offers it (rate as today, B2B or B2C); otherwise name, route and
      // vehicle only, no currency and rate 0, so the line never keeps an
      // old rate under the new name. Captured before setDlg.
      final code = _pickCode(m);
      final offered = _offeredCodes.contains(code);
      final pickedRate = _masterRate(m);
      setDlg(() {
        draft = draft.copyWith(
          service: m.name,
          route: m.route,
          vehicle: m.vehicle,
          rate: offered ? pickedRate : 0,
          currency: offered ? code : '',
        );
        pickWarning = offered ? null : _pickNotOffered(code);
        pickEpoch++;
        nameCtrl.text = m.name;
        nameCtrl.selection =
            TextSelection.collapsed(offset: nameCtrl.text.length);
        pickedName = m.name;
        showOptions = false;
        dlgInvalid.remove('trn-$k-rate');
      });
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) {
          final total = lineTotal(draft);
          final code = _norm(draft.currency);
          // Design 2.10: a line joins the quotation only in a currency
          // the box offers; the total names it only once it is picked.
          final picked = _offeredCodes.contains(code);
          final unit = picked ? '${draft.currency} ' : '';
          final digest = total > 0
              ? '$unit${_grouped(draft.rate)} × ${draft.qty}'
              : '';
          final moreDigest = [
            if (draft.route.isNotEmpty) draft.route,
            if (draft.vehicle.isNotEmpty) draft.vehicle,
            draft.basis.label,
            if (draft.category.isNotEmpty) draft.category,
          ].join(' · ');
          final warning = pickWarning;
          final lineWarning =
              draft.service.trim().isEmpty ? null : _lineWarning(code);
          return _lineDialogShell(
            dlgCtx: dlgCtx,
            title: isNew ? 'Add transport line' : 'Edit transport line',
            icon: Icons.directions_bus_outlined,
            totalText: '$unit${_grouped(total)}',
            digest: digest,
            canSave: dlgInvalid.isEmpty && picked,
            onCancel: () => Navigator.of(dlgCtx).pop(),
            onSave: () {
              setState(() {
                final inUseBefore = _ownCodesInUse;
                if (isNew) {
                  _transport.add(draft);
                  _transportKeys.add(k);
                } else {
                  _transport[idx] = draft;
                }
                _noteLineCurrency(draft.currency,
                    was: was, inUseBefore: inUseBefore);
              });
              Navigator.of(dlgCtx).pop();
            },
            fields: [
              _masterTypeAhead(
                label: 'Service',
                kind: MasterKind.transport,
                controller: nameCtrl,
                showOptions: showOptions,
                picked: pickedName != null,
                autofocus: isNew,
                onTextChanged: (v) => setDlg(() {
                  draft = draft.copyWith(service: v);
                  showOptions = v.trim().isNotEmpty;
                  if (pickedName != null && v != pickedName) {
                    pickedName = null;
                    pickWarning = null;
                  }
                }),
                onPick: (m) => applyPick(m, setDlg),
                onBrowse: () async {
                  final m = await _browseMasters(MasterKind.transport);
                  if (m != null) applyPick(m, setDlg);
                },
              ),
              if (warning != null) _warnText(warning),
              _dateButton(
                label: 'Travel date',
                value: draft.date,
                onPick: (d) =>
                    setDlg(() => draft = draft.copyWith(date: d)),
              ),
              _moreToggle(
                expanded: moreOpen,
                digest: moreDigest,
                onToggle: () => setDlg(() => moreOpen = !moreOpen),
              ),
              if (moreOpen) ...[
                _fieldRow([
                  _keyedTextField(
                    fieldKey: 'trn-$k-route',
                    epoch: pickEpoch,
                    label: 'Route',
                    initialValue: draft.route,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(route: v)),
                    helper: 'e.g. Makkah › Madinah.',
                  ),
                  _keyedTextField(
                    fieldKey: 'trn-$k-vehicle',
                    epoch: pickEpoch,
                    label: 'Vehicle',
                    initialValue: draft.vehicle,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(vehicle: v)),
                    helper: 'e.g. GMC, Coaster.',
                  ),
                ]),
                _fieldRow([
                  _dropdownField<RateBasis>(
                    label: 'Rate basis',
                    value: draft.basis,
                    items: RateBasis.values,
                    display: (b) => b.label,
                    onChanged: (b) {
                      if (b != null) {
                        setDlg(() => draft = draft.copyWith(basis: b));
                      }
                    },
                    helper: 'How the rate is counted.',
                  ),
                  _keyedTextField(
                    fieldKey: 'trn-$k-category',
                    label: 'Category',
                    initialValue: draft.category,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(category: v)),
                    helper: 'e.g. Private, Shared.',
                  ),
                ]),
              ],
              _miniHeader('Price'),
              _fieldRow([
                _dlgIntField(
                  fieldKey: 'trn-$k-qty',
                  label: 'Quantity',
                  initialValue: draft.qty,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(qty: v),
                  helper: 'How many.',
                ),
                _dlgNumField(
                  fieldKey: 'trn-$k-rate',
                  epoch: pickEpoch,
                  label: 'Rate',
                  initialValue: draft.rate,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(rate: v),
                  helper: 'Per unit, in the currency below.',
                ),
              ]),
              _currencyBox(
                fieldKey: ValueKey('trn-$k-currency@$pickEpoch'),
                code: code,
                onPicked: (c) => setDlg(() {
                  draft = draft.copyWith(currency: c);
                  pickWarning = null;
                }),
              ),
              if (lineWarning != null) _warnText(lineWarning),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
  }

  Widget _serviceBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Flights, tours & other services'),
        _blockNote(
          'Tap a line to edit it. Type the service name — matching '
          'catalog entries appear; no match, the typed name is used.',
        ),
        _mastersNote(),
        if (_services.isEmpty)
          _emptyState(
            icon: Icons.flight_outlined,
            line: 'No service lines yet',
            sub: 'Add the first flight, tour, or other service.',
            actionLabel: 'Add service line',
            onAction: () => _editServiceLine(null),
          ),
        for (var i = 0; i < _services.length; i++)
          _serviceSummaryRow(_services[i], i),
        if (_services.isNotEmpty)
          _addLineButton('Add service line', () => _editServiceLine(null)),
      ],
    );
  }

  Widget _serviceSummaryRow(ServiceLine s, int i) {
    final total = serviceLineTotal(s);
    final digest = [
      if (s.route.isNotEmpty) s.route,
      if (s.type.isNotEmpty) s.type,
      if (s.date != null) _fmtDate(s.date),
    ].join(' · ');
    return _lineSummaryRow(
      icon: Icons.flight_outlined,
      title:
          '${i + 1}. ${s.service.trim().isEmpty ? 'New service line' : s.service.trim()}',
      digest: digest,
      totalText: '${s.currency} ${_grouped(total)}',
      note: _lineRupeesNote(s.currency, total),
      warning:
          s.service.trim().isEmpty ? null : _lineWarning(s.currency),
      priced: serviceLineIsPriced(s),
      started:
          s.service.trim().isNotEmpty || s.route.trim().isNotEmpty || s.rate > 0,
      onTap: () => _editServiceLine(i),
      onDelete: () => _deleteLineWithUndo(
        lines: _services,
        keys: _serviceKeys,
        index: i,
        keyPrefix: 'svc-${_serviceKeys[i]}-',
        label: 'Service line',
      ),
    );
  }

  Future<void> _editServiceLine(int? index) async {
    final isNew = index == null;
    final idx = index ?? -1;
    final k = isNew ? _nextLineKey++ : _serviceKeys[idx];
    // M2: new lines seed qty 1 (see _editVisaLine note). Multi-currency
    // step 1 (design 2.2): and no currency until one is picked.
    var draft =
        isNew ? const ServiceLine(qty: 1, currency: '') : _services[idx];
    final was = isNew ? null : _services[idx].currency;
    final nameCtrl = TextEditingController(text: draft.service);
    final dlgInvalid = <String>{};
    var moreOpen = false;
    var showOptions = false;
    String? pickedName;
    var pickEpoch = 0;
    // Design 2.2: set when a price-list row is priced in a code the box
    // does not offer (no rate filled).
    String? pickWarning;

    void applyPick(MasterRow m, void Function(VoidCallback) setDlg) {
      // Design 2.2: as the transport pick — the row keeps its currency
      // when offered, else no currency and rate 0. Captured before
      // setDlg.
      final code = _pickCode(m);
      final offered = _offeredCodes.contains(code);
      final pickedRate = _masterRate(m);
      setDlg(() {
        draft = draft.copyWith(
          service: m.name,
          route: m.route,
          rate: offered ? pickedRate : 0,
          currency: offered ? code : '',
        );
        pickWarning = offered ? null : _pickNotOffered(code);
        pickEpoch++;
        nameCtrl.text = m.name;
        nameCtrl.selection =
            TextSelection.collapsed(offset: nameCtrl.text.length);
        pickedName = m.name;
        showOptions = false;
        dlgInvalid.remove('svc-$k-rate');
      });
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) {
          final total = serviceLineTotal(draft);
          final code = _norm(draft.currency);
          // Design 2.10: a line joins the quotation only in a currency
          // the box offers; the total names it only once it is picked.
          final picked = _offeredCodes.contains(code);
          final unit = picked ? '${draft.currency} ' : '';
          final digest = total > 0
              ? '$unit${_grouped(draft.rate)} × ${draft.qty}'
              : '';
          final moreDigest = [
            if (draft.route.isNotEmpty) draft.route,
            if (draft.travelClass.isNotEmpty) draft.travelClass,
            if (draft.type.isNotEmpty) draft.type,
            if (draft.date != null) _fmtDate(draft.date),
            draft.basis.label,
            if (draft.category.isNotEmpty) draft.category,
          ].join(' · ');
          final warning = pickWarning;
          final lineWarning =
              draft.service.trim().isEmpty ? null : _lineWarning(code);
          return _lineDialogShell(
            dlgCtx: dlgCtx,
            title: isNew ? 'Add service line' : 'Edit service line',
            icon: Icons.flight_outlined,
            totalText: '$unit${_grouped(total)}',
            digest: digest,
            canSave: dlgInvalid.isEmpty && picked,
            onCancel: () => Navigator.of(dlgCtx).pop(),
            onSave: () {
              setState(() {
                final inUseBefore = _ownCodesInUse;
                if (isNew) {
                  _services.add(draft);
                  _serviceKeys.add(k);
                } else {
                  _services[idx] = draft;
                }
                _noteLineCurrency(draft.currency,
                    was: was, inUseBefore: inUseBefore);
              });
              Navigator.of(dlgCtx).pop();
            },
            fields: [
              _masterTypeAhead(
                label: 'Service',
                kind: MasterKind.service,
                controller: nameCtrl,
                showOptions: showOptions,
                picked: pickedName != null,
                autofocus: isNew,
                onTextChanged: (v) => setDlg(() {
                  draft = draft.copyWith(service: v);
                  showOptions = v.trim().isNotEmpty;
                  if (pickedName != null && v != pickedName) {
                    pickedName = null;
                    pickWarning = null;
                  }
                }),
                onPick: (m) => applyPick(m, setDlg),
                onBrowse: () async {
                  final m = await _browseMasters(MasterKind.service);
                  if (m != null) applyPick(m, setDlg);
                },
              ),
              if (warning != null) _warnText(warning),
              _moreToggle(
                expanded: moreOpen,
                digest: moreDigest,
                onToggle: () => setDlg(() => moreOpen = !moreOpen),
              ),
              if (moreOpen) ...[
                _fieldRow([
                  _keyedTextField(
                    fieldKey: 'svc-$k-route',
                    epoch: pickEpoch,
                    label: 'Route',
                    initialValue: draft.route,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(route: v)),
                    helper: 'e.g. LHE › JED.',
                  ),
                  _keyedTextField(
                    fieldKey: 'svc-$k-details',
                    label: 'Details',
                    initialValue: draft.details,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(details: v)),
                    helper: 'Anything the client should see.',
                  ),
                ]),
                _fieldRow([
                  _keyedTextField(
                    fieldKey: 'svc-$k-class',
                    label: 'Travel class',
                    initialValue: draft.travelClass,
                    onChanged: (v) => setDlg(
                        () => draft = draft.copyWith(travelClass: v)),
                    helper: 'e.g. Economy, Business.',
                  ),
                  _keyedTextField(
                    fieldKey: 'svc-$k-type',
                    label: 'Service type',
                    initialValue: draft.type,
                    onChanged: (v) =>
                        setDlg(() => draft = draft.copyWith(type: v)),
                    helper: 'e.g. Flight, Tour, Other.',
                  ),
                ]),
                _fieldRow([
                  _dateButton(
                    label: 'Travel date',
                    value: draft.date,
                    onPick: (d) =>
                        setDlg(() => draft = draft.copyWith(date: d)),
                  ),
                  _dropdownField<RateBasis>(
                    label: 'Rate basis',
                    value: draft.basis,
                    items: RateBasis.values,
                    display: (b) => b.label,
                    onChanged: (b) {
                      if (b != null) {
                        setDlg(() => draft = draft.copyWith(basis: b));
                      }
                    },
                    helper: 'How the rate is counted.',
                  ),
                ]),
                _keyedTextField(
                  fieldKey: 'svc-$k-category',
                  label: 'Category',
                  initialValue: draft.category,
                  onChanged: (v) =>
                      setDlg(() => draft = draft.copyWith(category: v)),
                  helper: 'e.g. Adult, Child.',
                ),
              ],
              _miniHeader('Price'),
              _fieldRow([
                _dlgIntField(
                  fieldKey: 'svc-$k-qty',
                  label: 'Quantity',
                  initialValue: draft.qty,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(qty: v),
                  helper: 'How many.',
                ),
                _dlgNumField(
                  fieldKey: 'svc-$k-rate',
                  epoch: pickEpoch,
                  label: 'Rate',
                  initialValue: draft.rate,
                  invalid: dlgInvalid,
                  setDlg: setDlg,
                  onChanged: (v) => draft = draft.copyWith(rate: v),
                  helper: 'Per unit, in the currency below.',
                ),
              ]),
              _currencyBox(
                fieldKey: ValueKey('svc-$k-currency@$pickEpoch'),
                code: code,
                onPicked: (c) => setDlg(() {
                  draft = draft.copyWith(currency: c);
                  pickWarning = null;
                }),
              ),
              if (lineWarning != null) _warnText(lineWarning),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
  }

  // ── Shared line-editor pieces ────────────────────────────────────

  /// A price-list row's currency as a line takes it (design 2.2): codes
  /// normalised, a missing one read as SAR (as the adapter reads it).
  String _pickCode(MasterRow m) {
    final c = _norm(m.currency);
    return c.isEmpty ? 'SAR' : c;
  }

  /// The warning for a price-list row priced in a code the box does not
  /// offer (design 2.10).
  String _pickNotOffered(String code) => kOwnRoeCurrencies.contains(code)
      ? 'This price-list row is priced in $code — dollar and dirham lines '
          'are not available in this console yet. Pick SAR or PKR and '
          'type the rate.'
      : 'This price-list row is priced in $code — quotation lines take '
          'SAR, USD, AED or PKR. Pick a currency and type the rate.';

  /// The line popup's currency box (design 2.10): the codes this console
  /// offers, no default ("Pick a currency"), refreshed by a price-list
  /// pick through [fieldKey].
  Widget _currencyBox({
    required Key fieldKey,
    required String code,
    required ValueChanged<String> onPicked,
  }) {
    final offered = _offeredCodes;
    final helpers = [
      if (_rateSource && _mastersLoading)
        'Loading price lists…'
      else if (_rateSource && _mastersError != null)
        'Price lists could not load — dollar and dirham lines wait until '
            'they do.'
      else if (_sheetEngine)
        'Dollar and dirham lines are not available in this console yet.',
      if (!offered.contains(code))
        'Pick the currency the price is in. A rupee price must be marked '
            'PKR.',
    ];
    return _dropdownField<String?>(
      label: 'Currency',
      fieldKey: fieldKey,
      value: offered.contains(code) ? code : null,
      items: offered,
      hint: 'Pick a currency',
      display: (c) => c ?? '',
      onChanged: (c) {
        if (c != null) onPicked(c);
      },
      helper: helpers.isEmpty ? null : helpers.join('\n'),
    );
  }

  /// One line at rest: name, digest, status, total — tap to edit,
  /// trash to remove (with undo). The whole row is the tap target.
  Widget _lineSummaryRow({
    required IconData icon,
    required String title,
    required String digest,
    required String totalText,
    required bool priced,
    required bool started,
    required VoidCallback onTap,
    required VoidCallback onDelete,
    String? note,
    String? warning,
  }) {
    final markColor =
        priced ? cc.success : (started ? cc.warning : cc.textTertiary);
    final markLabel =
        priced ? 'Priced' : (started ? 'Not priced yet' : 'Empty');
    // Premium v2: the line reads as a rich card — tinted icon disc,
    // status as a tinted pill (not a bare dot), the price set big,
    // and a hover lift so the tap target answers the pointer.
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _HoverLift(
        builder: (hover) => Material(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Ink(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: hover ? cc.gold400 : cc.line,
                  width: hover ? 1.5 : 1),
              boxShadow: hover ? AppShadows.e1 : const <BoxShadow>[],
            ),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: cc.ink50,
                        shape: BoxShape.circle,
                        border: Border.all(color: cc.line),
                      ),
                      child: Icon(icon, size: 20, color: cc.ink600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.body(color: cc.textPrimary)
                                .copyWith(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700),
                          ),
                          if (digest.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                digest,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    AppType.bodySmall(color: cc.textTertiary),
                              ),
                            ),
                          // Multi-currency step 1 (design 2.10): the
                          // rupees of a dollar or dirham line at its own
                          // ROE, and an old line's warning.
                          if (note != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                note,
                                style:
                                    AppType.bodySmall(color: cc.textSecondary),
                              ),
                            ),
                          if (warning != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                warning,
                                style: AppType.bodySmall(color: cc.warning),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: markColor.withValues(alpha: .12),
                                borderRadius:
                                    BorderRadius.circular(AppRadius.pill),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: markColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    markLabel,
                                    style: AppType.bodySmall(color: markColor)
                                        .copyWith(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Text(
                      totalText,
                      softWrap: false,
                      style: AppType.price(color: cc.textPrimary)
                          .copyWith(fontSize: 16.5),
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 18),
                      tooltip: 'Remove line',
                      constraints:
                          const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: onDelete,
                    ),
                    Icon(Icons.chevron_right,
                        size: 20, color: cc.textTertiary),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Popup card shell for a line editor: title + close, scrollable
  /// fields, pinned footer with the live line total and
  /// Cancel / Save line. Same shape as the new-quotation dialog.
  Widget _lineDialogShell({
    required BuildContext dlgCtx,
    required String title,
    IconData? icon,
    required List<Widget> fields,
    required String totalText,
    required String digest,
    required bool canSave,
    required VoidCallback onSave,
    required VoidCallback onCancel,
  }) {
    return Dialog(
      backgroundColor: cc.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 680,
          maxHeight: MediaQuery.sizeOf(dlgCtx).height * .92,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 12, 0),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        gradient: AppColors.inkGradient,
                        shape: BoxShape.circle,
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x2E102748),
                            blurRadius: 10,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(icon, size: 21, color: AppColors.gold300),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Text(
                      title,
                      style: AppType.h2(color: cc.textPrimary)
                          .copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ),
                  Container(
                    decoration: BoxDecoration(
                      color: cc.mist,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      onPressed: onCancel,
                      icon: const Icon(Icons.close),
                      tooltip: 'Cancel',
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: fields,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: cc.line)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _lineTotalStrip(amountText: totalText, digest: digest),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                              ),
                            ),
                            onPressed: onCancel,
                            child: const Text('Cancel'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GradientPrimaryButton(
                          label: 'Save line',
                          expand: true,
                          onPressed: canSave ? onSave : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Decimal field inside a line-editor popup. Same contract as
  /// [_keyedNumField] (comma-tolerant; unparseable or cleared text
  /// flags the field) but the flag lives in the dialog's own set,
  /// so the popup's Save — not the page's — is held off.
  Widget _dlgNumField({
    required String fieldKey,
    required String label,
    required double initialValue,
    required ValueChanged<double> onChanged,
    required Set<String> invalid,
    required void Function(VoidCallback) setDlg,
    String? helper,
    int epoch = 0,
  }) {
    final bad = invalid.contains(fieldKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              // Epoch in the key: a master pick changes initialValue,
              // and a TextFormField only reads initialValue on first
              // build — bumping the epoch rebuilds the field so the
              // picked rate actually shows (2026-12-06 fix).
              key: ValueKey('$fieldKey@$epoch'),
              initialValue: _fmtNum(initialValue),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: _inputDecoration(error: bad),
              onChanged: (v) {
                final r = _parseDecimalInput(v);
                if (r.value != null) {
                  setDlg(() {
                    invalid.remove(fieldKey);
                    onChanged(r.value!);
                  });
                } else {
                  setDlg(() => invalid.add(fieldKey));
                }
              },
            ),
          ),
          if (bad)
            _errorText('Enter a number — commas are fine, e.g. 1,250.50.'),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Whole-number field inside a line-editor popup. Same contract
  /// as [_keyedIntField]; see [_dlgNumField].
  Widget _dlgIntField({
    required String fieldKey,
    required String label,
    required int initialValue,
    required ValueChanged<int> onChanged,
    required Set<String> invalid,
    required void Function(VoidCallback) setDlg,
    String? helper,
  }) {
    final bad = invalid.contains(fieldKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              key: ValueKey(fieldKey),
              initialValue: '$initialValue',
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(error: bad),
              onChanged: (v) {
                final r = _parseIntInput(v);
                if (r.value != null) {
                  setDlg(() {
                    invalid.remove(fieldKey);
                    onChanged(r.value!);
                  });
                } else {
                  setDlg(() => invalid.add(fieldKey));
                }
              },
            ),
          ),
          if (bad)
            _errorText('Enter a whole number — commas are fine, e.g. 1,000.'),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Type-to-search masters field (owner orders 2026-12-06
  /// 00:40/00:41): staff type, matching masters appear as options
  /// under the field; no match shows nothing and the typed text
  /// stands as the name. "Browse all" is the quiet secondary path.
  Widget _masterTypeAhead({
    required String label,
    required MasterKind kind,
    required TextEditingController controller,
    required bool showOptions,
    required bool picked,
    required bool autofocus,
    required ValueChanged<String> onTextChanged,
    required ValueChanged<MasterRow> onPick,
    required VoidCallback onBrowse,
  }) {
    final query = controller.text.trim().toLowerCase();
    final all = _masters[kind] ?? const <MasterRow>[];
    final matches = query.isEmpty
        ? const <MasterRow>[]
        : all
            .where((m) =>
                m.name.toLowerCase().contains(query) ||
                m.city.toLowerCase().contains(query))
            .toList();
    final shown = matches.take(6).toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: _fieldLabel(label)),
              TextButton(
                onPressed: onBrowse,
                child: const Text('Browse all'),
              ),
            ],
          ),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              controller: controller,
              autofocus: autofocus,
              decoration: _inputDecoration(hint: 'Type to search…'),
              onChanged: onTextChanged,
            ),
          ),
          if (_mastersLoading)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 8),
                  Text('Loading masters…'),
                ],
              ),
            )
          else if (showOptions && shown.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                border: Border.all(color: cc.line),
                boxShadow: AppShadows.e1,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < shown.length; i++) ...[
                    if (i > 0) Divider(height: 1, color: cc.line),
                    _masterOptionRow(shown[i], onPick),
                  ],
                  if (matches.length > shown.length)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Text(
                        '+${matches.length - shown.length} more — keep typing',
                        style: AppType.bodySmall(color: cc.textTertiary),
                      ),
                    ),
                ],
              ),
            ),
          if (picked)
            _helperText('Filled from masters — edit any value below if needed.')
          else
            _helperText('Type to search masters, or just type the name.'),
          if (widget.adapter.mastersIsMock)
            _helperText(
                'Sample masters shown until the live rate masters are connected.'),
        ],
      ),
    );
  }

  /// One tappable master option (type-ahead + browse share it).
  Widget _masterOptionRow(MasterRow m, ValueChanged<MasterRow> onPick) {
    final rate = _masterRate(m);
    final detail = _masterDetail(m);
    return InkWell(
      onTap: () => onPick(m),
      hoverColor: cc.gold100.withValues(alpha: .5),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: cc.ink50,
                shape: BoxShape.circle,
                border: Border.all(color: cc.line),
              ),
              child: Icon(_kindIcon(m.kind), size: 16, color: cc.ink600),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    m.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textTertiary),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              rate > 0 ? '${m.currency} ${_grouped(rate)}' : '—',
              softWrap: false,
              style: AppType.price(color: cc.textPrimary)
                  .copyWith(fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  /// "Browse all" secondary path: the full masters list for one
  /// kind, searchable, tap to pick. Returns the picked row (or
  /// null on cancel) — the editor applies it exactly like a
  /// type-ahead pick.
  Future<MasterRow?> _browseMasters(MasterKind kind) async {
    final searchCtrl = TextEditingController();
    var query = '';
    final result = await showDialog<MasterRow>(
      context: context,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (dlgCtx, setDlg) {
          final all = _masters[kind] ?? const <MasterRow>[];
          final q = query.trim().toLowerCase();
          final rows = q.isEmpty
              ? all
              : all
                  .where((m) =>
                      m.name.toLowerCase().contains(q) ||
                      m.city.toLowerCase().contains(q))
                  .toList();
          return Dialog(
            backgroundColor: cc.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 620,
                maxHeight: MediaQuery.sizeOf(dlgCtx).height * .88,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 16, 8, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_kindLabel(kind)} — all masters',
                            style: AppType.h2(color: cc.textPrimary),
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(dlgCtx).pop(),
                          icon: const Icon(Icons.close),
                          tooltip: 'Close',
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: SizedBox(
                      height: 52,
                      child: TextFormField(
                        style: AppType.body(color: cc.textPrimary),
                        controller: searchCtrl,
                        autofocus: true,
                        decoration: _inputDecoration(hint: 'Search…'),
                        onChanged: (v) => setDlg(() => query = v),
                      ),
                    ),
                  ),
                  Flexible(
                    child: _mastersLoading
                        ? const Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator(),
                          )
                        : rows.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.all(24),
                                child: Text(
                                  all.isEmpty
                                      ? 'No masters loaded for this kind yet.'
                                      : 'No match — try another spelling.',
                                  style: AppType.body(
                                      color: cc.textSecondary),
                                ),
                              )
                            : ListView.separated(
                                shrinkWrap: true,
                                padding:
                                    const EdgeInsets.fromLTRB(8, 0, 8, 12),
                                itemCount: rows.length,
                                separatorBuilder: (_, __) =>
                                    Divider(height: 1, color: cc.line),
                                itemBuilder: (_, i) => _masterOptionRow(
                                  rows[i],
                                  (m) => Navigator.of(dlgCtx).pop(m),
                                ),
                              ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
    return result;
  }

  // ── Price summary ────────────────────────────────────────────────────

  Widget _priceSummary() {
    final p = _pricing;
    // Multi-currency step 1 (design 2.10): while a total would add a
    // line with no ROE yet (or in a code this console does not offer),
    // every figure that adds it in shows "—".
    final waiting = _ratesWaiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Price summary'),
        _blockNote(
          'SAR is the calculation currency. A saved quotation FREEZES its '
          'rates + ROE — later master changes never re-price old quotes.',
        ),
        if (_ownRoeFields && _ownCodesInUse.isNotEmpty)
          _blockNote(
              'Dollar and dirham lines convert at their own ROE, shown below.'),
        // E2: the price panel is the most important object on the
        // step — a raised surface lifts it off the page.
        Container(
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e2,
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                _moneyRow('Subtotal — Hotels (SAR)', p.hotelSubtotalSar, 'SAR'),
                _moneyRow('Subtotal — Visas (SAR)', p.visaSubtotalSar, 'SAR'),
                _moneyRow(
                  'Subtotal — Transport (SAR)',
                  p.transportSubtotalSar,
                  'SAR',
                  waiting: _transportWaits,
                ),
                _moneyRow('Subtotal — Other (SAR)', p.otherSubtotalSar, 'SAR',
                    waiting: _servicesWait),
                const Divider(),
                _moneyRow(
                  'GROSS TOTAL (SAR)',
                  p.grossTotalSar,
                  'SAR',
                  strong: true,
                  waiting: waiting,
                ),
                const SizedBox(height: 12),
                ..._roeFields(),
                const SizedBox(height: 12),
                _moneyRow('SAR in PKR', p.sarInPkr, 'PKR', waiting: waiting),
                // Design 2.10: one row per dollar or dirham code with an
                // ROE, after the riyals in rupees.
                for (final c in p.otherCurrencies)
                  _moneyRow(
                    '${c.code == 'USD' ? 'Dollar' : 'Dirham'} lines: '
                    '${c.code} ${_money2(c.subtotal)} × ${formatRate(c.roe)}',
                    c.inPkr,
                    'PKR',
                    waiting: waiting,
                  ),
                _moneyRow('PKR items', p.pkrItems, 'PKR'),
                _moneyRow(
                  'GROSS TOTAL (PKR)',
                  p.grossTotalPkr,
                  'PKR',
                  strong: true,
                  waiting: waiting,
                ),
                const SizedBox(height: 12),
                _fieldLabel('Discount'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: cc.ink50,
                          border: Border.all(color: cc.line),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: DropdownButton<DiscountType>(
                          value: _discountType,
                          isExpanded: true,
                          underline: const SizedBox.shrink(),
                          items: [
                            for (final d in DiscountType.values)
                              DropdownMenuItem(value: d, child: Text(d.label)),
                          ],
                          onChanged: (d) => setState(() {
                            _discountType = d ?? _discountType;
                            if (_discountType == DiscountType.none) {
                              _discountValue = null;
                              _discountInvalid = false;
                            }
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SizedBox(
                      width: 140,
                      height: 52,
                      child: TextFormField(
                        style: AppType.body(color: cc.textPrimary),
                        key: const ValueKey('discount-value'),
                        // Blank (null) shows an empty field — never a
                        // fake 0 (V-19 D1).
                        initialValue: _discountValue == null
                            ? ''
                            : _fmtNum(_discountValue!),
                        enabled: _discountType != DiscountType.none,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: _inputDecoration(
                          hint: _discountValueHint(),
                          error: _discountInvalid,
                        ),
                        onChanged: (v) {
                          // Blank = no discount (V-19 D1) — that
                          // part stands. But non-empty text that
                          // does not parse (a comma value used to
                          // land here) no longer silently removes
                          // the discount (H-2): commas parse, true
                          // garbage flags the field and holds Save
                          // off with the last good value in place.
                          final r = _parseDecimalInput(v);
                          setState(() {
                            if (v.trim().isEmpty) {
                              _discountValue = null;
                              _discountInvalid = false;
                            } else if (r.value != null) {
                              _discountValue = r.value;
                              _discountInvalid = false;
                            } else {
                              _discountInvalid = true;
                            }
                          });
                        },
                      ),
                    ),
                  ],
                ),
                if (_discountInvalid)
                  _errorText(
                    'Enter the discount as a number — commas are fine, '
                    'e.g. 5,000. The old discount stays until fixed.',
                  ),
                // M3 (2026-12-06): the typed discount does not fit
                // the gross and has been bounded in the model — say
                // so where the discount is typed, instead of
                // silently showing a clamped NET.
                if (p.discountWasClamped && !waiting)
                  _errorText(
                    'Discount is more than the total — NET cannot go '
                    'below Rs 0, so the discount has been limited.',
                  ),
                _helperText(_discountValueHelp()),
                _moneyRow('Discount (PKR)', p.discountPkr, 'PKR',
                    waiting: waiting),
                const SizedBox(height: 12),
                // NET TOTAL hero band — the single most important number
                // on the step gets its own signature moment: deep-navy
                // gradient, white tabular price type, ROE context line.
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg,
                    vertical: AppSpace.lg,
                  ),
                  decoration: BoxDecoration(
                    // AppColors, not cc: cc.ink800 inverts to
                    // near-white in dark mode and swallowed the
                    // white total. The receipt gradient stays
                    // navy in both brightnesses.
                    gradient: AppColors.inkGradient,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    boxShadow: AppShadows.e2,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'NET TOTAL (PKR)',
                        style: AppType.eyebrow(
                          color: AppColors.gold300,
                        ).copyWith(fontSize: 11, letterSpacing: 1.6),
                      ),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          waiting ? '—' : rs(p.netTotalPkr.round()),
                          softWrap: false,
                          style: AppType.price(
                            color: Colors.white,
                          ).copyWith(fontSize: 38),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        waiting
                            ? _waitingSentences.first
                            : 'NET (SAR) ${_grouped(p.netTotalSar)} · '
                                'ROE $_roe',
                        style: AppType.bodySmall(
                          color: Colors.white.withValues(alpha: .78),
                        ).copyWith(fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Grouped money to 2 decimals: 3600 -> "3,600.00".
  static String _money2(double v) {
    final fixed = v.abs().toStringAsFixed(2);
    final parts = fixed.split('.');
    final buf = StringBuffer();
    for (var i = 0; i < parts[0].length; i++) {
      if (i > 0 && (parts[0].length - i) % 3 == 0) buf.write(',');
      buf.write(parts[0][i]);
    }
    return '${v < 0 ? '-' : ''}$buf.${parts[1]}';
  }

  /// A line in the warning colour, under a field.
  Widget _warnText(String message) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(message, style: AppType.bodySmall(color: cc.warning)),
      );

  /// One ROE field: label left, the field right (the SAR row's shape).
  Widget _roeRow({
    required String label,
    required Key fieldKey,
    required String initialValue,
    required bool error,
    required ValueChanged<String> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: AppType.body(color: cc.textPrimary)),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 110,
          height: 52,
          child: TextFormField(
            key: fieldKey,
            style: AppType.body(color: cc.textPrimary),
            initialValue: initialValue,
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
            ),
            // Filled field with a visible focus ring (E3). Red ring
            // while the typed ROE does not parse (H-2).
            decoration: _inputDecoration(error: error),
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  /// The agency line under an ROE field (design 2.10): today's agency
  /// ROE and since when, in the warning colour when review is due; or
  /// that the live table has no agency ROE for the code.
  Widget? _agencyLine(String code) {
    final t = _rateTable;
    if (t == null || !t.isLive) return null;
    final row = t.rows[code];
    if (row == null) {
      return _helperText('No agency ROE for $code — type the rate.');
    }
    final since = row.agencySet.when;
    final due = isRateStale(row.reviewed.when, DateTime.now());
    final text = 'Agency ROE ${formatRate(row.agency)} · since '
        '${since == null ? '—' : pkDay(since)}${due ? ' · review due' : ''}';
    return due ? _warnText(text) : _helperText(text);
  }

  /// The sentence under a field priced below the agency ROE it is
  /// compared with (design 2.6), unless the owner's OK covers it.
  Widget? _belowLine(String code) {
    if (!_belowCodes.contains(code) || _belowOkMatches) return null;
    final snap = _agencyRoe[code];
    if (snap == null) return null;
    return _warnText('Below the agency ROE (${formatRate(snap.roe)}). '
        "Needs the owner's OK.");
  }

  /// The warning a transport or service line in [currency] carries
  /// (design 2.7, 2.10): an old line counted as riyals when saved, or a
  /// code this console does not quote in. Null otherwise, and always
  /// null for an adapter that is not a rate-table source.
  String? _lineWarning(String currency) {
    if (!_rateSource) return null;
    final c = _norm(currency);
    if (c.isEmpty || c == 'SAR' || c == 'PKR') return null;
    final own = kOwnRoeCurrencies.contains(c);
    if (_isExempt(c)) {
      if (!own) {
        return 'Counted as riyals when saved. $c is not a quotation '
            'currency: change this line to SAR, USD, AED or PKR.';
      }
      if (_sheetEngine) {
        return 'Counted as riyals when saved. Dollar and dirham lines are '
            'not available in this console yet: change this line to SAR '
            'or PKR to re-price it.';
      }
      return 'Counted as riyals when saved. Type the $c ROE to re-price it.';
    }
    if (!own) {
      return '$c is not a quotation currency: change this line to SAR, '
          'USD, AED or PKR.';
    }
    return null;
  }

  /// "= Rs 140,000 at ROE 280.00" under a dollar or dirham line that
  /// converts at its own ROE (design 2.10).
  String? _lineRupeesNote(String currency, double total) {
    final roe = _activeCurrencyRoe[_norm(currency)];
    if (roe == null) return null;
    return '= ${rs((total * roe).round())} at ROE ${formatRate(roe)}';
  }

  /// The ROE fields of the price summary and everything said under them
  /// (design 2.4-2.10, 4.4).
  List<Widget> _roeFields() {
    final t = _rateTable;
    final below = _belowCodes;
    final warnings = <String>{
      for (final l in _transport)
        if (l.service.trim().isNotEmpty) ?_lineWarning(l.currency),
      for (final l in _services)
        if (l.service.trim().isNotEmpty) ?_lineWarning(l.currency),
    };
    return [
      _roeRow(
        label: 'ROE (1 SAR = PKR)',
        fieldKey: ValueKey('roe-SAR@$_roeFieldEpoch'),
        initialValue: '$_roe',
        error: _roeInvalid,
        onChanged: (v) {
          // Rates as typed, up to 4 decimals (design 1.2). A changed
          // value takes a fresh snapshot and clears the owner's OK.
          final units = parseRateUnits(v);
          setState(() {
            _roeTouched = true;
            _roeTypedHere = true;
            if (units != null) {
              if (rateToUnits(_roe) != units) _belowOk = null;
              _roe = unitsToRate(units);
              _roeInvalid = false;
              _snapshotFromTable('SAR');
            } else {
              _roeInvalid = true;
            }
          });
        },
      ),
      _helperText('Per quotation — freezes on save.'),
      if (_roeInvalid)
        _errorText(
          'Enter the ROE as a number above 0, with up to 4 decimals — '
          'e.g. 74.50. Totals keep the old ROE until this is fixed.',
        ),
      if (_rateSource) ...[
        if (_ratesLoading)
          _helperText("Loading today's rates…")
        else if (_ratesError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSpace.sm,
              children: [
                Text(
                  "Today's rates could not be loaded: $_ratesError.",
                  style: AppType.bodySmall(color: cc.warning),
                ),
                TextButton(
                  onPressed: _retryRates,
                  child: const Text('Try again'),
                ),
              ],
            ),
          )
        else if (t != null && !t.isLive)
          _helperText('No agency ROE yet — new quotations start at 77 until '
              'the owner saves the first rates.')
        else
          ?_agencyLine('SAR'),
        ?_belowLine('SAR'),
      ],
      if (_ownRoeFields)
        for (final c in _ownCodesInUse) ...[
          const SizedBox(height: 12),
          _roeRow(
            label: 'ROE (1 $c = PKR)',
            fieldKey: ValueKey('roe-$c@$_roeFieldEpoch'),
            initialValue: (_currencyRoe[c] ?? 0) > 0 ? '${_currencyRoe[c]}' : '',
            error: _currencyRoeInvalid.contains(c),
            onChanged: (v) {
              // Invalid or empty text is "no ROE": the lines wait. A
              // valid rate re-prices every line of the code, ends an old
              // line's exemption and takes a fresh snapshot.
              final units = parseRateUnits(v);
              setState(() {
                _roeTypedHere = true;
                final had = _currencyRoe[c];
                if (units == null) {
                  _currencyRoe.remove(c);
                  if (v.trim().isEmpty) {
                    _currencyRoeInvalid.remove(c);
                  } else {
                    _currencyRoeInvalid.add(c);
                  }
                  if (had != null) _belowOk = null;
                } else {
                  if (had == null || rateToUnits(had) != units) {
                    _belowOk = null;
                  }
                  _currencyRoe[c] = unitsToRate(units);
                  _currencyRoeInvalid.remove(c);
                  _oldLineCodes.remove(c);
                  _oldCodesChanged.remove(c);
                  _snapshotFromTable(c);
                }
              });
            },
          ),
          _helperText('Per quotation — freezes on save.'),
          ?_agencyLine(c),
          if (_currencyRoeInvalid.contains(c))
            _errorText('Type the $c ROE as a number above 0, with up to 4 '
                'decimals, for example ${c == 'USD' ? '280.00' : '78.00'}.')
          else if (!((_currencyRoe[c] ?? 0) > 0) && !_isExempt(c))
            _warnText(c == 'USD'
                ? 'Type the USD ROE — dollar lines need their own rate.'
                : 'Type the AED ROE — dirham lines need their own rate.'),
          ?_belowLine(c),
        ],
      if (below.isNotEmpty) ...[
        if (_belowOkMatches)
          _helperText('Approved below the agency ROE by ${_belowOk!.byName} '
              'on ${_okDay(_belowOk!.at)}.'),
        if (_isOwner)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Checkbox(
                  value: _belowOkMatches,
                  onChanged: (v) => setState(() {
                    _belowOk = v == true
                        ? BelowAgencyOk(
                            byName: widget.viewer.name,
                            at: DateTime.fromMillisecondsSinceEpoch(
                                    DateTime.now().millisecondsSinceEpoch,
                                    isUtc: true)
                                .toIso8601String(),
                            roes: {
                              for (final c in below) c: _roeOf(c)!,
                            },
                          )
                        : null;
                  }),
                ),
                Expanded(
                  child: Text(
                    'I approve this ROE below the agency ROE.',
                    style: AppType.bodySmall(color: cc.textPrimary),
                  ),
                ),
              ],
            ),
          )
        else if (!_belowOkMatches)
          _warnText('Save at the agency ROE, or ask the owner to open this '
              'quotation and approve it.'),
      ],
      for (final w in warnings) _warnText(w),
      for (final w in _waitingSentences) _warnText(w),
      if (_canUseTodaysRates) ...[
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: _useTodaysRates,
          child: const Text("Use today's rates"),
        ),
        _helperText(_todaysRatesText),
      ],
    ];
  }

  /// "Mon 7 Dec" for a stored ISO time, or the text as stored.
  static String _okDay(String at) {
    final when = DateTime.tryParse(at);
    return when == null ? at : pkDay(when.toUtc());
  }

  /// Hint + helper for the discount value field, per discount type.
  String _discountValueHint() {
    switch (_discountType) {
      case DiscountType.none:
        return '—';
      case DiscountType.percentage:
        return '%';
      case DiscountType.sarAmount:
        return 'SAR';
      case DiscountType.pkrAmount:
        return 'PKR';
      case DiscountType.roundToTotal:
        return 'PKR total';
    }
  }

  String _discountValueHelp() {
    switch (_discountType) {
      case DiscountType.none:
        return 'Choose a discount type first.';
      case DiscountType.percentage:
        return 'Percent off the total. Example: 10 means 10% off.';
      case DiscountType.sarAmount:
        return 'Amount off, in SAR.';
      case DiscountType.pkrAmount:
        return 'Amount off, in PKR.';
      case DiscountType.roundToTotal:
        return 'The final total in PKR. The discount is the difference.';
    }
  }

  Widget _moneyRow(
    String label,
    double value,
    String ccy, {
    bool strong = false,
    bool waiting = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppType.bodySmall(
                color: strong ? cc.textPrimary : cc.textSecondary,
              ).copyWith(
                fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          // Grouped tabular figures keep money columns aligned. While a
          // total waits for an ROE it shows "—" (design 2.10).
          Text(
            waiting ? '—' : '$ccy ${_grouped(value)}',
            softWrap: false,
            style: AppType.price(color: cc.textPrimary).copyWith(
              fontSize: strong ? 16 : 14.5,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  // ── Payments & review ────────────────────────────────────────────────

  /// Adds the payment form's row. Amount must be more than 0; a bad
  /// amount shows a plain-words error and adds nothing.
  ///
  /// B5: the amount parses through the shared MoneyField parser
  /// (console_components.dart) — commas are accepted ("45,000" is
  /// 45000, where double.tryParse used to reject it), decimals and
  /// letters are refused with the field's own inline reason, and
  /// the saved value is the same whole-rupee amount as before.
  void _addPayment() {
    final parsed = parseMoneyInput(_payAmountCtrl.text);
    final amount = parsed.value;
    if (amount == null || amount <= 0) {
      // Invalid text already carries the field's inline error; an
      // empty field (or 0) gets the plain-words reason here.
      setState(
        () => _payError =
            parsed.isValid ? 'Enter an amount more than 0, in PKR.' : null,
      );
      return;
    }
    setState(() {
      _payments.add(
        QuotationPayment(
          date: _payDate ?? DateTime.now(),
          method: _payMethod,
          reference: _payRefCtrl.text.trim(),
          amountPkr: amount.toDouble(),
          recordedBy: widget.viewer.name,
        ),
      );
      _payError = null;
      _payRefCtrl.clear();
      _payAmountCtrl.clear();
      _payFieldEpoch++;
      _payDate = null;
    });
  }

  Widget _paymentsAndReview() {
    final p = _pricing;
    final remaining = p.netTotalPkr - _received;
    // Design 2.10: no balance and no NET while a total waits for an ROE.
    final waiting = _ratesWaiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _blockTitle('Payments'),
        _blockNote(
          'Add each payment as it arrives: date, method, reference, '
          'amount in PKR.',
        ),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: BorderSide(color: cc.line),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                if (_payments.isEmpty)
                  Text(
                    'No payments added yet — add the first one below.',
                    style: AppType.bodySmall(color: cc.textTertiary),
                  ),
                for (var i = 0; i < _payments.length; i++)
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${_fmtDate(_payments[i].date)} — ${_payments[i].method}',
                              style: AppType.bodySmall(color: cc.textPrimary),
                            ),
                            if (_payments[i].reference.isNotEmpty)
                              Text(
                                _payments[i].reference,
                                style: AppType.bodySmall(
                                    color: cc.textTertiary),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        rs(_payments[i].amountPkr.round()),
                        softWrap: false,
                        style: AppType.price(color: cc.textPrimary)
                            .copyWith(fontSize: 14),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 18),
                        tooltip: 'Remove payment',
                        constraints: const BoxConstraints(
                          minWidth: 44,
                          minHeight: 44,
                        ),
                        onPressed: () => _deletePaymentWithUndo(i),
                      ),
                    ],
                  ),
                const Divider(),
                _moneyRow('Total Received (PKR)', _received, 'PKR'),
                _moneyRow(
                  'Remaining Balance (PKR)',
                  remaining,
                  'PKR',
                  strong: true,
                  waiting: waiting,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        _blockTitle('Add a payment'),
        _dateButton(
          label: 'Payment date',
          value: _payDate,
          onPick: (d) => setState(() => _payDate = d),
        ),
        _fieldRow([
          _dropdownField<String>(
            label: 'Method',
            value: _payMethod,
            items: const ['Bank transfer', 'Cash at office', 'Other'],
            display: (m) => m,
            onChanged: (m) {
              if (m != null) setState(() => _payMethod = m);
            },
          ),
          _textField(
            label: 'Reference',
            controller: _payRefCtrl,
            // S1-21: typing here clears a stale payment error too,
            // like the amount field already does.
            onChanged: (_) {
              if (_payError != null) setState(() => _payError = null);
            },
            helper: 'Bank reference, if any.',
          ),
        ]),
        // B5: the shared MoneyField — comma-tolerant, with the
        // "Will be saved as Rs …" preview, so the amount the
        // operator sees is the amount _addPayment records.
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MoneyField(
                key: ValueKey('pay-amount-$_payFieldEpoch'),
                label: 'Amount (PKR)',
                controller: _payAmountCtrl,
                hintText: 'e.g. 45,000',
                onChanged: (_) => setState(() => _payError = null),
              ),
              _helperText('Amount the customer paid, in PKR.'),
            ],
          ),
        ),
        if (_payError != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_payError!, style: AppType.bodySmall(color: cc.error)),
          ),
        OutlinedButton.icon(
          onPressed: _addPayment,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add payment'),
        ),
        const SizedBox(height: 16),
        _blockTitle('Review before save'),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: BorderSide(color: cc.line),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _kv('Type', '${_type.label} (${_type.code})'),
                _kv('Client', _clientType.label),
                _kv(
                  'Pax',
                  '${_header.adults}A / ${_header.children}C / ${_header.infants}I',
                ),
                _kv('Status', _status.label),
                _kv('NET TOTAL', waiting ? '—' : rs(p.netTotalPkr.round())),
                _kv(
                  'Readiness',
                  _ready ? 'All checks pass' : 'Some checks incomplete',
                ),
                _kv('Terms', 'Terms 1–6 + payment note (company settings)'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Document card: theme, language, and sharing the saved
        // PDF in one place. Preview / print / download of the
        // current draft live in the bottom Document menu — one
        // obvious way for each job, nothing duplicated.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.md + 4),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: cc.gold100,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: Icon(Icons.description_outlined,
                        size: 16, color: cc.gold600),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text('Document', style: AppType.h3(color: cc.textPrimary)),
                ],
              ),
              _miniHeader('Proforma theme'),
              Text(
                'Which proforma renders on Download PDF. Premium is '
                'the default.',
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  for (final t in DocumentTheme.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ConsoleSelectCard(
                          label: t == DocumentTheme.premium
                              ? 'Premium — 4-page magazine'
                              : 'Simple — 1-page dense',
                          selected: _theme == t,
                          onSelected: (v) {
                            if (v) setState(() => _theme = t);
                          },
                        ),
                      ),
                    ),
                ],
              ),
              _miniHeader('Document language'),
              Text(
                'The language every document renders in. Urdu is '
                'right-to-left.',
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
              const SizedBox(height: AppSpace.sm),
              Row(
                children: [
                  for (final l in DocumentLanguage.values)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ConsoleSelectCard(
                          label: l == DocumentLanguage.english
                              ? 'English'
                              : 'Urdu — اردو',
                          selected: _language == l,
                          onSelected: (v) {
                            if (v) {
                              setState(() => _language = l);
                              // One language truth (item 2): this picker is
                              // the source; remember it so other screens'
                              // print-language dialogs pre-select the same.
                              PrintLanguagePreference.remember(l);
                            }
                          },
                        ),
                      ),
                    ),
                ],
              ),
              // Share the stored PDF (owner order 2026-11-28).
              // Shown once this quotation has a number; the actions
              // enable when a PDF is actually stored and stay
              // disabled with the reason otherwise.
              if (_header.quotationNo.isNotEmpty) ...[
                _miniHeader('Share the saved PDF'),
                QuotationPdfActions(
                  number: _saved?.quotationNo ?? _header.quotationNo,
                  customer: _header.customer,
                  pdfUrl: _saved?.pdfUrl ??
                      (_storedPdfUrl.isEmpty ? null : _storedPdfUrl),
                  driveFileId: _saved?.driveFileId ??
                      (_storedDriveFileId.isEmpty
                          ? null
                          : _storedDriveFileId),
                  whatsappPhone: _header.whatsapp,
                  email: _header.email,
                  // Quotations saved since the 2026-12-05 Drive
                  // removal have no stored PDF (audit M6) — render
                  // the SAVED quotation on demand so Preview/Print/
                  // Download and the WhatsApp/Email share-sheet route
                  // work here too. This is the saved document, not
                  // the unsaved draft (the Document menu below is
                  // the draft's route, as the caption says).
                  onDemandPdfBytes: () async {
                    final (bytes, _) = await renderSavedQuotationPdf(
                      widget.adapter,
                      _saved?.quotationNo ?? _header.quotationNo,
                    );
                    return bytes;
                  },
                  // M6 (2026-12-07): Copy link without a stored PDF —
                  // the server's tokenised summary URL.
                  onCopyShareLink: () => quotationShareLink(
                      _saved?.quotationNo ?? _header.quotationNo),
                ),
                const SizedBox(height: AppSpace.sm),
                Text(
                  'The buttons above open the saved PDF. To preview, '
                  'print or download the current draft, use the '
                  'Document menu below.',
                  style: AppType.bodySmall(color: cc.textTertiary),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _readinessCard(),
        const SizedBox(height: 8),
        // Plain-words reason Save is off, shown where the operator
        // looks. Tappable: jumps to what is missing.
        if (_saveHint != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: InkWell(
              onTap: _jumpToFirstMissing,
              borderRadius: BorderRadius.circular(AppRadius.xs),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        _saveHint!,
                        style: AppType.bodySmall(color: cc.warning).copyWith(
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Icon(Icons.arrow_forward, size: 14, color: cc.warning),
                  ],
                ),
              ),
            ),
          ),
        if (_saving)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _busyLabel(_saveStage),
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: 6),
                const LinearProgressIndicator(),
              ],
            ),
          ),
        if (_saveError != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cc.error.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cc.error.withValues(alpha: .4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Not saved. ${_saveError!}',
                  style: AppType.bodySmall(color: cc.error),
                ),
                // The number was issued but the save failed: retry with
                // the SAME number, never mint a second one (M-4).
                if (_retryNumber != null) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _save(retryNo: _retryNumber),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Retry save with the SAME number'),
                  ),
                ],
              ],
            ),
          ),
        if (_saved != null)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: cc.success.withValues(alpha: .1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: cc.success.withValues(alpha: .4)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved. Quotation number: ${_saved!.quotationNo}',
                  style: AppType.bodySmall(
                    color: cc.success,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
                // The save landed but the PDF render failed (M-3): the
                // save stands — say so, and point at Download.
                if (_saved!.pdfError != null)
                  Text(
                    'Saved, but the PDF could not be rendered: '
                    '${_saved!.pdfError}. Use Download PDF below to '
                    'get the document.',
                    style: AppType.bodySmall(color: cc.warning),
                  ),
                if (_saved!.pdfUrl != null)
                  SelectableText(
                    'PDF: ${_saved!.pdfUrl}',
                    style: AppType.bodySmall(color: cc.textPrimary),
                  ),
              ],
            ),
          ),
        Text(
          'Save stores this quotation in this system and issues its '
          'MFLY number.',
          style: AppType.bodySmall(color: cc.textTertiary),
        ),
        const SizedBox(height: 16),
        // Status change as its own clear card.
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppSpace.md + 4),
          decoration: BoxDecoration(
            color: cc.surface,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(color: cc.line),
            boxShadow: AppShadows.e1,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: cc.gold100,
                      borderRadius: BorderRadius.circular(AppRadius.xs),
                    ),
                    child: Icon(Icons.flag_outlined,
                        size: 16, color: cc.gold600),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Text('Change status',
                      style: AppType.h3(color: cc.textPrimary)),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                'A confirmed status creates the booking. Save the '
                'quotation first — a status needs its MFLY number.',
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
              const SizedBox(height: AppSpace.smd),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _dropdownField<QuotationStatus>(
                      label: 'New status',
                      value: _newStatus,
                      items: QuotationStatus.values,
                      display: (s) => s.label,
                      onChanged: (s) {
                        if (s != null) setState(() => _newStatus = s);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: OutlinedButton(
                      // S1-08: off when nothing would change, and while
                      // hydration is still landing (S1-01).
                      onPressed: (_header.quotationNo.isEmpty ||
                              _statusBusy ||
                              _loadingExisting ||
                              _newStatus == _status)
                          ? null
                          : _changeStatus,
                      child:
                          Text(_statusBusy ? 'Updating…' : 'Update status'),
                    ),
                  ),
                ],
              ),
              if (_statusError != null)
                Text(_statusError!,
                    style: AppType.bodySmall(color: cc.error)),
              if (_statusResult != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Status updated to ${_statusResult!.status.label}.',
                        style: AppType.bodySmall(color: cc.success)
                            .copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (_statusResult!.bookingNo != null)
                        Text(
                          'Booking created: ${_statusResult!.bookingNo}',
                          style: AppType.bodySmall(color: cc.textPrimary),
                        ),
                      if (_statusResult!.bookingError != null)
                        Text(
                          'Status saved, but the booking could not be created: '
                          '${_statusResult!.bookingError}',
                          style: AppType.bodySmall(color: cc.warning),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
  // ── Small builders ───────────────────────────────────────────────────

  // Phase 1 form helpers (dev-skill §3.3): a real label above every
  // field, 48px targets, helper text that answers "what do I type here?".
  static const _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String _fmtDate(DateTime? d) =>
      d == null ? '—' : '${d.day} ${_monthsShort[d.month - 1]} ${d.year}';

  /// Filled field treatment (premium v2, 2026-12-06): a soft ice
  /// fill with a 12px radius reads as an app control, where the old
  /// bare outline on white read as a raw web form. Focus is a 2px
  /// ice ring (gold500 — 4.32:1 on the fill, non-text UI needs 3:1)
  /// so the active field is unmistakable at a glance.
  InputDecoration _inputDecoration({String? hint, bool error = false}) =>
      InputDecoration(
        hintText: hint,
        hintStyle: AppType.body(color: cc.textTertiary),
        isDense: true,
        filled: true,
        fillColor: cc.ink50,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: error ? cc.error : cc.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: error ? cc.error : cc.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(
            color: error ? cc.error : cc.gold500,
            width: 2,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: cc.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          borderSide: BorderSide(color: cc.error, width: 2),
        ),
      );

  Widget _fieldLabel(String label) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Text(
      label,
      style: AppType.bodySmall(
        color: cc.textPrimary,
      ).copyWith(fontWeight: FontWeight.w700, fontSize: 13.5),
    ),
  );

  Widget _helperText(String helper) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(helper, style: AppType.bodySmall(color: cc.textTertiary)),
  );

  /// Inline error line under a field (H-1/H-2): rendered below the
  /// 48px field box so the fixed-height layout never overflows.
  Widget _errorText(String message) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(message, style: AppType.bodySmall(color: cc.error)),
  );

  /// Mini section header inside a step or line card: groups fields
  /// under a short plain label (Hotel / Stay / Price) so a long
  /// form reads as a few small groups, not one wall of boxes.
  Widget _miniHeader(String t) => Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 6),
        child: Text(
          t.toUpperCase(),
          style: AppType.eyebrow(color: cc.textTertiary)
              .copyWith(fontSize: 10.5, letterSpacing: 1.2),
        ),
      );

  String _plural(int n, String one, String many) => n == 1 ? one : many;

  /// "More details" disclosure row. Collapsed by default; the
  /// digest keeps hidden values visible in one short line, so
  /// nothing staff entered ever disappears without a trace.
  Widget _moreToggle({
    required bool expanded,
    required String digest,
    required VoidCallback onToggle,
  }) {
    return Semantics(
      button: true,
      expanded: expanded,
      label: 'More details',
      child: Material(
        color: cc.mist.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: SizedBox(
            height: 44,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    expanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: cc.gold600,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'More details',
                    style: AppType.bodySmall(color: cc.gold600)
                        .copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (!expanded && digest.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        digest,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textTertiary),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Line total strip at the card bottom: the total is always
  /// visible (open or collapsed, "More details" open or shut),
  /// with a one-line digest of how it is counted.
  Widget _lineTotalStrip({
    required String amountText,
    required String digest,
  }) {
    // Premium v2: the line's money rides a navy-gradient band (the
    // receipt's smaller sibling) so the popup foot carries weight.
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'LINE TOTAL',
                  style: AppType.eyebrow(color: AppColors.gold300)
                      .copyWith(fontSize: 10.5, letterSpacing: 1.3),
                ),
                if (digest.isNotEmpty)
                  Text(
                    digest,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(
                            color: Colors.white.withValues(alpha: .78))
                        .copyWith(fontSize: 11.5),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Text(
            amountText,
            softWrap: false,
            style: AppType.price(color: Colors.white).copyWith(fontSize: 20),
          ),
        ],
      ),
    );
  }

  /// Parses a decimal rate/count input, comma-tolerant. Returns
  /// `(value, null)` when usable, `(null, null)` for blank text
  /// (the caller decides what blank means), and `(null, reason)`
  /// for text that cannot be used. Pure and total — never throws,
  /// never silently zeroes (H-1/H-2).
  ///
  /// E-11: delegates to the shared [parseDecimalInput] (same
  /// comma/space stripping, one decimal point, never silent-zero)
  /// adapted to this record shape, instead of a private copy of
  /// the grammar. One semantic difference is preserved on purpose:
  /// the old private parser accepted scientific notation via
  /// `double.tryParse` ("1e3" = 1000) and a leading "+", which the
  /// shared regex rejects — so a shared-parse refusal falls back
  /// to that acceptance for finite, non-negative values. Pricing
  /// behaviour is therefore identical for every input the old
  /// parser accepted; only the grammar now lives in one place.
  ({double? value, String? error}) _parseDecimalInput(String raw) {
    final shared = parseDecimalInput(raw);
    if (shared.isValid) return (value: shared.value, error: null);
    final cleaned =
        raw.trim().replaceAll(',', '').replaceAll(' ', '');
    final legacy = double.tryParse(cleaned);
    if (legacy != null && legacy.isFinite && legacy >= 0) {
      return (value: legacy, error: null);
    }
    if (legacy != null && legacy < 0) {
      return (value: null, error: 'This cannot be negative.');
    }
    return (
      value: null,
      error: 'Enter a number — commas are fine, e.g. 1,250.50.',
    );
  }

  /// Whole-number variant of [_parseDecimalInput] for count fields
  /// (rooms, pax, beds, qty). Same comma tolerance, same contract.
  ///
  /// E-11: delegates to the shared [parseMoneyInput] — functionally
  /// the whole-number grammar (digits only, commas fine, decimals
  /// refused, never silent-zero) — adapted to this record shape.
  /// [parsePkr] is deliberately NOT used: it is the stored/import
  /// cell parser (strips currency words, accepts "25,000.00"), so
  /// it would change what typed counts mean. The one legacy
  /// difference is preserved like [_parseDecimalInput]: the old
  /// parser accepted a leading "+" via `int.tryParse`, so a
  /// shared-parse refusal falls back to that acceptance for
  /// non-negative values.
  ({int? value, String? error}) _parseIntInput(String raw) {
    final shared = parseMoneyInput(raw);
    if (shared.isValid) return (value: shared.value, error: null);
    final cleaned =
        raw.trim().replaceAll(',', '').replaceAll(' ', '');
    final legacy = int.tryParse(cleaned);
    if (legacy != null && legacy >= 0) {
      return (value: legacy, error: null);
    }
    if (legacy != null && legacy < 0) {
      return (value: null, error: 'This cannot be negative.');
    }
    return (
      value: null,
      error: 'Enter a whole number — commas are fine, e.g. 1,000.',
    );
  }

  /// Records whether a line number field currently parses. Only
  /// rebuilds when the flag actually changes, so typing a valid
  /// value costs no extra frame beyond the caller's own setState.
  void _setNumValid(String fieldKey, bool valid) {
    final changed = valid
        ? _invalidNumFields.remove(fieldKey)
        : _invalidNumFields.add(fieldKey);
    if (changed && mounted) setState(() {});
  }

  /// Drops validity flags for a removed line's fields — a deleted
  /// line must never leave Save blocked behind it.
  void _dropInvalidFor(String keyPrefix) {
    _invalidNumFields.removeWhere((k) => k.startsWith(keyPrefix));
  }

  /// S1-19: delete one line with an Undo affordance. A mis-tap on a
  /// fully-priced line used to be unrecoverable except by retyping.
  /// The exact line object and its key go back at the same index —
  /// field values live in the model (the keyed fields re-read them
  /// by [ValueKey]), and the validity flags dropped with the line
  /// are restored too, so Undo returns the line exactly as it was,
  /// including a half-typed invalid rate still blocking Save.
  void _deleteLineWithUndo<T>({
    required List<T> lines,
    required List<int> keys,
    required int index,
    required String keyPrefix,
    required String label,
  }) {
    final removed = lines[index];
    final removedKey = keys[index];
    final droppedFlags = _invalidNumFields
        .where((k) => k.startsWith(keyPrefix))
        .toSet();
    setState(() {
      _dropInvalidFor(keyPrefix);
      lines.removeAt(index);
      keys.removeAt(index);
    });
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: Text('$label removed.'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          if (!mounted) return;
          setState(() {
            final at = index > lines.length ? lines.length : index;
            lines.insert(at, removed);
            keys.insert(at, removedKey);
            _invalidNumFields.addAll(droppedFlags);
          });
        },
      ),
    ));
  }

  /// S1-19 (payments): same undo for a recorded payment row.
  /// Payments carry no line key or validity flags — the object
  /// itself is the whole state.
  void _deletePaymentWithUndo(int index) {
    final removed = _payments[index];
    setState(() => _payments.removeAt(index));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(SnackBar(
      content: const Text('Payment removed.'),
      action: SnackBarAction(
        label: 'Undo',
        onPressed: () {
          if (!mounted) return;
          setState(() {
            final at =
                index > _payments.length ? _payments.length : index;
            _payments.insert(at, removed);
          });
        },
      ),
    ));
  }

  /// One-line, capped rendering of an error for operator-facing
  /// messages (M-12): the reason stays diagnosable without
  /// dumping a raw exception blob into the UI.
  String _plainReason(Object e) {
    var s = e.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    s = s.replaceFirst(RegExp(r'^(Exception|Error):\s*'), '');
    if (s.length > 180) s = '${s.substring(0, 180)}…';
    return s.isEmpty ? 'unknown error' : s;
  }

  /// Text field kept by a controller (step 1, payment form): typing
  /// survives rebuilds.
  Widget _textField({
    required String label,
    required TextEditingController controller,
    required ValueChanged<String> onChanged,
    TextInputType? keyboardType,
    String? helper,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              controller: controller,
              keyboardType: keyboardType,
              decoration: _inputDecoration(),
              onChanged: onChanged,
            ),
          ),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Text field for a line row, kept by a stable key so typed text stays
  /// with its line across rebuilds and deletions.
  Widget _keyedTextField({
    required String fieldKey,
    required String label,
    required String initialValue,
    required ValueChanged<String> onChanged,
    TextInputType? keyboardType,
    String? helper,
    int epoch = 0,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              // See _dlgNumField: epoch rebuilds the field when a
              // master pick changes initialValue.
              key: ValueKey('$fieldKey@$epoch'),
              initialValue: initialValue,
              keyboardType: keyboardType,
              decoration: _inputDecoration(),
              onChanged: onChanged,
            ),
          ),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  /// Number field for a line row. Comma-tolerant decimal parse
  /// (H-1): "1,250.50" is a rate, not a typo. Text that does not
  /// parse (or a cleared field) keeps the last good value in the
  /// model but flags the field with an inline error and holds
  /// Save/documents off — the old value can never price silently.
  Widget _keyedNumField({
    required String fieldKey,
    required String label,
    required double initialValue,
    required ValueChanged<double> onChanged,
    String? helper,
  }) {
    final invalid = _invalidNumFields.contains(fieldKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              key: ValueKey(fieldKey),
              initialValue: _fmtNum(initialValue),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: _inputDecoration(error: invalid),
              onChanged: (v) {
                final r = _parseDecimalInput(v);
                if (r.value != null) {
                  _setNumValid(fieldKey, true);
                  onChanged(r.value!);
                } else {
                  _setNumValid(fieldKey, false);
                }
              },
            ),
          ),
          if (invalid)
            _errorText('Enter a number — commas are fine, e.g. 1,250.50.'),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Whole-number field for a line row. Same contract as
  /// [_keyedNumField] (M-6): comma-tolerant, unparseable or
  /// cleared text flags the field and holds Save off instead of
  /// silently keeping the old count.
  Widget _keyedIntField({
    required String fieldKey,
    required String label,
    required int initialValue,
    required ValueChanged<int> onChanged,
    String? helper,
  }) {
    final invalid = _invalidNumFields.contains(fieldKey);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: TextFormField(
              style: AppType.body(color: cc.textPrimary),
              key: ValueKey(fieldKey),
              initialValue: '$initialValue',
              keyboardType: TextInputType.number,
              decoration: _inputDecoration(error: invalid),
              onChanged: (v) {
                final r = _parseIntInput(v);
                if (r.value != null) {
                  _setNumValid(fieldKey, true);
                  onChanged(r.value!);
                } else {
                  _setNumValid(fieldKey, false);
                }
              },
            ),
          ),
          if (invalid)
            _errorText('Enter a whole number — commas are fine, e.g. 1,000.'),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Two fields side by side (one column on very narrow screens is
  /// handled by the panel's own width; fields shrink, never clip).
  Widget _fieldRow(List<Widget> children) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: children[i]),
        ],
      ],
    );
  }

  /// Date picker button (48px). Shows the picked date, or "Choose date".
  Widget _dateButton({
    required String label,
    required DateTime? value,
    required ValueChanged<DateTime?> onPick,
    String? helper,
  }) {
    // Premium v2: a big tappable date card — calendar disc, the
    // date set large, chevron trailing. A chosen date earns the
    // ice border + tint so "filled" reads at a glance. The picker
    // call is unchanged.
    final set = value != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          Material(
            color: set ? cc.gold100 : cc.ink50,
            borderRadius: BorderRadius.circular(AppRadius.sm),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: value ?? DateTime.now(),
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (picked != null) onPick(picked);
              },
              child: Container(
                height: 56,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(
                    color: set ? cc.gold400 : cc.line,
                    width: set ? 1.5 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: set ? cc.gold600 : cc.surface,
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: set ? cc.gold600 : cc.line),
                      ),
                      child: Icon(Icons.calendar_today_outlined,
                          size: 17,
                          color: set ? Colors.white : cc.ink600),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        value == null ? 'Choose date' : _fmtDate(value),
                        style: AppType.body(
                                color: set
                                    ? cc.textPrimary
                                    : cc.textTertiary)
                            .copyWith(
                                fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(Icons.chevron_right,
                        size: 20, color: cc.textTertiary),
                  ],
                ),
              ),
            ),
          ),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Minus / value / plus stepper with 48px targets.
  Widget _stepper({
    required String label,
    String? sub,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    // Premium v2: each traveller count is a friendly card with big
    // round −/+ buttons (44px) and a plain-words caption, instead
    // of bare icon buttons on a hairline row.
    Widget stepButton(IconData icon, String tip, VoidCallback? onTap,
        {required bool filled}) {
      return Material(
        color: filled ? cc.gold600 : cc.surface,
        shape: CircleBorder(
          side: BorderSide(color: filled ? cc.gold600 : cc.lineStrong),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Tooltip(
            message: tip,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Icon(
                icon,
                size: 20,
                color: onTap == null
                    ? cc.textTertiary
                    : filled
                        ? Colors.white
                        : cc.ink600,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: AppType.body(color: cc.textPrimary)
                      .copyWith(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                if (sub != null)
                  Text(
                    sub,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 12),
                  ),
              ],
            ),
          ),
          stepButton(
            Icons.remove,
            'One less',
            value > 0 ? () => onChanged(value - 1) : null,
            filled: false,
          ),
          SizedBox(
            width: 44,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: AppType.price(color: cc.textPrimary)
                  .copyWith(fontSize: 19),
            ),
          ),
          stepButton(Icons.add, 'One more', () => onChanged(value + 1),
              filled: true),
        ],
      ),
    );
  }

  /// Dropdown field (48px) with a real label above it. [hint] shows
  /// while [value] is null; [fieldKey] rebuilds the field when its value
  /// is set from outside (its initial value is read once).
  Widget _dropdownField<T>({
    required String label,
    required T value,
    required List<T> items,
    required String Function(T) display,
    required ValueChanged<T?> onChanged,
    String? helper,
    String? hint,
    Key? fieldKey,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _fieldLabel(label),
          SizedBox(
            height: 52,
            child: DropdownButtonFormField<T>(
              key: fieldKey,
              initialValue: value,
              isExpanded: true,
              hint: hint == null
                  ? null
                  : Text(hint, style: AppType.body(color: cc.textTertiary)),
              decoration: _inputDecoration(),
              items: [
                for (final item in items)
                  DropdownMenuItem(value: item, child: Text(display(item))),
              ],
              onChanged: onChanged,
            ),
          ),
          if (helper != null) _helperText(helper),
        ],
      ),
    );
  }

  /// Banner shown on line steps when masters failed to load.
  Widget _mastersNote() {
    if (_mastersLoading || _mastersError == null) {
      return const SizedBox.shrink();
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: cc.ink50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cc.line),
      ),
      child: Text(
        'Masters could not load ($_mastersError). You can still type '
        'each line by hand.',
        style: AppType.bodySmall(color: cc.ink700),
      ),
    );
  }

  /// Recent quotations on the same page (owner order 2026-12-05):
  /// the desk's latest work, one tap from opening. Same adapter
  /// rows and viewer scope as the list screen; display only — a
  /// tap opens that quotation through the list's own push.
  Widget _recentQuotationsStrip({bool capped = false}) {
    // Rows part: capped (right rail) scrolls internally so the strip
    // can never squeeze the Summary panel out of a short rail
    // (2026-12-06: at 1409x666 the strip's intrinsic height left the
    // Expanded summary at 0 and NET TOTAL vanished).
    final Widget rowsPart;
    if (_recentLoading) {
      rowsPart = Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
        child: Row(children: [
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: AppSpace.sm),
          Text('Loading…', style: AppType.bodySmall(color: cc.textTertiary)),
        ]),
      );
    } else if (_recentError != null) {
      rowsPart = Text(_recentError!,
          style: AppType.bodySmall(color: cc.textTertiary));
    } else if (_recent.isEmpty) {
      rowsPart = Text(
        'No quotations yet — this will be the first.',
        style: AppType.bodySmall(color: cc.textTertiary),
      );
    } else {
      rowsPart = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < _recent.length; i++) ...[
            if (i > 0) const Divider(height: AppSpace.md),
            _recentRow(_recent[i]),
          ],
        ],
      );
    }
    return Container(
      padding: const EdgeInsets.all(AppSpace.md + 4),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: cc.gold100,
                  shape: BoxShape.circle,
                  border: Border.all(color: cc.gold200),
                ),
                child:
                    Icon(Icons.history_outlined, size: 17, color: cc.gold600),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Recent quotations',
                    style: AppType.h3(color: cc.textPrimary)
                        .copyWith(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              Container(
                decoration: BoxDecoration(
                  color: cc.mist,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.refresh, size: 18),
                  tooltip: 'Refresh recent quotations',
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  onPressed: _recentLoading ? null : _loadRecent,
                ),
              ),
            ],
          ),
          if (capped)
            Flexible(child: SingleChildScrollView(child: rowsPart))
          else
            rowsPart,
        ],
      ),
    );
  }

  /// One recent-quotation row: number + customer/type on the
  /// left, status pill + NET (tabular) on the right.
  Widget _recentRow(_RecentQuotation r) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openRecent(r),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        hoverColor: cc.gold100.withValues(alpha: .5),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.number,
                      // One line, never wrapped: the right column
                      // (pill + amount) takes its intrinsic width,
                      // so a long number ellipsises instead of
                      // breaking over two lines.
                      softWrap: false,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.price(color: cc.textPrimary)
                          .copyWith(fontSize: 13.5),
                    ),
                    Text(
                      '${r.customer.isEmpty ? '—' : r.customer} · ${r.type.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(color: cc.textTertiary),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpace.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _recentStatusChip(r.status),
                  const SizedBox(height: 4),
                  Text(
                    rs(r.netTotalPkr.round()),
                    style: AppType.price(color: cc.textPrimary)
                        .copyWith(fontSize: 14),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _blockTitle(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          t,
          style: AppType.h3(color: cc.textPrimary)
              .copyWith(fontSize: 19, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Container(
          width: 36,
          height: 3,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [cc.gold500, cc.gold400]),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    ),
  );

  /// Quotation type selector as premium tiles (owner complaint
  /// 2026-12-05: the plain pill chips read as unfinished). Same
  /// selection logic and type codes — the H/V/T/O grammar still
  /// drives steps and masters kinds; only the presentation changed.
  /// 4-across on desktop, 3 at mid widths, 2 at 390px.
  ///
  /// Since the 2026-12-06 layout pass the grid lives in the Change
  /// dialog (step 1 shows a compact type bar instead — the wizard
  /// already chose the type, so step 1 must not re-ask it with eight
  /// cards). [onPicked] lets the dialog close itself on a tap; the
  /// selection itself is the same setState it always was.
  Widget _typeTiles({VoidCallback? onPicked}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final cols = w >= 560 ? 4 : (w >= 380 ? 3 : 2);
        const gap = AppSpace.sm;
        final tileW = (w - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in QuotationType.values)
              SizedBox(width: tileW, child: _typeTile(t, onPicked: onPicked)),
          ],
        );
      },
    );
  }

  IconData _typeIcon(QuotationType t) => switch (t) {
        QuotationType.umrahFullPackage => Icons.mosque_outlined,
        QuotationType.hotel => Icons.hotel_outlined,
        QuotationType.umrahVisa => Icons.badge_outlined,
        QuotationType.transportZiyarat => Icons.directions_bus_outlined,
        QuotationType.tourPackage => Icons.tour_outlined,
        QuotationType.visitVisa => Icons.public_outlined,
        QuotationType.airTicket => Icons.confirmation_number_outlined,
        QuotationType.customOther => Icons.category_outlined,
      };

  /// One type tile: icon chip, label, code. Selected = navy fill +
  /// ice ring + check (the fill and ring ARE the state, colour is
  /// never alone — the check and the semantics carry it too).
  Widget _typeTile(QuotationType t, {VoidCallback? onPicked}) {
    final selected = _type == t;
    // Premium v2: the selected tile wears the logo gradient
    // (AppColors — stays navy in dark mode, where cc.ink800 used
    // to invert to near-white and swallow the white label).
    return Semantics(
      button: true,
      selected: selected,
      label: '${t.label} (${t.code})',
      child: _HoverLift(
        builder: (hover) => Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Ink(
            decoration: BoxDecoration(
              gradient: selected ? AppColors.inkGradient : null,
              color: selected ? null : cc.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              boxShadow: (selected || hover)
                  ? AppShadows.e1
                  : const <BoxShadow>[],
            ),
            child: InkWell(
              onTap: () {
                setState(() => _type = t);
                onPicked?.call();
              },
              borderRadius: BorderRadius.circular(AppRadius.md),
              hoverColor: cc.gold100.withValues(alpha: .55),
              splashColor: cc.gold100,
              child: AnimatedContainer(
                duration: AppMotion.uiBase,
                curve: Curves.easeOutCubic,
                height: 100,
                padding: const EdgeInsets.all(AppSpace.smd),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(
                    color: selected
                        ? AppColors.gold500
                        : (hover ? cc.gold400 : cc.line),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.white.withValues(alpha: .16)
                                : cc.gold100,
                            borderRadius: BorderRadius.circular(AppRadius.xs),
                          ),
                          child: Icon(
                            _typeIcon(t),
                            size: 17,
                            color: selected
                                ? AppColors.gold300
                                : cc.gold600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          t.label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.body(
                            color: selected ? Colors.white : cc.textPrimary,
                          ).copyWith(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          t.code,
                          style: AppType.labelSmall(
                            color: selected
                                ? AppColors.gold300
                                : cc.textTertiary,
                          ).copyWith(letterSpacing: 1.1),
                        ),
                      ],
                    ),
                    if (selected)
                      const Positioned(
                        top: 0,
                        right: 0,
                        child: Icon(
                          Icons.check_circle,
                          size: 18,
                          color: AppColors.gold500,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Compact selected-type bar for step 1 (2026-12-06 layout pass).
  /// The wizard already chose the type, so step 1 shows WHAT was
  /// chosen — icon chip, label, code — with one quiet Change action
  /// that reopens the tile grid in a dialog. One screen, one job:
  /// step 1 is for the customer, not for re-asking the type.
  Widget _typeBar() {
    // Premium v2: the chosen service reads as a selected card —
    // a gradient accent edge, a navy icon disc, the name big, the
    // code as a chip. White card + e1 so it sits above the form.
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 4,
              decoration: BoxDecoration(
                gradient: AppColors.inkGradient,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 14),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                gradient: AppColors.inkGradient,
                shape: BoxShape.circle,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2E102748),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Icon(_typeIcon(_type),
                  size: 22, color: AppColors.gold300),
            ),
            const SizedBox(width: AppSpace.smd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'QUOTATION TYPE',
                    style: AppType.eyebrow(color: cc.textTertiary)
                        .copyWith(fontSize: 10, letterSpacing: 1.4),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          _type.label,
                          style: AppType.body(color: cc.textPrimary)
                              .copyWith(
                                  fontSize: 17, fontWeight: FontWeight.w800),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: cc.ink50,
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          border: Border.all(color: cc.line),
                        ),
                        child: Text(
                          _type.code,
                          style: AppType.bodySmall(color: cc.ink600)
                              .copyWith(
                                  fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44),
                foregroundColor: cc.textPrimary,
                side: BorderSide(color: cc.line),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
              ),
              onPressed: _changeTypeDialog,
              icon: const Icon(Icons.swap_horiz, size: 17),
              label: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }

  /// The type grid, on demand: same tiles, same selection logic —
  /// a tap sets the type (steps re-derive from it exactly as before)
  /// and closes the dialog.
  Future<void> _changeTypeDialog() async {
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) => Dialog(
        backgroundColor: cc.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.xl),
        ),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 680,
            maxHeight: MediaQuery.sizeOf(dlgCtx).height * .92,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 12, 0),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        gradient: AppColors.inkGradient,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.swap_horiz,
                          size: 20, color: AppColors.gold300),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Quotation type',
                        style: AppType.h2(color: cc.textPrimary)
                            .copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: cc.mist,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        onPressed: () => Navigator.of(dlgCtx).pop(),
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
                child: Text(
                  'Steps change to match the type. Nothing you have '
                  'entered is lost.',
                  style: AppType.bodySmall(color: cc.textTertiary),
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                  child: _typeTiles(
                    onPicked: () => Navigator.of(dlgCtx).pop(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Read-only facts about this quotation as one compact chip strip
  /// (number, status, prepared-by, validity). These are status, not
  /// inputs — as full-width label/value rows they made step 1 read
  /// as a form dump; as chips they read at a glance.
  Widget _metaStrip() {
    Widget chip(String label, String value) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: cc.mist,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label  ',
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
                ),
                TextSpan(
                  text: value,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        );
    return Wrap(
      spacing: AppSpace.sm,
      runSpacing: AppSpace.sm,
      children: [
        chip(
          'Quotation No',
          _header.quotationNo.isEmpty
              ? 'Issued on save'
              : _header.quotationNo,
        ),
        chip('Status', _status.label),
        if (_header.preparedBy.trim().isNotEmpty)
          chip('Prepared by', _header.preparedBy.trim()),
        chip('Valid until', '3 days from save'),
      ],
    );
  }

  /// Section header for step 1's field groups: icon chip + title +
  /// hairline, so the customer form reads as a few named groups
  /// instead of one wall of boxes.
  Widget _sectionHeader(IconData icon, String title, {String? subtitle}) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.smd),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: cc.gold100,
              shape: BoxShape.circle,
              border: Border.all(color: cc.gold200),
            ),
            child: Icon(icon, size: 17, color: cc.gold600),
          ),
          const SizedBox(width: AppSpace.smd),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: AppType.body(color: cc.textPrimary)
                    .copyWith(fontSize: 16, fontWeight: FontWeight.w800),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 12),
                ),
            ],
          ),
          const SizedBox(width: AppSpace.smd),
          Expanded(
            child: Container(
              height: 1.5,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    cc.gold300.withValues(alpha: .8),
                    cc.gold300.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Readiness checklist as real checklist UI: a bordered card with an
  /// "X/5 ready" status pill, a progress bar, and checkbox rows. Every
  /// rule is still the same _readiness data that gates the final save —
  /// presentation only.
  Widget _readinessCard() {
    final checks = _readiness;
    final done = checks.where((r) => r.ok).length;
    final allDone = done == checks.length;
    return Container(
      padding: const EdgeInsets.all(AppSpace.md + 4),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Readiness check',
                  style: AppType.h3(color: cc.textPrimary)
                      .copyWith(fontSize: 16, fontWeight: FontWeight.w800)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: (allDone ? cc.success : cc.warning).withValues(
                    alpha: .14,
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  '$done/${checks.length} ready',
                  style: AppType.bodySmall(
                    color: allDone ? cc.success : cc.warning,
                  ).copyWith(fontSize: 11.5, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.smd),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: checks.isEmpty ? 0 : done / checks.length,
              minHeight: 8,
              backgroundColor: cc.mist,
              valueColor: AlwaysStoppedAnimation(
                allDone ? cc.success : cc.gold600,
              ),
            ),
          ),
          const SizedBox(height: AppSpace.smd),
          for (final r in checks)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: ConsoleSelectCard(
                label: r.label,
                selected: r.ok,
                // Display-only: readiness is computed from the form, so
                // there is no tap target — the button IS the state
                // (navy = ready, ring = pending).
              ),
            ),
        ],
      ),
    );
  }

  Widget _blockNote(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(t, style: AppType.bodySmall(color: cc.textTertiary)),
  );

  /// Empty state for a line step: a designed invitation, not a
  /// blank — soft icon disc, one line saying what is empty, and
  /// (where the step has a single add action) the primary button
  /// that fills it. While empty, that button is the step's ONE
  /// primary action; the quiet outline add-button below the rows
  /// only appears once a line exists.
  Widget _emptyState({
    required IconData icon,
    required String line,
    String? sub,
    String? actionLabel,
    VoidCallback? onAction,
  }) =>
      Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.lg,
          vertical: 28,
        ),
        decoration: BoxDecoration(
          color: cc.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: cc.line),
          boxShadow: AppShadows.e1,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: cc.gold100,
                shape: BoxShape.circle,
                border: Border.all(color: cc.gold200, width: 1.5),
              ),
              child: Icon(icon, size: 30, color: cc.gold600),
            ),
            const SizedBox(height: AppSpace.md),
            Text(
              line,
              textAlign: TextAlign.center,
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (sub != null) ...[
              const SizedBox(height: 4),
              Text(
                sub,
                textAlign: TextAlign.center,
                style: AppType.bodySmall(color: cc.textTertiary),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpace.md),
              GradientPrimaryButton(
                label: actionLabel,
                icon: Icons.add,
                onPressed: onAction,
              ),
            ],
          ],
        ),
      );

  Widget _addLineButton(String label, VoidCallback onPressed) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: SizedBox(
      width: double.infinity,
      height: 48,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          backgroundColor: cc.ink50,
          foregroundColor: cc.gold700,
          side: BorderSide(color: cc.gold300),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          textStyle: AppType.button().copyWith(fontSize: 14),
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.add, size: 18),
        label: Text(label),
      ),
    ),
  );

  Widget _kv(String label, String value) {
    if (value.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: LayoutBuilder(
        builder: (context, c) {
          final labelStyle = AppType.bodySmall(color: cc.textTertiary);
          final valueStyle = AppType.bodySmall(color: cc.textPrimary);
          // Narrow: label above value, so neither is squeezed.
          if (c.maxWidth < 420) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: labelStyle),
                Text(value, style: valueStyle),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 170, child: Text(label, style: labelStyle)),
              Expanded(child: Text(value, style: valueStyle)),
            ],
          );
        },
      ),
    );
  }
}

/// Grouped money for display: 120813000 → "120,813,000".
/// Display only — field text keeps its own formatter so typed
/// values round-trip exactly as before. Top-level because the
/// NET bar widget shares it with the builder state.
String _grouped(double v) {
  final neg = v < 0;
  final abs = v.abs();
  final s =
      abs == abs.roundToDouble() ? abs.toStringAsFixed(0) : abs.toStringAsFixed(2);
  final parts = s.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (var i = 0; i < intPart.length; i++) {
    if (i > 0 && (intPart.length - i) % 3 == 0) buf.write(',');
    buf.write(intPart[i]);
  }
  final out = parts.length > 1 ? '$buf.${parts[1]}' : '$buf';
  return neg ? '-$out' : out;
}

/// Rail warning in plain words: what to do, not what is wrong.
/// The validity reasons themselves are unchanged (they live in
/// quotation_step_validity.dart); this only rewords the display.
String _railGuidance(String reason) => switch (reason) {
      'customer name missing' => 'Add customer name',
      'travellers missing' => 'Add travellers',
      'travel dates missing' => 'Add travel dates',
      'agent details missing' => 'Add agent + code',
      'stay dates missing' => 'Add stay dates',
      'check-out must be after check-in' => 'Fix stay dates',
      'hotel line: check-out must be after check-in missing' =>
        'Fix stay dates',
      'rate missing' => 'Add a rate',
      'duration missing' => 'Add duration',
      'no priced lines yet' => 'Price a line first',
      'adults/children/infants pax missing' => 'Add travellers',
      'take-off and return dates missing' => 'Add travel dates',
      'at least one priced line missing' => 'Price a line first',
      'agent / agency + agent code (b2b) missing' => 'Add agent + code',
      'valid numbers (fix highlighted fields) missing' =>
        'Fix highlighted fields',
      'saved quotation finished loading missing' => 'Wait for loading',
      'client type b2c missing' => 'Check client type',
      'rates finished loading missing' => 'Wait for rates',
      'an roe for every currency used missing' => 'Type each ROE',
      'every line in a currency this console offers missing' =>
        'Change the line currency',
      "owner's ok for an roe below the agency roe missing" => 'Ask the owner',
      'your approval for an roe below the agency roe missing' =>
        'Tick the approval',
      _ => reason,
    };

/// Step rail for the quotation builder — numbered markers for a
/// genuine sequence. Phase 2 (item 10): the marker now carries
/// the step's VALIDITY, not just position — valid = success check,
/// incomplete = amber ring with the reason under the label, todo =
/// muted number. The current step keeps its filled marker (it is
/// where you are; its validity shows when you leave it). Tappable;
/// 160ms transitions, no layout shift.
///
/// B5 (spec §4.3): on wide screens the rail stands vertically at
/// the left of the builder; on narrow screens it keeps the
/// horizontal strip across the top. Same steps, same states, same
/// taps in both shapes — only the axis changes.
/// Hover lift for tappable cards (premium v2): on pointer hover the
/// card lifts 1px and picks up a shadow — cheap transform/opacity
/// motion (app-web-design §5.7), no layout thrash. The builder
/// receives the hover state so callers can also tint borders.
class _HoverLift extends StatefulWidget {
  const _HoverLift({required this.builder});

  final Widget Function(bool hover) builder;

  @override
  State<_HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<_HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: AppMotion.uiFast,
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -1 : 0, 0),
        child: widget.builder(_hover),
      ),
    );
  }
}

class _StepRail extends StatelessWidget {
  const _StepRail({
    required this.steps,
    required this.states,
    required this.current,
    required this.onTap,
    this.vertical = false,
  });

  final List<({String title, IconData icon, Widget content})> steps;

  /// Validity per step, aligned with [steps] (see
  /// quotation_step_validity.dart). Display only — never the gate.
  final List<QuotationStepState> states;
  final int current;
  final ValueChanged<int> onTap;

  /// Vertical left rail (wide screens) instead of the top strip.
  final bool vertical;

  QuotationStepState _stateAt(int i) => i < states.length
      ? states[i]
      : (validity: QuotationStepValidity.todo, reason: null);

  @override
  Widget build(BuildContext context) {
    if (vertical) return _verticalRail();
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.smd,
      ),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(bottom: BorderSide(color: cc.line)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < steps.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: 28,
                      height: 3,
                      margin:
                          const EdgeInsets.symmetric(horizontal: AppSpace.sm),
                      decoration: BoxDecoration(
                        color: i <= current ? cc.gold500 : cc.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  _RailStep(
                    index: i,
                    title: steps[i].title,
                    state: _stateAt(i),
                    current: i == current,
                    done: i < current &&
                        _stateAt(i).validity == QuotationStepValidity.valid,
                    onTap: () => onTap(i),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          _journeyProgress(),
        ],
      ),
    );
  }

  /// Journey progress: how much of the quotation is ready, as a
  /// bar + caption. Reads the same per-step validity the markers
  /// show — display only, never the save gate.
  Widget _journeyProgress() {
    final total = steps.length;
    var done = 0;
    for (var i = 0; i < total; i++) {
      if (_stateAt(i).validity == QuotationStepValidity.valid) done++;
    }
    final frac = total == 0 ? 0.0 : done / total;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(children: [
          Expanded(
            child: Text(
              'Step ${current + 1} of $total',
              style: AppType.bodySmall(color: cc.textSecondary)
                  .copyWith(fontSize: 11.5, fontWeight: FontWeight.w600),
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: cc.gold100,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(color: cc.gold200),
            ),
            child: Text(
              '$done ready',
              style: AppType.bodySmall(color: cc.gold700)
                  .copyWith(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            return Stack(children: [
              Container(
                height: 6,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: cc.mist,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              AnimatedContainer(
                duration: AppMotion.uiBase,
                curve: Curves.easeOutCubic,
                height: 6,
                width: constraints.maxWidth * frac,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [cc.gold600, cc.gold400],
                  ),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ]);
          },
        ),
      ],
    );
  }

  /// The left rail: the same steps stacked, connectors running
  /// down through the markers' centres.
  Widget _verticalRail() {
    return Container(
      width: 232,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd,
        vertical: AppSpace.md,
      ),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(right: BorderSide(color: cc.line)),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _journeyProgress(),
            const SizedBox(height: AppSpace.md),
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0)
                Padding(
                  // _RailStep pads 8px then centres a 30px marker:
                  // the connector sits on that centre line (23px).
                  // The Align is load-bearing: this Column stretches
                  // its children, and a tight width overrides the
                  // connector's width:2 — the "grey bars" under
                  // every step were this 2px line stretched to the
                  // full rail width.
                  padding: const EdgeInsets.only(left: 22),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 3,
                      height: 18,
                      decoration: BoxDecoration(
                        color: i <= current ? cc.gold500 : cc.line,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              _RailStep(
                index: i,
                title: steps[i].title,
                state: _stateAt(i),
                current: i == current,
                done: i < current &&
                    _stateAt(i).validity == QuotationStepValidity.valid,
                onTap: () => onTap(i),
                vertical: true,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RailStep extends StatelessWidget {
  const _RailStep({
    required this.index,
    required this.title,
    required this.state,
    required this.current,
    required this.onTap,
    this.done = false,
    this.vertical = false,
  });

  final int index;
  final String title;
  final QuotationStepState state;
  final bool current;
  final VoidCallback onTap;

  /// Completed: valid AND behind the current step. The marker rule
  /// is deliberate — tick = completed, number = current or upcoming.
  /// A future step that happens to be valid (an edit that pre-fills
  /// it) still shows its number, muted; validity detail lives in
  /// the warning border/reason and the readiness panel, not in a
  /// premature tick.
  final bool done;

  /// In the vertical rail the label takes the remaining width (so
  /// it wraps instead of overflowing) and the tap target is taller.
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final incomplete = state.validity == QuotationStepValidity.incomplete;
    // Premium v2: the vertical rail's current step is a full
    // navy-gradient pill with white text — the active screen is
    // obvious at a glance. AppColors (not cc) so it stays navy in
    // dark mode; white on ink500 = 9.92:1.
    final onGradient = vertical && current;
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: AppType.bodySmall(
            color: onGradient
                ? Colors.white
                : current
                    ? cc.ink800
                    : done
                        ? cc.textPrimary
                        : cc.textTertiary,
          ).copyWith(
            fontSize: 12.5,
            fontWeight: current
                ? FontWeight.w700
                : done
                    ? FontWeight.w600
                    : FontWeight.w500,
          ),
        ),
        if (!current && incomplete && state.reason != null)
          Text(
            _railGuidance(state.reason!),
            style: AppType.bodySmall(color: cc.warning)
                .copyWith(fontSize: 10.5, fontWeight: FontWeight.w600),
          ),
      ],
    );
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.pill),
      // In the vertical rail the current step also gets a filled
      // background pill, so the active screen is obvious at a
      // glance — the marker alone was too quiet at rail width.
      // Ink (not Container) so the splash still paints over it.
      child: Ink(
        decoration: onGradient
            ? BoxDecoration(
                gradient: AppColors.inkGradient,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x2E102748),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              )
            : null,
        child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: AppSpace.sm,
          vertical: vertical ? AppSpace.sm : AppSpace.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // B5 (spec §4.3): the active marker is ice. gold600
                // (ice600) rather than gold500 — white on gold500
                // measures 4.32:1, under AA for the number. On the
                // gradient pill (vertical rail) the marker flips to
                // a white disc with a navy number.
                color: onGradient
                    ? Colors.white
                    : current
                        ? cc.gold600
                        : done
                            ? cc.success
                            : cc.mist,
                border: (!current && incomplete)
                    ? Border.all(color: cc.warning, width: 2)
                    : null,
              ),
              alignment: Alignment.center,
              child: done
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : Text(
                      '${index + 1}',
                      style: AppType.bodySmall(
                        color: onGradient
                            ? AppColors.ink800
                            : current
                                ? Colors.white
                                : incomplete
                                    ? cc.warning
                                    : cc.textSecondary,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
            ),
            const SizedBox(width: AppSpace.sm),
            if (vertical) Expanded(child: label) else label,
          ],
        ),
        ),
      ),
    );
  }
}

/// Sticky action bar (E2) pinned to the bottom of the builder: the
/// quotation's actions are always one tap away. Exactly one primary
/// action per view — Next while building, Save on the review step.
/// Save is always tappable (2026-12-07): when the quotation is not
/// ready, tapping it shows the popup naming what is missing instead
/// of doing nothing — only a save actually in flight disables it.
/// The Document menu previews, prints and downloads the local
/// document; voucher entries download a local preview.
class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.canGoBack,
    required this.onBack,
    required this.isLast,
    required this.onNext,
    required this.saving,
    required this.savingLabel,
    required this.saveHint,
    required this.onSaveHintTap,
    required this.saveError,
    required this.savedNumber,
    required this.onRetrySave,
    required this.onSave,
    required this.onPreviewPdf,
    required this.onPrintPdf,
    required this.onExportPdf,
    required this.onPreviewVoucher,
    required this.onPrintVoucher,
    this.onCreateInvoice,
  });

  final bool canGoBack;
  final VoidCallback onBack;
  final bool isLast;
  final VoidCallback onNext;
  final bool saving;

  /// Stage + elapsed while saving ("Rendering PDF… (12s)").
  final String savingLabel;
  final String? saveHint;

  /// Slice-09 §2.3 change 3: tap target for the save hint — jumps
  /// to the step/field the hint names. Null when there is no hint.
  final VoidCallback? onSaveHintTap;

  /// H-3: last save failure, shown in the sticky bar on every
  /// step (the full panel with PDF links stays on the last step).
  final String? saveError;

  /// H-3: number of the last successful save, echoed in the bar.
  final String? savedNumber;

  /// H-3: same-number retry (M-4) when a failed save issued one.
  final VoidCallback? onRetrySave;
  final VoidCallback onSave;
  final VoidCallback onPreviewPdf;
  final VoidCallback onPrintPdf;
  final VoidCallback onExportPdf;
  final VoidCallback onPreviewVoucher;
  final VoidCallback onPrintVoucher;

  /// H3: open the invoice editor prefilled from this quotation.
  /// Null hides the button (unsaved quotation, or no
  /// `invoices.create` permission) — the builder decides.
  final VoidCallback? onCreateInvoice;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.smd,
      ),
      decoration: BoxDecoration(
        color: cc.surface,
        border: Border(top: BorderSide(color: cc.line)),
        // E2, lifted upward: the bar floats above the page.
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A004577),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (canGoBack)
                SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                    ),
                    onPressed: onBack,
                    icon: const Icon(Icons.arrow_back, size: 16),
                    label: const Text('Back'),
                  ),
                ),
              // Wrap (not Row+Spacer): the trailing buttons wrap instead of
              // clipping on a narrow console. Build check: check_toolbars.mjs.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.end,
                  spacing: AppSpace.sm,
                  runSpacing: AppSpace.xs,
                  children: [
                    if (isLast) ...[
                      // H3: invoice from this quotation — beside
                      // Document, before Save. Only present for a
                      // saved quotation the viewer may invoice.
                      if (onCreateInvoice != null)
                        SizedBox(
                          height: 52,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm),
                              ),
                            ),
                            onPressed: onCreateInvoice,
                            icon: const Icon(
                                Icons.receipt_long_outlined,
                                size: 16),
                            label: const Text('Create invoice'),
                          ),
                        ),
                      // One Document menu instead of competing
                      // buttons — every entry is the same document,
                      // a different exit. Save keeps the single
                      // primary slot; nothing is duplicated.
                      PopupMenuButton<String>(
                        tooltip: 'Document actions',
                        onSelected: (a) {
                          switch (a) {
                            case 'previewPdf':
                              onPreviewPdf();
                            case 'printPdf':
                              onPrintPdf();
                            case 'downloadPdf':
                              onExportPdf();
                            case 'previewVoucher':
                              onPreviewVoucher();
                            case 'printVoucher':
                              onPrintVoucher();
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'previewPdf',
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.visibility_outlined, size: 18),
                              title: Text('Preview PDF'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'printPdf',
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.print_outlined, size: 18),
                              title: Text('Print PDF'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'downloadPdf',
                            child: ListTile(
                              dense: true,
                              leading:
                                  Icon(Icons.picture_as_pdf_outlined, size: 18),
                              title: Text('Download PDF'),
                            ),
                          ),
                          const PopupMenuDivider(),
                          const PopupMenuItem(
                            value: 'previewVoucher',
                            child: ListTile(
                              dense: true,
                              leading:
                                  Icon(Icons.receipt_long_outlined, size: 18),
                              title: Text('Preview voucher'),
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'printVoucher',
                            child: ListTile(
                              dense: true,
                              leading: Icon(Icons.print_outlined, size: 18),
                              title: Text('Print voucher'),
                            ),
                          ),
                        ],
                        child: Container(
                          height: 52,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: cc.lineStrong),
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.description_outlined, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                'Document',
                                style: AppType.bodySmall(
                                  color: cc.textPrimary,
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                              const Icon(Icons.arrow_drop_down, size: 18),
                            ],
                          ),
                        ),
                      ),
                      GradientPrimaryButton(
                        label: saving ? savingLabel : 'Save quotation',
                        icon: Icons.save_outlined,
                        // Always tappable (2026-12-07) — onSave
                        // explains what is missing when not ready.
                        // Only a save in flight disables the button.
                        onPressed: saving ? null : onSave,
                      ),
                    ] else
                      GradientPrimaryButton(
                        label: 'Next',
                        icon: Icons.arrow_forward,
                        onPressed: onNext,
                      ),
                  ],
                ),
              ),
            ],
          ),
          // H-3: save outcome in the sticky bar — visible from
          // every step, including after Ctrl+S / app-bar saves.
          if (saveError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 16, color: cc.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Not saved. $saveError',
                      style: AppType.bodySmall(color: cc.error),
                    ),
                  ),
                  if (onRetrySave != null)
                    TextButton(
                      onPressed: onRetrySave,
                      child: const Text('Retry save (same number)'),
                    ),
                ],
              ),
            )
          else if (savedNumber != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    size: 16,
                    color: cc.success,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Saved. Quotation number: $savedNumber',
                    style: AppType.bodySmall(
                      color: cc.success,
                    ).copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          // Plain-words reason Save is off, right under the buttons —
          // on every step (item 10), not only the last. Tappable
          // (slice-09 §2.3 change 3): the tap jumps to the step and
          // field the hint names instead of leaving the operator
          // to hunt for it.
          if (saveHint != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.sm),
              child: InkWell(
                onTap: onSaveHintTap,
                borderRadius: BorderRadius.circular(AppRadius.sm),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: cc.warning.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                        color: cc.warning.withValues(alpha: .35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, size: 16, color: cc.warning),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          saveHint!,
                          style: AppType.bodySmall(color: cc.warning)
                              .copyWith(
                                  decoration: onSaveHintTap == null
                                      ? null
                                      : TextDecoration.underline),
                        ),
                      ),
                      if (onSaveHintTap != null) ...[
                        const SizedBox(width: AppSpace.sm),
                        Icon(Icons.arrow_forward,
                            size: 14, color: cc.warning),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Compact sticky NET TOTAL bar for narrow layouts (slice-09 §2.3
/// change 2), pinned directly above [_ActionBar] below the 1150px
/// breakpoint where the summary card sits after the form and its
/// total scrolls away. Display-only: it renders the exact values
/// the summary panel renders (same [_pricing] fields, same
/// formatting) and computes nothing of its own.
class _NetTotalBar extends StatelessWidget {
  const _NetTotalBar({
    required this.netTotalPkr,
    required this.netTotalSar,
    required this.roe,
    this.waiting,
  });

  /// NET TOTAL in PKR, already rounded exactly as the summary
  /// panel rounds it. Null while a total waits for an ROE
  /// (multi-currency step 1, design 2.10): drawn "—".
  final int? netTotalPkr;

  /// The waiting sentence shown in place of the NET (SAR) echo.
  final String? waiting;

  /// NET (SAR), formatted to whole SAR like the summary panel.
  final double netTotalSar;

  /// The quotation's ROE, echoed as the summary panel echoes it.
  final double roe;

  @override
  Widget build(BuildContext context) {
    // Premium v2: the narrow money bar is the receipt's strip —
    // navy gradient, ice eyebrow, white tabular total.
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.lg,
        vertical: AppSpace.smd,
      ),
      decoration: BoxDecoration(
        gradient: AppColors.inkGradient,
        border: Border(top: BorderSide(color: AppColors.lineOnDark)),
        // E2, lifted upward like the action bar below it: the two
        // pinned bars read as one raised stack above the page.
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A004577),
            blurRadius: 24,
            offset: Offset(0, -8),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'NET TOTAL',
                  style: AppType.eyebrow(color: AppColors.gold300)
                      .copyWith(fontSize: 10, letterSpacing: 1.4),
                ),
                Text(
                  waiting ?? 'NET (SAR) ${_grouped(netTotalSar)} · ROE $roe',
                  style: AppType.bodySmall(
                      color: Colors.white.withValues(alpha: .78)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.smd),
          Text(
            netTotalPkr == null ? '—' : rs(netTotalPkr!),
            style: AppType.price(color: Colors.white).copyWith(fontSize: 22),
          ),
        ],
      ),
    );
  }
}
