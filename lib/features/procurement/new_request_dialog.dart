/// "New request" — the desk raises a procurement request itself (5a).
///
/// A walk-in customer, a phone call, a WhatsApp thread: most of this
/// desk's work does not arrive through the website. This gives the
/// operator the same pipeline the forms use — a backend-allocated
/// number, the universal sheet row, the fan-out — with the fields that
/// fit the service being asked for.
///
/// The composed strings come from request_intake.dart, which is pure
/// and tested; this file is only the dialog around it.
library;

import 'dart:async' show unawaited;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/inquiry.dart';
import '../../data/models/procurement.dart';
import '../../data/repositories.dart';
import '../../data/request_number.dart';
import 'request_intake.dart';

/// The request document the desk writes to `hotelRequests`, built
/// apart from the dialog so a test can read exactly what is stored.
Map<String, dynamic> deskRequestDocument({
  required String service,
  required String number,
  required String customerName,
  required String phone,
  required String email,
  required String campaignId,
  required String campaignName,
  required String vendors,
  required String destination,
  required String serviceType,
  required String requirements,
  required Map<String, String> details,
  required String source,
  required DateTime now,
}) =>
    {
      'service': service,
      'number': number,
      'requestRef': number,
      // Internal only: the register and the desk see the customer;
      // the vendor row's allowlist strips these before any sheet.
      'customerName': customerName.trim(),
      'phone': phone.trim(),
      // Lower-cased: ownsEmail() in firestore.rules compares this to
      // the token's email, which Firebase keeps in lower case. A
      // mixed-case address here was a request its owner could never
      // see in their hub.
      'email': email.trim().toLowerCase(),
      if (campaignId.isNotEmpty) 'campaignId': campaignId,
      if (campaignId.isNotEmpty) 'campaign': campaignName,
      // §3 Lead destination — the fan-out reads routing.vendors:
      // 'none' records the lead on the Central register and stops.
      'routing': {'vendors': vendors},
      'country': destination,
      'city': destination,
      // `hotelName` is the SUBTYPE label for the services whose
      // summary line has no other home for it (a cabin class, a
      // vehicle, a visa type). For hotels it is the hotel or area,
      // and overwriting it with the composed label is how a vendor
      // sheet came to show "Area / Hotel name: BB" — the meal plan.
      'hotelName': service == 'hotel'
          ? (details['hotelName'] ?? '').trim()
          : serviceType,
      'serviceType': serviceType,
      'notes': requirements,
      // The TYPED fields. Without these the request carries the
      // model's defaults — an epoch date and one room — and the desk
      // renders them as though they were what the operator typed.
      // The vendor sheet was right all along because it reads
      // `details`; the desk was reading fields nobody wrote.
      ...composeTypedFields(service, details),
      'details': details,
      'source': source,
      'status': RequestStatus.newRequest.id,
      'timeline': [
        // UTC text ending in Z, the shape every other writer of these two
        // fields stores. The local clock's text carries no zone: the desk
        // orders its queue by this text, and the Central Leads sheet read
        // it as UTC, five hours late.
        {
          'status': RequestStatus.newRequest.id,
          'at': now.toUtc().toIso8601String(),
        },
      ],
      'createdAt': now.toUtc().toIso8601String(),
    };

class NewRequestDialog extends StatefulWidget {
  const NewRequestDialog(
      {super.key, this.initialService = 'flight', this.campaigns = const []});

  final String initialService;

  /// Published campaigns, as (slug, display name) — passed by the desk
  /// so a campaign lead raised by hand rides the campaign's own vendor
  /// routing instead of the plain service panel.
  final List<(String, String)> campaigns;

  @override
  State<NewRequestDialog> createState() => _NewRequestDialogState();
}

class _NewRequestDialogState extends State<NewRequestDialog> {
  late String _service = widget.initialService;
  final Map<String, TextEditingController> _fields = {};
  bool _saving = false;
  // Pinned in-dialog error (premium close-out): the "fill a
  // field" refusal used to be a SnackBar behind the modal.
  String? _error;

  // §9 of the Central Leads brief: the desk records WHO the customer is
  // and WHERE the lead came from. These reach the request document and
  // the internal Central Leads register only — the vendor row's
  // allowlist (sheetRow in request-fanout.js) still strips them, so no
  // supplier ever sees a customer.
  final _customerName = TextEditingController();
  final _customerPhone = TextEditingController();
  final _customerEmail = TextEditingController();
  String _source = 'desk';
  String _campaignId = '';

