/// Vendor WhatsApp Templates — the database-driven registry of Twilio
/// Content SIDs used for VENDOR messaging.
///
/// Meta only delivers business-initiated WhatsApps sent as approved
/// templates. The admin registers each approved template's Content SID
/// (HX…) here against a service + event; the fan-out resolves the
/// registry at send time (functions/wa-templates.js), so nothing is
/// ever hard-coded and an edit takes effect on the very next message.
///
/// Rules of the road (mirrored server-side):
///  - enabled template matching (service, event) → sent as template;
///  - matching template DISABLED → the send is blocked with a named
///    error (an unapproved template must never go out);
///  - no template registered → free-form text fallback (works inside a
///    24h WhatsApp session; outside it Meta drops free-form messages —
///    the coverage panel below says exactly which pairs run that risk).
///
/// This screen manages VENDOR-facing templates. Staff notification
/// wording lives in MANAGE → WhatsApp Templates, unchanged.
library;

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'widgets/admin_ui.dart';

/// (id, label) — ids match functions/wa-templates.js VENDOR_WA_EVENTS.
const kVendorWaEvents = <(String, String)>[
  ('newRequest', 'New request'),
  ('reminder', 'Vendor reminder'),
  ('quoteReceived', 'Quotation received'),
  ('quoteApproved', 'Quotation approved'),
  ('requestUpdated', 'Request updated'),
  ('requestCancelled', 'Request cancelled'),
  ('needBooking', 'Booking required'),
  // Present in VENDOR_WA_EVENTS server-side since the payment→issue
  // flow shipped, but missing here — so the one template the server
  // creates for it rendered with a raw id for a label, and nobody could
  // register one by hand.
  ('paymentReceived', 'Payment received — issue now'),
];

String vendorWaEventLabel(String id) => kVendorWaEvents
    .firstWhere((e) => e.$1 == id, orElse: () => (id, id))
    .$2;

final vendorWaTemplatesProvider =
    StreamProvider<List<Map<String, dynamic>>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('vendorWaTemplates')
      .snapshots()
      .map((s) => [
            for (final d in s.docs) {'id': d.id, ...d.data()}
          ]..sort((a, b) => '${a['service']}·${a['event']}'
              .compareTo('${b['service']}·${b['event']}')));
});

class AdminVendorWaTemplates extends ConsumerStatefulWidget {
  const AdminVendorWaTemplates({super.key});

  @override
  ConsumerState<AdminVendorWaTemplates> createState() =>
      _AdminVendorWaTemplatesState();
}

