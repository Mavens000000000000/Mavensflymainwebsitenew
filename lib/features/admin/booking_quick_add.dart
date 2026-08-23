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
///   customer → phone → service → that service's own fields → price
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

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/doc_numbers.dart';
import '../../data/models/booking_crm.dart';
import '../../data/models/booking_spec.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'booking_repo.dart';
import 'booking_service_form.dart';
import 'widgets/admin_ui.dart';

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
  final int sellPkr;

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
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        backgroundColor: AppColors.error,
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
  void dispose() {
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
    // Only Super Admin and Accounts work across departments. For
    // everybody else the answer is their own desk and the question is
    // noise on a form that is meant to be one screen.
    final canPickDept = widget.me == null ||
        widget.me!.department == Department.superAdmin ||
        widget.me!.department == Department.accounts ||
        widget.me!.role == StaffRole.systemAdmin.id;

    return AlertDialog(
      title: Row(children: [
        const Expanded(child: Text('Add booking')),
        IconButton(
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
        // out.
        constraints: BoxConstraints(
          maxWidth: dialogWidth(context, 620),
          maxHeight: MediaQuery.sizeOf(context).height * .62,
        ),
        child: SizedBox(
          width: dialogWidth(context, 620),
          child: SingleChildScrollView(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── 1 · who ────────────────────────────────────────────
                _heading('CUSTOMER'),
                TextField(
                    controller: _name,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                        labelText: 'Customer name *', isDense: true)),
                Row(children: [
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
                if (canPickDept)
                  DropdownButtonFormField<String>(
                    initialValue: _dept,
                    decoration: const InputDecoration(
                        labelText: 'Department that works it',
                        isDense: true),
                    items: [
                      for (final d in Department.values)
                        if (d != Department.superAdmin)
                          DropdownMenuItem(
                              value: d.id, child: Text(d.label)),
                    ],
                    onChanged: (v) => setState(() => _dept = v ?? _dept),
                  ),

                // ── 2 · what ───────────────────────────────────────────
                _heading('SERVICE'),
                DropdownButtonFormField<String>(
                  initialValue: _kind,
                  decoration: const InputDecoration(
                      labelText: 'What was booked *', isDense: true),
                  items: [
                    for (final e in _serviceChoices())
                      DropdownMenuItem(
                          value: e.$1, child: Text(e.$2)),
                  ],
                  onChanged: (v) {
                    if (v == null || v == _kind) return;
                    setState(() {
                      _kind = v;
                      _inputs.switchTo(bookingSpecFor(v));
                    });
                  },
                ),
                Row(children: [
                  Expanded(
                      child: BookingDateField(
                    label: spec.startLabel,
                    value: _start,
                    onSet: (d) => setState(() => _start = d),
                  )),
                  if (spec.wantsEnd)
                    Expanded(
                        child: BookingDateField(
                      label: spec.endLabel,
                      value: _end,
                      onSet: (d) => setState(() => _end = d),
                    )),
                ]),
                if (nights != null && spec.wantsEnd)
                  Text(
                      '$nights ${nights == 1 ? "night" : "nights"} — '
                      'counted from the dates, never typed.',
                      style:
                          AppType.bodySmall(color: AppColors.textTertiary)),
                Row(children: [
                  Expanded(
                      child: TextField(
                          controller: _supplier,
                          decoration: const InputDecoration(
                              labelText: 'Supplier', isDense: true))),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                      child: TextField(
                          controller: _ref,
                          decoration: InputDecoration(
                              labelText: spec.refLabel, isDense: true))),
                ]),
                const SizedBox(height: 4),
                // ── 3 · the service's own questions ────────────────────
                ..._inputs.widgets(() => setState(() {})),

                // ── 4 · money ──────────────────────────────────────────
                _heading('PRICE'),
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: _sell,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Selling price (PKR) *',
                            helperText: 'What the customer is paying. '
                                'Raise the invoice from the booking '
                                'afterwards.',
                            helperMaxLines: 2,
                            isDense: true)),
                  ),
                  const InfoHint(
                      'Only the selling price is recorded here. What the '
                      'booking cost us is entered by Accounts or Admin on '
                      'the booking itself.'),
                ]),
                TextField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(
                        labelText: 'Notes', isDense: true)),
                const SizedBox(height: AppSpace.sm),
                Text(
                    'Saving this creates the booking, its checklist and '
                    'its deadlines — everything a ${spec.label.toLowerCase()} '
                    'needs chasing.',
                    style: AppType.bodySmall(color: AppColors.textTertiary)),
                if (_error.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(_error,
                      style: AppType.bodySmall(color: AppColors.error)),
                ],
                const SizedBox(height: AppSpace.md),
              ]),
          ),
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
            child: const Text('Cancel')),
        FilledButton.icon(
          icon: const Icon(Icons.check, size: 17),
          onPressed: _saving ? null : _save,
          label: Text(_saving ? 'Saving…' : 'Save booking'),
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

  Widget _heading(String s) => Padding(
        padding: const EdgeInsets.only(top: AppSpace.md, bottom: 2),
        child: Text(s, style: AppType.eyebrow(color: AppColors.gold600)),
      );

  Future<void> _save() async {
    final name = _name.text.trim();
    final sell = int.tryParse(_sell.text.trim());
    if (name.isEmpty) {
      setState(() => _error =
          'A booking needs a customer name — it is how the same person '
          'is recognised next time.');
      return;
    }
    if (sell == null || sell <= 0) {
      setState(() => _error =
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
        email: _email.text.trim(),
        dept: _dept,
        assignedTo: me?.email ?? '',
        notes: _notes.text.trim(),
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
            supplierName: _supplier.text.trim(),
            supplierRef: _ref.text.trim(),
            startAt: _start,
            endAt: _spec.wantsEnd ? _end : null,
            sellPkr: sell,
            fields: _inputs.values(),
          ),
        ],
        confirmedAt: now,
        createdAt: now,
      );
      final result = await repo.create(draft);
      if (!mounted) return;
      Navigator.pop(context, result.booking);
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
