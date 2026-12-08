/// Email & AI Setup — the CEO arms the ticketing email identity and the
/// AI ticket extraction entirely from here, no Coolify involved.
///
/// Security model mirrors Twilio Setup: credentials go to the
/// `secrets/smtp` and `secrets/anthropic` vault documents, which
/// Firestore rules make WRITE-ONLY — no browser (including this one)
/// can ever read them back. Only the server (Admin SDK, bypasses rules)
/// consumes them; environment variables remain the fallback. The screen
/// shows a live "is it armed" answer straight from the server's
/// /healthz, which is the truth the emails actually send with.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import '../../data/api_base.dart';
import '../../data/notifications.dart' show notificationSettingsProvider;
import 'admin_providers.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';
import 'widgets/console_components.dart';

class AdminEmailAiSetup extends ConsumerStatefulWidget {
  const AdminEmailAiSetup({super.key});

  @override
  ConsumerState<AdminEmailAiSetup> createState() =>
      _AdminEmailAiSetupState();
}

class _AdminEmailAiSetupState extends ConsumerState<AdminEmailAiSetup> {
  final _host = TextEditingController(text: 'smtp.hostinger.com');
  final _port = TextEditingController(text: '465');
  final _user = TextEditingController(text: 'ticketing@mavensflytravel.com');
  final _pass = TextEditingController();
  final _fromName = TextEditingController(text: 'MavensFly Travel & Tours');
  final _apiKey = TextEditingController();
  final _model = TextEditingController(text: 'claude-sonnet-5');
  bool _savingSmtp = false;
  bool _savingAi = false;
  bool _testing = false;
  String? _testResult;
  Map<String, dynamic>? _health;
  bool _healthLoading = false;

  @override
  void initState() {
    super.initState();
    _refreshHealth();
  }

