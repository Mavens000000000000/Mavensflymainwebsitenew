/// Twilio / WhatsApp Setup — the CEO configures WhatsApp delivery
/// entirely from here, no terminal involved.
///
/// Security model: the Account SID / Auth Token / sender are written to
/// the `secrets/twilio` vault document, which Firestore rules make
/// WRITE-ONLY — no browser (including this one) can ever read it back.
/// Only the notification Cloud Function (server-side Admin SDK)
/// consumes it. The UI shows a "configured" status from non-secret
/// markers and offers a live test send.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import '../../data/notifications.dart';
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

class AdminTwilioSetup extends ConsumerStatefulWidget {
  const AdminTwilioSetup({super.key});

  @override
  ConsumerState<AdminTwilioSetup> createState() =>
      _AdminTwilioSetupState();
}

class _AdminTwilioSetupState extends ConsumerState<AdminTwilioSetup> {
  final _sid = TextEditingController();
  final _token = TextEditingController();
  // Deliberately EMPTY: this field once shipped pre-filled with the
  // Twilio sandbox number, so an admin re-saving the form without
  // touching it would silently downgrade the stored business sender to
  // the sandbox. A live credential form never pre-fills a literal.
  final _from = TextEditingController();
  final _ceo = TextEditingController();
  bool _ceoLoaded = false;
  bool _saving = false;
  bool _testing = false;
  String? _testResult;

