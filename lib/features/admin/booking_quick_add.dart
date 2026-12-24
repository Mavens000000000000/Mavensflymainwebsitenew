/// Add a booking in ONE step.
///
/// ── WHAT THIS REPLACED ─────────────────────────────────────────────────
///
/// The old dialog created a booking with an EMPTY service on it. The
/// operator then closed it, found the booking, opened it, pressed "Add
/// service", filled the fields and typed the price — five screens to
/// record one sale, and the reason a booking was often left half-typed.
///
/// This form is the whole thing:
///
///   customer › phone › service › that service's own fields › price
///
/// and one write at the end. No record is created until the operator
/// presses Save, so an abandoned form leaves nothing behind — the old
/// flow left a bookings list full of empty shells.
///
/// ── WHAT IT DELIBERATELY DOES NOT ASK ──────────────────────────────────
///
/// Cost. Selling price is what the desk knows and what the customer
/// agreed; what we PAID is Accounts' and Admin's, on the costing panel,
/// behind `accounts.costing`. See [canSeeBookingCosts].
library;

import 'widgets/fx_convert.dart';
import '../../data/pricing_basis.dart';
import 'widgets/vendor_field.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/booking_costs.dart';
import '../../data/doc_numbers.dart';
import 'booking_cost_providers.dart';
import 'booking_providers.dart'
    show canSeeBookingCosts, confirmedBookingsProvider;
import 'duplicate_guard.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'booking_repo.dart';
import 'booking_service_form.dart';
import 'quotation/quotation_agent_picker.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

/// Everything already known about the customer, so nothing is retyped.
///
/// A booking converted from a lead must not make the desk copy a name and
/// a number that the system has had all along — retyping is how one
/// customer becomes two customers with one digit different.
class BookingPrefill {
  const BookingPrefill({
    this.customerName = '',
    this.phone = '',
    this.email = '',
    this.dept = '',
    this.kind = '',
    this.notes = '',
    this.leadId = '',
    this.leadCollection = '',
    this.requestRef = '',
    this.quotationNumber = '',
    this.sellPkr = 0,
  });

  final String customerName;
  final String phone;
  final String email;
  final String dept;
  final String kind;
  final String notes;
  final String leadId;
  final String leadCollection;
  final String requestRef;
  final String quotationNumber;
  final num sellPkr;

  /// Everything a lead contributes, taken from the ONE mapping that
  /// already decides it.
  ///
  /// [bookingFromLead] is what a converted lead becomes, and it is the
  /// thing with the rules in it — reuse the existing request reference
  /// rather than minting a second one, inherit the assignee, never
  /// invent a price. Reading the prefill off a draft it built means the
  /// form and the draft cannot disagree about what came across.
  factory BookingPrefill.fromLead(Lead lead, {required String kind}) {
    final draft = bookingFromLead(lead, serviceKind: kind);
    return BookingPrefill(
      customerName: draft.customerName,
      phone: draft.phone,
      email: draft.email,
      dept: draft.dept,
      kind: kind,
      notes: draft.notes,
      leadId: draft.leadId,
      leadCollection: draft.leadCollection,
      requestRef: draft.requestRef,
      quotationNumber: draft.quotationNumber,
      sellPkr: draft.components.isEmpty ? 0 : draft.components.first.sellPkr,
    );
  }
}

/// Opens the form, and on success opens the booking it made.
Future<ConfirmedBooking?> showNewBooking(
  BuildContext context,
  WidgetRef ref, {
  BookingPrefill prefill = const BookingPrefill(),
}) async {
  final me = ref.read(staffSelfProvider).value;
  if (!staffCan(me, 'bookings.update')) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        backgroundColor: cc.error,
        content: Text('Creating a booking needs the "bookings.update" '
            'permission.')));
    return null;
  }
  return showDialog<ConfirmedBooking>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _QuickAddDialog(me: me, prefill: prefill),
  );
}

/// What pressing a Save button leaves behind.
enum _After { close, fresh, keep }

class _QuickAddDialog extends ConsumerStatefulWidget {
  const _QuickAddDialog({this.me, required this.prefill});
  final StaffMember? me;
  final BookingPrefill prefill;
  @override
  ConsumerState<_QuickAddDialog> createState() => _QuickAddDialogState();
}

class _QuickAddDialogState extends ConsumerState<_QuickAddDialog> {
  late final _name =
      TextEditingController(text: widget.prefill.customerName);
  late final _phone = TextEditingController(text: widget.prefill.phone);
  late final _email = TextEditingController(text: widget.prefill.email);
  late final _sell = TextEditingController(
      text: widget.prefill.sellPkr > 0 ? '${widget.prefill.sellPkr}' : '');
  late final _supplier = TextEditingController();
  String _supplierId = '';
  String _sellProblem = '';
  String _costProblem = '';
  late final _ref = TextEditingController();
  late final _notes = TextEditingController(text: widget.prefill.notes);

  late String _dept = widget.prefill.dept.isNotEmpty
      ? widget.prefill.dept
      : (widget.me?.department ?? Department.sales).id;
  late String _kind = _openingKind();
  late final BookingFieldInputs _inputs =
      BookingFieldInputs(bookingSpecFor(_kind));

  DateTime? _start;
  DateTime? _end;
  bool _saving = false;
  String _error = '';

  /// B2B: the booking is a travel agent's, chosen from the agent accounts.
  bool _b2b = false;
  String _agentId = '';
  String _agentCode = '';

