/// The Vendor pipeline and Services registry dialogs.
///
/// These are the procurement desk's OWN controls — the kill switch, the
/// fan-out and pull settings, the Gateway URL, the token, the
/// per-service registry. They lived on the Google Sheets (CRM import)
/// screen only because settings/integrations historically did; the desk
/// they govern is where they are opened from now. Shared functions so
/// no screen ever grows its own copy.
library;

import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/admin_api.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/console_components.dart'
    show parseDecimalInput, SegmentedFilter, SegmentedOption;

/// ── Premium pass helpers (2026-12-05) ────────────────────────────────
///
/// Display-only: sectioned cards with an icon header, and an inline
/// banner whose meaning is icon + words (never colour alone). Mirrors
/// the Hotel Desk helpers so sibling dialogs read as one system.
Widget _premiumSection({
  required IconData icon,
  required String title,
  String? subtitle,
  required List<Widget> children,
}) {
  return Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: AppSpace.md),
    padding: const EdgeInsets.all(AppSpace.md),
    decoration: BoxDecoration(
      color: cc.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: cc.line),
      boxShadow: AppShadows.e1,
    ),
    // The switches are ListTiles, which paint their ink on the nearest
    // Material; without one of its own inside the decorated box the
    // framework asserts and the ink is hidden (the vendor row pattern).
    child: Material(
      type: MaterialType.transparency,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: cc.ink50,
            borderRadius: BorderRadius.circular(AppRadius.xs),
          ),
          child: Icon(icon, size: 17, color: cc.ink700),
        ),
        const SizedBox(width: AppSpace.smd),
        Expanded(
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: AppType.h3().copyWith(fontSize: 14)),
                if (subtitle != null)
                  Text(subtitle,
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
              ]),
        ),
      ]),
      const SizedBox(height: AppSpace.smd),
      ...children,
      ]),
    ),
  );
}

Widget _inlineBanner({
  required IconData icon,
  required String text,
  required Color color,
}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(
        horizontal: AppSpace.smd, vertical: AppSpace.sm),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      border: Border.all(color: color.withValues(alpha: .45)),
    ),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, size: 16, color: color),
      const SizedBox(width: AppSpace.sm),
      Expanded(
        child: Text(text,
            style: AppType.bodySmall(color: color)
                .copyWith(fontSize: 12, fontWeight: FontWeight.w600)),
      ),
    ]),
  );
}

TextStyle _tab(TextStyle s) =>
    s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

String newSheetToken() {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return 'MF-${List.generate(32, (_) => chars[r.nextInt(chars.length)]).join()}';
}

