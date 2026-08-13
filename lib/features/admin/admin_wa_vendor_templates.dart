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
                  'service': service,
                  'event': event,
                  'enabled': enabled,
                  'updatedAt':
                      DateTime.now().toUtc().toIso8601String(),
                };
                final col = FirebaseFirestore.instance
                    .collection('vendorWaTemplates');
                if (existing == null) {
                  await col.add(doc);
                } else {
                  await col
                      .doc(existing['id'] as String)
                      .set(doc, SetOptions(merge: true));
                }
                if (context.mounted) Navigator.pop(context);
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
                          ]),
                          const SizedBox(height: 2),
                          Text(
                              '${(t['service'] ?? '') == '' ? 'All services' : kServiceTabNames[t['service']] ?? t['service']}'
                              ' · ${vendorWaEventLabel('${t['event'] ?? ''}')}'
                              ' · ${_maskSid('${t['sid'] ?? ''}')}',
                              style: AppType.bodySmall(
                                      color: AppColors.textSecondary)
                                  .copyWith(fontSize: 11.5)),
                        ],
                      ),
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