  @override
  void dispose() {
    _host.dispose();
    _port.dispose();
    _user.dispose();
    _pass.dispose();
    _fromName.dispose();
    _apiKey.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _refreshHealth() async {
    // The post-save refresh fires 31s later via Future.delayed; if
    // the operator left this screen meanwhile, the unguarded
    // setState below threw after dispose (az-audit 2026-12-07).
    if (!mounted) return;
    setState(() => _healthLoading = true);
    try {
      final r = await http
          .get(Uri.parse('$kApiBase/healthz'))
          .timeout(const Duration(seconds: 12));
      final decoded = json.decode(r.body);
      if (mounted && decoded is Map) {
        setState(() => _health = Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      if (mounted) setState(() => _health = null);
    } finally {
      if (mounted) setState(() => _healthLoading = false);
    }
  }

  Future<void> _saveSmtp() async {
    final host = _host.text.trim();
    final user = _user.text.trim();
    final pass = _pass.text;
    // A mistyped port used to fall back to 465 silently — the
    // vault then held a port nobody typed (az-audit 2026-12-07).
    final port = int.tryParse(_port.text.trim());
    if (port == null || port < 1 || port > 65535) {
      _snack('The SMTP port must be a number between 1 and 65535 '
          '(Hostinger SSL uses 465).');
      return;
    }
    if (host.isEmpty || !host.contains('.')) {
      _snack('The SMTP host looks wrong — Hostinger uses '
          'smtp.hostinger.com.');
      return;
    }
    if (!user.contains('@')) {
      _snack('The SMTP user is the full mailbox address, e.g. '
          'ticketing@mavensflytravel.com.');
      return;
    }
    if (pass.isEmpty) {
      _snack('Enter the mailbox password (Hostinger hPanel › Emails › '
          'Mailboxes).');
      return;
    }
    setState(() => _savingSmtp = true);
    try {
      final repo = ref.read(adminRepoProvider);
      // Into the write-only vault (rules block ALL client reads).
      await repo.saveSecret('smtp', {
        'host': host,
        'port': port,
        'user': user,
        'pass': pass,
        'fromName': _fromName.text.trim().isEmpty
            ? 'MavensFly Travel & Tours'
            : _fromName.text.trim(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      // Non-secret status markers for this screen.
      await repo.saveSettings('notifications', {
        'smtpConfigured': true,
        'smtpUserDisplay': user,
      });
      _pass.clear();
      _snack('Mailbox saved to the secure vault. The server picks it up '
          'within 30 seconds — use "Send test email" to verify.');
      Future<void>.delayed(const Duration(seconds: 31), _refreshHealth);
    } catch (e) {
      _snack('Save failed: $e');
    } finally {
      if (mounted) setState(() => _savingSmtp = false);
    }
  }

  Future<void> _saveAi() async {
    final key = _apiKey.text.trim();
    if (!key.startsWith('sk-ant-')) {
      _snack('An Anthropic API key starts with "sk-ant-" — create one at '
          'console.anthropic.com › API Keys.');
      return;
    }
    setState(() => _savingAi = true);
    try {
      final repo = ref.read(adminRepoProvider);
      await repo.saveSecret('anthropic', {
        'apiKey': key,
        'model': _model.text.trim().isEmpty
            ? 'claude-sonnet-5'
            : _model.text.trim(),
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
      });
      await repo.saveSettings('notifications', {
        'aiConfigured': true,
        'aiModelDisplay':
            _model.text.trim().isEmpty ? 'claude-sonnet-5' : _model.text.trim(),
      });
      _apiKey.clear();
      _snack('AI key saved to the secure vault. New quote screenshots '
          'will start extracting automatically.');
      Future<void>.delayed(const Duration(seconds: 31), _refreshHealth);
    } catch (e) {
      _snack('Save failed: $e');
    } finally {
      if (mounted) setState(() => _savingAi = false);
    }
  }

  Future<void> _sendTestEmail() async {
    setState(() {
      _testing = true;
      _testResult = null;
    });
    try {
      final r = await adminGateway({'action': 'testEmail'});
      if (mounted) {
        setState(() => _testResult =
            'Sent via ${r['via'] ?? 'unknown'} — check your own inbox '
            '(the signed-in admin address).');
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
    final smtpConfigured = settings['smtpConfigured'] == true;
    final smtpUser = settings['smtpUserDisplay'] as String? ?? '';
    final aiConfigured = settings['aiConfigured'] == true;
    final aiModel = settings['aiModelDisplay'] as String? ?? '';
    final emailLive = _health?['email'] as String?;
    final aiLive = _health?['aiExtraction'] as String?;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionToolbar(
              title: 'Email & AI Setup',
              subtitle: 'The ticketing mailbox that sends customer '
                  'quotations, and the AI that reads vendor ticket '
                  'screenshots — configured here, nothing on the '
                  'command line.',
              actions: [
                smtpConfigured
                    ? StatusChip.confirmed(
                        'Mailbox saved · $smtpUser')
                    : const StatusChip.cancelled('Mailbox not saved'),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            // ── Live server answer ─────────────────────────────────────
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Row(children: [
                Icon(
                  _health == null
                      ? Icons.cloud_off_outlined
                      : Icons.monitor_heart_outlined,
                  color: _health == null
                      ? cc.error
                      : cc.success,
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: Text(
                    _health == null
                        ? 'Server unreachable — the live status could not '
                            'be read.'
                        : 'Server says: email sends via '
                            '${emailLive == 'smtp' ? 'the company mailbox (SMTP)' : 'the Google Gateway fallback'}'
                            ' · AI extraction '
                            '${aiLive == 'configured' ? 'ARMED' : 'OFF'}.',
                    style: AppType.bodySmall(),
                  ),
                ),
                TextButton.icon(
                  onPressed: _healthLoading ? null : _refreshHealth,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: Text(_healthLoading ? 'Checking…' : 'Refresh'),
                ),
              ]),
            ),
            const SizedBox(height: AppSpace.md),
            // ── SMTP vault ─────────────────────────────────────────────
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('COMPANY MAILBOX (SMTP)',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Customer quotations send from this mailbox. The '
                      'password is stored in a write-only vault readable '
                      'only by the delivery server — never by any '
                      'browser. Hostinger: hPanel › Emails › Mailboxes '
                      '» Change password if you do not know it.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  AdaptiveRow(spacing: AppSpace.md, children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _host,
                        decoration: const InputDecoration(
                            labelText: 'SMTP host'),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _port,
                        decoration: const InputDecoration(
                            labelText: 'Port',
                            helperText: '465 = SSL'),
                      ),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _user,
                    decoration: const InputDecoration(
                        labelText: 'Mailbox address (SMTP user)'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _pass,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Mailbox password'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _fromName,
                    decoration: const InputDecoration(
                        labelText: 'Sender display name',
                        helperText:
                            'How the sender appears in the customer\'s '
                            'inbox'),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  // Wrap, like every other toolbar: two labelled
                  // buttons are ~390px and the panel is ~300 on a phone.
                  Wrap(spacing: AppSpace.md, runSpacing: AppSpace.sm,
                      children: [
                    FilledButton.icon(
                      onPressed: _savingSmtp ? null : _saveSmtp,
                      icon: const Icon(Icons.lock_outline, size: 16),
                      label: Text(_savingSmtp
                          ? 'Saving…'
                          : 'Save to secure vault'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _testing ? null : _sendTestEmail,
                      icon: const Icon(Icons.outgoing_mail, size: 16),
                      label: Text(
                          _testing ? 'Sending…' : 'Send test email'),
                    ),
                  ]),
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
            // ── Anthropic vault ────────────────────────────────────────
            AdminPanel(
              padding: const EdgeInsets.all(AppSpace.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text('AI TICKET EXTRACTION',
                        style:
                            AppType.eyebrow(color: cc.textTertiary)),
                    const Spacer(),
                    aiConfigured
                        ? StatusChip.confirmed(
                            'Key saved · $aiModel')
                        : const StatusChip.draft('No key saved'),
                  ]),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      'Reads vendor ticket screenshots on the '
                      'Procurement Desk into editable flight details. '
                      'Create a key at console.anthropic.com › API Keys '
                      '(billing must be enabled). The key is stored in '
                      'the same write-only vault.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _apiKey,
                    obscureText: true,
                    decoration: const InputDecoration(
                        labelText: 'Anthropic API key (sk-ant-…)'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _model,
                    decoration: const InputDecoration(
                      labelText: 'Model',
                      helperText:
                          'Leave as claude-sonnet-5 unless advised '
                          'otherwise',
                    ),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  FilledButton.icon(
                    onPressed: _savingAi ? null : _saveAi,
                    icon: const Icon(Icons.lock_outline, size: 16),
                    label: Text(
                        _savingAi ? 'Saving…' : 'Save to secure vault'),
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
                  Text('HOW DELIVERY CHOOSES A CHANNEL',
                      style: AppType.eyebrow(color: cc.textTertiary)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                      '1. Company mailbox (SMTP) — used whenever the '
                      'vault above is filled.\n'
                      '2. Google Gateway — the Apps Script fallback; '
                      'catches a mailbox outage so a quotation is never '
                      'lost.\n'
                      '3. Legacy master-sheet webhook — old setups '
                      'only.\n\n'
                      'Every attempt (any channel, success or failure) '
                      'is recorded in Admin › System Logs › Email.',
                      style: AppType.bodySmall()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