Future<void> showServiceRegistryDialog(
  BuildContext context, WidgetRef ref) async {
  const services = <String, String>{
    'hotel': 'Hotels',
    'flight': 'Air tickets',
    'transport': 'Transport & Ziyarat',
    'umrah': 'Umrah packages',
    'hajj': 'Hajj packages',
    'visa': 'Visas',
    'tour': 'Tours & holidays',
    'groupTicket': 'Group tickets',
  };
  const defaultSla = <String, int>{
    'hotel': 24, 'flight': 12, 'transport': 24, 'umrah': 48,
    'hajj': 72, 'visa': 48, 'tour': 48, 'groupTicket': 24,
  };
  // The per-service intake keys an admin can mark required — the same
  // keys the desk intake and public forms write.
  const fieldChoices = <String, List<String>>{
    'hotel': ['city', 'hotelName', 'checkIn', 'checkOut', 'rooms',
      'adults', 'mealPlan'],
    'flight': ['city', 'checkIn', 'adults', 'tripType'],
    'transport': ['route', 'vehicleType', 'pax', 'dates'],
    'umrah': ['packageTier', 'makkahNights', 'madinahNights', 'pax',
      'travelMonth'],
    'hajj': ['year', 'packageTier', 'pax'],
    'visa': ['country', 'visaType', 'nationality', 'pax'],
    'tour': ['destination', 'nights', 'startDate', 'pax'],
    'groupTicket': ['airline', 'route', 'travelDate', 'seatsNeeded'],
  };
  final saved = FirebaseBootstrap.initialized
      ? (await FirebaseFirestore.instance
              .doc('settings/serviceRegistry')
              .get())
          .data() ??
          {}
      : <String, dynamic>{};
  if (!context.mounted) return;

  final state = <String, Map<String, dynamic>>{
    for (final key in services.keys)
      key: {
        'enabled': (saved[key] as Map?)?['enabled'] != false,
        'marginPct':
            ((saved[key] as Map?)?['marginPct'] as num?)?.toDouble() ?? 0,
        'slaHours': ((saved[key] as Map?)?['slaHours'] as num?)?.toInt() ??
            defaultSla[key]!,
        'currency': (saved[key] as Map?)?['currency'] as String? ?? 'PKR',
        'requiredFields': <String>{
          for (final f
              in ((saved[key] as Map?)?['requiredFields'] as List? ??
                  const []))
            f.toString(),
        },
        'blurb': TextEditingController(
            text: (saved[key] as Map?)?['blurb'] as String? ?? ''),
        // Admin-overridable display name (functions/service-registry.js
        // honours it); blank = the built-in label.
        'name': TextEditingController(
            text: (saved[key] as Map?)?['name'] as String? ?? ''),
      },
  };

  // Fields whose current text cannot be read as a number. The old
  // onChanged wrote `tryParse(...) ?? 0` straight into state, so
  // clearing the margin field — or typing "12,5" — silently saved a
  // 0% margin. Now an unreadable keystroke keeps the last good value
  // and flags the field; Save refuses while any flag stands.
  final invalidNumeric = <String>{};
  String? saveError;
  // N-17: busy state for Save — the write is an idempotent merge,
  // but a button that looks dead during the save invites a second
  // press (the vendor/hotel dialogs already guard this way).
  bool saving = false;

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('Services registry'),
        content: SizedBox(
          width: dialogWidth(context, 640),
          height: (MediaQuery.sizeOf(context).height * .62)
              .clamp(280.0, 560.0),
          child: Column(children: [
            Expanded(
              child: ListView(children: [
            Text(
                'One row per service. Disabled = no fan-out and hidden '
                'from the desk filter. A required field that is blank '
                'HOLDS the request and names the gap on the desk. '
                'Margin is applied to vendor rates to produce the '
                'customer-facing price.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.sm),
            for (final e in services.entries)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Row(children: [
                  Switch(
                    value: state[e.key]!['enabled'] as bool,
                    onChanged: (v) => setLocal(
                        () => state[e.key]!['enabled'] = v),
                  ),
                  const SizedBox(width: 8),
                  Text(e.value),
                ]),
                subtitle: Text(
                    'margin ${state[e.key]!['marginPct']}% - reply-by '
                    '${state[e.key]!['slaHours']}h - '
                    '${state[e.key]!['currency']}',
                    style: AppType.bodySmall().copyWith(fontSize: 11)),
                children: [
                  // A Wrap, not a Row: 382px of fixed-width fields in
                  // a dialog that is 232px wide on a phone pushed the
                  // Currency dropdown past the dialog's clip.
                  Wrap(spacing: AppSpace.md, runSpacing: AppSpace.sm,
                      children: [
                    SizedBox(
                      width: 120,
                      child: TextFormField(
                        initialValue:
                            '${state[e.key]!['marginPct']}',
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: 'Margin %',
                            isDense: true,
                            errorText:
                                invalidNumeric.contains('margin:${e.key}')
                                    ? 'Number only'
                                    : null),
                        onChanged: (v) {
                          final p = parseDecimalInput(v);
                          if (p.isValid && p.value != null) {
                            state[e.key]!['marginPct'] = p.value;
                            if (invalidNumeric
                                .remove('margin:${e.key}')) {
                              setLocal(() {});
                            }
                          } else if (invalidNumeric
                              .add('margin:${e.key}')) {
                            setLocal(() {});
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: TextFormField(
                        initialValue: '${state[e.key]!['slaHours']}',
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                            labelText: 'Reply-by SLA (h)',
                            isDense: true,
                            errorText:
                                invalidNumeric.contains('sla:${e.key}')
                                    ? 'Whole hours'
                                    : null),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null && n >= 1) {
                            state[e.key]!['slaHours'] = n;
                            if (invalidNumeric.remove('sla:${e.key}')) {
                              setLocal(() {});
                            }
                          } else if (invalidNumeric.add('sla:${e.key}')) {
                            setLocal(() {});
                          }
                        },
                      ),
                    ),
                    SizedBox(
                      width: 110,
                      child: DropdownButtonFormField<String>(
                        initialValue:
                            state[e.key]!['currency'] as String,
                        decoration: const InputDecoration(
                            labelText: 'Currency', isDense: true),
                        items: const [
                          DropdownMenuItem(
                              value: 'PKR', child: Text('PKR')),
                          DropdownMenuItem(
                              value: 'SAR', child: Text('SAR')),
                          DropdownMenuItem(
                              value: 'USD', child: Text('USD')),
                          DropdownMenuItem(
                              value: 'AED', child: Text('AED')),
                        ],
                        onChanged: (v) => state[e.key]!['currency'] =
                            v ?? 'PKR',
                      ),
                    ),
                  ]),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Required before sending to vendors:',
                        style:
                            AppType.bodySmall().copyWith(fontSize: 11)),
                  ),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    for (final f in fieldChoices[e.key]!)
                      FilterChip(
                        label: Text(f,
                            style: TextStyle(
                                fontSize: 11,
                                color: (state[e.key]!['requiredFields']
                                            as Set<String>)
                                        .contains(f)
                                    ? Colors.white
                                    : null)),
                        selected: (state[e.key]!['requiredFields']
                                as Set<String>)
                            .contains(f),
                        // Ice fill when ticked: the console chip theme
                        // sets no selectedColor, so required fields
                        // read as muted grey.
                        selectedColor: cc.gold600,
                        checkmarkColor: Colors.white,
                        onSelected: (on) => setLocal(() {
                          final set = state[e.key]!['requiredFields']
                              as Set<String>;
                          if (on) {
                            set.add(f);
                          } else {
                            set.remove(f);
                          }
                        }),
                      ),
                  ]),
                  TextField(
                    controller: state[e.key]!['blurb']
                        as TextEditingController,
                    decoration: const InputDecoration(
                        labelText: 'Vendor-facing note for this tab',
                        isDense: true),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: state[e.key]!['name']
                        as TextEditingController,
                    decoration: InputDecoration(
                        labelText: 'Display name (optional)',
                        hintText: e.value,
                        helperText: 'Shown to staff and vendors instead '
                            'of the built-in name',
                        isDense: true),
                  ),
                  const SizedBox(height: AppSpace.sm),
                ],
              ),
              ]),
            ),
            if (saveError != null) ...[
              const SizedBox(height: AppSpace.smd),
              _inlineBanner(
                  icon: Icons.error_outline,
                  text: saveError!,
                  color: cc.error),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
              if (invalidNumeric.isNotEmpty) {
                setLocal(() => saveError = 'Fix the highlighted '
                    'number fields first — nothing was saved.');
                return;
              }
              setLocal(() => saveError = null);
              setLocal(() => saving = true);
              await ref
                  .read(adminRepoProvider)
                  .saveSettings('serviceRegistry', {
                for (final key in services.keys)
                  key: {
                    'enabled': state[key]!['enabled'],
                    'marginPct': state[key]!['marginPct'],
                    'slaHours': state[key]!['slaHours'],
                    'currency': state[key]!['currency'],
                    'requiredFields':
                        (state[key]!['requiredFields'] as Set<String>)
                            .toList()
                          ..sort(),
                    'blurb': (state[key]!['blurb']
                            as TextEditingController)
                        .text
                        .trim(),
                    'name': (state[key]!['name']
                            as TextEditingController)
                        .text
                        .trim(),
                  },
              }).then((_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Services registry saved.')));
                  Navigator.pop(context);
                }
              }).catchError((e) {
                // Same rule as the pipeline dialog: a failed save must
                // not close the dialog and look like a landed one.
                setLocal(() {
                  saving = false;
                  saveError = 'Nothing was saved: $e';
                });
              });
            },
            child: saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<void> showVendorPipelineDialog(BuildContext context, WidgetRef ref,
  Map<String, dynamic>? settings) async {
  // AUDIT FIX (13 Aug): the caller used to hand in a PROVIDER SNAPSHOT
  // (`ref.read(...).value`) — null whenever nothing on screen was
  // watching that stream, which is the desk's normal state. The dialog
  // then opened with every field EMPTY ("not configured"), and a Save
  // from that state wiped the real Gateway URL and token. The dialog
  // now loads the document itself, awaited, every time it opens; the
  // passed snapshot is only a fallback for offline rigs.
  if (FirebaseBootstrap.initialized) {
    try {
      final fresh = (await FirebaseFirestore.instance
              .doc('settings/integrations')
              .get())
          .data();
      final proc = (await FirebaseFirestore.instance
              .doc('settings/procurement')
              .get())
          .data();
      settings = {...?settings, ...?proc, ...?fresh};
    } catch (_) {/* offline: the snapshot (or empty) stands */}
  }
  if (!context.mounted) return;
  final token =
      TextEditingController(text: settings?['sheetToken'] as String? ?? '');
  var revealToken = false;
  var rotated = false;
  final master = TextEditingController(
      text: settings?['masterSheetWebhook'] as String? ?? '');
  var notifyVendors = settings?['notifyVendors'] != false;
  var chatReplies =
      (settings?['vendorReplyMode'] as String?) == 'chat_allowed';
  // Exactly true, matching the server. Anything else is not consent to
  // email a stranger.
  var emailCustomers = settings?['emailCustomers'] == true;
  final reminders = TextEditingController(
      text: (settings?['reminderHours'] as List?)?.join(', ') ?? '24, 72');
  var remindVendors = settings?['remindVendors'] != false;
  var notifyOnQuote = settings?['notifyOnQuote'] == true;
  final internalWhatsApp = TextEditingController(
      text: settings?['internalWhatsApp'] as String? ?? '');
  final quietFrom = TextEditingController(
      text: (settings?['quietFrom'] as num?)?.toInt().toString() ?? '');
  final quietTo = TextEditingController(
      text: (settings?['quietTo'] as num?)?.toInt().toString() ?? '');
  final gateway = TextEditingController(
      text: settings?['gatewayUrl'] as String? ?? '');
  var pipelineEnabled = settings?['pipelineEnabled'] != false;
  var autoFanout = settings?['autoFanout'] != false;
  var pullMinutes = const [2, 5, 15, 30, 60]
          .contains((settings?['pullMinutes'] as num?)?.toInt())
      ? (settings?['pullMinutes'] as num).toInt()
      : 5;
  final maxVendors = TextEditingController(
      text: ((settings?['maxVendorsPerRequest'] as num?)?.toInt() ?? 5)
          .toString());
  final quoteExpiry = TextEditingController(
      text: ((settings?['quoteExpiryHours'] as num?)?.toInt() ?? 0)
          .toString());
  // §11 — the unread-quotation chase. Default ON: the whole point is
  // that a quotation sitting unopened in spam gets a second chance.
  var quoteFallback = settings?['quoteFallbackEnabled'] != false;
  final fallbackMinutes = TextEditingController(
      text: ((settings?['quoteFallbackMinutes'] as num?)?.toInt() ?? 15)
          .toString());
  String? saveError;
  // N-17: busy state for Save (idempotent merge write; the button
  // must not look dead while it runs).
  bool saving = false;
  showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('Vendor pipeline'),
        content: SizedBox(
          width: dialogWidth(context, 520),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    'Requests are pushed to each supplier\'s Google '
                    'Sheet and their quotes are read back every 15 '
                    'minutes. See docs/VENDOR-PIPELINE.md for the '
                    'five-minute setup per sheet.',
                    style: AppType.bodySmall()),
                const SizedBox(height: AppSpace.md),
                _premiumSection(
                  icon: Icons.tune_outlined,
                  title: 'Pipeline',
                  children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: pipelineEnabled,
                  onChanged: (v) => setLocal(() => pipelineEnabled = v),
                  title: const Text('Vendor sheet pipeline'),
                  subtitle: Text(
                      'Master switch. Off = nothing fans out, and every '
                      'request says PIPELINE OFF on the desk rather '
                      'than silently doing nothing.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: autoFanout,
                  onChanged: (v) => setLocal(() => autoFanout = v),
                  title: const Text('Auto fan-out on new request'),
                  subtitle: Text(
                      'Off = requests wait for a manual "Send to '
                      'vendors" on the desk.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                  ],
                ),
                _premiumSection(
                  icon: Icons.cloud_outlined,
                  title: 'Gateway & pull',
                  children: [
                TextField(
                  controller: gateway,
                  onChanged: (_) => setLocal(() {}),
                  decoration: InputDecoration(
                    labelText: 'Sheet Gateway URL (.../exec)',
                    errorText: gateway.text.trim().isEmpty ||
                            RegExp(r'^https://script\.google\.com/macros/s/[\w-]+/exec$')
                                .hasMatch(gateway.text.trim())
                        ? null
                        : 'Must be an Apps Script Web App /exec URL '
                            '(https://script.google.com/macros/s/.../exec)',
                    errorMaxLines: 3,
                    helperText: 'The ONE company Apps Script Web App '
                        '(tool/sheets/mavensfly-gateway.gs). Vendor '
                        'sheets, sharing and quotes all go through it '
                        '- no per-vendor scripts.',
                    helperMaxLines: 3,
                    suffixIcon: IconButton(
                      tooltip: 'Test: is it reachable, and does the '
                          'token match?',
                      icon: const Icon(Icons.network_check, size: 18),
                      onPressed: gateway.text.trim().isEmpty
                          ? null
                          : () async {
                              // Through the API, which holds the real
                              // token — this also proves the whole
                              // admin -> API -> Gateway chain, not
                              // just DNS.
                              try {
                                final r = await adminGateway(
                                    {'action': 'testGateway'});
                                final auth = r['auth'] ?? 'unknown';
                                final reach = r['reachable'] == true;
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(
                                          content: Text(!reach
                                              ? 'Gateway NOT reachable '
                                                  '- check the URL.'
                                              : auth == 'valid'
                                                  ? 'Gateway reachable, '
                                                      'token VALID.'
                                                  : 'Gateway reachable '
                                                      'but the token is '
                                                      '$auth - rotate '
                                                      'or re-paste '
                                                      'SHARED_TOKEN.')));
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(
                                          content:
                                              Text('Test failed: $e')));
                                }
                              }
                            },
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Pull frequency',
                      style: AppType.bodySmall(color: cc.textPrimary)
                          .copyWith(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(height: 6),
                SegmentedFilter(
                  options: const [
                    SegmentedOption('2 min'),
                    SegmentedOption('5 min'),
                    SegmentedOption('15 min'),
                    SegmentedOption('30 min'),
                    SegmentedOption('60 min'),
                  ],
                  selectedIndex:
                      const [2, 5, 15, 30, 60].indexOf(pullMinutes),
                  onChanged: (i) => setLocal(
                      () => pullMinutes = const [2, 5, 15, 30, 60][i]),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('How often quotes are read back.',
                      style: AppType.bodySmall(color: cc.textTertiary)
                          .copyWith(fontSize: 11.5)),
                ),
                const SizedBox(height: AppSpace.sm),
                AdaptiveRow(children: [
                  Expanded(
                    child: TextField(
                      controller: maxVendors,
                      keyboardType: TextInputType.number,
                      style: _tab(AppType.bodySmall(
                              color: cc.textPrimary)
                          .copyWith(fontSize: 14)),
                      decoration: const InputDecoration(
                          labelText: 'Max vendors per request',
                          helperText: 'Fan-out cap - protects goodwill'),
                    ),
                  ),
                ]),
                TextField(
                  controller: quoteExpiry,
                  keyboardType: TextInputType.number,
                  style: _tab(AppType.bodySmall(color: cc.textPrimary)
                      .copyWith(fontSize: 14)),
                  decoration: const InputDecoration(
                      labelText: 'Quote expiry (hours after Valid until)',
                      helperText: '0 = a quote goes stale the moment its '
                          'Valid until passes'),
                ),
                  ],
                ),
                _premiumSection(
                  icon: Icons.key_outlined,
                  title: 'Sheet token & master sheet',
                  children: [
                // The token is a credential: masked by default,
                // revealed on purpose, copied without being shown.
                TextField(
                  controller: token,
                  obscureText: !revealToken,
                  decoration: InputDecoration(
                    labelText: 'Sheet token',
                    helperText: 'Must match SHARED_TOKEN in every '
                        'sheet\'s Apps Script, exactly',
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: revealToken ? 'Hide' : 'Reveal',
                          icon: Icon(revealToken
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined),
                          onPressed: () => setLocal(
                              () => revealToken = !revealToken),
                        ),
                        IconButton(
                          tooltip: 'Copy token',
                          icon: const Icon(Icons.copy, size: 18),
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: token.text.trim()));
                            ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                    content: Text('Token copied.')));
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.autorenew, size: 16),
                    label: const Text('Rotate token'),
                    onPressed: () async {
                      final go = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('Rotate the sheet token?'),
                          content: const Text(
                              'A new token is generated NOW, but every '
                              'vendor sheet keeps rejecting the server '
                              'until its SHARED_TOKEN is updated by '
                              'hand.\n\nAfter saving:\n'
                              '1. Open each vendor sheet › Extensions › '
                              'Apps Script\n'
                              '2. Replace SHARED_TOKEN with the new '
                              'value and save\n'
                              '3. The vendor list marks each supplier '
                              '“token not updated” until their next successful '
                              'sync proves the sheet was updated.'),
                          actions: [
                            TextButton(
                                onPressed: () =>
                                    Navigator.pop(context, false),
                                child: const Text('Cancel')),
                            FilledButton(
                                onPressed: () =>
                                    Navigator.pop(context, true),
                                child: const Text('Generate new token')),
                          ],
                        ),
                      );
                      if (go != true) return;
                      final next = newSheetToken();
                      // With a Gateway configured, both ends rotate in
                      // ONE action: the API tells the Gateway the new
                      // token (authenticated with the old one) and
                      // updates Firestore in the same request. Leaving
                      // the two out of sync is exactly the failure
                      // that cost a day of deliveries.
                      if (gateway.text.trim().isNotEmpty) {
                        try {
                          await adminGateway({
                            'action': 'rotateToken',
                            'newToken': next,
                          });
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                    content: Text('Rotate failed - '
                                        'nothing changed: $e')));
                          }
                          return;
                        }
                      }
                      token.text = next;
                      rotated = true;
                      setLocal(() => revealToken = true);
                    },
                  ),
                ),
                const SizedBox(height: AppSpace.md),
                TextField(
                  controller: master,
                  decoration: const InputDecoration(
                    labelText: 'Your master sheet endpoint (…/exec)',
                    helperText: 'Every request lands here, whatever the '
                        'service. Customer emails send from this '
                        'script too.',
                  ),
                ),
                  ],
                ),
                _premiumSection(
                  icon: Icons.notifications_outlined,
                  title: 'Vendor notifications',
                  children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: notifyVendors,
                  onChanged: (v) => setLocal(() => notifyVendors = v),
                  title: const Text('WhatsApp vendors on a new request'),
                  subtitle: Text(
                      'Off means their sheet fills silently.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: chatReplies,
                  onChanged: (v) => setLocal(() => chatReplies = v),
                  title:
                      const Text('Allow vendors to reply in WhatsApp'),
                  subtitle: Text(
                      'Vendors quote in their Google Sheet — that '
                      'stays the quotation channel. Off '
                      '(recommended): the '
                      'message says chat replies are not monitored. '
                      'On: vendors may ask questions in chat.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: internalWhatsApp,
                      decoration: const InputDecoration(
                        labelText: 'Internal WhatsApp number',
                        helperText: 'Where "vendor has quoted" pings go',
                      ),
                    ),
                  ),
                ]),
                SwitchListTile(
                  value: notifyOnQuote,
                  onChanged: (v) => setLocal(() => notifyOnQuote = v),
                  title: const Text('Tell us when a vendor quotes'),
                  subtitle: Text(
                      'Global default — each vendor can override it',
                      style: AppType.bodySmall()),
                  contentPadding: EdgeInsets.zero,
                ),
                AdaptiveRow(children: [
                  Expanded(
                    child: TextField(
                      controller: quietFrom,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Quiet from (hour 0–23, PKT)',
                        helperText: 'Vendor and staff WhatsApps queue overnight',
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: quietTo,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Quiet until (hour 0–23, PKT)',
                        helperText: 'Blank pair = no quiet hours',
                      ),
                    ),
                  ),
                ]),
                  ],
                ),
                _premiumSection(
                  icon: Icons.mail_outline,
                  title: 'Customer delivery',
                  children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: emailCustomers,
                  onChanged: (v) => setLocal(() => emailCustomers = v),
                  title: const Text('Email the customer when a rate is '
                      'approved'),
                  subtitle: Text(
                      'Sends from your master sheet\'s Google account. '
                      'Only to requests that carry an email address, '
                      'once each, and never naming the supplier or what '
                      'they charged.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: quoteFallback,
                  onChanged: (v) => setLocal(() => quoteFallback = v),
                  title: const Text('WhatsApp the customer if the '
                      'quotation email goes unread'),
                  subtitle: Text(
                      'On: the email goes first, and the WhatsApp only '
                      'follows if nobody opened it. Off: both go at '
                      'once, as before. A customer with no email '
                      'address always gets the WhatsApp immediately.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                if (quoteFallback)
                  TextField(
                    controller: fallbackMinutes,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Wait before the WhatsApp (minutes)',
                      helperText: 'Default 15. Opening the email — or '
                          'the PDF link in it — cancels the WhatsApp.',
                      helperMaxLines: 2,
                    ),
                  ),
                  ],
                ),
                _premiumSection(
                  icon: Icons.alarm_outlined,
                  title: 'Reminders',
                  children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: remindVendors,
                  onChanged: (v) => setLocal(() => remindVendors = v),
                  title: const Text('Chase suppliers who do not reply'),
                  subtitle: Text(
                      'Only suppliers the request actually reached, and '
                      'only until they answer.',
                      style: AppType.bodySmall().copyWith(fontSize: 11.5)),
                ),
                if (remindVendors)
                  TextField(
                    controller: reminders,
                    decoration: const InputDecoration(
                      labelText: 'Remind after (hours)',
                      helperText: 'e.g. 24, 72 — one message at each. '
                          'Blank uses 24 and 72.',
                    ),
                  ),
                if (emailCustomers &&
                    (settings?['emailCustomers'] != true))
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: AppSpace.sm),
                    padding: const EdgeInsets.all(AppSpace.sm2),
                    decoration: BoxDecoration(
                      color: cc.warning.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                          color: cc.warning.withValues(alpha: .45)),
                    ),
                    // Turning this on starts sending mail to real
                    // people on the next approval. Saying so once,
                    // here, is cheaper than the first surprised reply.
                    child: Text(
                        'This starts sending real email on the next '
                        'approval. The rate the customer is quoted is '
                        'whatever is on the request — check that it is '
                        'your selling price, not the supplier\'s.',
                        style: AppType.bodySmall(color: cc.warning)
                            .copyWith(fontSize: 11.5)),
                  ),
                  ],
                ),
                  ],
                ),
              ),
            ),
            if (saveError != null) ...[
              const SizedBox(height: AppSpace.smd),
              _inlineBanner(
                  icon: Icons.error_outline,
                  text: saveError!,
                  color: cc.error),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
              if (rotated) {
                // The next successful pull from each endpoint flips
                // this back — see functions/vendor-pull.js. Until
                // then the vendor list shows who still needs their
                // sheet's SHARED_TOKEN pasted.
                final vendors = await FirebaseFirestore.instance
                    .collection('vendors')
                    .get();
                final batch = FirebaseFirestore.instance.batch();
                for (final d in vendors.docs) {
                  batch.update(d.reference, {'tokenOk': false});
                }
                await batch.commit();
              }
              final gwUrl = gateway.text.trim();
              if (gwUrl.isNotEmpty &&
                  !RegExp(r'^https://script\.google\.com/macros/s/[\w-]+/exec$')
                      .hasMatch(gwUrl)) {
                setLocal(() => saveError = 'Gateway URL must be an '
                    'Apps Script /exec URL - not saved.');
                return;
              }
              // Credential wipe-guard: an empty field NEVER overwrites a
              // stored URL/token — clearing credentials is done
              // deliberately via rotate, not by saving a blank form.
              final storedToken =
                  (settings?['sheetToken'] as String? ?? '').trim();
              final storedGw =
                  (settings?['gatewayUrl'] as String? ?? '').trim();
              // Numbers typed here used to fall back to defaults (or,
              // for quiet hours, to deleting the stored value) when
              // they could not be read — a typo changed live fan-out
              // behaviour under a "saved" message. Blank keeps its
              // documented meaning; garbage refuses the save.
              String? numProblem;
              int? wholeOrNull(TextEditingController c) =>
                  c.text.trim().isEmpty
                      ? null
                      : int.tryParse(c.text.trim());
              final maxV = wholeOrNull(maxVendors);
              if (maxVendors.text.trim().isNotEmpty &&
                  (maxV == null || maxV < 1)) {
                numProblem = 'Max vendors per request must be a whole '
                    'number of 1 or more — not saved.';
              }
              final expiry = wholeOrNull(quoteExpiry);
              if (numProblem == null &&
                  quoteExpiry.text.trim().isNotEmpty &&
                  (expiry == null || expiry < 0)) {
                numProblem = 'Quote expiry must be a whole number of '
                    'hours (0 or more) — not saved.';
              }
              final fallback = wholeOrNull(fallbackMinutes);
              if (numProblem == null &&
                  fallbackMinutes.text.trim().isNotEmpty &&
                  (fallback == null || fallback < 0)) {
                numProblem = 'WhatsApp fallback wait must be a whole '
                    'number of minutes (0 or more) — not saved.';
              }
              final qFrom = wholeOrNull(quietFrom);
              if (numProblem == null &&
                  quietFrom.text.trim().isNotEmpty &&
                  (qFrom == null || qFrom < 0 || qFrom > 23)) {
                numProblem = 'Quiet from must be an hour from 0 to 23 '
                    '— not saved.';
              }
              final qTo = wholeOrNull(quietTo);
              if (numProblem == null &&
                  quietTo.text.trim().isNotEmpty &&
                  (qTo == null || qTo < 0 || qTo > 23)) {
                numProblem = 'Quiet until must be an hour from 0 to 23 '
                    '— not saved.';
              }
              if (numProblem == null) {
                for (final part in reminders.text.split(',')) {
                  if (part.trim().isEmpty) continue;
                  final h = parseDecimalInput(part);
                  if (!h.isValid || (h.value ?? 0) <= 0) {
                    numProblem = 'Remind after must be hours like '
                        '"24, 72" — not saved.';
                    break;
                  }
                }
              }
              if (numProblem != null) {
                setLocal(() => saveError = numProblem);
                return;
              }
              setLocal(() => saveError = null);
              // Busy from the first settings write (the token
              // rotation above keeps its original unguarded shape).
              setLocal(() => saving = true);
              try {
              await ref.read(adminRepoProvider).saveSettings('integrations', {
                'sheetToken': token.text.trim().isEmpty
                    ? storedToken
                    : token.text.trim(),
                'masterSheetWebhook': master.text.trim(),
                'gatewayUrl': gwUrl.isEmpty ? storedGw : gwUrl,
                'pipelineEnabled': pipelineEnabled,
                'autoFanout': autoFanout,
                'pullMinutes': pullMinutes,
                'maxVendorsPerRequest': maxV ?? 5,
                'quoteExpiryHours': expiry ?? 0,
                'notifyVendors': notifyVendors,
                'vendorReplyMode':
                    chatReplies ? 'chat_allowed' : 'sheet_only',
                'emailCustomers': emailCustomers,
                'quoteFallbackEnabled': quoteFallback,
                'quoteFallbackMinutes': fallback ?? 15,
                'notifyOnQuote': notifyOnQuote,
                'internalWhatsApp': internalWhatsApp.text.trim(),
                // Blank pair = no quiet hours (documented on the
                // fields). A typed hour was validated 0–23 above, so
                // it is stored as typed — the old `% 24` silently
                // turned 25 into 1am.
                if (qFrom != null)
                  'quietFrom': qFrom
                else
                  'quietFrom': FieldValue.delete(),
                if (qTo != null)
                  'quietTo': qTo
                else
                  'quietTo': FieldValue.delete(),
              });
              // Reminder timings are read by the scheduled function
              // from its own document, so the two can be tightened
              // separately without one screen overwriting the other.
              await ref.read(adminRepoProvider).saveSettings('procurement', {
                'remindVendors': remindVendors,
                'reminderHours': [
                  for (final part in reminders.text.split(','))
                    if (part.trim().isNotEmpty)
                      parseDecimalInput(part).value!,
                ],
              });
              } catch (e) {
                // The dialog stays open with everything typed: a save
                // that failed must not LOOK like a save that landed.
                setLocal(() {
                  saving = false;
                  saveError = '$e';
                });
                return;
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                    content: Text('Vendor pipeline settings saved.')));
                Navigator.pop(context);
              }
            },
            child: saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