  /// Bumped whenever the price is set from code (Save & New clears
  /// it, Duplicate refills it) so the MoneyField re-reads the
  /// controller instead of previewing the previous record's amount.
  int _sellEpoch = 0;
  FxPrice? _sellFx;

  /// How each price was worked out (basis, rate, quantities).
  Map<String, String> _sellBasis = const {};
  Map<String, String> _costBasis = const {};

  /// What the supplier charges; only for a login that may see costs.
  late final _cost = TextEditingController();
  int _costEpoch = 0;

  /// Bumped for another record: both price converters start afresh.
  int _formEpoch = 0;
  FxPrice? _costFx;
  bool get _showCost => canCost(widget.me, 'add');


  /// Everything saved without leaving this panel, newest first.
  ///
  /// A data-entry station shows the run of work behind you. Without it
  /// the only way to check that the last four bookings landed is to
  /// close the form, find them, and open them again — which is the
  /// website behaviour this panel exists to stop.
  final _added = <ConfirmedBooking>[];

  /// The confirmation line. Specific and persistent, because a toast has
  /// gone by the time an operator looks up from the keyboard.
  String _savedNote = '';

  /// The service to open on. A lead that says "hotel" opens on Hotel;
  /// otherwise the department's own trade, because a visa officer adding
  /// a booking is adding a visa nine times out of ten.
  String _openingKind() {
    if (kBookingSpecs.containsKey(widget.prefill.kind)) {
      return widget.prefill.kind;
    }
    const byDept = {
      'umrah': 'umrah',
      'visas': 'visa',
      'hotels': 'hotel',
      'ticketing': 'flight',
      'groupTickets': 'groupTicket',
      'tours': 'tour',
      'transport': 'transport',
    };
    return byDept[widget.me?.department.id] ?? 'flight';
  }

  @override
  void initState() {
    super.initState();
    // The pinned summary strip mirrors the price as it is typed.
    _sell.addListener(_onSellChanged);
  }