  /// §3 Lead destination: 'auto' = the register plus the normal vendor
  /// fan-out; 'none' = the register ONLY, no vendor is contacted.
  String _destination = 'auto';

  static const _serviceLabels = <String, String>{
    'hotel': 'Hotels',
    'flight': 'Air tickets',
    'transport': 'Transport & Ziyarat',
    'umrah': 'Umrah',
    'hajj': 'Hajj',
    'visa': 'Visas',
    'tour': 'Tours & holidays',
    'groupTicket': 'Group tickets',
  };

  /// Warns when a date field holds something the storage layer will
  /// refuse. `composeTypedFields` calls `DateTime.tryParse` and, on
  /// failure, simply does not write the field — so "15 Sept" left the
  /// request with no date, invisible to the desk card, every date sort,
  /// every SLA view and every reminder, while the raw string still went
  /// to the vendor. Silent then; visible now.
  String? _dateWarning(IntakeField f) {
    if (!f.date) return null;
    final v = _fields[f.key]?.text.trim() ?? '';
    if (v.isEmpty) return null;
    return DateTime.tryParse(v) == null
        ? 'Use the calendar, or type 2026-09-01 — this will not be saved '
            'as a date'
        : null;
  }

  Future<void> _pickDate(String key) async {
    final now = DateTime.now();
    final current = DateTime.tryParse(_ctl(key).text.trim());
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      // Travel is booked ahead and occasionally recorded late; neither
      // bound should be the thing that stops an operator working.
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 3),
    );
    if (picked == null) return;
    setState(() {
      _ctl(key).text =
          '${picked.year.toString().padLeft(4, '0')}-'
          '${picked.month.toString().padLeft(2, '0')}-'
          '${picked.day.toString().padLeft(2, '0')}';
    });
  }

  TextEditingController _ctl(String key) =>
      _fields.putIfAbsent(key, () => TextEditingController());

  Map<String, String> get _details => {
        for (final f in intakeFields[_service] ?? const <IntakeField>[])
          f.key: _ctl(f.key).text.trim(),
      };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    _customerName.dispose();
    _customerPhone.dispose();
    _customerEmail.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final details = _details;
    if (details.values.every((v) => v.isEmpty)) {
      setState(() => _error = 'Fill in at least one field first.');
      return;
    }
    // A reversed date pair saved cleanly and reached every vendor
    // sheet as check-out before check-in (the desk's `nights` getter
    // clamps the display, so nobody saw it). Refuse it here, where
    // the operator can still fix the typing.
    for (final (startKey, endKey, startLabel, endLabel) in const [
      ('checkIn', 'checkOut', 'Check-in', 'Check-out'),
      ('departDate', 'returnDate', 'Departure', 'Return'),
    ]) {
      final start = DateTime.tryParse(details[startKey] ?? '');
      final end = DateTime.tryParse(details[endKey] ?? '');
      if (start != null && end != null && end.isBefore(start)) {
        setState(() => _error =
            '$endLabel is before $startLabel — fix the dates first. '
            'Nothing was saved.');
        return;
      }
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final now = DateTime.now();
    final destination = composeDestination(_service, details);
    final serviceType = composeServiceType(_service, details);
    final requirements = composeRequirements(_service, details);
    try {
      // Inside the try: the number allocation is a Firestore
      // transaction, and a failure here (offline, rules) used to be
      // the ONE await outside the catch — the dialog wedged at
      // "Saving…" forever with no error and no way out.
      final number = FirebaseBootstrap.initialized
          ? await nextRequestNumber(FirebaseFirestore.instance, now: now)
          : offlineRequestNumber(now: now);
      if (FirebaseBootstrap.initialized) {
        final db = FirebaseFirestore.instance;
        // The same shape every public form writes, so the fan-out, the
        // pull, the comparison and the tracker treat this request
        // identically. `details` keeps the structured intake for the
        // admin; the composed strings are what reach the vendor sheet.
        final campaignName = _campaignId.isEmpty
            ? ''
            : widget.campaigns
                .where((c) => c.$1 == _campaignId)
                .map((c) => c.$2)
                .firstOrNull ?? _campaignId;
        await db.collection('hotelRequests').add(deskRequestDocument(
          service: _service,
          number: number,
          customerName: _customerName.text,
          phone: _customerPhone.text,
          email: _customerEmail.text,
          campaignId: _campaignId,
          campaignName: campaignName,
          vendors: _destination,
          destination: destination,
          serviceType: serviceType,
          requirements: requirements,
          details: details,
          source: _source,
          now: now,
        ));
        await db.collection('hotelRequestStatus').doc(number).set({
          'status': RequestStatus.newRequest.id,
          'hotel': serviceType,
          'city': destination,
          'updatedAt': now.toUtc().toIso8601String(),
        });
        // ── The CRM twin ────────────────────────────────────────────
        //
        // Every PUBLIC form writes two documents joined by the MF-REQ
        // number: the procurement request, and the CRM lead. This
        // dialog — the one the desk uses for a walk-in or a WhatsApp
        // enquiry it is typing up — wrote only the first. Leads & CRM
        // is `inquiries + bookings`, so a lead raised AT THE DESK was
        // invisible to the CRM by construction: not filtered out, not
        // late, simply never written.
        //
        // Deferred like the public forms' mirror, and for the same
        // reason: the request is already saved and numbered, and a
        // failure here must not un-raise it. Unlike theirs, the failure
        // is REPORTED — an operator standing in front of the customer
        // can retype a lead; they cannot notice one that vanished.
        unawaited(CustomerActions()
            .submitInquiry(Inquiry(
              requestRef: number,
              name: _customerName.text.trim(),
              phone: _customerPhone.text.trim(),
              // Lower-cased: the My Account hub matches on the token's email, which Firebase keeps in lower case.
              email: _customerEmail.text.trim().toLowerCase(),
              city: destination,
              service: serviceType,
              dept: (departmentForService(_service) ?? kUnroutedDepartment).id,
              // The desk knows exactly where this came from; it is not
              // a website visit and must not be attributed as one.
              source: _source.isEmpty ? 'manual' : _source,
              campaign: campaignName,
              message: requirements,
            ))
            .then((_) {}, onError: (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('$number was raised, but did NOT reach '
                    'Leads & CRM: $e')));
          }
        }));
      }
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(_destination == 'none'
                ? '$number recorded on the Central Leads register — '
                    'no vendor was contacted.'
                : '$number raised — it lands on the Central register '
                    'and fans out to the '
                    '${_serviceLabels[_service]} suppliers now.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save: $e';
        });
      }
    }
  }

  Widget _section(String title, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpace.md),
      decoration: BoxDecoration(
        color: cc.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: cc.line),
        boxShadow: AppShadows.e1,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppType.eyebrow(color: cc.textTertiary)),
          const SizedBox(height: AppSpace.sm),
          ...children,
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fields = intakeFields[_service] ?? const <IntakeField>[];
    // Premium treatment (close-out): icon-chip title, three
    // sectioned cards (Service / Customer / Requirement),
    // error banner pinned above the footer, pinned actions,
    // PopScope while saving. Every field, controller and the
    // save flow are unchanged.
    return PopScope(
      canPop: !_saving,
      child: Dialog(
        child: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
                child: Row(children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: cc.gold100,
                      borderRadius:
                          BorderRadius.circular(AppRadius.xs),
                    ),
                    child: Icon(Icons.add_task_outlined,
                        size: 17, color: cc.gold600),
                  ),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text('New procurement request',
                        style: AppType.h3()),
                  ),
                ]),
              ),
              if (_error != null) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: cc.error.withValues(alpha: .08),
                      borderRadius:
                          BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                          color: cc.error.withValues(alpha: .4)),
                    ),
                    child: Text(_error!,
                        style: AppType.bodySmall(color: cc.error)),
                  ),
                ),
              ],
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                      AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
                  child: Column(children: [
                    _section('SERVICE', [
                      DropdownButtonFormField<String>(
                        initialValue: _service,
                        decoration: const InputDecoration(
                            labelText: 'Service'),
                        items: [
                          for (final e in _serviceLabels.entries)
                            DropdownMenuItem(
                                value: e.key, child: Text(e.value)),
                        ],
                        onChanged: (v) =>
                            setState(() => _service = v ?? _service),
                      ),
                      if (widget.campaigns.isNotEmpty) ...[
                        const SizedBox(height: AppSpace.sm),
                        DropdownButtonFormField<String>(
                          initialValue: _campaignId,
                          decoration: const InputDecoration(
                              labelText: 'Campaign (optional)',
                              helperText:
                                  'A campaign lead rides the campaign\'s '
                                  'own vendor routing, not the plain service panel',
                              helperMaxLines: 2),
                          items: [
                            const DropdownMenuItem(
                                value: '',
                                child: Text('— no campaign —')),
                            for (final c in widget.campaigns)
                              DropdownMenuItem(
                                  value: c.$1, child: Text(c.$2)),
                          ],
                          onChanged: (v) =>
                              setState(() => _campaignId = v ?? ''),
                        ),
                      ],
                    ]),
                    const SizedBox(height: AppSpace.md),
                    _section('CUSTOMER (INTERNAL ONLY)', [
                      TextField(
                          controller: _customerName,
                          decoration: const InputDecoration(
                              labelText: 'Customer name',
                              isDense: true)),
                      const SizedBox(height: AppSpace.sm),
                      Row(children: [
                        Expanded(
                          child: TextField(
                              controller: _customerPhone,
                              keyboardType: TextInputType.phone,
                              decoration: const InputDecoration(
                                  labelText: 'Phone / WhatsApp',
                                  isDense: true)),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: TextField(
                              controller: _customerEmail,
                              keyboardType:
                                  TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                  labelText: 'Email',
                                  isDense: true)),
                        ),
                      ]),
                      const SizedBox(height: AppSpace.sm),
                      Row(children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _source,
                            decoration: const InputDecoration(
                                labelText: 'Lead source'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'desk',
                                  child: Text('Desk')),
                              DropdownMenuItem(
                                  value: 'whatsapp',
                                  child: Text('WhatsApp')),
                              DropdownMenuItem(
                                  value: 'phone',
                                  child: Text('Phone')),
                              DropdownMenuItem(
                                  value: 'walk-in',
                                  child: Text('Walk-in')),
                            ],
                            onChanged: (v) => setState(
                                () => _source = v ?? 'desk'),
                          ),
                        ),
                        const SizedBox(width: AppSpace.sm),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _destination,
                            decoration: const InputDecoration(
                                labelText: 'Lead destination'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'auto',
                                  child:
                                      Text('Register + vendors')),
                              DropdownMenuItem(
                                  value: 'none',
                                  child: Text('Register only')),
                            ],
                            onChanged: (v) => setState(
                                () => _destination = v ?? 'auto'),
                          ),
                        ),
                      ]),
                    ]),
                    const SizedBox(height: AppSpace.md),
                    _section('REQUIREMENT', [
                      for (final f in fields)
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: 2),
                          child: TextField(
                            controller: _ctl(f.key),
                            // A date field still accepts typing — an operator who
                            // knows the format is faster than a picker — but the
                            // calendar guarantees an ISO value, and the warning
                            // below catches the rest. Before this, "15 Sept"
                            // failed DateTime.tryParse, composeTypedFields dropped
                            // the typed field WITHOUT A WORD, and the request
                            // vanished from every date view while the raw string
                            // still rode to the vendor.
                            decoration: InputDecoration(
                              labelText: f.label,
                              hintText: f.hint.isEmpty
                                  ? (f.date ? 'YYYY-MM-DD' : null)
                                  : f.hint,
                              isDense: true,
                              errorText: _dateWarning(f),
                              suffixIcon: !f.date
                                  ? null
                                  : IconButton(
                                      tooltip: 'Pick a date',
                                      icon: const Icon(
                                          Icons.event_outlined,
                                          size: 18),
                                      onPressed: () =>
                                          _pickDate(f.key),
                                    ),
                            ),
                            onChanged: f.date
                                ? (_) => setState(() {})
                                : null,
                          ),
                        ),
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'Customer details stay INTERNAL: they reach the Central '
                          'Leads register and this desk only. Vendor sheets carry '
                          'the requirement, never the person.',
                          style: TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ]),
                    const SizedBox(height: AppSpace.md),
                  ]),
                ),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpace.lg,
                    vertical: AppSpace.smd),
                decoration: BoxDecoration(
                  color: cc.surface,
                  border: Border(top: BorderSide(color: cc.line)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14004577),
                      blurRadius: 18,
                      offset: Offset(0, -5),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                        onPressed: _saving
                            ? null
                            : () => Navigator.pop(context),
                        child: const Text('Cancel')),
                    const SizedBox(width: AppSpace.sm),
                    FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(
                          _saving ? 'Saving…' : 'Raise request'),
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
}