/// The day a pipeline was last saved, on this computer's clock. The
/// stamp is UTC text, and its first ten characters named the day before
/// for a save made between midnight and 05:00 in Lahore. Text that will
/// not parse is cut as it always was.
String pipelineUpdatedDay(String stamp) {
  final at = DateTime.tryParse(stamp);
  if (at != null) return dayOf(at.toLocal());
  return stamp.length > 10 ? stamp.substring(0, 10) : stamp;
}

/// Vendor Notification Pipelines — the CEO's on/off board.
///
/// One row per service; every switch is a field on that service's
/// `settings/serviceRegistry` entry, read by the server at send time:
///  - Google Sheet   -> fan-out row delivery (`sheetEnabled`)
///  - WhatsApp       -> the service's vendor WhatsApp master
///                      (`waEnabled`)
///  - New request    -> the initial notification event
///                      (`notifyNewRequest`)
///  - Quote ping     -> the internal quotation-received notification
///                      (`notifyQuote`)
///  - Fast reminder  -> the follow-up when no quote lands within the
///                      configured minutes (`reminderEnabled` +
///                      `reminderMinutes`)
///
/// The two channels are INDEPENDENT: sheet off + WhatsApp on still
/// notifies every vendor, and vice versa. Template coverage per service
/// is shown from the registered Twilio templates so "on but falling
/// back to free-form" is visible where the switch lives.
Future<void> showNotificationPipelinesDialog(
    BuildContext context, WidgetRef ref) async {
  const services = <String, String>{
    'hotel': 'Hotels',
    'flight': 'Air tickets',
    'transport': 'Transport & Ziyarat',
    'umrah': 'Umrah packages',
    'hajj': 'Hajj packages',
    'visa': 'Visas',
    'tour': 'Tours & holidays',
    'groupTicket': 'Group tickets',
  };
  const delayChoices = <int>[5, 10, 15, 30, 60];
  final saved = FirebaseBootstrap.initialized
      ? (await FirebaseFirestore.instance
              .doc('settings/serviceRegistry')
              .get())
          .data() ??
          {}
      : <String, dynamic>{};
  final tplSnap = FirebaseBootstrap.initialized
      ? await FirebaseFirestore.instance
          .collection('vendorWaTemplates')
          .get()
      : null;
  final templates = [
    for (final d in tplSnap?.docs ?? const [])
      {'id': d.id, ...d.data() as Map<String, dynamic>}
  ];
  if (!context.mounted) return;

  bool flag(String key, String field, bool dflt) =>
      ((saved[key] as Map?)?[field] as bool?) ?? dflt;
  final state = <String, Map<String, dynamic>>{
    for (final key in services.keys)
      key: {
        'sheetEnabled': flag(key, 'sheetEnabled', true),
        'waEnabled': flag(key, 'waEnabled', true),
        'notifyNewRequest': flag(key, 'notifyNewRequest', true),
        'notifyQuote': flag(key, 'notifyQuote', true),
        'reminderEnabled': flag(key, 'reminderEnabled', false),
        'autoSendQuote': flag(key, 'autoSendQuote', false),
        'reminderMinutes':
            ((saved[key] as Map?)?['reminderMinutes'] as num?)?.toInt() ??
                5,
        'updatedAt':
            (saved[key] as Map?)?['pipelineUpdatedAt'] as String? ?? '',
      },
  };

  String? saveError;
  // N-17: busy state for Save (idempotent merge write; the button
  // must not look dead while it runs).
  bool saving = false;

  Map<String, dynamic>? liveTemplate(String svc, String event) {
    for (final t in templates) {
      if (t['enabled'] != false &&
          t['event'] == event &&
          (t['service'] == svc || (t['service'] ?? '') == '')) {
        return t;
      }
    }
    return null;
  }

  String coverage(String svc) {
    final n = liveTemplate(svc, 'newRequest');
    final r = liveTemplate(svc, 'reminder');
    if (n != null && r != null) return 'templates: new + reminder';
    if (n != null) return 'template: new request only';
    if (r != null) return 'template: reminder only';
    return 'no template — free-form fallback';
  }

  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('Vendor notification pipelines'),
        content: SizedBox(
          width: dialogWidth(context, 720),
          height: (MediaQuery.sizeOf(context).height * .62)
              .clamp(280.0, 560.0),
          child: Column(children: [
            Expanded(
              child: ListView(children: [
            Text(
                'Per-service switches, applied by the server on the '
                'very next request — no deploy. Sheet and WhatsApp are '
                'independent: either can run without the other. The '
                'fast reminder follows up once when no quote has '
                'arrived within the set minutes.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.sm),
            for (final e in services.entries)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Row(children: [
                  Expanded(child: Text(e.value)),
                  if (!(state[e.key]!['sheetEnabled'] as bool) ||
                      !(state[e.key]!['waEnabled'] as bool))
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Text(
                          [
                            if (!(state[e.key]!['sheetEnabled'] as bool))
                              'sheet OFF',
                            if (!(state[e.key]!['waEnabled'] as bool))
                              'WhatsApp OFF',
                          ].join(' · '),
                          style: AppType.bodySmall(
                                  color: cc.gold700)
                              .copyWith(fontSize: 11)),
                    ),
                ]),
                subtitle: Text(
                    '${coverage(e.key)}'
                    '${(state[e.key]!['updatedAt'] as String).isEmpty ? '' : ' · updated ${pipelineUpdatedDay(state[e.key]!['updatedAt'] as String)}'}',
                    style: AppType.bodySmall().copyWith(fontSize: 11)),
                children: [
                  for (final (field, label, help) in const [
                    ('sheetEnabled', 'Google Sheet delivery',
                        'Off = no row is pushed to vendor sheets for '
                            'this service; WhatsApp continues if on'),
                    ('waEnabled', 'Vendor WhatsApp (master)',
                        'Off = no vendor WhatsApp of any kind for this '
                            'service; sheets continue if on'),
                    ('notifyNewRequest', 'New-request notification',
                        'The initial WhatsApp when a request arrives'),
                    ('notifyQuote', 'Quotation-received ping',
                        'Internal WhatsApp + bell when a vendor quotes'),
                    ('reminderEnabled', 'Fast reminder',
                        'One follow-up if no quote within the minutes '
                            'below; never repeats for the same request'),
                    ('autoSendQuote', 'AUTO-SEND first quotation to '
                            'client',
                        'The first usable vendor quote is approved and '
                            'delivered automatically (branded email + '
                            'WhatsApp PDF, service margin applied). '
                            'Held visibly if no margin is configured. '
                            'Off = every quote waits for your review — '
                            'the default.'),
                  ])
                    SwitchListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: state[e.key]![field] as bool,
                      onChanged: (v) =>
                          setLocal(() => state[e.key]![field] = v),
                      title: Text(label,
                          style: const TextStyle(fontSize: 13)),
                      subtitle: Text(help,
                          style: AppType.bodySmall(
                                  color: cc.textTertiary)
                              .copyWith(fontSize: 11)),
                    ),
                  // Paired control kept, premium-styled (close-out):
                  // preset delays as segmented pills + the custom
                  // minutes field beside them. Same state key, same
                  // values; the custom field re-keys on a preset
                  // tap so it shows the picked preset.
                  Wrap(
                      spacing: AppSpace.md,
                      runSpacing: AppSpace.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text('Reminder delay',
                            style: AppType.bodySmall(
                                    color: cc.textSecondary)
                                .copyWith(fontSize: 11.5)),
                        const SizedBox(height: 4),
                        SegmentedFilter(
                          options: [
                            for (final m in delayChoices)
                              SegmentedOption(m >= 60
                                  ? '${m ~/ 60} hour'
                                  : '$m min'),
                          ],
                          selectedIndex: delayChoices.indexOf(
                              state[e.key]!['reminderMinutes']
                                  as int),
                          onChanged: (i) => setLocal(() =>
                              state[e.key]!['reminderMinutes'] =
                                  delayChoices[i]),
                        ),
                      ],
                    ),
                    SizedBox(
                      width: 150,
                      child: TextFormField(
                        key: ValueKey(
                            state[e.key]!['reminderMinutes']),
                        initialValue:
                            '${state[e.key]!['reminderMinutes']}',
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Custom (minutes)',
                            isDense: true),
                        onChanged: (v) {
                          final n = int.tryParse(v.trim());
                          if (n != null && n >= 1) {
                            state[e.key]!['reminderMinutes'] = n;
                          }
                        },
                      ),
                    ),
                    if (liveTemplate(e.key, 'newRequest') != null)
                      TextButton.icon(
                        icon: const Icon(Icons.send_outlined, size: 14),
                        label: const Text('Test',
                            style: TextStyle(fontSize: 12)),
                        onPressed: () async {
                          final t = liveTemplate(e.key, 'newRequest')!;
                          try {
                            await adminGateway({
                              'action': 'testWaTemplate',
                              'templateId': t['id'],
                            });
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('Test sent to the '
                                          'CEO WhatsApp.')));
                            }
                          } catch (err) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                      content: Text('Test failed: '
                                          '$err')));
                            }
                          }
                        },
                      ),
                    TextButton.icon(
                      icon: const Icon(Icons.visibility_outlined,
                          size: 14),
                      label: const Text('Preview',
                          style: TextStyle(fontSize: 12)),
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: Text('${e.value} — sample message'),
                          content: SizedBox(
                            width: dialogWidth(context, 380),
                            child: Text(
                              '🧾 New request — MavensFly\n'
                              'Ref: MF-REQ-20260813-0001\n'
                              'Service: ${e.value}\n'
                              '(requirement lines from the request — '
                              'the same values the sheet row carries)\n\n'
                              'Please update the quotation against '
                              'this Request Number in your assigned '
                              'Google Sheet. — Vendor name',
                              style: AppType.bodySmall(),
                            ),
                          ),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Close')),
                          ],
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.sm),
                ],
              ),
              ]),
            ),
            if (saveError != null) ...[
              const SizedBox(height: AppSpace.smd),
              _inlineBanner(
                  icon: Icons.error_outline,
                  text: saveError!,
                  color: cc.error),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: saving
                  ? null
                  : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: saving
                ? null
                : () async {
              setLocal(() => saveError = null);
              setLocal(() => saving = true);
              final stamp = DateTime.now().toUtc().toIso8601String();
              await ref
                  .read(adminRepoProvider)
                  .saveSettings('serviceRegistry', {
                for (final key in services.keys)
                  key: {
                    'sheetEnabled': state[key]!['sheetEnabled'],
                    'waEnabled': state[key]!['waEnabled'],
                    'notifyNewRequest': state[key]!['notifyNewRequest'],
                    'notifyQuote': state[key]!['notifyQuote'],
                    'reminderEnabled': state[key]!['reminderEnabled'],
                    'autoSendQuote': state[key]!['autoSendQuote'],
                    'reminderMinutes': state[key]!['reminderMinutes'],
                    'pipelineUpdatedAt': stamp,
                  },
              }).then((_) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Pipelines saved.')));
                  Navigator.pop(context);
                }
              }).catchError((e) {
                setLocal(() {
                  saving = false;
                  saveError = 'Nothing was saved: $e';
                });
              });
            },
            child: saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
