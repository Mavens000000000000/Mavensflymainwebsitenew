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

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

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

  /// Which service's sample the Test button sends.
  ///
  /// It used to always send an air-ticket sample, whatever template was
  /// being tested — so six of the eight services were never exercised,
  /// and a hotel supplier's template was only ever proven against
  /// flight vocabulary.
  String _testService = 'flight';

  Future<void> _test(String id) async {
    setState(() => _testingId = id);
    try {
      final r = await adminGateway({
        'action': 'testWaTemplate',
        'templateId': id,
        'service': _testService,
      });
      // The SID is the proof: Twilio accepted the template send and
      // created a message resource the console can trace.
      final vars = r['variables'] as Map<String, dynamic>?;
      _snack('Sent as ${kServiceTabNames[_testService] ?? _testService} '
          '— Twilio accepted it (SID ${r['sid'] ?? '?'}). '
          '${vars != null ? '{{3}} = ${vars['3']}' : ''}');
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
  Map<String, dynamic>? _previewVars;

  /// Ask the server what a real send would carry.
  ///
  /// The dialog used to hold its own hardcoded samples, which is how a
  /// flight-shaped block came to be shown for hotels and visas: it was
  /// the one place anybody looked to answer "what does the supplier
  /// actually receive", answering from a different source than the
  /// sender. It has no source of its own now.
  Future<void> _loadPreview(String service, void Function() refresh) async {
    try {
      final r = await adminGateway(
          {'action': 'previewWaVariables', 'service': service});
      _previewVars = (r['variables'] as Map?)?.map(
          (k, v) => MapEntry('$k', v));
    } catch (e) {
      _previewVars = {'3': 'could not load: $e'};
    }
    refresh();
  }

  void _preview(Map<String, dynamic> t) {
    // The service being previewed: the template's own where it has one,
    // otherwise whichever the Test picker is set to. An "all services"
    // template has no single answer, and showing the flight sample for
    // it was how a flight-shaped preview came to stand for all eight.
    final service =
        ((t['service'] as String?) ?? '').isEmpty
            ? _testService
            : t['service'] as String;
    _previewVars = null;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          if (_previewVars == null) {
            _loadPreview(service, () {
              if (context.mounted) setLocal(() {});
            });
          }
          return AlertDialog(
        title: const Text('Template preview'),
        content: SizedBox(
          width: dialogWidth(context, 440),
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
                  color: cc.paper,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: cc.line),
                ),
                child: Text(
                    '{{1}} = ${_previewVars?['1'] ?? '…'}\n'
                    '{{2}} = ${_previewVars?['2'] ?? '…'}\n'
                    '{{3}} = ${_previewVars?['3'] ?? 'loading…'}',
                    style: AppType.bodySmall()
                        .copyWith(fontFamily: 'monospace', fontSize: 12)),
              ),
              const SizedBox(height: AppSpace.sm),
              Text(
                  'One line, separated by · — Meta rejects a variable '
                  'containing a newline. No customer name, phone or '
                  'email can appear: the variables are built from '
                  'operational fields only.',
                  style: AppType.bodySmall(
                      color: cc.textSecondary)),
            ],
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
      // The save succeeded; only the check did not. Say so — a
      // silent failure left a template believed live that may not
      // deliver until the morning cron (tiny-things T-L14).
      _snack('Saved, but the Meta approval check could not run. '
          'Press Validate on the row to check again.');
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
    var saving = false;
    var dupWarned = false;
    String? dialogError;
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Register template'
              : 'Edit template'),
          content: SizedBox(
            width: dialogWidth(context, 480),
            // Scrolls internally like every other console editor:
            // the bare Column overflowed short windows.
            child: SingleChildScrollView(
              child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'The SID comes from Twilio Console › Content '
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
                AdaptiveRow(spacing: AppSpace.md, children: [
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
                      onChanged: (v) => setLocal(() {
                        service = v ?? '';
                        dupWarned = false;
                      }),
                    ),
                  ),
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
                      onChanged: (v) => setLocal(() {
                        event = v ?? 'newRequest';
                        dupWarned = false;
                      }),
                    ),
                  ),
                ]),
                SwitchListTile(
                  value: enabled,
                  onChanged: (v) => setLocal(() {
                    enabled = v;
                    dupWarned = false;
                  }),
                  title: const Text('Enabled'),
                  subtitle: const Text(
                      'Disabled = sends for this service/event are '
                      'BLOCKED with a visible error, not sent free-form'),
                  contentPadding: EdgeInsets.zero,
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: AppSpace.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: cc.error.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                          color: cc.error.withValues(alpha: .4)),
                    ),
                    child: Text(dialogError!,
                        style: AppType.bodySmall(color: cc.error)),
                  ),
                ],
              ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed:
                    saving ? null : () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                final s = sid.text.trim();
                if (!s.startsWith('HX') || s.length < 30) {
                  setLocal(() => dialogError =
                      'A Twilio Content SID starts with "HX" '
                      'and is 34 characters.');
                  return;
                }
                // Two ENABLED templates for the same service+event:
                // the server sends the first enabled one it finds
                // (pickTemplate), so which wording a supplier gets
                // becomes arbitrary. Warn once, allow on the
                // second press — replacing a template legitimately
                // starts with registering the new one (az-audit
                // 2026-12-07).
                if (enabled && !dupWarned) {
                  final all =
                      ref.read(vendorWaTemplatesProvider).value ??
                          const [];
                  final dup = all.where((t) =>
                      t['id'] != existing?['id'] &&
                      t['event'] == event &&
                      (t['service'] ?? '') == service &&
                      t['enabled'] != false);
                  if (dup.isNotEmpty) {
                    setLocal(() {
                      dupWarned = true;
                      dialogError =
                          '"${dup.first['name'] ?? dup.first['id']}" '
                          'already covers this service and event, and '
                          'the server sends the first enabled one it '
                          'finds. Press Save again to register anyway, '
                          'then disable the old one.';
                    });
                    return;
                  }
                }
                setLocal(() {
                  saving = true;
                  dialogError = null;
                });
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
                try {
                  if (existing == null) {
                    id = (await col.add(doc)).id;
                  } else {
                    id = existing['id'] as String;
                    await col.doc(id).set(doc, SetOptions(merge: true));
                  }
                } catch (e) {
                  // No catch/busy before: failure was an unhandled
                  // throw with the dialog open and no reason, and a
                  // double-tap on a new template created duplicates
                  // (tiny-things NEW-03). Stay open with the reason.
                  if (context.mounted) {
                    setLocal(() {
                      saving = false;
                      dialogError = e
                              .toString()
                              .contains('permission-denied')
                          ? 'Nothing was saved — your account does '
                              'not have permission to change vendor '
                              'templates.'
                          : 'Nothing was saved. Check your '
                              'connection and try again.';
                    });
                  }
                  return;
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
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Flattened to `?? const []`, every coverage check below returned
    // false while the templates were still loading — so the panel
    // opened by telling the owner that no service has a live vendor
    // template, which is an alarm rather than an answer.
    final templatesAsync = ref.watch(vendorWaTemplatesProvider);
    if (!templatesAsync.hasValue) {
      return AsyncSection<List<Map<String, dynamic>>>(
          value: templatesAsync,
          what: 'the WhatsApp templates',
          onRetry: () => ref.invalidate(vendorWaTemplatesProvider),
          builder: (_) => const SizedBox.shrink());
    }
    final templates = templatesAsync.value!;
    // Coverage: which (service, event) pairs resolve to a live
    // template. `newRequest` is the one the fan-out fires today.
    bool covered(String svc, String ev) => templates.any((t) =>
        t['enabled'] != false &&
        t['event'] == ev &&
        (t['service'] == svc || (t['service'] ?? '') == ''));
    // Coverage across EVERY service and EVERY event, not just the one
    // event that happened to be checked.
    //
    // The panel used to report only "New request", which was true and
    // reassuring and hid the fact that six other events had no template
    // at all for any service. A gap that is never named is a gap nobody
    // closes.
    bool metaApproved(String svc, String ev) => templates.any((t) {
          if (t['enabled'] == false || t['event'] != ev) return false;
          if (t['service'] != svc && (t['service'] ?? '') != '') return false;
          final st = (t['check'] as Map<String, dynamic>?)?['status'];
          return st == 'approved' || st == 'valid';
        });
    final gaps = <String>[];
    for (final (ev, evLabel) in kVendorWaEvents) {
      final missing = [
        for (final e in kServiceTabNames.entries)
          if (!covered(e.key, ev)) e.value,
      ];
      if (missing.length == kServiceTabNames.length) {
        gaps.add('$evLabel — no template for any service');
      } else if (missing.isNotEmpty) {
        gaps.add('$evLabel — missing for ${missing.join(', ')}');
      }
    }
    final unapproved = <String>[
      for (final (ev, evLabel) in kVendorWaEvents)
        for (final e in kServiceTabNames.entries)
          if (covered(e.key, ev) && !metaApproved(e.key, ev))
            '$evLabel · ${e.value}',
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Icon(
                        gaps.isEmpty
                            ? Icons.verified_outlined
                            : Icons.info_outline,
                        color: gaps.isEmpty
                            ? cc.success
                            : cc.gold700),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: Text(
                          gaps.isEmpty
                              ? 'Every service has a live template for '
                                  'every event — supplier notifications '
                                  'ride approved templates end to end.'
                              : 'COVERAGE — ${gaps.length} of '
                                  '${kVendorWaEvents.length} events have a '
                                  'gap. An uncovered event falls back to '
                                  'free-form text, which Meta delivers '
                                  'only inside a 24h chat session and '
                                  'silently drops otherwise.',
                          style: AppType.bodySmall()),
                    ),
                  ]),
                  for (final g in gaps)
                    Padding(
                      padding: const EdgeInsets.only(top: 4, left: 28),
                      child: Text('· $g',
                          style: AppType.bodySmall(
                                  color: cc.textSecondary)
                              .copyWith(fontSize: 11.5)),
                    ),
                  if (unapproved.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, left: 28),
                      child: Text(
                          'Registered but NOT confirmed Meta-approved: '
                          '${unapproved.take(6).join(' · ')}'
                          '${unapproved.length > 6 ? ' …' : ''}. '
                          'Press "Validate all".',
                          style: AppType.bodySmall(color: cc.gold700)
                              .copyWith(fontSize: 11.5)),
                    ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: AdaptiveRow(
                  spacing: AppSpace.sm,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                const Icon(Icons.science_outlined, size: 18),
                Expanded(
                  child: Text(
                      'Test messages are built from a real sample request '
                      'for this service, through the same code a live '
                      'send uses.',
                      style: AppType.bodySmall()),
                ),
                SizedBox(
                  width: 200,
                  child: DropdownButtonFormField<String>(
                    initialValue: _testService,
                    decoration: const InputDecoration(
                        labelText: 'Test as service', isDense: true),
                    items: [
                      for (final e in kServiceTabNames.entries)
                        DropdownMenuItem(
                            value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) =>
                        setState(() => _testService = v ?? 'flight'),
                  ),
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
                      style: AppType.eyebrow(color: cc.textTertiary)),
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
              EmptyState.noneExist(
                icon: Icons.sms_outlined,
                title: 'No templates registered yet',
                message: 'Approve a template in Twilio Console › '
                    'Content Template Builder, then press "Register '
                    'template" and paste its HX… SID.',
                action: FilledButton.icon(
                  onPressed: () => _edit(),
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('Register template'),
                ),
              )
            else
              for (final t in templates)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: cc.surface,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(
                        color: t['enabled'] != false
                            ? cc.line
                            : cc.gold700),
                    // e1, like every other resting panel (S-1): these
                    // rows were flat while the panels above them
                    // floated — two elevations for one list.
                    boxShadow: AppShadows.e1,
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Wrap, not Row: a long template name plus
                          // two status chips overflowed a phone row
                          // instead of flowing to a second line.
                          Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: 4,
                            crossAxisAlignment:
                                WrapCrossAlignment.center,
                            children: [
                            Text('${t['name'] ?? t['id']}',
                                style: AppType.h3()
                                    .copyWith(fontSize: 13.5)),
                            t['enabled'] != false
                                ? const StatusChip.confirmed('Active')
                                : const StatusChip.followUp(
                                    'Disabled — sends blocked'),
                            // Live verdict from the last Validate run:
                            // configured and will-deliver are
                            // different facts.
                            () {
                              final check =
                                  t['check'] as Map<String, dynamic>?;
                              final s =
                                  check?['status'] as String? ?? '';
                              return switch (s) {
                                // `valid` is the pre-August spelling of
                                // `approved`; templates checked before
                                // the rename still carry it.
                                'approved' || 'valid' =>
                                  const StatusChip.confirmed(
                                      'Meta-approved'),
                                'pending' || 'unapproved' =>
                                  const StatusChip.followUp(
                                      'Awaiting Meta approval'),
                                'rejected' => const StatusChip.cancelled(
                                    'Rejected by Meta'),
                                'missing' || 'invalid' =>
                                  const StatusChip.cancelled(
                                      'SID not found'),
                                'error' => const StatusChip.followUp(
                                    'Check failed'),
                                _ => const StatusChip.draft(
                                    'Not validated'),
                              };
                            }(),
                          ]),
                          const SizedBox(height: 2),
                          Text(
                              '${(t['service'] ?? '') == '' ? 'All services' : kServiceTabNames[t['service']] ?? t['service']}'
                              ' · ${vendorWaEventLabel('${t['event'] ?? ''}')}'
                              ' · ${_maskSid('${t['sid'] ?? ''}')}',
                              style: AppType.bodySmall(
                                      color: cc.textSecondary)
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
                                          color: cc.error)
                                      .copyWith(fontSize: 11.5)),
                            );
                          }(),
                        ],
                      ),
                    ),
                    // Six icon buttons crushed the name/meta on a
                    // phone. Below 640: Preview + Edit stay, the
                    // rest go to an overflow menu — same handlers.
                    ...() {
                      final previewButton = IconButton(
                        tooltip:
                            'Preview — what the variables resolve to',
                        icon: const Icon(Icons.visibility_outlined,
                            size: 16),
                        onPressed: () => _preview(t),
                      );
                      final editButton = IconButton(
                        tooltip: 'Edit',
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        onPressed: () => _edit(t),
                      );
                      Future<void> deleteTemplate() async {
                        // Deleting an enabled template removes its
                        // (service, event) coverage: the next vendor
                        // send falls back to free-form text, which
                        // Meta silently drops outside the 24h window.
                        // Say so before it happens.
                        final sure = await confirmDialog(context,
                            title: 'Delete this template?',
                            message:
                                '"${t['service'] ?? ''} · ${t['event'] ?? ''}" '
                                'loses its approved template — sends '
                                'for that event fall back to free-form '
                                'text, which WhatsApp drops outside '
                                'the 24-hour window. Consider '
                                'disabling it instead.');
                        if (!sure || !context.mounted) return;
                        // Bare await before: a failed delete was
                        // invisible and success had no feedback at
                        // all (tiny-things NEW-04).
                        await runGuarded(
                            context,
                            () => FirebaseFirestore.instance
                                .collection('vendorWaTemplates')
                                .doc(t['id'] as String)
                                .delete(),
                            success: 'Template deleted.');
                      }

                      if (MediaQuery.sizeOf(context).width < 640) {
                        return <Widget>[
                          previewButton,
                          editButton,
                          PopupMenuButton<String>(
                            tooltip: 'More actions',
                            icon: const Icon(Icons.more_vert, size: 16),
                            onSelected: (v) async {
                              if (v == 'validate') {
                                _validate(t['id'] as String);
                              }
                              if (v == 'copy') {
                                await Clipboard.setData(ClipboardData(
                                    text: '${t['sid'] ?? ''}'));
                                _snack('SID copied.');
                              }
                              if (v == 'test') {
                                _test(t['id'] as String);
                              }
                              if (v == 'delete') deleteTemplate();
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'validate',
                                enabled: _validatingId == null,
                                child: const Text('Validate'),
                              ),
                              const PopupMenuItem(
                                value: 'copy',
                                child: Text('Copy Content SID'),
                              ),
                              PopupMenuItem(
                                value: 'test',
                                enabled: _testingId == null,
                                child: const Text('Send test'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Delete',
                                    style: TextStyle(color: cc.error)),
                              ),
                            ],
                          ),
                        ];
                      }
                      return <Widget>[
                        previewButton,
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
                            await Clipboard.setData(ClipboardData(
                                text: '${t['sid'] ?? ''}'));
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
                        editButton,
                        IconButton(
                          tooltip: 'Delete',
                          icon:
                              const Icon(Icons.delete_outline, size: 16),
                          onPressed: deleteTemplate,
                        ),
                      ];
                    }(),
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
