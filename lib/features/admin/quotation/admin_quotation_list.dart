/// Quotation list — one row per quotation in this system, full
/// snapshot semantics (rates + ROE frozen
/// at save time; the list never re-prices).
///
/// Role awareness: ADMIN sees every quotation; STAFF sees only their own
/// (prepared-by). The button that opens this screen is shown to EVERY user
/// (see `admin_quotation_button.dart`); visibility inside is what differs.
library;

import '../widgets/admin_responsive.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';

import '../../../core/design/console_palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import '../../../core/utils/app_messenger.dart';
import '../../../core/utils/export/pdf_deliver.dart';
import '../../../data/admin_api.dart' show quotationShareLink;
import '../../../data/models/cms_models.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/permissions.dart' show staffCan;
import '../../../data/quotation_link.dart';
import '../../../data/document_email.dart' show DocEmailKind;
import '../widgets/send_email_dialog.dart' show showSendDocumentEmail;
import 'quotation_confirm.dart';
import '../widgets/admin_ui.dart';
import '../widgets/app_table.dart';
import '../widgets/console_components.dart';
import 'admin_quotation_builder.dart';
import 'admin_quotation_models.dart';
import 'document/document_models.dart';
import 'document/document_wiring.dart';
import 'quotation_adapter.dart';
import 'quotation_draft_store.dart';
import 'quotation_new_flow.dart';
import 'quotation_pdf_actions.dart';
import 'quotation_conversion.dart';
import 'quotation_detail.dart';
import 'quotation_to_invoice.dart';

/// A row in the quotation list. In the wired-up backend this is hydrated
/// from the CENTRAL QUOTATION DATABASE (one row per quotation); until the
/// data adapter is connected the screen renders its column grammar and
/// empty states honestly with no invented rows.
class QuotationRow {
  const QuotationRow({
    required this.number,
    required this.date,
    required this.customer,
    required this.type,
    required this.clientType,
    required this.totalPax,
    required this.netTotalPkr,
    required this.status,
    required this.preparedBy,
    this.pdfUrl = '',
    this.driveFileId = '',
    this.theme = DocumentTheme.premium,
  });

  final String number;
  final DateTime date;
  final String customer;
  final QuotationType type;
  final QuotationClientType clientType;
  final int totalPax;
  final double netTotalPkr;
  final QuotationStatus status;

  /// Staff identity from the assignment table (MFLY-Q-NN owner).
  final String preparedBy;

  /// Stored PDF pointer ('' until a PDF is stored) — drives the
  /// row's download/share actions.
  final String pdfUrl;
  final String driveFileId;

  /// Proforma theme the stored PDF was rendered in.
  final DocumentTheme theme;
}

/// Set while the console's top bar asks for the cursor in this list's
/// search box.
final _searchAsked = ValueNotifier<bool>(false);

/// Puts the cursor in the search box of the quotation list: at once when
/// the list is open, else as soon as it stands.
void askQuotationSearch() => _searchAsked.value = true;

/// Quotation list + entry point to the builder.
///
/// `viewer` decides scope: super-admin (ADMIN) sees all rows; everyone else
/// (STAFF) sees only their own. The section itself is offered to every user.
/// `adapter` is the data seam (Phase 1): rows come from the CENTRAL
/// QUOTATION DATABASE via the adapter, not from a hardcoded empty list.
class AdminQuotationList extends StatefulWidget {
  AdminQuotationList({
    required this.viewer,
    QuotationAdapter? adapter,
    this.draftStore,
    this.tabControl,
    this.onRowsLoaded,
    this.linkApi,
    super.key,
  }) : adapter = adapter ?? LiveQuotationAdapter();

  /// Where the invoice, payment and posting badges come from. Null
  /// asks the server when the console is connected, and shows no
  /// badges when it is not.
  final QuotationLinkApi? linkApi;

  final StaffMember viewer;
  final QuotationAdapter adapter;

  /// Autosave store (Phase 2, item 9) — feeds the continue-card and
  /// is handed to the builder. Injectable for tests.
  final QuotationDraftStore? draftStore;

  /// The module tab bar, rendered in this screen's header row.
  final Widget? tabControl;

  /// Reports the scoped row count after each load, for the module
  /// tab bar's count. Display only — never a fetch trigger.
  final ValueChanged<int>? onRowsLoaded;

  @override
  State<AdminQuotationList> createState() => _AdminQuotationListState();
}

class _AdminQuotationListState extends State<AdminQuotationList> {
  QuotationStatus? _statusFilter;

  /// Set by a tile that stands for several statuses.
  Set<QuotationStatus>? _groupFilter;
  QuotationType? _typeFilter;
  QuotationClientType? _clientFilter;

  /// Badges by quotation number, read from the records by the server.
  Map<String, QuotationBadges> _badges = const {};

  /// A badge the rows must carry, or null for every row.
  String? _progressFilter;

  QuotationLinkApi? get _linkApi =>
      widget.linkApi ??
      (FirebaseBootstrap.initialized ? const HttpQuotationLinkApi() : null);

  /// Loads the badges of the newest rows in scope. A failure leaves
  /// the rows as they are, without badges.
  Future<void> _loadBadges() async {
    final api = _linkApi;
    if (api == null) return;
    try {
      final got = await api
          .badges([for (final r in _scoped.take(300)) r.number]);
      if (mounted) setState(() => _badges = got);
    } catch (e) {
      debugPrint('quotation list: badges unavailable: $e');
    }
  }

  /// The progress filters this login can use: those its badges show.
  List<String> get _progressChoices {
    final kinds = {for (final b in _badges.values) ...b.badges.keys};
    return [
      'Not invoiced',
      'Invoiced',
      'Unpaid',
      'Verification pending',
      'Partially paid',
      'Fully paid',
      'Not booked',
      if (kinds.contains('posting')) 'Not posted',
      if (kinds.contains('vendor')) 'No cost entered',
      if (kinds.contains('vendor')) 'Cost entered',
      if (kinds.contains('reconciliation')) 'Reconciled',
    ];
  }

  bool _loading = true;

  /// Elapsed seconds on the current first load, ticked once a second
  /// so the loading state says what is happening and for how long —
  /// a bare skeleton for a minute reads as a hang, not a load.
  int _loadElapsed = 0;
  Timer? _loadTimer;

  /// Background refresh in flight (Phase 2, item 7): rows stay on
  /// screen while fresh ones load — no blank-out on return.
  bool _refreshing = false;
  String? _error;
  List<QuotationRow> _rows = const [];

  late final QuotationDraftStore _draftStore;
  List<AutosavedQuotationDraft> _autosaves = const [];

  /// The newest unfinished quotation has its card; the others open on a
  /// press, so that they never push the list off the screen.
  bool _allUnfinished = false;

  bool _bannerDismissed = false;
  static const _bannerKey = 'mf.quotation.numberingBanner.dismissed';

  /// Quotation number whose Duplicate load is in flight (S1-10):
  /// the row's Duplicate action stays off until the builder opens,
  /// so a double-tap cannot stack two builders for one copy.
  String? _duplicatingNo;

  /// Quotation number whose Create-invoice load is in flight (H3):
  /// same guard as [_duplicatingNo] — a double-tap must not stack
  /// two invoice editors (each would allocate its own number).
  String? _invoicingNo;

  /// H3: only staff who may raise invoices see the action at all.
  bool get _canInvoice => staffCan(widget.viewer, 'invoices.create');