class _AdminVendorWaTemplatesState
    extends ConsumerState<AdminVendorWaTemplates> {
  String? _testingId;
  String? _validatingId;

  Future<void> _test(String id) async {
    setState(() => _testingId = id);
    try {
      final r =
          await adminGateway({'action': 'testWaTemplate', 'templateId': id});
      // The SID is the proof: Twilio accepted the template send and
      // created a message resource the console can trace.
      _snack('Sent — Twilio accepted it (SID ${r['sid'] ?? '?'}, HTTP '
          '${r['twilioStatus'] ?? '?'}). Check the CEO WhatsApp.');
    } catch (e) {
      // The server now relays Twilio's exact code + message + more_info
      // — report it verbatim, it is the only diagnosis that exists.
      _snack('Test failed: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _testingId = null);
    }
  }

  /// Asks Twilio's Content API whether the SID exists on our account
  /// and whether Meta approved it — configured vs will-deliver are
  /// different facts, and the row chip shows which one is true.
  Future<void> _validate(String id) async {
    setState(() => _validatingId = id);
    try {
      final r = await adminGateway(
          {'action': 'validateWaTemplate', 'templateId': id});
      final status = '${r['status'] ?? '?'}';
      final approval = '${r['approval'] ?? ''}';
      _snack(status == 'valid'
          ? 'Template is live: SID found and Meta-approved'
              '${r['language'] != null ? ' (${r['language']})' : ''}.'
          : status == 'unapproved'
              ? 'SID exists but WhatsApp approval is '
                  '"${approval.isEmpty ? 'unknown' : approval}" — Meta '
                  'will refuse business-initiated sends until approved.'
              : 'Validation: $status'
                  '${r['error'] != null ? ' — ${r['error']}' : ''}');
    } catch (e) {
      _snack('Validation failed: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _validatingId = null);
    }
  }

  /// What the vendor's phone will show: the fixed variable contract
  /// resolved with realistic sample values for this template's service.
  void _preview(Map<String, dynamic> t) {
    final service = (t['service'] as String?) ?? '';
    final sample = switch (service) {
      'flight' => 'Route (From → To): Lahore → Jeddah\n'
          'Trip type: Return\nDepart date: 27 Aug 2026\n'
          'Return date: 10 Sep 2026\nAdults: 2\nChildren: 1\n'
          'Cabin: Economy\nQuote needed within: 30 minutes',
      'hotel' => 'City: Makkah\nCheck-in: 27 Aug 2026\n'
          'Check-out: 3 Sep 2026\nNights: 7\nRooms: 2\n'
          'Adults: 4\nMeal plan: BB\n'
          'Quote needed within: 30 minutes',
      'transport' => 'Route: Jeddah Airport → Makkah\n'
          'Vehicle type: GMC\nPax: 6\nPickup date: 27 Aug 2026\n'
          'Quote needed within: 30 minutes',
      _ => 'Route: Lahore → Jeddah\nTravel dates: 27 Aug 2026\n'
          'Adults: 2\nQuote needed within: 30 minutes',
    };
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Template preview'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'The message BODY lives in the approved Twilio '
                  'template (SID ${_maskSid('${t['sid'] ?? ''}')}). At '
                  'send time the system fills its variables with:',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpace.md),
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F6FA),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.line),
                ),
                child: Text(
                    '{{1}} = MF-REQ-20260813-0042\n'
                    '{{2}} = ${service.isEmpty ? 'Service name' : service}\n'
                    '{{3}} =\n$sample',
                    style: AppType.bodySmall()
                        .copyWith(fontFamily: 'monospace', fontSize: 12)),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'No customer name, phone or email can appear — the '
                  'variables are built from operational fields only.',
                  style: AppType.bodySmall(
                      color: AppColors.textSecondary)),
            ],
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

  bool _creating = false;
  bool _validatingAll = false;

  /// Re-ask Twilio and Meta about every registered template at once.
  ///
  /// The same thing the daily cron runs at 09:17 PKT — exposed as a
  /// button because "is everything going to deliver tomorrow?" is a
  /// question worth being able to answer on demand, the evening before
  /// a launch, rather than waiting for a scheduler.
  Future<void> _validateAll() async {
    setState(() => _validatingAll = true);
    try {
      final r = await adminGateway({'action': 'validateWaTemplates'});
      final checked = r['checked'] ?? 0;
      final approved = r['approved'] ?? 0;
      final results = (r['results'] as List?) ?? const [];
      final bad = results
          .whereType<Map>()
          .where((x) => x['status'] != 'approved')
          .map((x) => '${x['event'] ?? x['name']}: ${x['status']}')
          .toList();
      _snack(bad.isEmpty
          ? 'All $checked templates are Meta-approved and will deliver.'
          : '$approved of $checked approved. Not delivering: '
              '${bad.join(', ')}.');
    } catch (e) {
      _snack('Validate all failed: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _validatingAll = false);
    }
  }

  /// Create every vendor template that currently has no coverage.
  ///
  /// Idempotent by EVENT on the server: an event already served by an
  /// enabled template is skipped, so pressing this twice creates
  /// nothing and never disturbs a template registered by hand.
  ///
  /// Creation is instant; WhatsApp APPROVAL is Meta's and usually takes
  /// minutes. The result reports the approval state each template came
  /// back with rather than claiming they are live — Validate is how you
  /// ask again later.
  Future<void> _createMissing() async {
    setState(() => _creating = true);
    try {
      final r = await adminGateway({'action': 'createWaTemplates'});
      final results = (r['results'] as List?) ?? const [];
      final made = results.where((x) => x is Map && x['ok'] == true).length;
      final skipped =
          results.where((x) => x is Map && x['skipped'] != null).length;
      final failed = results
          .whereType<Map>()
          .where((x) => x['ok'] == false)
          .map((x) => '${x['event']}: ${x['error']}')
          .toList();
      _snack(failed.isNotEmpty
          ? 'Created $made, failed: ${failed.join('; ')}'
          : made == 0
              ? 'Nothing to create — every event already has an '
                  'enabled template.'
              : 'Created $made template${made == 1 ? '' : 's'}'
                  '${skipped > 0 ? ', $skipped already covered' : ''}. '
                  'Meta approval usually lands within minutes — press '
                  'Validate to check.');
    } catch (e) {
      _snack('Create failed: '
          '${e.toString().replaceFirst('Exception: ', '')}');
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// Validate a just-saved template and say so, quietly.
  ///
  /// Failure here is reported but never treated as a failed save: the
  /// document is already written, and "could not reach Twilio" must not
  /// read as "your template did not save".
  Future<void> _validateAfterSave(String id) async {
    try {
      final r = await adminGateway(
          {'action': 'validateWaTemplate', 'templateId': id});
      final status = '${r['status'] ?? ''}';
      if (status == 'approved' || status == 'valid') {
        _snack('Saved — Meta-approved, this template will deliver.');
      } else if (status == 'pending') {
        _snack('Saved. Meta has not approved it yet — it will be '
            're-checked automatically every morning.');
      } else {
        _snack('Saved, but it will NOT deliver: $status'
            '${r['rejectionReason'] != null ? ' — ${r['rejectionReason']}' : ''}'
            '${r['error'] != null ? ' — ${r['error']}' : ''}');
      }
    } catch (_) {
      // The save succeeded; only the check did not.
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  Future<void> _edit([Map<String, dynamic>? existing]) async {
    final name = TextEditingController(
        text: existing?['name'] as String? ?? '');
    final sid = TextEditingController(
        text: existing?['sid'] as String? ?? '');
    final language = TextEditingController(
        text: existing?['language'] as String? ?? 'en');
    var service = existing?['service'] as String? ?? '';
    var event = existing?['event'] as String? ?? 'newRequest';
    var enabled = existing?['enabled'] != false;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Register template'
              : 'Edit template'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'The SID comes from Twilio Console → Content '
                    'Template Builder, after Meta approves the '
                    'template. Build the template body on the standard '
                    'variables: {{1}} request number · {{2}} service · '
                    '{{3}} requirement lines.',
                    style: AppType.bodySmall()),
                const SizedBox(height: AppSpace.md),
                TextField(
                  controller: name,
                  decoration: const InputDecoration(
                      labelText: 'Template name (for this list)'),
                ),
                const SizedBox(height: AppSpace.md),
                TextField(
                  controller: sid,
                  decoration: const InputDecoration(
                      labelText: 'Twilio Content SID (HX…)'),
                ),
                const SizedBox(height: AppSpace.md),
                TextField(
                  controller: language,
                  decoration: const InputDecoration(
                      labelText: 'Language (as approved, e.g. en, ur)'),
                ),
                const SizedBox(height: AppSpace.md),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: service,
                      decoration: const InputDecoration(
                          labelText: 'Service', isDense: true),
                      items: [
                        const DropdownMenuItem(
                            value: '', child: Text('All services')),
                        for (final e in kServiceTabNames.entries)
                          DropdownMenuItem(
                              value: e.key, child: Text(e.value)),
                      ],
                      onChanged: (v) =>
                          setLocal(() => service = v ?? ''),
                    ),
                  ),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: event,
                      decoration: const InputDecoration(
                          labelText: 'Event', isDense: true),
                      items: [
                        for (final (id, label) in kVendorWaEvents)
                          DropdownMenuItem(
                              value: id, child: Text(label)),
                      ],
                      onChanged: (v) =>
                          setLocal(() => event = v ?? 'newRequest'),
                    ),
                  ),
                ]),
                SwitchListTile(
                  value: enabled,
                  onChanged: (v) => setLocal(() => enabled = v),
                  title: const Text('Enabled'),
                  subtitle: const Text(
                      'Disabled = sends for this service/event are '
                      'BLOCKED with a visible error, not sent free-form'),
                  contentPadding: EdgeInsets.zero,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final s = sid.text.trim();
                if (!s.startsWith('HX') || s.length < 30) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'A Twilio Content SID starts with "HX" '
                              'and is 34 characters.')));
                  return;
                }
                final doc = {
                  'name': name.text.trim().isEmpty
                      ? '${vendorWaEventLabel(event)} template'
                      : name.text.trim(),
                  'sid': s,
                  'language': language.text.trim(),
                  'service': service,
                  'event': event,
                  'enabled': enabled,
                  'updatedAt':
                      DateTime.now().toUtc().toIso8601String(),
                };
                final col = FirebaseFirestore.instance
                    .collection('vendorWaTemplates');
                String id;
                if (existing == null) {
                  id = (await col.add(doc)).id;
                } else {
                  id = existing['id'] as String;
                  await col.doc(id).set(doc, SetOptions(merge: true));
                }
                if (context.mounted) Navigator.pop(context);
                // Ask Twilio and Meta straight away. Registering a SID
                // and discovering weeks later that approval never
                // landed is precisely the failure this screen exists to
                // catch, and it is not worth waiting for the daily cron
                // or for somebody to press Validate.
                //
                // Deliberately not awaited before closing the dialog:
                // the save is already durable, and a slow Twilio must
                // not hold the form open.
                unawaited(_validateAfterSave(id));
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final templates =
        ref.watch(vendorWaTemplatesProvider).value ?? const [];
    // Coverage: which (service, event) pairs resolve to a live
    // template. `newRequest` is the one the fan-out fires today.
    bool covered(String svc, String ev) => templates.any((t) =>
        t['enabled'] != false &&
        t['event'] == ev &&
        (t['service'] == svc || (t['service'] ?? '') == ''));
    final uncoveredNewReq = [
      for (final e in kServiceTabNames.entries)
        if (!covered(e.key, 'newRequest')) e.value,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionToolbar(
              title: 'Vendor WhatsApp Templates',
              subtitle:
                  'Approved Meta/Twilio templates for supplier '
                  'messages. Database-driven: register a Content SID '
                  'here and the very next request uses it.',
              actions: [
                // Was buried in the per-row Preview dialog, which is
                // nobody's first guess for "create the templates I do
                // not have yet" — the owner looked for it on this page,
                // did not find it, and reported it missing. It creates
                // page-level things, so it lives at page level.
                OutlinedButton.icon(
                  onPressed: _creating ? null : _createMissing,
                  icon: _creating
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.auto_awesome, size: 16),
                  label: Text(
                      _creating ? 'Creating…' : 'Create missing templates'),
                ),
                const SizedBox(width: AppSpace.sm),
                OutlinedButton.icon(
                  onPressed: _validatingAll ? null : _validateAll,
                  icon: _validatingAll
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.fact_check_outlined, size: 16),
                  label: Text(_validatingAll ? 'Checking…' : 'Validate all'),
                ),
                const SizedBox(width: AppSpace.sm),
                FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Register template'),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Row(children: [
                Icon(
                    uncoveredNewReq.isEmpty
                        ? Icons.verified_outlined
                        : Icons.info_outline,
                    color: uncoveredNewReq.isEmpty
                        ? AppColors.success
                        : AppColors.gold700),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                      uncoveredNewReq.isEmpty
                          ? 'Every service has a live "New request" '
                              'template — supplier notifications ride '
                              'approved templates end to end.'
                          : 'No "New request" template yet for: '
                              '${uncoveredNewReq.join(', ')}. Those '
                              'services fall back to free-form text, '
                              'which Meta only delivers inside a 24h '
                              'chat session.',
                      style: AppType.bodySmall()),
                ),
              ]),
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('TEMPLATE VARIABLES — the fixed contract',
                      style: AppType.eyebrow(color: AppColors.gold600)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Build every template body in Twilio\'s Content '
                      'Template Builder on exactly these three '
                      'placeholders — the system fills them from the '
                      'request at send time:\n\n'
                      '{{1}}  Request Number (e.g. '
                      'MF-REQ-20260813-0001)\n'
                      '{{2}}  Service name (e.g. Air tickets)\n'
                      '{{3}}  Requirement lines — the same values the '
                      'vendor\'s sheet row carries (route, dates, pax, '
                      'rooms…); for reminders, the awaiting-quotation '
                      'line\n\n'
                      'No customer name, phone or email is ever '
                      'available to a template — the variables are '
                      'built from operational fields only.',
                      style: AppType.bodySmall()),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            if (templates.isEmpty)
              AdminPanel(
                padding: const EdgeInsets.all(AppSpace.lg),
                child: Text(
                    'Nothing registered yet. Approve a template in '
                    'Twilio Console → Content Template Builder, then '
                    'press "Register template" and paste its HX… SID.',
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
              )
            else
              for (final t in templates)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                        color: t['enabled'] != false
                            ? AppColors.line
                            : AppColors.gold700),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Text('${t['name'] ?? t['id']}',
                                style: AppType.h3()
                                    .copyWith(fontSize: 13.5)),
                            const SizedBox(width: AppSpace.sm),
                            StatusPill(
                                t['enabled'] != false
                                    ? 'ACTIVE'
                                    : 'DISABLED — sends blocked',
                                t['enabled'] != false
                                    ? AppColors.success
                                    : AppColors.gold700),
                            const SizedBox(width: AppSpace.sm),
                            // Live verdict from the last Validate run:
                            // configured and will-deliver are
                            // different facts.
                            () {
                              final check =
                                  t['check'] as Map<String, dynamic>?;
                              final s =
                                  check?['status'] as String? ?? '';
                              return StatusPill(
                                switch (s) {
                                  // `valid` is the pre-August spelling of
                                  // `approved`; templates checked before
                                  // the rename still carry it.
                                  'approved' || 'valid' => 'META-APPROVED',
                                  'pending' ||
                                  'unapproved' =>
                                    'AWAITING META APPROVAL',
                                  'rejected' => 'REJECTED BY META',
                                  'missing' || 'invalid' => 'SID NOT FOUND',
                                  'error' => 'CHECK FAILED',
                                  _ => 'NOT VALIDATED',
                                },
                                switch (s) {
                                  'approved' || 'valid' => AppColors.success,
                                  'pending' ||
                                  'unapproved' ||
                                  'error' =>
                                    AppColors.gold700,
                                  'rejected' ||
                                  'missing' ||
                                  'invalid' =>
                                    AppColors.error,
                                  _ => AppColors.textTertiary,
                                },
                              );
                            }(),
                          ]),
                          const SizedBox(height: 2),
                          Text(
                              '${(t['service'] ?? '') == '' ? 'All services' : kServiceTabNames[t['service']] ?? t['service']}'
                              ' · ${vendorWaEventLabel('${t['event'] ?? ''}')}'
                              ' · ${_maskSid('${t['sid'] ?? ''}')}',
                              style: AppType.bodySmall(
                                      color: AppColors.textSecondary)
                                  .copyWith(fontSize: 11.5)),
                          // The rejection reason is Meta's own sentence
                          // and the only actionable thing in a
                          // rejection — shown whole, on the row, not
                          // hidden behind a button nobody presses.
                          () {
                            final check =
                                t['check'] as Map<String, dynamic>?;
                            final why = '${check?['rejectionReason'] ?? check?['error'] ?? ''}';
                            if (why.isEmpty) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text('Meta says: $why',
                                  style: AppType.bodySmall(
                                          color: AppColors.error)
                                      .copyWith(fontSize: 11.5)),
                            );
                          }(),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Preview — what the variables resolve to',
                      icon:
                          const Icon(Icons.visibility_outlined, size: 16),
                      onPressed: () => _preview(t),
                    ),
                    IconButton(
                      tooltip: 'Validate against Twilio — does the SID '
                          'exist and is it Meta-approved?',
                      icon: _validatingId == t['id']
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2))
                          : const Icon(Icons.fact_check_outlined,
                              size: 16),
                      onPressed: _validatingId == null
                          ? () => _validate(t['id'] as String)
                          : null,
                    ),
                    IconButton(
                      tooltip: 'Copy Content SID',
                      icon: const Icon(Icons.copy, size: 16),
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: '${t['sid'] ?? ''}'));
                        _snack('SID copied.');
                      },
                    ),
                    IconButton(
                      tooltip: 'Send a test to the CEO WhatsApp',
                      icon: _testingId == t['id']
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2))
                          : const Icon(Icons.send_outlined, size: 16),
                      onPressed: _testingId == null
                          ? () => _test(t['id'] as String)
                          : null,
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      onPressed: () => _edit(t),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      icon: const Icon(Icons.delete_outline, size: 16),
                      onPressed: () async {
                        await FirebaseFirestore.instance
                            .collection('vendorWaTemplates')
                            .doc(t['id'] as String)
                            .delete();
                      },
                    ),
                  ]),
                ),
          ],
        ),
      ),
    );
  }
}

/// SIDs are configuration, not secrets, but a full SID in a list view
/// invites accidental screenshots — show enough to recognise.
String _maskSid(String s) =>
    s.length < 10 ? s : '${s.substring(0, 6)}…${s.substring(s.length - 4)}';