  @override
  void dispose() {
    _sid.dispose();
    _token.dispose();
    _from.dispose();
    _ceo.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final sid = _sid.text.trim();
    final token = _token.text.trim();
    var from = _from.text.trim();
    if (!sid.startsWith('AC') || sid.length < 30) {
      _snack('The Account SID should start with "AC" (from the Twilio '
          'Console dashboard).');
      return;
    }
    if (token.length < 24) {
      _snack('That Auth Token looks too short — copy it from the '
          'Twilio Console (click the eye icon to reveal).');
      return;
    }
    final settings =
        ref.read(notificationSettingsProvider).value ?? const {};
    final storedFrom = settings['twilioFromDisplay'] as String? ?? '';
    if (from.isNotEmpty && !from.startsWith('whatsapp:')) {
      from = 'whatsapp:${from.replaceAll(' ', '')}';
    }
    if (from.isEmpty && storedFrom.isEmpty) {
      _snack('Enter the WhatsApp sender (e.g. whatsapp:+9230… for your '
          'approved business number).');
      return;
    }
    // Changing the live sender is an explicit decision, confirmed with
    // old → new in front of the operator — never a side effect of
    // re-saving the form.
    if (from.isNotEmpty && storedFrom.isNotEmpty && from != storedFrom) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Change the WhatsApp sender?'),
          content: Text('Currently sending as:\n$storedFrom\n\n'
              'You are about to switch to:\n$from\n\n'
              'Every vendor and customer WhatsApp will come from the '
              'new number.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep current')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Change sender')),
          ],
        ),
      );
      if (yes != true) return;
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(adminRepoProvider);
      // Into the write-only vault (rules block ALL client reads). An
      // empty sender field means "keep the stored sender" — the merge
      // write simply omits the key.
      await repo.saveSecret('twilio', {
        'accountSid': sid,
        'authToken': token,
        if (from.isNotEmpty) 'whatsappFrom': from,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      // Non-secret status markers for this screen.
      await repo.saveSettings('notifications', {
        'twilioConfigured': true,
        'twilioSidTail': sid.substring(sid.length - 4),
        if (from.isNotEmpty) 'twilioFromDisplay': from,
        if (_ceo.text.trim().isNotEmpty)
          'ceoWhatsApp': _ceo.text.trim(),
        // NOT 'whatsappEnabled': true. That switch is the owner's
        // company-wide kill switch on the Settings card; rotating a
        // token here used to flip it back on silently.
      });
      _sid.clear();
      _token.clear();
      _from.clear();
      _snack('Twilio saved to the secure vault — WhatsApp is armed. '
          'Use "Send test message" to verify.');
    } catch (e) {
      _snack('Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendTest() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      // A REAL send through the server, with the result rendered right
      // here: the SID and Twilio's answer on success, the exact error
      // on failure. A bell-count with no inline outcome taught nobody
      // anything.
      final r = await adminGateway({'action': 'testWhatsApp'});
      if (mounted) {
        setState(() => _testResult =
            'Sent — Twilio accepted it (SID ${r['sid'] ?? 'n/a'}, '
            'HTTP ${r['twilioStatus'] ?? '?'}). Check the CEO '
            'WhatsApp.');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _testResult =
            'Failed: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  void _snack(String msg) {
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings =
        ref.watch(notificationSettingsProvider).value ?? const {};
    final configured = settings['twilioConfigured'] == true;
    final sidTail = settings['twilioSidTail'] as String? ?? '';
    final fromDisplay = settings['twilioFromDisplay'] as String? ?? '';
    if (!_ceoLoaded && settings['ceoWhatsApp'] != null) {
      _ceoLoaded = true;
      _ceo.text = settings['ceoWhatsApp'] as String;
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.md),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionToolbar(
              title: 'Twilio / WhatsApp Setup',
              subtitle:
                  'Connect the company WhatsApp channel — everything '
                  'is configured here, nothing on the command line.',
              actions: [
                configured
                    ? StatusChip.confirmed(
                        'Configured · SID …$sidTail')
                    : const StatusChip.cancelled('Not configured'),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            if (configured)
              AdminPanel(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Stacks on a phone: the test button beside the
                    // status text left the text ~80px wide there.
                    AdaptiveRow(
                        spacing: AppSpace.sm,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                      Icon(Icons.verified_outlined,
                          color: cc.success),
                      Expanded(
                        child: Text(
                            'WhatsApp is armed via $fromDisplay. Saving '
                            'new values below replaces the stored '
                            'credentials. For security, saved '
                            'credentials are never shown again — the '
                            'vault is write-only.',
                            style: AppType.bodySmall()),
                      ),
                      FilledButton.icon(
                        onPressed: _testing ? null : _sendTest,
                        icon: const Icon(Icons.send_outlined, size: 16),
                        label: Text(_testing
                            ? 'Sending…'
                            : 'Send test message'),
                      ),
                    ]),
                    // The verdict lives HERE, inside the card — a
                    // clipped snackbar or a bell count is invisible at
                    // laptop heights and the operator cannot tell
                    // success from failure without their phone.
                    if (_testResult != null) ...[
                      const SizedBox(height: AppSpace.sm),
                      Text(_testResult!,
                          style: AppType.bodySmall(
                              color: _testResult!.startsWith('Failed')
                                  ? cc.error
                                  : cc.success)),
                    ],
                  ],
                ),
              ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('CREDENTIALS',
                      style:
                          AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'From console.twilio.com › dashboard. They are '
                      'stored in a write-only vault readable only by '
                      'the delivery server — never by any browser.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _sid,
                    decoration: const InputDecoration(
                        labelText: 'Account SID (starts with AC…)'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _token,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Auth Token'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _from,
                    decoration: InputDecoration(
                      labelText: 'WhatsApp sender',
                      hintText: 'whatsapp:+92…',
                      helperText: configured
                          ? 'Currently $fromDisplay — leave blank to '
                              'KEEP it. Typing a different sender asks '
                              'for confirmation before switching.'
                          : 'Production: your Meta-approved business '
                              'number (whatsapp:+9230…). Sandbox '
                              'testing: the Twilio sandbox number from '
                              'Console › Try WhatsApp.',
                      // Four lines at a phone's width; three cut the
                      // sandbox sentence short.
                      helperMaxLines: 4,
                    ),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _ceo,
                    decoration: const InputDecoration(
                      labelText:
                          'CEO WhatsApp number (receives every event)',
                      hintText: '+92 300 1234567',
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  FilledButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.lock_outline, size: 16),
                    label: Text(_saving
                        ? 'Saving…'
                        : 'Save to secure vault'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SETUP GUIDE',
                      style:
                          AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: AppSpace.sm),
                  for (final (i, step) in const [
                    'Create a free account at twilio.com/try-twilio '
                        'and verify your email + phone.',
                    'Console dashboard shows the Account SID and Auth '
                        'Token — paste them above.',
                    'TESTING: Console › Messaging › Try it out › Send '
                        'a WhatsApp message. Every receiving number '
                        '(including the CEO number) sends the shown '
                        '"join …" code to +1 415 523 8886 once.',
                    'PRODUCTION: Console › Messaging › Senders › '
                        'WhatsApp senders › register your business '
                        'number (Meta approves in 1–3 days), then '
                        'update the sender field above.',
                    // Was a Blaze-plan prerequisite for a Cloud
                    // Function: delivery runs on the API server
                    // now (outbox listener + sweep — see Settings
                    // › WhatsApp & Push Notifications), so the
                    // step sent operators to a billing page for
                    // nothing (az-audit 2026-12-07).
                    'Delivery runs on the API server (the outbox '
                        'listener and its sweep) — nothing to enable '
                        'here. If a test message does not arrive, '
                        'Admin › System Logs › Notifications shows '
                        'the exact Twilio error.',
                    'Press "Send test message" — it must arrive on '
                        'the CEO WhatsApp.',
                  ].indexed)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 11,
                            backgroundColor: cc.gold100,
                            child: Text('${i + 1}',
                                style: AppType.h3(
                                        color: cc.gold700)
                                    .copyWith(fontSize: 11)),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          Expanded(
                              child: Text(step,
                                  style: AppType.bodySmall())),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppSpace.xs),
                  Text(
                      'Message wording per event: MANAGE › WhatsApp '
                      'Templates. Channel on/off switches: Settings › '
                      'WhatsApp & Push Notifications.',
                      style: AppType.bodySmall(
                          color: cc.textTertiary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