  /// Quotation number whose on-demand PDF render is in flight:
  /// that row's PDF actions stay off (with a spinner on Download)
  /// until the guarded runner finishes.
  String? _pdfBusyNumber;

  bool get _isAdmin => widget.viewer.department == Department.superAdmin;

  @override
  void initState() {
    super.initState();
    _draftStore = widget.draftStore ?? QuotationDraftStore();
    try {
      _bannerDismissed = readLocal(_bannerKey) == '1';
    } catch (e) {
      // Cosmetic only: blocked site data means the numbering banner
      // simply shows again. Logged so the degradation is diagnosable
      // instead of invisible.
      debugPrint('quotation list: banner pref unreadable: $e');
      _bannerDismissed = false;
    }
    _reloadAutosave();
    _load();
    _searchAsked.addListener(_answerSearch);
    _answerSearch();
  }

  final _searchFocus = FocusNode();

  /// The box is not there while the rows load: a focus asked for before
  /// it stands is taken when it does.
  void _answerSearch() {
    if (!_searchAsked.value) return;
    _searchAsked.value = false;
    _searchFocus.requestFocus();
  }

  void _reloadAutosave() {
    _autosaves = _draftStore.loadAll(widget.viewer.name);
  }

  Future<void> _load({bool keepRows = false}) async {
    setState(() {
      if (keepRows) {
        _refreshing = true;
      } else {
        _loading = true;
        _loadElapsed = 0;
        _loadTimer?.cancel();
        _loadTimer = Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _loadElapsed++);
        });
      }
      _error = null;
    });
    try {
      final rows = await widget.adapter.listQuotations();
      if (!mounted) return;
      _loadTimer?.cancel();
      setState(() {
        _loading = false;
        _refreshing = false;
        _rows = rows;
      });
      widget.onRowsLoaded?.call(_scoped.length);
      unawaited(_loadBadges());
    } on QuotationAdapterException catch (e) {
      if (!mounted) return;
      _loadTimer?.cancel();
      setState(() {
        _loading = false;
        _refreshing = false;
        // A failed background refresh keeps the rows already shown.
        if (!keepRows) _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      _loadTimer?.cancel();
      setState(() {
        _loading = false;
        _refreshing = false;
        if (!keepRows) {
          _error =
              'Could not load the quotations. Check the connection '
              'and try again.';
        }
      });
    }
  }

  @override
  void dispose() {
    _loadTimer?.cancel();
    _searchAsked.removeListener(_answerSearch);
    _searchFocus.dispose();
    super.dispose();
  }

  /// Rows in this viewer's scope (staff rule), before table filters —
  /// the KPI strip counts THESE (the desk's real numbers), while the
  /// table below applies the status/type/client filters on top.
  List<QuotationRow> get _scoped => _rows
      .where((r) => _isAdmin || r.preparedBy == widget.viewer.name)
      .toList();

  List<QuotationRow> get _visible {
    // Staff scope is applied here so the rule is in one place.
    return _scoped.where((r) {
      if (_groupFilter != null
          ? !_groupFilter!.contains(r.status)
          : _statusFilter != null && r.status != _statusFilter) {
        return false;
      }
      if (_typeFilter != null && r.type != _typeFilter) return false;
      if (_progressFilter != null &&
          !(_badges[r.number]?.badges.values.contains(_progressFilter) ??
              false)) {
        return false;
      }
      if (_clientFilter != null && r.clientType != _clientFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  /// Statuses mapped onto the redesign spec's StatusChip states
  /// (console_components.dart) instead of a private colour switch.
  /// The meanings carry over from the console's one status grammar:
  /// draft = raised, untouched; sent = with the customer, working;
  /// followUp = stopped, awaiting a person; the confirmed/paid
  /// family = finished as intended; cancelled = over, not a result;
  /// expired = finished as it should not have (the red pair, named
  /// custom so the code does not call an expiry a cancellation).
  Widget _statusChip(QuotationStatus s) {
    switch (s) {
      case QuotationStatus.draft:
        return StatusChip.draft(s.label);
      case QuotationStatus.sent:
        return StatusChip.sent(s.label);
      case QuotationStatus.followUp:
      case QuotationStatus.underDiscussion:
      case QuotationStatus.revised:
        return StatusChip.followUp(s.label);
      case QuotationStatus.confirmed:
      case QuotationStatus.partiallyPaid:
      case QuotationStatus.fullyPaid:
      case QuotationStatus.paidClosed:
        return StatusChip.confirmed(s.label);
      case QuotationStatus.cancelled:
      case QuotationStatus.rejected:
        return StatusChip.cancelled(s.label);
      case QuotationStatus.expired:
        return StatusChip.custom(
          s.label,
          foreground: cc.error,
          background: cc.error.withValues(alpha: .09),
        );
    }
  }

  /// Optimistic row update (Phase 2, item 7): the builder reports
  /// each successful save; the row lands here immediately and the
  /// background refetch reconciles. Display only — the save itself
  /// already waited for the real result (never optimistic money).
  void _onBuilderSaved(QuotationDraft draft, QuotationSaveResult result) {
    final pricing = liveQuotationPricing(
      hotels: draft.hotels,
      visas: draft.visas,
      transport: draft.transport,
      services: draft.services,
      roe: draft.roe,
      discountType: draft.discountType,
      discountValue: draft.discountValue,
    );
    final row = QuotationRow(
      number: result.quotationNo,
      date: DateTime.now(),
      customer: draft.header.customer,
      type: draft.type,
      clientType: draft.clientType,
      totalPax: draft.header.totalPax,
      netTotalPkr: pricing.netTotalPkr,
      status: draft.status,
      preparedBy: draft.preparedBy,
      pdfUrl: result.pdfUrl ?? '',
      driveFileId: result.driveFileId ?? '',
      theme: draft.theme,
    );
    if (!mounted) return;
    setState(() {
      final i = _rows.indexWhere((r) => r.number == row.number);
      _rows = i >= 0
          ? ([..._rows]..[i] = row)
          : [row, ..._rows];
    });
    widget.onRowsLoaded?.call(_scoped.length);
  }

  Future<void> _pushBuilder(Widget builder) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => builder));
    // A save inside the builder must show here without a manual
    // refresh (Step E follow-up: the list kept stale totals/status).
    // Phase 2: the refresh keeps the current rows on screen.
    if (mounted) {
      _reloadAutosave();
      _load(keepRows: true);
    }
  }

  /// New quotation via the popup-guided flow (owner directive): pick
  /// the service, then the customer basics, then the builder opens
  /// prefilled. Cancelling either popup opens nothing.
  Future<void> _openNew() async {
    final choice = await showNewQuotationFlow(context, viewer: widget.viewer);
    if (choice == null || !mounted) return;
    await _pushBuilder(
      AdminQuotationBuilder(
        viewer: widget.viewer,
        adapter: widget.adapter,
        type: choice.type,
        header: choice.header,
        onSaved: _onBuilderSaved,
        draftStore: _draftStore,
      ),
    );
  }

  Future<void> _openExisting(QuotationRow r) async {
    await _pushBuilder(
      AdminQuotationBuilder(
        viewer: widget.viewer,
        adapter: widget.adapter,
        type: r.type,
        header: QuotationHeader(
          quotationNo: r.number,
          status: r.status,
          customer: r.customer,
          preparedBy: r.preparedBy,
        ),
        onSaved: _onBuilderSaved,
        draftStore: _draftStore,
      ),
    );
  }

  /// Continue the autosaved draft exactly where it was left.
  Future<void> _continueDraft(AutosavedQuotationDraft saved) async {
    await _pushBuilder(
      AdminQuotationBuilder(
        viewer: widget.viewer,
        adapter: widget.adapter,
        type: saved.draft.type,
        header: saved.draft.header,
        initialDraft: saved.draft,
        initialStep: saved.step,
        onSaved: _onBuilderSaved,
        draftStore: _draftStore,
        draftId: saved.id,
      ),
    );
  }

  Future<void> _discardDraft(AutosavedQuotationDraft saved) async {
    // One mis-tap on a small red button under "Continue building"
    // must not permanently lose an in-progress quotation.
    final who = saved.draft.header.customer.trim();
    final ok = await confirmDialog(context,
        title: 'Discard autosaved draft?',
        message: 'Discard the autosaved draft'
            '${who.isEmpty ? '' : ' for $who'}? This cannot be undone.',
        confirmLabel: 'Discard');
    if (!ok || !mounted) return;
    _draftStore.clear(widget.viewer.name, id: saved.id);
    setState(_reloadAutosave);
  }

  /// Duplicate: same content, NO number — the copy earns its own
  /// MFLY number on save. A summary-only record (no saved lines
  /// in this system) cannot be duplicated honestly, and says so.
  Future<void> _duplicate(QuotationRow r) async {
    if (_duplicatingNo != null) return;
    setState(() => _duplicatingNo = r.number);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final saved = await widget.adapter.getQuotation(r.number);
      if (!mounted) return;
      final draft = saved?.draft;
      if (draft == null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${r.number} has no saved lines in this system to copy — '
              'it cannot be duplicated here. Open it to work on the '
              'original.',
            ),
          ),
        );
        return;
      }
      final copy = QuotationDraft(
        type: draft.type,
        clientType: draft.clientType,
        header: draft.header.copyWith(
          quotationNo: '',
          status: QuotationStatus.draft,
          preparedBy: widget.viewer.name,
          clearValidUntil: true,
        ),
        hotels: [
          for (final h in draft.hotels) h.copyWith(confirmationNo: ''),
        ],
        visas: draft.visas,
        transport: draft.transport,
        services: draft.services,
        payments: const [],
        roe: draft.roe,
        discountType: draft.discountType,
        discountValue: draft.discountValue,
        theme: draft.theme,
        language: draft.language,
        preparedBy: widget.viewer.name,
        status: QuotationStatus.draft,
      );
      await _pushBuilder(
        AdminQuotationBuilder(
          viewer: widget.viewer,
          adapter: widget.adapter,
          type: copy.type,
          header: copy.header,
          initialDraft: copy,
          onSaved: _onBuilderSaved,
          draftStore: _draftStore,
        ),
      );
    } on QuotationAdapterException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not load that quotation to duplicate it.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _duplicatingNo = null);
    }
  }

  /// H3 (2026-12-07): create an invoice from a saved quotation.
  /// Loads the stored draft (frozen rates + ROE), maps it through
  /// [quotationToInvoicePrefill], and opens the EXISTING invoice
  /// editor prefilled — customer, lines with PKR amounts, discount,
  /// total. Nothing is posted here: staff review in the editor and
  /// press Save there (the editor's own allocator, guards and
  /// ledger posting all apply unchanged). A summary-only record
  /// (no saved lines) cannot be converted honestly, and says so —
  /// same rule as Duplicate.
  Future<void> _openDetail(QuotationRow r) async {
    await showQuotationDetail(context, r.number,
        onCreateInvoice: _canInvoice ? () => _createInvoice(r) : null);
    if (mounted) unawaited(_loadBadges());
  }

  /// The invoice already standing for [number], or null. Throws when
  /// the server could not be asked.
  Future<String?> _invoiceOf(String number) async {
    final api = _linkApi;
    if (api == null) return null;
    final b = (await api.badges([number]))[number];
    return b == null ||
            b.invoiceNumber.isEmpty ||
            b['invoice'] == 'Not invoiced' ||
            b['invoice'] == 'Cancelled'
        ? null
        : b.invoiceNumber;
  }

  Future<void> _createInvoice(QuotationRow r) async {
    if (_invoicingNo != null) return;
    setState(() => _invoicingNo = r.number);
    final messenger = ScaffoldMessenger.of(context);
    try {
      // One quotation, one invoice: asked of the server every time, so
      // a colleague's invoice made a minute ago counts.
      String? standing;
      try {
        standing = await _invoiceOf(r.number);
      } catch (_) {
        messenger.showSnackBar(const SnackBar(
            content: Text('Could not check whether this quotation is '
                'already invoiced. Nothing was opened. Try again.')));
        return;
      }
      if (!mounted) return;
      final saved = await widget.adapter.getQuotation(r.number);
      if (!mounted) return;
      final draft = saved?.draft;
      if (draft == null) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${r.number} has no saved lines in this system — '
              'an invoice cannot be built from it here. Open it to '
              'work on the original.',
            ),
          ),
        );
        return;
      }
      final prefill =
          quotationToInvoicePrefill(draft, quotationNo: r.number);
      if (prefill.items.isEmpty) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              '${r.number} has no priced lines — there is nothing '
              'to invoice. Add a priced line in the builder first.',
            ),
          ),
        );
        return;
      }
      // QA-04/QR-3: a line saved in dollars or dirhams is never
      // invoiced as riyals; Confirm and Update invoice both wait until
      // it is put in SAR or PKR.
      final refusal = quotationInvoiceRefusal(draft);
      if (refusal != null) {
        messenger.showSnackBar(
            SnackBar(content: Text('${r.number}: $refusal')));
        return;
      }
      // Already confirmed: the invoice standing is brought to the
      // quotation as saved, with the reason. Never a second invoice.
      if (standing != null) {
        await showAmendQuotation(context,
            number: r.number, invoiceNumber: standing, prefill: prefill);
        if (mounted) unawaited(_loadBadges());
        return;
      }
      // One controlled step: the summary, then the server raises
      // the one invoice and sets the quotation to Confirmed.
      final done = await showConfirmQuotation(context,
          number: r.number, prefill: prefill);
      if (done != null && mounted) unawaited(_load());
      if (mounted) unawaited(_loadBadges());
    } on QuotationAdapterException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content:
              Text('Could not load that quotation to invoice it.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _invoicingNo = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _visible;
    // S2 empty-state honesty: "none exist" (an empty desk) is a
    // different event from "none match" (filters hiding real rows),
    // and the table must not call the second one the first.
    final scopedEmpty = _scoped.isEmpty;
    return TablePageColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionToolbar(
          title: 'Quotations',
          subtitle: _isAdmin
              ? 'Every quotation in the company'
              : 'The quotations you prepared',
          control: widget.tabControl,
          actions: [
            // Status is the SegmentedFilter row under the KPI strip
            // (redesign B4, spec §4.2) — Type and Client stay selects.
            FilterDropdown<QuotationType?>(
              value: _typeFilter,
              label: 'Type',
              items: const [null, ...QuotationType.values],
              display: (t) => t?.label ?? 'All types',
              onChanged: (v) => setState(() => _typeFilter = v),
            ),
            FilterDropdown<QuotationClientType?>(
              value: _clientFilter,
              label: 'Client',
              items: const [null, ...QuotationClientType.values],
              display: (c) => c?.label ?? 'All',
              onChanged: (v) => setState(() => _clientFilter = v),
            ),
            if (_badges.isNotEmpty)
              FilterDropdown<String?>(
                value: _progressFilter,
                label: 'Progress',
                items: [null, ..._progressChoices],
                display: (p) => p ?? 'Any progress',
                onChanged: (v) => setState(() => _progressFilter = v),
              ),
            if (_linkApi != null)
              IconButton(
                key: const ValueKey('quotation-conversion'),
                icon: const Icon(Icons.swap_horiz),
                tooltip: 'Quotation conversion',
                onPressed: () => showQuotationConversion(context),
              ),
            // Visible refresh (Phase 2, item 7): a colleague's save
            // no longer needs a leave-and-re-enter.
            IconButton(
              icon: _refreshing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              tooltip: 'Refresh',
              onPressed: _refreshing ? null : () => _load(keepRows: true),
            ),
            FilledButton.icon(
              onPressed: _openNew,
              icon: const Icon(Icons.add),
              label: const Text('New quotation'),
            ),
          ],
        ),
        if (!_loading && _error == null) _kpiStrip(),
        if (!_loading && _error == null) _statusSegmented(),
        for (final saved in _allUnfinished ? _autosaves : _autosaves.take(1))
          _continueCard(saved),
        if (_autosaves.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const ValueKey('quotation-more-unfinished'),
              onPressed: () =>
                  setState(() => _allUnfinished = !_allUnfinished),
              child: Text(_allUnfinished
                  ? 'Show only the newest unfinished quotation'
                  : 'Show ${_autosaves.length - 1} more unfinished '
                      'quotation${_autosaves.length == 2 ? '' : 's'}'),
            ),
          ),
        // The numbering explanation banner renders BELOW the table
        // (layout restructure §2.2): reference text must not consume
        // prime space above the rows on every visit.
        if (_loading)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Behind the same 200ms grace as the skeleton under
                // it: shown at once, a fast load flashed this line and
                // its spinner on every visit to the list.
                _AfterGrace(
                  child: Padding(
                    padding:
                        const EdgeInsets.only(bottom: AppSpace.smd),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child:
                              CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: Text(
                            _loadElapsed < 8
                                ? 'Loading quotations — fetching the '
                                    'full list… ${_loadElapsed}s'
                                : 'Still loading quotations — the '
                                    'full list is large and can take '
                                    'a while on a slow connection… '
                                    '${_loadElapsed}s',
                            style: AppType.bodySmall(
                                color: cc.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Expanded(child: ConsoleTableSkeleton()),
              ],
            ),
          )
        else if (_error != null)
          Expanded(
            child: EmptyState(
              icon: Icons.cloud_off_outlined,
              title: 'Could not load quotations',
              message: _error!,
              action: FilledButton(
                onPressed: _load,
                child: const Text('Try again'),
              ),
            ),
          )
        else
          Expanded(
            child: AppTable<QuotationRow>(
              stateKey: 'admin.quotations',
              rows: rows,
              rowId: (r) => r.number,
              searchHint: 'Search number, customer…',
              searchFocus: _searchFocus,
              // Layout restructure (§2.2): the row cluster is Open +
              // PDF + overflow only (Print / WhatsApp / Duplicate
              // moved into the overflow, handlers unchanged), so the
              // slot shrinks from 560 to 360 — and to a single
              // overflow button under 640, where 360px of actions
              // would force the whole table sideways. 88, not 76: on a
              // phone the overflow button keeps its 48px tap target,
              // and with the table's 32px Open button beside it the
              // pair spilled 12px out of a 76px slot.
              actionsWidth:
                  MediaQuery.sizeOf(context).width < 640 ? 88 : 450,
              // Sticky header + pinned pager (redesign B4, spec §3):
              // a long list never loses its column names or its
              // pager (S1's reachable-pager rule).
              stickyHeader: true,
              emptyTitle:
                  scopedEmpty ? 'No quotations' : 'No quotations match',
              emptyHint: scopedEmpty
                  ? (_isAdmin
                      ? 'Quotations issued in the system will appear here.'
                      : 'Quotations you prepare will appear here.')
                  : 'Quotations exist, but the current filters hide '
                      'them. Clear a filter above to see more.',
              onOpen: _showQuotationCard,
              // Visible row actions (owner directive): Open/Edit and
              // Download PDF as real buttons; Print / WhatsApp /
              // Duplicate live in the overflow (layout restructure
              // §2.2 — same handlers, narrower slot). Under 640 the
              // whole cluster is the overflow alone. PDF file actions
              // open the stored PDF or render on demand; share
              // actions need the stored link.
              rowActions: (ctx, r) => [_rowActions(ctx, r)],
              columns: [
                AppColumn<QuotationRow>(
                  id: 'number',
                  label: 'Quotation No',
                  text: (r) => r.number,
                  sortKey: (r) => r.number,
                  // Fixed, wide enough for the full number
                  // (MFLY-UMR-2026-0358) — a flex share truncated
                  // every row to "MFLY-UMR-2026-0…". Below the
                  // table's minimum width the table scrolls
                  // sideways instead of crushing this column.
                  width: 172,
                ),
                AppColumn<QuotationRow>(
                  id: 'date',
                  label: 'Date',
                  // `dayOf`: the console's one date shape (21 Oct 2026),
                  // not the ad-hoc 23/10/2026 that was here.
                  text: (r) => dayOf(r.date),
                  sortKey: (r) => r.date,
                ),
                AppColumn<QuotationRow>(
                  id: 'customer',
                  label: 'Customer',
                  text: (r) => r.customer,
                  flex: 2,
                ),
                AppColumn<QuotationRow>(
                  id: 'type',
                  label: 'Type',
                  text: (r) => r.type.label,
                  // Fixed so "Umrah Full Package" keeps its full
                  // width when the number/money columns take theirs.
                  width: 148,
                ),
                AppColumn<QuotationRow>(
                  id: 'client',
                  label: 'Client',
                  text: (r) => r.clientType.label,
                ),
                AppColumn<QuotationRow>(
                  id: 'pax',
                  label: 'Pax',
                  text: (r) => '${r.totalPax}',
                  numeric: true,
                  sortKey: (r) => r.totalPax,
                  width: 52,
                ),
                AppColumn<QuotationRow>(
                  id: 'net',
                  label: 'Net Total (PKR)',
                  text: (r) => r.netTotalPkr.toStringAsFixed(0),
                  numeric: true,
                  sortKey: (r) => r.netTotalPkr,
                  // Fixed width + no-wrap: "Rs 120,813,000" on one
                  // line, tabular numerals so the column reads as a
                  // column of figures, not a wrap puzzle.
                  width: 152,
                  cell: (ctx, r) => Text(
                    // `rs`: the console's one money shape (Rs 45,000),
                    // not the ad-hoc "PKR 45000" that was here.
                    rs(r.netTotalPkr.toInt()),
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body(color: cc.textPrimary).copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                AppColumn<QuotationRow>(
                  id: 'status',
                  label: 'Status',
                  text: (r) => r.status.label,
                  width: 136,
                  cell: (ctx, r) => _statusChip(r.status),
                ),
                // Invoice, payment and posting badges, read from the
                // records by the server; a tap opens the full record.
                if (_badges.isNotEmpty)
                  AppColumn<QuotationRow>(
                    id: 'progress',
                    label: 'Progress',
                    text: (r) =>
                        _badges[r.number]?.badges.values.join(', ') ?? '',
                    width: 340,
                    cell: (ctx, r) => _badges[r.number] == null
                        ? const SizedBox.shrink()
                        : InkWell(
                            key: ValueKey('quotation-progress-${r.number}'),
                            onTap: () => _openDetail(r),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: QuotationBadgeRow(
                                _badges[r.number]!,
                                max: 3,
                              ),
                            ),
                          ),
                  ),
              ],
            ),
          ),
        // The numbering explanation, collapsed to a dismissible
        // one-liner (Phase 2, item 16), below the table (layout
        // restructure §2.2) — reference text, not prime space.
        if (!_bannerDismissed)
          Container(
            margin: const EdgeInsets.only(top: AppSpace.smd),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: cc.ink50,
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: cc.line),
            ),
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 16, color: cc.ink700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Numbers are issued by the system on save '
                    '(MFLY-<TYPE>-<YEAR>-<NNNN>) — this screen never '
                    'invents one. Every quotation lives in this '
                    'system; the full history is on this list.',
                    style: AppType.bodySmall(color: cc.ink700),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 16),
                  tooltip: 'Dismiss',
                  visualDensity: VisualDensity.compact,
                  onPressed: () {
                    setState(() => _bannerDismissed = true);
                    try {
                      writeLocal(_bannerKey, '1');
                    } catch (e) {
                      // The banner is dismissed for this session
                      // either way; a failed write only means it
                      // returns next visit. Logged, not silent.
                      debugPrint(
                          'quotation list: banner pref unwritable: $e');
                    }
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Status filter as a segmented pill group (redesign B4, spec
  /// §4.2) replacing the Status dropdown: All + every status, each
  /// with its live count from the scoped rows — the same numbers
  /// the KPI cards above read, so the two never disagree. The KPI
  /// cards' taps set the same [_statusFilter], and this row simply
  /// reflects it.
  Widget _statusSegmented() {
    final scoped = _scoped;
    int count(QuotationStatus s) =>
        scoped.where((r) => r.status == s).length;
    // The paid words belong to the invoice: an old quotation that
    // still carries one keeps its segment, a new one never gets it.
    final statuses = [
      for (final s in QuotationStatus.values)
        if (!(s == QuotationStatus.partiallyPaid ||
                s == QuotationStatus.fullyPaid ||
                s == QuotationStatus.paidClosed) ||
            count(s) > 0 ||
            _statusFilter == s)
          s,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.smd),
      child: SegmentedFilter(
        options: [
          SegmentedOption('All', count: scoped.length),
          for (final s in statuses) SegmentedOption(s.label, count: count(s)),
        ],
        selectedIndex:
            _statusFilter == null ? 0 : statuses.indexOf(_statusFilter!) + 1,
        onChanged: (i) => setState(
          () {
            _groupFilter = null;
            _statusFilter = i == 0 ? null : statuses[i - 1];
          },
        ),
      ),
    );
  }

  /// KPI strip (Phase 2, item 16): live counts from the scoped rows.
  /// The mock's fourth card ("Expiring in 7 days") needs a
  /// valid-until on the list payload, which the row does not carry —
  /// "Follow-up needed" is the honest count from the same data.
  ///
  /// Layout restructure (§2.2): the four floating StatCards collapse
  /// into ONE slim summary bar — same counts, same taps (each stat
  /// still sets [_statusFilter]), no card chrome per number, so the
  /// table starts higher on the page.
  Widget _kpiStrip() {
    final scoped = _scoped;
    int count(bool Function(QuotationRow) f) => scoped.where(f).length;
    // Single-status predicates, identical to the segmented filter
    // below: the strip once counted the confirmed FAMILY (confirmed
    // + partially/fully paid + paid-closed) and sent+follow-up, so
    // "CONFIRMED 42" sat above a "Confirmed 41" chip and follow-ups
    // were counted twice. One predicate per status, everywhere.
    final drafts = count((r) => r.status == QuotationStatus.draft);
    final sent = count((r) => r.status == QuotationStatus.sent);
    final confirmed = count((r) => r.status.isConfirmedFamily);
    final followUp = count((r) =>
        r.status == QuotationStatus.followUp ||
        r.status == QuotationStatus.underDiscussion ||
        r.status == QuotationStatus.revised);
    final lost = count((r) =>
        r.status == QuotationStatus.rejected ||
        r.status == QuotationStatus.expired ||
        r.status == QuotationStatus.cancelled);
    final decided = confirmed + lost;

    // One tile per figure, each in its status colour with its icon,
    // so the four read apart at a glance; the tile whose status is the
    // list's filter is outlined in that colour.
    Widget stat(String label, int value,
        {String? caption,
        required Color color,
        required IconData icon,
        required QuotationStatus status,
        Set<QuotationStatus>? group}) {
      final on = _statusFilter == status;
      return Material(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          onTap: () => setState(() {
            _statusFilter = status;
            _groupFilter = group;
          }),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.smd, vertical: AppSpace.smd),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(
                  color: on ? color : cc.line, width: on ? 1.5 : 1),
              boxShadow: AppShadows.e1,
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(icon, size: 20, color: color),
                ),
                const SizedBox(width: AppSpace.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label.toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.eyebrow(color: cc.textSecondary)
                              .copyWith(
                                  fontSize: 10.5,
                                  letterSpacing: 1.1,
                                  fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text('$value',
                              style: AppType.h2(color: cc.textPrimary)
                                  .copyWith(
                                      fontSize: 24,
                                      height: 1.1,
                                      fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ])),
                          if (caption != null) ...[
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(caption,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppType.bodySmall(
                                          color: cc.textTertiary)
                                      .copyWith(fontSize: 11)),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final tiles = [
      // The figure counts saved drafts only; the autosaved ones on this
      // computer are said beside it, not as part of it ("0, incl. 6"
      // was wrong: release 23 review, minor 4a).
      stat('Drafts', drafts,
          caption: _autosaves.isEmpty
              ? 'not sent'
              : 'and ${_autosaves.length} autosaved',
          color: cc.textSecondary,
          icon: Icons.edit_note_outlined,
          status: QuotationStatus.draft),
      stat('Shared', sent,
          caption: 'waiting for reply',
          color: cc.gold600,
          icon: Icons.send_outlined,
          status: QuotationStatus.sent),
      stat('Confirmed', confirmed,
          caption: decided == 0
              ? 'invoice raised'
              : '${(confirmed * 100 / decided).round()}% of decided',
          color: cc.success,
          icon: Icons.verified_outlined,
          status: QuotationStatus.confirmed,
          group: {
            for (final s in QuotationStatus.values)
              if (s.isConfirmedFamily) s,
          }),
      stat('Pending confirmation', followUp,
          caption: 'follow-up, discussion, revised',
          color: cc.warning,
          icon: Icons.notifications_active_outlined,
          status: QuotationStatus.followUp,
          group: const {
            QuotationStatus.followUp,
            QuotationStatus.underDiscussion,
            QuotationStatus.revised,
          }),
      stat('Rejected or expired', lost,
          caption: 'not won',
          color: cc.error,
          icon: Icons.block_outlined,
          status: QuotationStatus.rejected,
          group: const {
            QuotationStatus.rejected,
            QuotationStatus.expired,
            QuotationStatus.cancelled,
          }),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.smd),
      child: LayoutBuilder(builder: (context, c) {
        final columns = c.maxWidth >= 1100
            ? 5
            : c.maxWidth >= 900
            ? 3
            : c.maxWidth >= 460
                ? 2
                : 1;
        final w = (c.maxWidth - (columns - 1) * AppSpace.smd) / columns;
        return Wrap(
          key: const ValueKey('quotation-kpi-tiles'),
          spacing: AppSpace.smd,
          runSpacing: AppSpace.sm,
          children: [for (final t in tiles) SizedBox(width: w, child: t)],
        );
      }),
    );
  }

  /// "Continue where you left off" (Phase 2, item 9): the autosaved
  /// draft as a first-class card — type, customer, step progress,
  /// age — with Continue and Discard.
  Widget _continueCard(AutosavedQuotationDraft saved) {
    final d = saved.draft;
    final titles = _stepTitles(d.type);
    final total = titles.length;
    final stepIdx = saved.step.clamp(0, total - 1);
    final pct = ((stepIdx + 1) / total * 100).round();
    final who = d.header.customer.trim().isEmpty
        ? 'Unnamed customer'
        : d.header.customer.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.smd),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.ink500.withValues(alpha: .5)),
        boxShadow: AppShadows.e1,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cc.ink800,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: const Icon(Icons.edit_outlined, size: 20, color: Colors.white),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Continue where you left off',
                  style: AppType.h3(color: cc.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '${d.type.label} · $who · ${d.header.totalPax} travellers',
                  style: AppType.bodySmall(color: cc.textSecondary),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: (stepIdx + 1) / total,
                    minHeight: 6,
                    backgroundColor: cc.mist,
                    valueColor: AlwaysStoppedAnimation(cc.ink500),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Step ${stepIdx + 1} of $total — ${titles[stepIdx]} · '
                  '$pct% complete',
                  style: AppType.bodySmall(color: cc.ink500)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_done_outlined, size: 14, color: cc.success),
                  const SizedBox(width: 5),
                  Text(
                    'Autosaved ${autosaveAgeLabel(saved.savedAt, DateTime.now())}',
                    style: AppType.bodySmall(color: cc.success)
                        .copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: () => _continueDraft(saved),
                child: const Text('Continue building'),
              ),
              TextButton(
                onPressed: () => _discardDraft(saved),
                child: Text(
                  'Discard draft',
                  style: AppType.bodySmall(color: cc.error),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The builder's step titles for a type (same order as its rail).
  List<String> _stepTitles(QuotationType t) => [
        'Customer',
        'Travellers & dates',
        if (t.showsHotels) 'Hotels',
        if (t.showsVisas) 'Visas',
        if (t.showsTransport) 'Transport & Ziyarat',
        if (t.showsOther) 'Flights / Tours / Other',
        'Price summary',
        'Payments & review',
      ];

  /// H-7: open a stored-PDF [url] and SAY SO when the browser
  /// refuses. The old fire-and-forget `openExternal` discarded the
  /// launch result, so a blocked popup read as a dead button.
  /// `launchUrl` runs immediately (still inside the tap's gesture);
  /// only its own result is awaited, and failure lands on the root
  /// messenger. Destinations are unchanged.
  Future<void> _openStoredPdf(String url) async {
    bool opened;
    try {
      opened = await launchUrl(Uri.parse(url),
          mode: LaunchMode.externalApplication);
    } catch (_) {
      opened = false;
    }
    if (!opened) {
      showRootSnack(
        'Could not open the PDF — your browser may have blocked the '
        'new tab. Allow popups for this site, or use Copy link.',
        error: true,
      );
    }
  }

  /// On-demand PDF for a row with no stored pointer (Drive
  /// removal, 2026-12-05): load the saved quotation and render
  /// it through the guarded runner — the same bytes path as the
  /// builder's Download/Print/Preview. Rows WITH a pointer never
  /// come here (the stored file is the issued document). Adapter
  /// failures (not found / summary-only) say why in plain words;
  /// render/deliver failures go through the guarded runner's
  /// plain message. Never silent either way.
  /// Sends the quotation PDF by email from the console: the address
  /// saved on the quotation is filled in, the message can be edited.
  Future<void> _emailRow(QuotationRow r) async {
    var to = '';
    try {
      to = (await widget.adapter.getQuotation(r.number))?.draft?.header.email
              .trim() ??
          '';
    } catch (_) {}
    if (!mounted) return;
    final sent = await showSendDocumentEmail(
      context,
      kind: DocEmailKind.quotation,
      number: r.number,
      to: to,
      customerName: r.customer,
      amountText: rs(r.netTotalPkr.toInt()),
      buildPdf: () async =>
          (await renderSavedQuotationPdf(widget.adapter, r.number)).$1,
    );
    if (!sent || !mounted) return;
    // An emailed draft is a shared quotation.
    if (r.status == QuotationStatus.draft) {
      try {
        await widget.adapter
            .changeStatus(quotationNo: r.number, status: QuotationStatus.sent);
      } catch (_) {}
      if (mounted) unawaited(_load());
    }
  }

  /// The statuses a person sets by hand; a confirmed quotation has none
  /// of them, its invoice and payments say how far it is.
  Future<void> _changeStatus(QuotationRow r) async {
    final to = await showDialog<QuotationStatus>(
      context: context,
      builder: (d) => SimpleDialog(
        title: Text('Status of ${r.number}'),
        children: [
          for (final s in QuotationStatus.lifecycle)
            if (s != r.status)
              SimpleDialogOption(
                key: ValueKey('quotation-status-${s.name}'),
                onPressed: () => Navigator.pop(d, s),
                child: Text(s.label),
              ),
        ],
      ),
    );
    if (to == null || !mounted) return;
    try {
      await widget.adapter.changeStatus(quotationNo: r.number, status: to);
      showRootSnack('${r.number} is now ${to.label}.');
    } on QuotationAdapterException catch (e) {
      showRootSnack(e.message, error: true);
    }
    if (mounted) unawaited(_load(keepRows: true));
  }

  Future<void> _renderRowPdf(QuotationRow r, String mode) async {
    if (_pdfBusyNumber != null) return;
    setState(() => _pdfBusyNumber = r.number);
    try {
      await runPdfGuarded(() async {
        try {
          final (bytes, title) =
              await renderSavedQuotationPdf(widget.adapter, r.number);
          switch (mode) {
            case 'preview':
              await previewPdf(bytes, title);
            case 'print':
              await printPdf(bytes, title);
            default:
              await deliverPdf(bytes, title);
          }
        } on QuotationAdapterException catch (e) {
          showRootSnack(e.message, error: true);
        }
      });
    } finally {
      if (mounted) setState(() => _pdfBusyNumber = null);
    }
  }

  /// Share route for a row with NO stored link (audit M6): render
  /// the saved quotation on demand — the same bytes Download uses —
  /// and hand the file to the system share sheet (Web Share API),
  /// so WhatsApp/Mail receive the PDF itself. Where the browser
  /// cannot share files, the PDF downloads and the channel opens
  /// with the covering message for a manual attach, said out loud.
  /// Rows WITH a stored link never come here (the stored file is
  /// the issued document and its link is what gets shared).
  Future<void> _shareRowPdf(QuotationRow r, String channel) async {
    if (_pdfBusyNumber != null) return;
    setState(() => _pdfBusyNumber = r.number);
    try {
      await runPdfGuarded(() async {
        try {
          final (bytes, title) =
              await renderSavedQuotationPdf(widget.adapter, r.number);
          final text = quotationShareText(
            kindLabel: 'Quotation',
            number: r.number,
            customer: r.customer,
          );
          final result = await sharePdf(bytes, title, text: text);
          if (result != PdfShareResult.unsupported) return;
          await deliverPdf(bytes, title);
          showRootSnack(
            'PDF download started — attach it from your downloads in '
            '${channel == 'whatsapp' ? 'WhatsApp' : 'your email'}.',
          );
          if (channel == 'whatsapp') {
            _openStoredPdf(quotationWhatsAppUrl(text: text));
          } else {
            _openStoredPdf(quotationMailtoUrl(
              subject:
                  'Quotation ${r.number} — MavensFLY Travel & Tours',
              body: text,
            ));
          }
        } on QuotationAdapterException catch (e) {
          showRootSnack(e.message, error: true);
        }
      });
    } finally {
      if (mounted) setState(() => _pdfBusyNumber = null);
    }
  }

  /// M6 (2026-12-07) Copy link for a row with NO stored PDF link:
  /// fetch the server's tokenised summary URL and copy it. Nothing
  /// is copied on failure, and the failure is said in plain words —
  /// never a guessed URL.
  Future<void> _copyShareLink(QuotationRow r, BuildContext ctx) async {
    final url = await quotationShareLink(r.number);
    if (!ctx.mounted) return;
    if (url == null) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(
          content: Text(
              'Could not get a share link — check your connection '
              'and try again.'),
        ),
      );
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } catch (_) {
      if (ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(
          const SnackBar(content: Text('Could not copy the link — try again.')),
        );
      }
      return;
    }
    if (ctx.mounted) {
      ScaffoldMessenger.of(ctx).showSnackBar(
        const SnackBar(content: Text('Quotation link copied')),
      );
    }
  }

  /// The visible row-action cluster (owner directive): Open/Edit and
  /// Download PDF as buttons; Print, WhatsApp, Duplicate, Preview /
  /// Copy link / Email in the overflow (layout restructure §2.2 —
  /// the same handlers, a 360px slot instead of 560). Under 640 the
  /// cluster is the overflow alone. Download/Print/Preview open the
  /// stored PDF when one exists and render on demand when it does
  /// not; WhatsApp/Email share the stored link or the rendered file,
  /// Copy link copies the stored URL or the M6 summary URL.
  /// Row tap → focused card popup (2026-12-06 redesign): the
  /// quotation's facts and its actions in one calm card, without
  /// opening the full builder. "Open / Edit" (here and on the row)
  /// still goes straight to the builder. Every action reuses the
  /// row handlers — this only changes where the tap lands.
  Future<void> _showQuotationCard(QuotationRow r) async {
    final link =
        quotationPdfShareLink(pdfUrl: r.pdfUrl, driveFileId: r.driveFileId);
    String shareText() => quotationShareText(
          kindLabel: 'Quotation',
          number: r.number,
          customer: r.customer,
          link: link!,
        );
    await showDialog<void>(
      context: context,
      builder: (dlgCtx) {
        final busy = _pdfBusyNumber == r.number;
        final fileEnabled = !busy;
        // WhatsApp/Email no longer wait for a stored link (audit
        // M6): without one they share the on-demand render as a
        // file. Copy link copies the stored URL when there is one,
        // else the server's tokenised summary URL (M6, 2026-12-07).
        final shareEnabled = !busy;
        final copyEnabled = !busy;
        Widget fact(String label, String value) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(
                      label,
                      style: AppType.bodySmall(color: cc.textTertiary),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      value,
                      style: AppType.bodySmall(color: cc.textPrimary)
                          .copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            );
        Widget actionBtn(IconData icon, String label, VoidCallback? onTap) =>
            OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 16),
              label: Text(label),
              style: OutlinedButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                textStyle: AppType.button().copyWith(fontSize: 12.5),
              ),
            );
        void closeThen(VoidCallback act) {
          Navigator.of(dlgCtx).pop();
          act();
        }

        return Dialog(
          backgroundColor: cc.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 560,
              maxHeight: MediaQuery.sizeOf(dlgCtx).height * .9,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Quotation',
                              style: AppType.bodySmall(
                                color: cc.textSecondary,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                r.number,
                                softWrap: false,
                                style: AppType.h2(color: cc.textPrimary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      _statusChip(r.status),
                      IconButton(
                        onPressed: () => Navigator.of(dlgCtx).pop(),
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                      ),
                    ],
                  ),
                  Text(
                    r.customer,
                    style: AppType.body(color: cc.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  fact('Date', dayOf(r.date)),
                  fact('Type', r.type.label),
                  fact('Client', r.clientType.label),
                  fact('Travellers', '${r.totalPax}'),
                  fact('Prepared by', r.preparedBy),
                  fact('PDF', 'Made by the console on Download or Print'),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: cc.mist,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: cc.line),
                    ),
                    child: Row(
                      children: [
                        Text(
                          'Net total',
                          style: AppType.bodySmall(color: cc.textTertiary),
                        ),
                        const Spacer(),
                        Text(
                          rs(r.netTotalPkr.toInt()),
                          style: AppType.price(color: cc.textPrimary)
                              .copyWith(fontSize: 18),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => closeThen(() => _openExisting(r)),
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Open / Edit'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      actionBtn(
                        Icons.download_outlined,
                        busy ? 'Preparing…' : 'Download PDF',
                        fileEnabled
                            ? () => closeThen(() => link != null
                                ? _openStoredPdf(link)
                                : _renderRowPdf(r, 'download'))
                            : null,
                      ),
                      actionBtn(
                        Icons.print_outlined,
                        'Print PDF',
                        fileEnabled
                            ? () => closeThen(() => link != null
                                ? _openStoredPdf(link)
                                : _renderRowPdf(r, 'print'))
                            : null,
                      ),
                      actionBtn(
                        Icons.visibility_outlined,
                        'Preview PDF',
                        fileEnabled
                            ? () => closeThen(() => link != null
                                ? _openStoredPdf(link)
                                : _renderRowPdf(r, 'preview'))
                            : null,
                      ),
                      actionBtn(
                        Icons.chat_outlined,
                        'WhatsApp',
                        shareEnabled
                            ? () => closeThen(() => link != null
                                ? _openStoredPdf(
                                    quotationWhatsAppUrl(text: shareText()))
                                : _shareRowPdf(r, 'whatsapp'))
                            : null,
                      ),
                      actionBtn(
                        Icons.mail_outline,
                        'Email',
                        shareEnabled
                            ? () => closeThen(() => link != null
                                ? _openStoredPdf(
                                      quotationMailtoUrl(
                                        subject:
                                            'Quotation ${r.number} — MavensFLY Travel & Tours',
                                        body: shareText(),
                                      ),
                                    )
                                : _shareRowPdf(r, 'email'))
                            : null,
                      ),
                      actionBtn(
                        Icons.link_outlined,
                        'Copy link',
                        copyEnabled
                            ? () => closeThen(() async {
                                  if (link == null) {
                                    await _copyShareLink(r, context);
                                    return;
                                  }
                                  try {
                                    await Clipboard.setData(
                                        ClipboardData(text: link));
                                  } catch (_) {
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                              'Could not copy the link — copy it from '
                                              'the PDF panel instead.'),
                                        ),
                                      );
                                    }
                                    return;
                                  }
                                  if (mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                          content: Text('PDF link copied')),
                                    );
                                  }
                                })
                            : null,
                      ),
                      actionBtn(
                        Icons.content_copy_outlined,
                        _duplicatingNo == r.number
                            ? 'Loading copy…'
                            : 'Duplicate',
                        _duplicatingNo == null
                            ? () => closeThen(() => _duplicate(r))
                            : null,
                      ),
                      if (_canInvoice)
                        actionBtn(
                          Icons.verified_outlined,
                          _invoicingNo == r.number
                              ? 'Loading…'
                              : (r.status.isConfirmedFamily
                                  ? 'Update invoice'
                                  : 'Confirm quotation'),
                          _invoicingNo == null
                              ? () =>
                                  closeThen(() => _createInvoice(r))
                              : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _rowActions(BuildContext ctx, QuotationRow r) {
    final link =
        quotationPdfShareLink(pdfUrl: r.pdfUrl, driveFileId: r.driveFileId);
    final busy = _pdfBusyNumber == r.number;
    final fileEnabled = !busy;
    // WhatsApp/Email work without a stored link (share-sheet route,
    // audit M6); Copy link copies the stored URL when there is one,
    // else the server's tokenised summary URL (M6, 2026-12-07).
    final shareEnabled = !busy;
    final copyEnabled = !busy;
    String shareText() => quotationShareText(
          kindLabel: 'Quotation',
          number: r.number,
          customer: r.customer,
          link: link!,
        );

    Future<void> handle(String a) async {
      switch (a) {
        case 'open':
          _openExisting(r);
        case 'download':
        case 'print':
        case 'preview':
          if (link != null) {
            _openStoredPdf(link);
          } else {
            _renderRowPdf(r, a);
          }
        case 'whatsapp':
          if (link != null) {
            _openStoredPdf(quotationWhatsAppUrl(text: shareText()));
          } else {
            _shareRowPdf(r, 'whatsapp');
          }
        case 'detail':
          _openDetail(r);
        case 'duplicate':
          if (_duplicatingNo == null) _duplicate(r);
        case 'invoice':
          if (_invoicingNo == null) _createInvoice(r);
        case 'copy':
          if (link == null) {
            await _copyShareLink(r, ctx);
            return;
          }
          try {
            await Clipboard.setData(ClipboardData(text: link));
          } catch (_) {
            if (ctx.mounted) {
              ScaffoldMessenger.of(ctx).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Could not copy the link — copy it from '
                      'the PDF panel instead.'),
                ),
              );
            }
            return;
          }
          if (ctx.mounted) {
            ScaffoldMessenger.of(ctx).showSnackBar(
              const SnackBar(content: Text('PDF link copied')),
            );
          }
        case 'email':
          await _emailRow(r);
        case 'status':
          await _changeStatus(r);
      }
    }

    PopupMenuItem<String> item(String value, IconData icon, String label,
            {bool on = true}) =>
        PopupMenuItem(
          value: value,
          enabled: on,
          child: ListTile(
            dense: true,
            leading: Icon(icon, size: 18),
            title: Text(label),
          ),
        );

    // Under 640: overflow only — every action, one button.
    if (MediaQuery.sizeOf(ctx).width < 640) {
      return PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert, size: 17),
        tooltip: 'Actions',
        padding: EdgeInsets.zero,
        onSelected: handle,
        itemBuilder: (_) => [
          item('open', Icons.edit_outlined, 'Open / Edit'),
          item('detail', Icons.account_tree_outlined, 'Progress and history'),
          if (!r.status.isConfirmedFamily)
            item('status', Icons.flag_outlined, 'Change status'),
          item('download', Icons.download_outlined, 'Download PDF',
              on: fileEnabled),
          item('print', Icons.print_outlined, 'Print PDF', on: fileEnabled),
          item('whatsapp', Icons.chat_outlined, 'Share on WhatsApp',
              on: shareEnabled),
          item(
              'duplicate',
              Icons.content_copy_outlined,
              _duplicatingNo == r.number ? 'Loading copy…' : 'Duplicate',
              on: _duplicatingNo == null),
          if (_canInvoice)
            item(
                'invoice',
                Icons.receipt_long_outlined,
                _invoicingNo == r.number
                    ? 'Loading…'
                    : (r.status.isConfirmedFamily
                        ? 'Update invoice'
                        : 'Confirm quotation'),
                on: _invoicingNo == null),
          item('preview', Icons.visibility_outlined, 'Preview PDF',
              on: fileEnabled),
          item('copy', Icons.link_outlined, 'Copy link', on: copyEnabled),
          item('email', Icons.outgoing_mail, 'Send email with PDF',
              on: shareEnabled),
        ],
      );
    }

    final download = OutlinedButton.icon(
      onPressed: fileEnabled
          ? () => link != null
              ? _openStoredPdf(link)
              : _renderRowPdf(r, 'download')
          : null,
      icon: busy
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.download_outlined, size: 16),
      label: Text(busy ? 'Preparing…' : 'Download PDF'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: AppType.button().copyWith(fontSize: 12.5),
      ),
    );

    // Bounded width: AppTable's action Row gives children unbounded
    // width, so the FittedBox needs an explicit slot to scale into
    // (360 slot − the table's own 32px Open icon − breathing room).
    return SizedBox(
      width: 410,
      child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        FilledButton.icon(
          onPressed: () => _openExisting(r),
          icon: const Icon(Icons.edit_outlined, size: 16),
          label: const Text('Open / Edit'),
          style: FilledButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: AppType.button().copyWith(fontSize: 12.5),
          ),
        ),
        const SizedBox(width: 6),
        download,
        const SizedBox(width: 6),
        OutlinedButton.icon(
          key: ValueKey('quotation-row-email-${r.number}'),
          onPressed: shareEnabled ? () => _emailRow(r) : null,
          icon: const Icon(Icons.outgoing_mail, size: 16),
          label: const Text('Send email'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            textStyle: AppType.button().copyWith(fontSize: 12.5),
          ),
        ),
        PopupMenuButton<String>(
          icon: const Icon(Icons.more_vert, size: 17),
          tooltip: 'More actions',
          padding: EdgeInsets.zero,
          onSelected: handle,
          itemBuilder: (_) => [
            item('detail', Icons.account_tree_outlined,
                'Progress and history'),
            if (!r.status.isConfirmedFamily)
              item('status', Icons.flag_outlined, 'Change status'),
            item('print', Icons.print_outlined, 'Print PDF',
                on: fileEnabled),
            item('whatsapp', Icons.chat_outlined, 'Share on WhatsApp',
                on: shareEnabled),
            item(
                'duplicate',
                Icons.content_copy_outlined,
                _duplicatingNo == r.number ? 'Loading copy…' : 'Duplicate',
                on: _duplicatingNo == null),
            if (_canInvoice)
              item(
                  'invoice',
                  Icons.receipt_long_outlined,
                  _invoicingNo == r.number
                      ? 'Loading…'
                      : (r.status.isConfirmedFamily
                          ? 'Update invoice'
                          : 'Confirm quotation'),
                  on: _invoicingNo == null),
            item('preview', Icons.visibility_outlined, 'Preview PDF',
                on: fileEnabled),
            item('copy', Icons.link_outlined, 'Copy link', on: copyEnabled),
            item('email', Icons.outgoing_mail, 'Send email with PDF',
              on: shareEnabled),
          ],
        ),
      ],
      ),
      ),
    );
  }
}

/// [child] only after the grace the table skeleton keeps (200ms), so a
/// load that finishes inside it shows nothing at all, and a slower one
/// shows the line and the skeleton together.
class _AfterGrace extends StatefulWidget {
  const _AfterGrace({required this.child});

  final Widget child;

  @override
  State<_AfterGrace> createState() => _AfterGraceState();
}

class _AfterGraceState extends State<_AfterGrace> {
  Timer? _timer;
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _shown ? widget.child : const SizedBox.shrink();
}