  void _onSellChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _sell.removeListener(_onSellChanged);
    for (final c in [_name, _phone, _email, _sell, _supplier, _ref, _notes]) {
      c.dispose();
    }
    _inputs.dispose();
    super.dispose();
  }

  BookingSpec get _spec => bookingSpecFor(_kind);

  @override
  Widget build(BuildContext context) {
    final spec = _spec;
    final nights = nightsBetween(_start, _end);
    // Room for the split view? Below this the form is the whole panel.
    final wide = MediaQuery.sizeOf(context).width >= 1080;
    final room = dialogWidth(context, wide ? 980 : 620);
    // Only Super Admin and Accounts work across departments. For
    // everybody else the answer is their own desk and the question is
    // noise on a form that is meant to be one screen.
    final canPickDept = widget.me == null ||
        widget.me!.department == Department.superAdmin ||
        widget.me!.worksAccounts ||
        widget.me!.role == StaffRole.systemAdmin.id;

    return AlertDialog(
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: cc.gold100,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(Icons.add_circle_outline,
              size: 17, color: cc.gold600),
        ),
        const SizedBox(width: AppSpace.sm),
        const Expanded(child: Text('Add booking')),
        IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: _saving ? null : () => Navigator.pop(context),
        ),
      ]),
      contentPadding: const EdgeInsets.fromLTRB(
          AppSpace.lg, AppSpace.sm, AppSpace.lg, 0),
      content: ConstrainedBox(
        // A bounded WIDTH so every child has one to wrap inside, and a
        // maximum height rather than a fixed one — a fixed 70% is taller
        // than the space an AlertDialog actually gets on a short window,
        // once its title, its actions and its inset padding are taken
        // out. The width is a wish: the dialog gives less of it on a
        // phone, after its own margins.
        constraints: BoxConstraints(
          minWidth: room,
          maxWidth: room,
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Beside the session list the form is 620 px; on its own it
          // takes what the window really leaves. Worked out from the
          // screen's width it was wrong twice: 20 px too wide on a
          // phone, and then 60 px too narrow, with no room for a date.
          Flexible(
          flex: wide ? 0 : 1,
          fit: FlexFit.tight,
          child: SizedBox(
          width: wide ? 620 : null,
          child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── 1 · who ────────────────────────────────────────────
                _sectionCard(
                  icon: Icons.person_outline,
                  title: _b2b ? 'Travel agent' : 'Customer',
                  children: [
                    SegmentedButton<bool>(
                      key: const ValueKey('booking-party-type'),
                      showSelectedIcon: false,
                      // Under 480 px the two icons cost the labels their
                      // room ("B2C · Cu / stomer"); the words stay.
                      segments: [
                        ButtonSegment(
                            value: false,
                            icon: MediaQuery.sizeOf(context).width < 480
                                ? null
                                : const Icon(Icons.person_outline, size: 18),
                            label: const Text('B2C · Customer')),
                        ButtonSegment(
                            value: true,
                            icon: MediaQuery.sizeOf(context).width < 480
                                ? null
                                : const Icon(Icons.business_outlined,
                                    size: 18),
                            label: const Text('B2B · Travel agent')),
                      ],
                      selected: {_b2b},
                      onSelectionChanged: (v) => setState(() {
                        _b2b = v.first;
                        _agentId = '';
                        _agentCode = '';
                      }),
                    ),
                    const SizedBox(height: AppSpace.sm2),
                    if (_b2b) ...[
                      QuotationAgentPicker(
                        key: const ValueKey('booking-agent'),
                        agentId: _agentId,
                        agentName: _agentId.isEmpty ? '' : _name.text,
                        agentCode: _agentCode,
                        onPicked: (a) => setState(() {
                          _agentId = a.id;
                          _agentCode = a.code;
                          _name.text = a.name;
                          if (a.phone.isNotEmpty) _phone.text = a.phone;
                          if (a.email.isNotEmpty) _email.text = a.email;
                          _error = '';
                        }),
                        onCleared: () => setState(() {
                          _agentId = '';
                          _agentCode = '';
                          _name.clear();
                        }),
                      ),
                      const SizedBox(height: AppSpace.sm2),
                    ],
                    if (!_b2b)
                    TextField(
                        controller: _name,
                        autofocus: true,
                        textCapitalization: TextCapitalization.words,
                        decoration: const InputDecoration(
                            labelText: 'Customer name *', isDense: true)),
                    const SizedBox(height: AppSpace.sm2),
                    AdaptiveRow(spacing: AppSpace.sm, children: [
                      Expanded(
                          child: TextField(
                              controller: _phone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                  labelText: 'WhatsApp number',
                                  helperText: 'Optional, but it is how the '
                                      'desk reaches them.',
                                  helperMaxLines: 2,
                                  isDense: true))),
                      const SizedBox(width: AppSpace.sm),
                      Expanded(
                          child: TextField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                  labelText: 'Email', isDense: true))),
                    ]),
                    if (canPickDept) ...[
                      const SizedBox(height: AppSpace.sm2),
                      DropdownButtonFormField<String>(
                        initialValue: serviceCategoryOf(_dept),
                        isExpanded: true,
                        decoration: const InputDecoration(
                            labelText: 'Category',
                            prefixIcon:
                                Icon(Icons.category_outlined, size: 18),
                            isDense: true),
                        items: [
                          for (final c in kServiceCategories.entries)
                            DropdownMenuItem(
                                value: c.key, child: Text(c.value)),
                        ],
                        onChanged: (v) =>
                            setState(() => _dept = v ?? _dept),
                      ),
                    ],
                  ],
                ),

                // ── 2 · what ───────────────────────────────────────────
                _sectionCard(
                  icon: Icons.event_note_outlined,
                  title: 'Service',
                  children: [
                    Text('What was booked *',
                        style: AppType.bodySmall(color: cc.textPrimary)
                            .copyWith(
                                fontSize: 13,
                                fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: AppSpace.sm,
                      runSpacing: AppSpace.sm,
                      children: [
                        for (final e in _serviceChoices())
                          _kindChip(e.$1, e.$2),
                      ],
                    ),
                    const SizedBox(height: AppSpace.sm2),
                    // One under the other on a phone: side by side a
                    // picked date had no room and could not be read.
                    AdaptiveRow(spacing: AppSpace.sm, children: [
                      Expanded(
                          child: _dateBox(BookingDateField(
                        label: spec.startLabel,
                        value: _start,
                        onSet: (d) => setState(() => _start = d),
                      ))),
                      if (spec.wantsEnd)
                        Expanded(
                            child: _dateBox(BookingDateField(
                          label: spec.endLabel,
                          value: _end,
                          onSet: (d) => setState(() => _end = d),
                        ))),
                    ]),
                    if (nights != null && spec.wantsEnd) ...[
                      const SizedBox(height: 6),
                      Text(
                          '$nights ${nights == 1 ? "night" : "nights"} — '
                          'counted from the dates, never typed.',
                          style:
                              AppType.bodySmall(color: cc.textTertiary)),
                    ],
                  ],
                ),
                // ── 3 · the service's own questions ────────────────────
                _sectionCard(
                  icon: Icons.route_outlined,
                  title: 'Travel details',
                  children: [
                    AdaptiveRow(spacing: AppSpace.sm, children: [
                      Expanded(
                          child: VendorField(
                              controller: _supplier,
                              service: _kind,
                              onPicked: (id) => _supplierId = id)),
                      Expanded(
                          child: TextField(
                              controller: _ref,
                              decoration: InputDecoration(
                                  labelText: spec.refLabel,
                                  isDense: true))),
                    ]),
                    const SizedBox(height: 4),
                    ..._inputs.widgets(() => setState(() {})),
                  ],
                ),

                // ── 4 · money ──────────────────────────────────────────
                _sectionCard(
                  icon: Icons.payments_outlined,
                  title: 'Price',
                  children: [
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // The shared money field: commas are fine
                            // ("150,000"), and the preview under it shows
                            // the exact whole-rupee value Save will store.
                            // The old plain field rejected a comma-typed
                            // price in silence — the refusal rendered at
                            // the bottom of the scroll, out of sight.
                            FxConvert(
                                key: ValueKey('sell-fx-$_formEpoch'),
                                what: 'Selling price',
                                onProblem: (p) => _sellProblem = p,
                                pkr: _sell,
                                initial: _sellFx,
                                initialBasis: _sellBasis,
                                kind: _kind,
                                rateB2b: _b2b,
                                // A hotel rate names the hotel: the
                                // form takes it.
                                onRatePicked: (r) {
                                  if (r.tab != 'hotel') return;
                                  setState(() => _inputs.load({
                                        ..._inputs.values(),
                                        for (final (to, from) in const [
                                          ('hotelName', 'name'),
                                          ('city', 'city'),
                                          ('roomType', 'roomType'),
                                          ('mealPlan', 'mealPlan'),
                                        ])
                                          if ('${r.row[from] ?? ''}'
                                              .trim()
                                              .isNotEmpty)
                                            to: '${r.row[from]}'.trim(),
                                      }));
                                },
                                counts: pricingCounts(
                                    start: _start,
                                    end: _spec.wantsEnd ? _end : null,
                                    fields: _inputs.values()),
                                onBasis: (b) => _sellBasis = b,
                                onChanged: (p) => setState(() {
                                      _sellFx = p;
                                      _sellEpoch++;
                                    })),
                            const SizedBox(height: 6),
                            MoneyField(
                              key: ValueKey(_sellEpoch),
                              label: 'Selling price (PKR) *',
                              controller: _sell,
                              hintText: 'e.g. 150,000',
                            ),
                            const SizedBox(height: 2),
                            Text(
                                'What the customer is paying. Raise the '
                                'invoice from the booking afterwards.',
                                style: AppType.bodySmall(
                                    color: cc.textTertiary)),
                          ],
                        ),
                      ),
                      InfoHint(_showCost
                          ? 'The selling price is recorded here. The purchase '
                              'cost you enter below is kept in costing, not '
                              'on the booking the desks read.'
                          : 'Only the selling price is recorded here. What '
                              'the booking cost us is entered by Accounts, or '
                              'by a person the CEO has authorised.'),
                    ]),
                    if (_showCost) ...[
                      const SizedBox(height: AppSpace.sm2),
                      FxConvert(
                          key: ValueKey('cost-fx-$_formEpoch'),
                          what: 'Purchase cost',
                          onProblem: (p) => _costProblem = p,
                          pkr: _cost,
                          kind: _kind,
                          rateCost: true,
                          counts: pricingCounts(
                              start: _start,
                              end: _spec.wantsEnd ? _end : null,
                              fields: _inputs.values()),
                          onBasis: (b) => _costBasis = b,
                          onChanged: (p) => setState(() {
                                _costFx = p;
                                _costEpoch++;
                              })),
                      const SizedBox(height: 6),
                      MoneyField(
                        key: ValueKey('cost-$_costEpoch'),
                        label: 'Purchase cost (PKR)',
                        controller: _cost,
                        hintText: 'What the supplier charges',
                      ),
                      const SizedBox(height: 2),
                      Text(
                          'Kept in costing, never on the booking the desks '
                          'read. It becomes the vendor\'s bill when '
                          'Accounts posts it against the invoice.',
                          style: AppType.bodySmall(color: cc.textTertiary)),
                    ],
                    const SizedBox(height: AppSpace.sm2),
                    TextField(
                        controller: _notes,
                        maxLines: 2,
                        decoration: const InputDecoration(
                            labelText: 'Notes', isDense: true)),
                  ],
                ),
                const SizedBox(height: AppSpace.sm),
                if (_savedNote.isEmpty)
                  Text(
                      'Saving this creates the booking, its checklist and '
                      'its deadlines — everything a '
                      '${spec.label.toLowerCase()} needs chasing.',
                      style:
                          AppType.bodySmall(color: cc.textTertiary))
                else
                  // Specific and persistent. A toast has gone by the
                  // time an operator looks up from the keyboard, and
                  // "did that save?" is the question this answers.
                  Row(children: [
                    Icon(Icons.check_circle,
                        size: 15, color: cc.success),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(_savedNote,
                          style: AppType.bodySmall(color: cc.success)
                              .copyWith(fontWeight: FontWeight.w700)),
                    ),
                  ]),
                const SizedBox(height: AppSpace.md),
              ]),
          ),
          ),
          ),
          // ── the run of work behind you ──────────────────────────────
          //
          // Only when there is room for it. On a narrow window the form
          // is the whole panel and the saved line above the buttons
          // carries the confirmation on its own.
          if (wide) ...[
            const SizedBox(width: AppSpace.md),
            const VerticalDivider(width: 1),
            const SizedBox(width: AppSpace.md),
            Expanded(child: _sessionList()),
          ],
              ]),
            ),
            // The running summary, pinned with the actions: what is
            // being saved and for how much, visible without scrolling
            // back up to the price field.
            const SizedBox(height: AppSpace.sm),
            _summaryStrip(),
            // The error, pinned above the action bar where the
            // operator is already looking. It used to render at the
            // very bottom of the scrolling form — a failed Save
            // looked exactly like a button that did nothing.
            if (_error.isNotEmpty) ...[
              const SizedBox(height: AppSpace.sm),
              _errorBanner(),
            ],
          ],
        ),
      ),
      // Cancel and Save, and nothing else.
      //
      // `AlertDialog.actions` is an OverflowBar, NOT a Flex. A `Spacer`
      // here is an `Expanded` with no Flex parent, which throws at
      // layout time — and Flutter paints a thrown layout as a grey
      // rectangle, so the whole form vanished behind one. The sentence
      // that used to live here is in the content now, where it can
      // wrap inside a bounded width.
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.pop(context),
            child: Text(_added.isEmpty ? 'Cancel' : 'Done')),
        // Two ways to stay at the desk, and one way to leave it.
        //
        // Save & New empties the customer, the price, the dates, the
        // supplier, the reference and the notes, and keeps the
        // service's own answers; Save & Duplicate keeps every answer,
        // so the next record differs by a name and two dates. Neither
        // keeps the driver (design 1.7, S8, lead decision L6).
        // Both leave the panel open, which is the whole difference
        // between a data-entry station and a page you keep re-opening.
        // A phone: the two stay-here saves fold into one menu, so the
        // buttons are one line instead of four.
        if (MediaQuery.sizeOf(context).width < 600)
          PopupMenuButton<_After>(
            key: const ValueKey('booking-more-saves'),
            tooltip: 'More ways to save',
            enabled: !_saving,
            onSelected: _save,
            itemBuilder: (_) => const [
              PopupMenuItem(value: _After.fresh, child: Text('Save & New')),
              PopupMenuItem(
                  value: _After.keep, child: Text('Save & Duplicate')),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('More',
                    style: AppType.body(color: cc.textPrimary)
                        .copyWith(fontWeight: FontWeight.w600)),
                const Icon(Icons.arrow_drop_down, size: 18),
              ]),
            ),
          )
        else ...[
        OutlinedButton(
          onPressed: _saving ? null : () => _save(_After.keep),
          child: const Text('Save & Duplicate'),
        ),
        OutlinedButton(
          onPressed: _saving ? null : () => _save(_After.fresh),
          child: const Text('Save & New'),
        ),
        ],
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 17),
          onPressed: _saving ? null : () => _save(_After.close),
          label: Text(_saving ? 'Saving…' : 'Save & Open'),
        ),
      ],
    );
  }

  /// The services on offer, the operator's own trade first.
  ///
  /// `kBookingSpecs` maps several ids onto one spec (a group ticket is an
  /// air ticket, Hajj is the Umrah shape), so the list is built from the
  /// service CATEGORIES rather than the spec map — otherwise "Hajj" would
  /// be missing from the menu purely because it shares a spec.
  List<(String, String)> _serviceChoices() {
    const labels = {
      'flight': 'Air ticket',
      'hotel': 'Hotel',
      'umrah': 'Umrah package',
      'hajj': 'Hajj package',
      'visa': 'Visa',
      'tour': 'Tour',
      'transport': 'Transport',
      'groupTicket': 'Group ticket',
      'other': 'Other service',
    };
    final all = [
      for (final e in labels.entries)
        if (kBookingSpecs.containsKey(e.key)) (e.key, e.value),
    ];
    all.sort((a, b) {
      if (a.$1 == _kind) return -1;
      if (b.$1 == _kind) return 1;
      return 0;
    });
    return all;
  }

  /// Everything saved without leaving the panel, newest first.
  ///
  /// The rows are a record of the sitting, not navigation — opening a
  /// booking happens from the Booking CRM once this panel closes.
  /// Each row's one action is "Duplicate" (refill the form from that
  /// booking), which is how the fifth Umrah family of the morning
  /// gets entered by typing a name and two dates instead of eleven
  /// fields.
  Widget _sessionList() {
    if (_added.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _heading('ADDED IN THIS SITTING'),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Bookings you save here stay listed, so you can check the '
              'run of work without closing the form. "Save & New" keeps '
              "the service's own answers, such as the vehicle and the "
              'route, and empties the rest; "Save & Duplicate" keeps every '
              'answer. Neither copies the driver.',
              style: AppType.bodySmall(color: cc.textTertiary)),
        ],
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _heading('ADDED IN THIS SITTING · ${_added.length}'),
      const SizedBox(height: 4),
      Expanded(
        child: ListView.separated(
          padding: EdgeInsets.zero,
          itemCount: _added.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final b = _added[i];
            final c = b.components.isEmpty ? null : b.components.first;
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                  b.customerName.isEmpty ? b.number : b.customerName,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body().copyWith(
                      fontSize: 13, fontWeight: FontWeight.w600)),
              subtitle: Text(
                  [
                    b.number,
                    if (c != null) bookingSpecFor(c.kind).label,
                    if (c != null && c.sellPkr > 0) rs(c.sellPkr),
                  ].join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textTertiary)
                      .copyWith(fontSize: 10.5)),
              trailing: IconButton(
                icon: const Icon(Icons.copy_all_outlined, size: 16),
                tooltip: 'Use this one as the starting point',
                onPressed: _saving ? null : () => _duplicateFrom(b),
              ),
            );
          },
        ),
      ),
    ]);
  }

  Widget _heading(String s) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: 2),
        child: Text(s, style: AppType.eyebrow(color: cc.textTertiary)),
      );

  /// One form section as a card: icon + title header, then the
  /// section's fields. Presentation only — every field inside is
  /// the same widget with the same controller and callbacks as
  /// before the cards existed.
  Widget _sectionCard({
    required IconData icon,
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.smd),
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: cc.gold100,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              child: Icon(icon, size: 16, color: cc.gold600),
            ),
            const SizedBox(width: AppSpace.sm),
            Text(title,
                style: AppType.h3(color: cc.textPrimary)
                    .copyWith(fontSize: 15)),
          ]),
          const SizedBox(height: AppSpace.smd),
          ...children,
        ],
      ),
    );
  }

  IconData _kindIcon(String id) => switch (id) {
        'flight' => Icons.flight_outlined,
        'hotel' => Icons.hotel_outlined,
        'umrah' => Icons.mosque_outlined,
        'hajj' => Icons.groups_outlined,
        'visa' => Icons.badge_outlined,
        'tour' => Icons.map_outlined,
        'transport' => Icons.directions_car_outlined,
        'groupTicket' => Icons.confirmation_number_outlined,
        _ => Icons.category_outlined,
      };

  /// One service choice as a tappable chip — the same selection the
  /// old dropdown made, with the same switchTo on change.
  Widget _kindChip(String id, String label) {
    final selected = _kind == id;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? cc.ink800 : cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        child: InkWell(
          onTap: () {
            if (id == _kind) return;
            setState(() {
              _kind = id;
              _inputs.switchTo(bookingSpecFor(id));
            });
          },
          borderRadius: BorderRadius.circular(AppRadius.pill),
          hoverColor: cc.gold100.withValues(alpha: .55),
          splashColor: cc.gold100,
          child: AnimatedContainer(
            duration: AppMotion.uiBase,
            curve: Curves.easeOutCubic,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? cc.gold500 : cc.line,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_kindIcon(id),
                  size: 16,
                  color: selected ? cc.gold300 : cc.gold600),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppType.bodySmall(
                  color: selected ? cc.onAccent : cc.textSecondary,
                ).copyWith(
                  fontSize: 13,
                  fontWeight:
                      selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// A date field in a bordered box, so it reads as a tappable row
  /// beside the boxed text fields. The field itself is untouched.
  Widget _dateBox(Widget child) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.smd),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: child,
    );
  }

  /// The pinned summary above the actions: service, customer,
  /// nights, and the selling price exactly as Save will store it
  /// (same parser as the MoneyField preview). Display only.
  Widget _summaryStrip() {
    final parsed = parseMoneyInput(_sell.text);
    final nights = nightsBetween(_start, _end);
    final sub = [
      if (_name.text.trim().isNotEmpty) _name.text.trim(),
      if (nights != null && _spec.wantsEnd)
        '$nights ${nights == 1 ? "night" : "nights"}',
    ].join(' · ');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
          horizontal: AppSpace.smd, vertical: AppSpace.sm),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Row(children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_spec.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(
                          fontSize: 13, fontWeight: FontWeight.w700)),
              if (sub.isNotEmpty)
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.bodySmall(color: cc.textTertiary)
                        .copyWith(fontSize: 11.5)),
            ],
          ),
        ),
        const SizedBox(width: AppSpace.sm),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('SELLING PRICE',
                style: AppType.labelSmall(color: cc.textTertiary)
                    .copyWith(letterSpacing: 1.1)),
            Text(
              parsed.value != null ? rs(parsed.value!) : '—',
              style: AppType.price(color: cc.textPrimary)
                  .copyWith(fontSize: 16),
            ),
          ],
        ),
      ]),
    );
  }

  /// The save error, pinned above the action bar. A refusal the
  /// operator cannot see is a Save button that "does nothing" —
  /// the dialog stays open, the input stays typed, and the reason
  /// sits next to the buttons that were just pressed.
  Widget _errorBanner() => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.sm, vertical: 8),
        decoration: BoxDecoration(
          color: cc.error.withValues(alpha: .08),
          border: Border.all(color: cc.error.withValues(alpha: .45)),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Row(children: [
          Icon(Icons.error_outline, size: 16, color: cc.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(_error,
                style: AppType.bodySmall(color: cc.error)
                    .copyWith(fontWeight: FontWeight.w700)),
          ),
        ]),
      );

  /// Empties the form for the next record, keeping the two answers
  /// that are almost never different twice in a row (the department
  /// and the service) and the service's own answers except the driver.
  void _clearForNext() {
    for (final c in [_name, _phone, _email, _sell, _supplier, _ref, _notes]) {
      c.clear();
    }
    // What stands behind the boxes goes with them: the price's currency
    // and basis, the vendor's account, the agent.
    _sellFx = null;
    _sellBasis = const {};
    _sellProblem = '';
    _sellEpoch++;
    _clearCost();
    _supplierId = '';
    _agentId = '';
    _agentCode = '';
    _formEpoch++;
    _start = null;
    _end = null;
    // Department and service stay. A visa officer entering forty visas
    // does not want to pick "Visa" forty times.
    _inputs.switchTo(_spec);
    // switchTo keeps the service's own answers (the vehicle, the route,
    // the flight). The driver belongs to the trip just saved and never
    // goes on to the next customer (design 1.7, S8, lead decision L6):
    // a key left out of the map clears its box.
    _inputs.load({..._inputs.values()}
      ..removeWhere((k, _) =>
          _ofOnePerson.contains(k) || k == 'flightDate' || k == 'returnDate'));
  }

  /// Answers about one person or one paper: never the next customer's.
  static const _ofOnePerson = {
    'driverName', 'driverContact', 'travellers', 'passportNumber', //
    'passportExpiry', 'visaNumber', 'visaExpiry', 'submittedAt',
    'issuedAt', 'mustEnterBy', 'missingDocs', 'ticketNumbers',
  };

  void _clearCost() {
    _cost.clear();
    _costFx = null;
    _costBasis = const {};
    _costProblem = '';
    _costEpoch++;
  }

  /// Refills the form from a booking already saved in this sitting.
  ///
  /// Everything EXCEPT the customer, because the whole point is a
  /// different customer on the same arrangement, and the reference and
  /// the driver, which belong to one booking and one trip (design 1.7,
  /// S8). The name and number come back empty and focused; the hotel,
  /// the room type, the meal plan and the dates are already right.
  void _duplicateFrom(ConfirmedBooking b) {
    final c = b.components.isEmpty ? null : b.components.first;
    setState(() {
      _name.clear();
      _phone.clear();
      _email.clear();
      _agentId = '';
      _agentCode = '';
      _notes.text = b.notes;
      _dept = b.dept.isEmpty ? _dept : b.dept;
      _savedNote = '';
      _error = '';
      if (c != null) {
        _kind = c.kind;
        _supplier.text = c.supplierName;
        _supplierId = c.supplierId;
        _ref.text = '';  // a reference belongs to ONE booking
        // Opened the way the service editor opens it, so the two can
        // never disagree. Today a copy is only offered for a booking
        // saved in this sitting on this computer, where the kept hour
        // and the stored moment are the same, so this changes nothing
        // staff see yet. It matters the day a copy is offered for a
        // booking saved on another desk: a transfer kept as 14:30 in
        // Jeddah would otherwise open as 16:30 in Lahore and save that.
        final at = pickedClockShown(c.kind, c.fields, c.startAt, c.endAt);
        _start = at.start;
        _end = at.end;
        _sell.text = c.sellPkr > 0 ? '${c.sellPkr}' : '';
        _sellEpoch++;
        // The price comes with its currency and the way it was worked
        // out, so the invoice of the copy says what this form says.
        String kept(String key) => '${c.fields[key] ?? ''}';
        _sellFx = kept('sellCurrency').isEmpty
            ? null
            : (
                currency: kept('sellCurrency'),
                amount: kept('sellFx'),
                rate: kept('sellRate'),
              );
        _sellBasis = {
          for (final e in c.fields.entries)
            if (e.key.startsWith('sellBasis_'))
              e.key.substring('sellBasis_'.length): '${e.value}',
        };
        _sellProblem = '';
        _clearCost();
        _formEpoch++;
        _inputs.switchTo(bookingSpecFor(c.kind));
        // A driver belongs to ONE trip (design 1.7, S8): a copied one
        // would show the next customer's transfer as assigned, keep it
        // out of the no-driver alert and print on its voucher. A
        // passport or a ticket number belongs to one person the same
        // way. The flight details stay; a group usually shares the
        // flight.
        _inputs.load({...c.fields}
          ..removeWhere((k, _) => _ofOnePerson.contains(k)));
      }
    });
  }

  /// What Save leaves behind.
  ///
  ///   close      the classic: the booking opens and the panel goes.
  ///   fresh      Save & New — the customer, the price, the dates, the
  ///              supplier, the reference and the notes emptied; the
  ///              department, the service and its answers kept except
  ///              the driver, because the next one is usually the same
  ///              kind of work.
  ///   keep       Save & Duplicate — everything stays typed except the
  ///              driver (design 1.7, S8). The second hotel booking of
  ///              the morning differs from the first by a name and two
  ///              dates, and retyping the rest is the tax this removes.
  Future<void> _save(_After after) async {
    final name = _name.text.trim();
    // The one money parser: commas and spaces are stripped, so
    // "150,000" saves as 150000 instead of being refused. The
    // stored sellPkr is the same whole-rupee int as before.
    final parsed = parseMoneyInput(_sell.text);
    final sell = parsed.value;
    if (_b2b && _agentId.isEmpty) {
      setState(() => _error = 'Choose the travel agent this booking is for.');
      return;
    }
    // A foreign amount with no ROE has no rupee figure: saving would
    // drop it without a word (the cost that "did not save first time").
    final fxProblem = _sellProblem.isNotEmpty
        ? _sellProblem
        : (_showCost ? _costProblem : '');
    if (fxProblem.isNotEmpty) {
      setState(() => _error = fxProblem);
      return;
    }
    if (name.isEmpty) {
      setState(() => _error =
          'A booking needs a customer name — it is how the same person '
          'is recognised next time.');
      return;
    }
    if (sell == null || sell <= 0) {
      setState(() => _error = parsed.error ??
          'Enter what the customer is paying. A booking saved with no '
          'price is one nobody chases for money.');
      return;
    }
    final missing = _inputs.missing();
    if (missing.isNotEmpty) {
      setState(() => _error =
          '${_spec.label} still needs: ${missing.join(', ')}.');
      return;
    }
    // An end before its start saved a negative stay: the nights
    // line quietly vanished (nightsBetween returns null) and the
    // booking landed with dates nobody could chase. Refuse it.
    if (_spec.wantsEnd &&
        _start != null &&
        _end != null &&
        _end!.isBefore(_start!)) {
      setState(() => _error =
          '${_spec.endLabel} is before ${_spec.startLabel}. '
          'Fix the dates — nothing was saved.');
      return;
    }
    // Duplicate auto-detect (owner, 25 Dec): the same customer,
    // service, date and amount — or the same supplier reference —
    // stops here with a red English warning. Post anyway needs a
    // reason, kept in the booking notes with the operator's name.
    var duplicateReason = '';
    final loaded = ref.read(confirmedBookingsProvider).value ??
        const <ConfirmedBooking>[];
    final hits = bookingDuplicates(
      customerName: name,
      phone: _phone.text.trim(),
      agentId: _b2b ? _agentId : '',
      kind: _kind,
      supplierRef: _ref.text.trim(),
      startAt: _start,
      sellPkr: sell,
      fields: _inputs.values(),
      existing: [..._added, ...loaded],
    );
    if (hits.isNotEmpty) {
      final decision =
          await showDuplicateWarning(context, hits, canOpenExisting: true);
      if (!mounted) return;
      if (decision == null ||
          decision.choice == DuplicateChoice.recheck) {
        return;
      }
      if (decision.choice == DuplicateChoice.openExisting) {
        final existing = [..._added, ...loaded]
            .where((b) => b.number == hits.first.existingNumber)
            .firstOrNull;
        if (existing != null) Navigator.pop(context, existing);
        return;
      }
      duplicateReason = decision.reason;
    }
    setState(() {
      _saving = true;
      _error = '';
    });
    try {
      final me = widget.me;
      final repo = BookingRepo(FirebaseFirestore.instance, me?.email ?? '');
      final now = DateTime.now().toUtc();
      final draft = ConfirmedBooking(
        number: newBookingNumber(on: now),
        customerName: name,
        phone: _phone.text.trim(),
        // Lower-cased: the My Account hub matches on the token's email, which Firebase keeps in lower case.
        email: _email.text.trim().toLowerCase(),
        dept: _dept,
        partyType: _b2b ? 'b2b' : 'b2c',
        agentId: _b2b ? _agentId : '',
        assignedTo: me?.email ?? '',
        notes: [
          _notes.text.trim(),
          if (duplicateReason.isNotEmpty)
            'Posted anyway after duplicate warning by '
                '${me?.email ?? 'operator'}: $duplicateReason',
        ].where((s) => s.isNotEmpty).join('\n'),
        leadId: widget.prefill.leadId,
        leadCollection: widget.prefill.leadCollection,
        requestRef: widget.prefill.requestRef,
        quotationNumber: widget.prefill.quotationNumber,
        components: [
          BookingComponent(
            id: 'c1',
            kind: _kind,
            // Requested, not confirmed: the customer has committed, the
            // supplier has not necessarily. Marking it confirmed here
            // would put an unproven confirmation on the board on day
            // one, which is the state this module exists to make
            // visible.
            status: ComponentStatus.requested,
            supplierId: _supplierId,
            supplierName: _supplier.text.trim(),
            supplierRef: _ref.text.trim(),
            startAt: _start,
            endAt: _spec.wantsEnd ? _end : null,
            sellPkr: sell,
            // A transfer or a group ticket also keeps the picked date
            // and hour as text, so its voucher prints the hour chosen
            // here whatever zone this device is on.
            fields: withPickedClock(_kind, {
              ..._inputs.values(),
              for (final e in _sellBasis.entries)
                'sellBasis_${e.key}': e.value,
              for (final e in _costBasis.entries)
                'costBasis_${e.key}': e.value,
              if (_sellFx != null) ...{
                'sellCurrency': _sellFx!.currency,
                'sellFx': _sellFx!.amount,
                'sellRate': _sellFx!.rate,
              },
            }, _start,
                _spec.wantsEnd ? _end : null),
          ),
        ],
        confirmedAt: now,
        createdAt: now,
      );
      final result = await repo.create(draft);
      // The purchase cost goes to the costing record, with the
      // currency and rate it was typed in.
      final costPkr = parseMoneyInput(_cost.text).value ?? 0;
      var costError = '';
      if (_showCost && !result.alreadyExisted && costPkr > 0) {
        try {
          await ref.read(bookingCostsApiProvider).setComponentCost(
              result.booking.number, 'c1', costPkr,
              fx: _costFx == null
                  ? null
                  : (
                      currency: _costFx!.currency,
                      amount: _costFx!.amount,
                      rate: _costFx!.rate
                    ));
          ref.invalidate(bookingCostsProvider);
        } catch (e) {
          // The booking stands. The cost did not: say so, with the
          // reason, instead of leaving it to be found missing later.
          costError = 'Booking ${result.booking.number} is saved, but its '
              'purchase cost was NOT saved'
              '${e is BookingCostsFailure ? ': ${e.message}' : '.'} '
              'Open the booking and enter the cost once under Costing.';
        }
      }
      if (!mounted) return;
      if (costError.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            key: const ValueKey('quick-add-cost-failed'),
            title: const Text('The purchase cost was not saved'),
            content: Text(costError),
            actions: [
              FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('OK')),
            ],
          ),
        );
        if (!mounted) return;
      }
      // H-15: the repository refuses a second booking for a lead or
      // request that already has one and hands back the EXISTING
      // booking. Claiming "saved" here — and, on Save & New, clearing
      // the form — would throw away everything typed for a write
      // that never happened. Say so, keep the form exactly as typed,
      // and let the operator decide what to do next.
      if (result.alreadyExisted) {
        setState(() {
          _saving = false;
          _savedNote = '';
          _error = 'This lead is already converted — booking '
              '${result.booking.number} already exists for it, so '
              'nothing new was saved. What you typed is still here: '
              'open ${result.booking.number} from the Booking CRM to '
              'work on it, or change the details and save again.';
        });
        return;
      }
      if (after == _After.close) {
        Navigator.pop(context, result.booking);
        return;
      }
      final at = DateTime.now();
      setState(() {
        _saving = false;
        _added.insert(0, result.booking);
        _savedNote = '${result.booking.number} saved '
            '${at.hour.toString().padLeft(2, '0')}:'
            '${at.minute.toString().padLeft(2, '0')}';
        if (after == _After.fresh) _clearForNext();
        // Save & Duplicate keeps every answer except the driver, who
        // belongs to the trip just saved (design 1.7, S8). A key left
        // out of the map clears its box.
        if (after == _After.keep) {
          _inputs.load({..._inputs.values()}
            ..remove('driverName')
            ..remove('driverContact'));
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        // Named, never swallowed, and the dialog stays open so a whole
        // form is not thrown away by one failed write.
        _error = 'Could not save the booking, and nothing was written. $e';
      });
    }
  }
}
