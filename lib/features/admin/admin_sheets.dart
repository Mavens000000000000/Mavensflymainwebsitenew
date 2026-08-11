/// Google Sheets → CRM integration console.
///
/// The CEO/admin connects each campaign's Google Sheet, maps its columns
/// onto CRM fields, and every new row lands in Leads & CRM — synced
/// automatically while the console is open, or on demand.
library;

import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../data/admin_api.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/sheet_connection.dart';
import '../../data/sheets/sheets_sync.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

final _fmt = DateFormat('d MMM, h:mm a');

class AdminSheetsSection extends ConsumerStatefulWidget {
  const AdminSheetsSection({super.key});

  @override
  ConsumerState<AdminSheetsSection> createState() =>
      _AdminSheetsSectionState();
}

class _AdminSheetsSectionState
    extends ConsumerState<AdminSheetsSection> {
  Timer? _autoTimer;
  final _syncing = <String>{};

  @override
  void initState() {
    super.initState();
    // Auto-sync every 5 minutes while this screen is open.
    _autoTimer = Timer.periodic(
        const Duration(minutes: 5), (_) => _syncAll(auto: true));
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  Future<void> _syncAll({bool auto = false}) async {
    final connections =
        ref.read(sheetConnectionsProvider).value ?? const [];
    for (final c in connections) {
      if (c.enabled && (!auto || c.autoSync)) {
        await _sync(c, quiet: auto);
      }
    }
  }

  Future<void> _sync(SheetConnection c, {bool quiet = false}) async {
    if (_syncing.contains(c.id)) return;
    setState(() => _syncing.add(c.id));
    try {
      final result =
          await ref.read(sheetsSyncProvider).syncConnection(c);
      if (!mounted || quiet) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(result.ok
              ? '"${c.name}": ${result.imported} new lead(s) imported, '
                  '${result.skipped} already in CRM.'
              : 'Sync failed: ${result.error}')));
    } finally {
      if (mounted) setState(() => _syncing.remove(c.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final connections = ref.watch(sheetConnectionsProvider);
    final settings = ref.watch(integrationSettingsProvider).value;
    final me = ref.watch(staffSelfProvider).value;
    final isSuper = me?.department == Department.superAdmin;
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: connections.when(
        loading: () =>
            const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Cannot load: $e')),
        data: (list) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionToolbar(
              title: 'Google Sheets Integration',
              subtitle:
                  'Campaign sheets connected to Leads & CRM — new rows '
                  'import automatically every 5 minutes.',
              count: list.length,
              actions: [
                if (isSuper)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.key_outlined, size: 16),
                    label: Text(
                        (settings?['googleSheetsApiKey'] as String?)
                                    ?.isNotEmpty ==
                                true
                            ? 'API key set'
                            : 'Add API key'),
                    onPressed: () => _editApiKey(context, settings),
                  ),
                // The procurement pipeline's own settings. The docs have
                // said "Admin → Integrations" for these since the fan-out
                // shipped and there was no screen — the owner was
                // expected to hand-edit settings/integrations in the
                // Firebase console, including the switch that decides
                // whether real customers get emailed.
                if (isSuper)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.hub_outlined, size: 16),
                    label: const Text('Vendor pipeline'),
                    onPressed: () => _editPipeline(context, settings),
                  ),
                if (isSuper)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.category_outlined, size: 16),
                    label: const Text('Services registry'),
                    onPressed: () => _editRegistry(context),
                  ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.sync, size: 16),
                  label: const Text('Sync all now'),
                  onPressed: list.isEmpty ? null : () => _syncAll(),
                ),
                FilledButton.icon(
                  icon: const Icon(Icons.add_link, size: 18),
                  label: const Text('Connect Sheet'),
                  onPressed: () => _editConnection(context, null),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Expanded(
              child: list.isEmpty
                  ? EmptyState(
                      icon: Icons.table_chart_outlined,
                      title: 'No sheets connected yet',
                      message:
                          'Connect the Google Sheet behind a campaign '
                          'form and its leads will appear in Leads & '
                          'CRM automatically.',
                      action: FilledButton.icon(
                        icon: const Icon(Icons.add_link, size: 18),
                        label: const Text('Connect your first sheet'),
                        onPressed: () =>
                            _editConnection(context, null),
                      ),
                    )
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpace.sm),
                      itemBuilder: (context, i) =>
                          _connectionTile(list[i]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _connectionTile(SheetConnection c) {
    final busy = _syncing.contains(c.id);
    final hasError = c.lastError.isNotEmpty;
    return AdminPanel(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 4),
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (c.enabled ? AppColors.success : AppColors.textTertiary)
                .withValues(alpha: .1),
            border: Border.all(
                color: c.enabled
                    ? AppColors.success
                    : AppColors.textTertiary),
          ),
          child: Icon(Icons.table_chart_outlined,
              size: 19,
              color: c.enabled
                  ? AppColors.success
                  : AppColors.textTertiary),
        ),
        title: Row(children: [
          Flexible(
              child: Text(c.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          StatusPill(
              c.enabled ? (c.autoSync ? 'auto-sync' : 'manual') : 'off',
              c.enabled ? AppColors.success : AppColors.textTertiary),
          if (hasError) ...[
            const SizedBox(width: 6),
            const StatusPill('sync error', AppColors.error),
          ],
        ]),
        subtitle: Text(
          [
            if (c.campaign.isNotEmpty) 'Campaign: ${c.campaign}',
            'Dept: ${Department.byId(c.dept).label}',
            '${c.importedCount} lead(s) imported',
            c.lastSyncAt == null
                ? 'never synced'
                : 'last sync ${_fmt.format(c.lastSyncAt!)}',
            if (hasError) c.lastError,
          ].join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: AppType.bodySmall().copyWith(fontSize: 11.5),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            tooltip: 'Sync now',
            onPressed: busy ? null : () => _sync(c),
            icon: busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.sync, size: 18),
          ),
          IconButton(
            tooltip: 'Column mapping',
            onPressed: () => _editMapping(context, c),
            icon: const Icon(Icons.account_tree_outlined, size: 18),
          ),
          IconButton(
            tooltip: 'Edit',
            onPressed: () => _editConnection(context, c),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
          IconButton(
            tooltip: c.enabled ? 'Disable' : 'Enable',
            onPressed: () => ref.read(adminRepoProvider).saveDoc(
                'sheetConnections', c.id, {'enabled': !c.enabled},
                logAs:
                    'Sheet "${c.name}" ${c.enabled ? 'disabled' : 'enabled'}'),
            icon: Icon(
                c.enabled
                    ? Icons.toggle_on_outlined
                    : Icons.toggle_off_outlined,
                size: 20,
                color: c.enabled
                    ? AppColors.success
                    : AppColors.textTertiary),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'Remove sheet connection?',
                  message:
                      'Leads already imported from "${c.name}" stay in '
                      'the CRM. Only the connection is removed.');
              if (ok) {
                await ref.read(adminRepoProvider).deleteDoc(
                    'sheetConnections', c.id,
                    logAs: 'Sheet connection "${c.name}" removed');
              }
            },
            icon: const Icon(Icons.delete_outline,
                size: 18, color: AppColors.error),
          ),
        ]),
      ),
    );
  }

  void _editApiKey(BuildContext context, Map<String, dynamic>? settings) {
    final key = TextEditingController(
        text: settings?['googleSheetsApiKey'] as String? ?? '');
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Google Sheets API key'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                  'Optional but recommended. Create a free API key in '
                  'Google Cloud Console (Sheets API enabled) and paste '
                  'it here — connections then read reliably from any '
                  'link-shared sheet. Without a key, sheets must be '
                  'shared as "Anyone with the link can view".',
                  style: AppType.bodySmall()),
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: key,
                decoration:
                    const InputDecoration(labelText: 'API key'),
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
              await ref.read(adminRepoProvider).saveSettings(
                  'integrations',
                  {'googleSheetsApiKey': key.text.trim()});
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  /// §3c — one row per service, admin-editable, no deploys to operate.
  ///
  /// The seed IS today's behaviour (everything enabled, no required
  /// fields, zero margin), so opening and saving this changes nothing
  /// until a value is actually edited. The server merges what is saved
  /// here over the same defaults — functions/service-registry.js.
  void _editRegistry(BuildContext context) async {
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
        },
    };

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Services registry'),
          content: SizedBox(
            width: 640,
            height: 520,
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
                    Row(children: [
                      SizedBox(
                        width: 120,
                        child: TextFormField(
                          initialValue:
                              '${state[e.key]!['marginPct']}',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Margin %', isDense: true),
                          onChanged: (v) => state[e.key]!['marginPct'] =
                              double.tryParse(v) ?? 0,
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
                      SizedBox(
                        width: 120,
                        child: TextFormField(
                          initialValue: '${state[e.key]!['slaHours']}',
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Reply-by SLA (h)', isDense: true),
                          onChanged: (v) => state[e.key]!['slaHours'] =
                              int.tryParse(v) ?? defaultSla[e.key]!,
                        ),
                      ),
                      const SizedBox(width: AppSpace.md),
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
                          label: Text(f, style: const TextStyle(fontSize: 11)),
                          selected: (state[e.key]!['requiredFields']
                                  as Set<String>)
                              .contains(f),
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
                    const SizedBox(height: AppSpace.sm),
                  ],
                ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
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
                    },
                });
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  /// The settings the request → vendor → quote pipeline runs on.
  void _editPipeline(BuildContext context, Map<String, dynamic>? settings) {
    final token =
        TextEditingController(text: settings?['sheetToken'] as String? ?? '');
    var revealToken = false;
    var rotated = false;
    final master = TextEditingController(
        text: settings?['masterSheetWebhook'] as String? ?? '');
    var notifyVendors = settings?['notifyVendors'] != false;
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
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Vendor pipeline'),
          content: SizedBox(
            width: 520,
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
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: pullMinutes,
                        decoration: const InputDecoration(
                            labelText: 'Pull frequency',
                            helperText: 'How often quotes are read back'),
                        items: const [
                          DropdownMenuItem(value: 2, child: Text('Every 2 min')),
                          DropdownMenuItem(value: 5, child: Text('Every 5 min')),
                          DropdownMenuItem(
                              value: 15, child: Text('Every 15 min')),
                          DropdownMenuItem(
                              value: 30, child: Text('Every 30 min')),
                          DropdownMenuItem(
                              value: 60, child: Text('Every 60 min')),
                        ],
                        onChanged: (v) => setLocal(() => pullMinutes = v ?? 5),
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
                    Expanded(
                      child: TextField(
                        controller: maxVendors,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'Max vendors per request',
                            helperText: 'Fan-out cap - protects goodwill'),
                      ),
                    ),
                  ]),
                  TextField(
                    controller: quoteExpiry,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Quote expiry (hours after Valid until)',
                        helperText: '0 = a quote goes stale the moment its '
                            'Valid until passes'),
                  ),
                  const SizedBox(height: AppSpace.sm),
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
                                '1. Open each vendor sheet → Extensions → '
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
                        final next = _newToken();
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
                  const SizedBox(height: AppSpace.sm),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: notifyVendors,
                    onChanged: (v) => setLocal(() => notifyVendors = v),
                    title: const Text('WhatsApp vendors on a new request'),
                    subtitle: Text(
                        'Off means their sheet fills silently.',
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
                  Row(children: [
                    Expanded(
                      child: TextField(
                        controller: quietFrom,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Quiet from (hour 0–23, PKT)',
                          helperText: 'Vendor WhatsApps queue overnight',
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.md),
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
                      padding: const EdgeInsets.all(AppSpace.sm + 2),
                      decoration: BoxDecoration(
                        color: AppColors.gold100,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: AppColors.gold500),
                      ),
                      // Turning this on starts sending mail to real
                      // people on the next approval. Saying so once,
                      // here, is cheaper than the first surprised reply.
                      child: Text(
                          'This starts sending real email on the next '
                          'approval. The rate the customer is quoted is '
                          'whatever is on the request — check that it is '
                          'your selling price, not the supplier\'s.',
                          style: AppType.bodySmall(color: AppColors.gold700)
                              .copyWith(fontSize: 11.5)),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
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
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Gateway URL must be an Apps Script '
                            '/exec URL - not saved.')));
                  }
                  return;
                }
                await ref.read(adminRepoProvider).saveSettings('integrations', {
                  'sheetToken': token.text.trim(),
                  'masterSheetWebhook': master.text.trim(),
                  'gatewayUrl': gwUrl,
                  'pipelineEnabled': pipelineEnabled,
                  'autoFanout': autoFanout,
                  'pullMinutes': pullMinutes,
                  'maxVendorsPerRequest':
                      int.tryParse(maxVendors.text.trim()) ?? 5,
                  'quoteExpiryHours':
                      int.tryParse(quoteExpiry.text.trim()) ?? 0,
                  'notifyVendors': notifyVendors,
                  'emailCustomers': emailCustomers,
                  'notifyOnQuote': notifyOnQuote,
                  'internalWhatsApp': internalWhatsApp.text.trim(),
                  if (int.tryParse(quietFrom.text.trim()) != null)
                    'quietFrom': int.parse(quietFrom.text.trim()) % 24
                  else
                    'quietFrom': FieldValue.delete(),
                  if (int.tryParse(quietTo.text.trim()) != null)
                    'quietTo': int.parse(quietTo.text.trim()) % 24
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
                      if (double.tryParse(part.trim()) != null)
                        double.parse(part.trim()),
                  ],
                });
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _editConnection(BuildContext context, SheetConnection? existing) {
    final name = TextEditingController(text: existing?.name);
    final url = TextEditingController(text: existing?.sheetUrl);
    final tab = TextEditingController(text: existing?.tabName);
    final campaign = TextEditingController(text: existing?.campaign);
    var dept = existing?.dept ?? 'sales';
    var autoSync = existing?.autoSync ?? true;
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(existing == null
              ? 'Connect Google Sheet'
              : 'Edit "${existing.name}"'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: name,
                      decoration: const InputDecoration(
                          labelText: 'Connection name *',
                          hintText:
                              'Umrah Ramadan Campaign — Meta form')),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                      controller: url,
                      decoration: const InputDecoration(
                          labelText: 'Google Sheet link *',
                          hintText:
                              'https://docs.google.com/spreadsheets/d/…')),
                  const SizedBox(height: AppSpace.md),
                  Row(children: [
                    Expanded(
                      child: TextField(
                          controller: tab,
                          decoration: const InputDecoration(
                              labelText: 'Tab name (optional)',
                              hintText: 'Form Responses 1')),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: TextField(
                          controller: campaign,
                          decoration: const InputDecoration(
                              labelText: 'Campaign name')),
                    ),
                  ]),
                  const SizedBox(height: AppSpace.md),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: dept,
                        decoration: const InputDecoration(
                            labelText: 'Default department'),
                        items: [
                          for (final d in Department.values)
                            if (d != Department.superAdmin &&
                                d != Department.hr)
                              DropdownMenuItem(
                                  value: d.id, child: Text(d.label)),
                        ],
                        onChanged: (v) =>
                            setLocal(() => dept = v ?? 'sales'),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Expanded(
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('Auto-sync',
                            style: AppType.bodySmall()),
                        value: autoSync,
                        onChanged: (v) =>
                            setLocal(() => autoSync = v),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final sheetId =
                    SheetConnection.parseSheetId(url.text.trim());
                if (name.text.trim().isEmpty || sheetId.isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text(
                              'Enter a name and a valid Google Sheet '
                              'link.')));
                  return;
                }
                final data = SheetConnection(
                  name: name.text.trim(),
                  sheetUrl: url.text.trim(),
                  sheetId: sheetId,
                  gid: SheetConnection.parseGid(url.text.trim()),
                  tabName: tab.text.trim(),
                  campaign: campaign.text.trim(),
                  dept: dept,
                  autoSync: autoSync,
                  mapping: existing?.mapping ?? const {},
                  headers: existing?.headers ?? const [],
                  importedCount: existing?.importedCount ?? 0,
                  lastSyncAt: existing?.lastSyncAt,
                  createdAt: existing?.createdAt,
                ).toMap();
                await ref.read(adminRepoProvider).saveDoc(
                    'sheetConnections', existing?.id, data,
                    logAs:
                        'Sheet connection "${name.text.trim()}" saved');
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save connection'),
            ),
          ],
        ),
      ),
    );
  }

  /// Column-mapping editor: fetches the live header row, then lets the
  /// admin bind each CRM field to a sheet column.
  Future<void> _editMapping(
      BuildContext context, SheetConnection c) async {
    List<String> headers = c.headers;
    try {
      final rows = await ref.read(sheetsSyncProvider).fetchRows(c);
      if (rows.isNotEmpty) {
        headers =
            rows.first.map((h) => h.trim()).toList(growable: false);
      }
    } catch (e) {
      if (context.mounted && headers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Could not read the sheet headers: $e')));
        return;
      }
    }
    if (!context.mounted) return;
    final mapping = Map<String, String>.from(c.mapping);
    // First-time convenience: guess obvious matches.
    if (mapping.isEmpty) {
      for (final (field, _) in kSheetMappableFields) {
        for (final h in headers) {
          final l = h.toLowerCase();
          final match = switch (field) {
            'name' => l.contains('name'),
            'phone' =>
              l.contains('phone') || l.contains('whatsapp') ||
                  l.contains('number'),
            'email' => l.contains('mail'),
            'city' => l.contains('city'),
            'service' =>
              l.contains('service') || l.contains('package'),
            'message' =>
              l.contains('message') || l.contains('detail'),
            'createdAt' =>
              l.contains('timestamp') || l.contains('date'),
            _ => false,
          };
          if (match) {
            mapping[field] = h;
            break;
          }
        }
      }
    }
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text('Column mapping — ${c.name}'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      'Bind each CRM field to a column of the sheet. '
                      'Every unmapped column is still imported as a '
                      'custom question & answer on the lead.',
                      style: AppType.bodySmall()),
                  const SizedBox(height: AppSpace.md),
                  for (final (field, label) in kSheetMappableFields)
                    Padding(
                      padding:
                          const EdgeInsets.only(bottom: AppSpace.sm),
                      child: Row(children: [
                        SizedBox(
                            width: 160,
                            child: Text(label,
                                style: AppType.bodySmall().copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600))),
                        Expanded(
                          child:
                              DropdownButtonFormField<String>(
                            initialValue: headers
                                    .contains(mapping[field])
                                ? mapping[field]
                                : '',
                            isDense: true,
                            decoration: const InputDecoration(
                                isDense: true),
                            items: [
                              const DropdownMenuItem(
                                  value: '',
                                  child: Text('— not mapped —')),
                              for (final h in headers)
                                DropdownMenuItem(
                                    value: h, child: Text(h)),
                            ],
                            onChanged: (v) => setLocal(() {
                              if (v == null || v.isEmpty) {
                                mapping.remove(field);
                              } else {
                                mapping[field] = v;
                              }
                            }),
                          ),
                        ),
                      ]),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await ref.read(adminRepoProvider).saveDoc(
                    'sheetConnections',
                    c.id,
                    {'mapping': mapping, 'headers': headers},
                    logAs: 'Sheet "${c.name}" mapping updated');
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save mapping'),
            ),
          ],
        ),
      ),
    );
  }
}


/// `MF-` + 32 characters, from a cryptographic source.
String _newToken() {
  const chars =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final r = Random.secure();
  return 'MF-${List.generate(32, (_) => chars[r.nextInt(chars.length)]).join()}';
}
