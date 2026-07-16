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

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/notifications.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

class AdminTwilioSetup extends ConsumerStatefulWidget {
  const AdminTwilioSetup({super.key});

  @override
  ConsumerState<AdminTwilioSetup> createState() =>
      _AdminTwilioSetupState();
}

class _AdminTwilioSetupState extends ConsumerState<AdminTwilioSetup> {
  final _sid = TextEditingController();
  final _token = TextEditingController();
  final _from = TextEditingController(text: 'whatsapp:+14155238886');
  final _ceo = TextEditingController();
  bool _ceoLoaded = false;
  bool _saving = false;
  bool _testing = false;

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
    if (!from.startsWith('whatsapp:')) {
      from = 'whatsapp:${from.replaceAll(' ', '')}';
    }
    setState(() => _saving = true);
    try {
      final repo = ref.read(adminRepoProvider);
      // Into the write-only vault (rules block ALL client reads).
      await repo.saveSecret('twilio', {
        'accountSid': sid,
        'authToken': token,
        'whatsappFrom': from,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      // Non-secret status markers for this screen.
      await repo.saveSettings('notifications', {
        'twilioConfigured': true,
        'twilioSidTail': sid.substring(sid.length - 4),
        'twilioFromDisplay': from,
        if (_ceo.text.trim().isNotEmpty)
          'ceoWhatsApp': _ceo.text.trim(),
        'whatsappEnabled': true,
      });
      _sid.clear();
      _token.clear();
      _snack('Twilio saved to the secure vault — WhatsApp is armed. '
          'Use "Send test message" to verify.');
    } catch (e) {
      _snack('Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _sendTest() async {
    setState(() => _testing = true);
    try {
      await pushNotification(
        title: 'Twilio test — MavensFly portal',
        body: 'If you are reading this on WhatsApp, delivery is fully '
            'working. 🎉',
        type: 'general',
        dept: 'super',
      );
      _snack('Test queued. It should arrive on the CEO WhatsApp within '
          '~10 seconds (make sure the number has joined the sandbox if '
          'you are using the test sender).');
    } catch (e) {
      _snack('Could not queue the test: $e');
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
      padding: const EdgeInsets.all(AppSpace.lg),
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
                StatusPill(
                    configured
                        ? 'configured · SID …$sidTail'
                        : 'not configured',
                    configured ? AppColors.success : AppColors.error),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            if (configured)
              AdminPanel(
                padding: const EdgeInsets.all(AppSpace.md),
                child: Row(children: [
                  const Icon(Icons.verified_outlined,
                      color: AppColors.success),
                  const SizedBox(width: AppSpace.sm),
                  Expanded(
                    child: Text(
                        'WhatsApp is armed via $fromDisplay. Saving new '
                        'values below replaces the stored credentials. '
                        'For security, saved credentials are never '
                        'shown again — the vault is write-only.',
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
              ),
            const SizedBox(height: AppSpace.md),
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('CREDENTIALS',
                      style:
                          AppType.eyebrow(color: AppColors.gold600)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'From console.twilio.com → dashboard. They are '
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
                    decoration: const InputDecoration(
                      labelText: 'WhatsApp sender',
                      helperText:
                          'Testing: whatsapp:+14155238886 (Twilio '
                          'sandbox). Production: your approved '
                          'business number, e.g. whatsapp:+9230…',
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
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SETUP GUIDE',
                      style:
                          AppType.eyebrow(color: AppColors.gold600)),
                  const SizedBox(height: AppSpace.sm),
                  for (final (i, step) in const [
                    'Create a free account at twilio.com/try-twilio '
                        'and verify your email + phone.',
                    'Console dashboard shows the Account SID and Auth '
                        'Token — paste them above.',
                    'TESTING: Console → Messaging → Try it out → Send '
                        'a WhatsApp message. Every receiving number '
                        '(including the CEO number) sends the shown '
                        '"join …" code to +1 415 523 8886 once.',
                    'PRODUCTION: Console → Messaging → Senders → '
                        'WhatsApp senders → register your business '
                        'number (Meta approves in 1–3 days), then '
                        'update the sender field above.',
                    'One-time prerequisite: the Firebase project must '
                        'be on the Blaze plan (Firebase console → '
                        'Usage & billing) so the delivery function '
                        'runs. It deploys automatically with the next '
                        'code push once Blaze is on.',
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
                            backgroundColor: AppColors.gold100,
                            child: Text('${i + 1}',
                                style: AppType.h3(
                                        color: AppColors.gold700)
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
                      'Message wording per event: MANAGE → WhatsApp '
                      'Templates. Channel on/off switches: Settings → '
                      'WhatsApp & Push Notifications.',
                      style: AppType.bodySmall(
                          color: AppColors.textTertiary)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
