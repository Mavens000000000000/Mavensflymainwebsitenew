import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/cms_providers.dart';
import '../../data/finance_providers.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/finance_models.dart';
import '../../data/models/travel_package.dart';
import 'admin_providers.dart';

/// SaaS-layer accounting screens: service costing (backend costs hidden
/// from departments), tax & charges, document branding, and finance
/// sub-users with granular permissions.

final _n = NumberFormat('#,##0');
String _rs(int v) =>
    v < 0 ? '(Rs ${_n.format(-v)})' : 'Rs ${_n.format(v)}';

/// Guard shown when a non-admin opens an Accounts-Admin-only screen.
class _AdminOnly extends StatelessWidget {
  const _AdminOnly();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_outline,
                size: 40, color: AppColors.textTertiary),
            const SizedBox(height: AppSpace.md),
            Text('Accounts Admin only', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                'This section is restricted. Ask your Accounts Admin '
                'for access.',
                textAlign: TextAlign.center,
                style: AppType.bodySmall()),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Service costing
// ---------------------------------------------------------------------------

/// Backend cost per package/rate. Departments set selling prices from
/// their own logins; costs live here, visible only to Accounts Admin
/// and Super Admin. Margin = sell − cost, per item.
class ServiceCostingScreen extends ConsumerStatefulWidget {
  const ServiceCostingScreen({super.key});

  @override
  ConsumerState<ServiceCostingScreen> createState() =>
      _ServiceCostingScreenState();
}

class _ServiceCostingScreenState
    extends ConsumerState<ServiceCostingScreen> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.can('costing')) return const _AdminOnly();

    final packages = ref.watch(adminPackagesProvider).value ?? const [];
    final rates = ref.watch(rateOptionsProvider).value ?? const [];
    final costs = ref.watch(serviceCostsProvider).value ?? const [];
    final costByKey = {
      for (final c in costs) '${c.linkedType}_${c.linkedId}': c
    };

    // Sellable items: packages + service rate options.
    final items = <({
      String type,
      String id,
      String label,
      String detail,
      int sellPkr
    })>[
      for (final p in packages)
        (
          type: 'package',
          id: p.id,
          label: p.title,
          detail:
              '${p.category == PackageCategory.umrah ? 'Umrah' : 'Tour'} · '
              '${p.durationLabel}',
          sellPkr: p.pricePkr
        ),
      for (final r in rates)
        (
          type: 'rate',
          id: r.id,
          label: r.label,
          detail: 'Service rate · ${r.detail}',
          sellPkr: r.pricePkr
        ),
    ];
    final q = _search.trim().toLowerCase();
    final shown = q.isEmpty
        ? items
        : items
            .where((i) =>
                i.label.toLowerCase().contains(q) ||
                i.detail.toLowerCase().contains(q))
            .toList();

    var totalSell = 0, totalCost = 0, costedCount = 0;
    for (final i in shown) {
      final c = costByKey['${i.type}_${i.id}'];
      totalSell += i.sellPkr;
      if (c != null) {
        totalCost += c.costPkr;
        costedCount++;
      }
    }

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: TextField(
                  onChanged: (v) => setState(() => _search = v),
                  decoration: const InputDecoration(
                    hintText: 'Search packages & rates…',
                    prefixIcon: Icon(Icons.search, size: 18),
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                  ),
                ),
              ),
            ),
            Text(
                '$costedCount/${shown.length} costed · '
                'margin ${_rs(totalSell - totalCost)}',
                style: AppType.bodySmall(color: AppColors.textPrimary)
                    .copyWith(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Departments only ever see selling prices. Backend costs '
              'here stay private to Accounts Admin & Super Admin and '
              'drive every margin report.',
              style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text('No packages or rates found.',
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final item = shown[i];
                      final cost =
                          costByKey['${item.type}_${item.id}'];
                      final margin =
                          item.sellPkr - (cost?.costPkr ?? 0);
                      return Card(
                        child: ListTile(
                          dense: true,
                          onTap: () =>
                              _editCost(context, item, cost),
                          title: Text(item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Text(item.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.end,
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Text(
                                      'Sell ${_rs(item.sellPkr)} · '
                                      'Cost ${cost == null ? '—' : _rs(cost.costPkr)}',
                                      style: AppType.bodySmall()
                                          .copyWith(fontSize: 11.5)),
                                  Text(
                                      cost == null
                                          ? 'no cost set'
                                          : 'Margin ${_rs(margin)}',
                                      style: AppType.h3().copyWith(
                                          fontSize: 13,
                                          color: cost == null
                                              ? AppColors.textTertiary
                                              : margin >= 0
                                                  ? AppColors.success
                                                  : AppColors.error)),
                                ],
                              ),
                              const SizedBox(width: AppSpace.sm),
                              const Icon(Icons.edit_outlined, size: 16),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _editCost(
      BuildContext context,
      ({
        String type,
        String id,
        String label,
        String detail,
        int sellPkr
      }) item,
      ServiceCost? existing) {
    final cost =
        TextEditingController(text: '${existing?.costPkr ?? ''}');
    final note = TextEditingController(text: existing?.note);
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Backend cost — ${item.label}'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                    'Selling price: ${_rs(item.sellPkr)} (set by the '
                    'department)',
                    style: AppType.bodySmall()),
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: cost,
                keyboardType: TextInputType.number,
                autofocus: true,
                decoration: const InputDecoration(
                    labelText: 'Backend cost (PKR) *',
                    prefixText: 'Rs '),
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: note,
                decoration: const InputDecoration(
                    labelText:
                        'Note (vendor breakdown, season, etc.)'),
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
              final v = int.tryParse(
                      cost.text.replaceAll(',', '').trim()) ??
                  0;
              await ref.read(adminRepoProvider).saveDoc(
                  'serviceCosts',
                  '${item.type}_${item.id}',
                  ServiceCost(
                    linkedType: item.type,
                    linkedId: item.id,
                    label: item.label,
                    costPkr: v,
                    note: note.text.trim(),
                  ).toMap(),
                  logAs: 'Cost for "${item.label}" = ${_rs(v)}');
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tax & charges
// ---------------------------------------------------------------------------

class TaxChargesScreen extends ConsumerStatefulWidget {
  const TaxChargesScreen({super.key});

  @override
  ConsumerState<TaxChargesScreen> createState() =>
      _TaxChargesScreenState();
}

class _TaxChargesScreenState extends ConsumerState<TaxChargesScreen> {
  final _tax = TextEditingController();
  final _discount = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _tax.dispose();
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.admin) return const _AdminOnly();
    final settings = ref.watch(pricingSettingsProvider).value;
    if (!_loaded && settings != null) {
      _tax.text = '${(settings['taxPct'] as num?) ?? 0}';
      _discount.text = '${(settings['discountPct'] as num?) ?? 0}';
      _loaded = true;
    }
    final charges = List<Map<String, dynamic>>.from(
        (settings?['charges'] as List? ?? const [])
            .map((c) => Map<String, dynamic>.from(c as Map)));

    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tax & Charges', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                'Applied live in the booking calculator and available '
                'for invoices. Set 0 to disable a line.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _tax,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Tax %', suffixText: '%'),
                ),
              ),
              const SizedBox(width: AppSpace.md),
              Expanded(
                child: TextField(
                  controller: _discount,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Discount %', suffixText: '%'),
                ),
              ),
            ]),
            const SizedBox(height: AppSpace.lg),
            Row(children: [
              Text('CUSTOM CHARGES',
                  style: AppType.eyebrow(color: AppColors.gold600)),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => _editCharge(context, charges, null),
                icon: const Icon(Icons.add, size: 14),
                label: const Text('Add charge'),
              ),
            ]),
            const SizedBox(height: AppSpace.sm),
            if (charges.isEmpty)
              Text(
                  'No custom charges yet — e.g. "Service Fee 2%", '
                  '"Bank Charges 1%".',
                  style: AppType.bodySmall())
            else
              for (var i = 0; i < charges.length; i++)
                Card(
                  child: ListTile(
                    dense: true,
                    title: Text('${charges[i]['name']}',
                        style: AppType.h3().copyWith(fontSize: 14)),
                    subtitle: Text('${charges[i]['pct']}%',
                        style: AppType.bodySmall()),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      IconButton(
                        iconSize: 16,
                        onPressed: () =>
                            _editCharge(context, charges, i),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        iconSize: 16,
                        onPressed: () async {
                          charges.removeAt(i);
                          await ref
                              .read(adminRepoProvider)
                              .saveSettings(
                                  'pricing', {'charges': charges});
                        },
                        icon: const Icon(Icons.delete_outline,
                            color: AppColors.error),
                      ),
                    ]),
                  ),
                ),
            const SizedBox(height: AppSpace.lg),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(adminRepoProvider)
                            .saveSettings('pricing', {
                          'taxPct':
                              double.tryParse(_tax.text.trim()) ?? 0,
                          'discountPct':
                              double.tryParse(_discount.text.trim()) ??
                                  0,
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Saved — live now.')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }

  void _editCharge(BuildContext context,
      List<Map<String, dynamic>> charges, int? index) {
    final name = TextEditingController(
        text: index == null ? '' : '${charges[index]['name']}');
    final pct = TextEditingController(
        text: index == null ? '' : '${charges[index]['pct']}');
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(index == null ? 'New Charge' : 'Edit Charge'),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
                controller: name,
                decoration: const InputDecoration(
                    labelText: 'Charge name (e.g. Service Fee)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: pct,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Percentage', suffixText: '%')),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              final entry = {
                'name': name.text.trim(),
                'pct': double.tryParse(pct.text.trim()) ?? 0,
              };
              if (index == null) {
                charges.add(entry);
              } else {
                charges[index] = entry;
              }
              await ref
                  .read(adminRepoProvider)
                  .saveSettings('pricing', {'charges': charges});
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Document branding
// ---------------------------------------------------------------------------

/// Admin-controlled branding for every generated PDF: terms &
/// conditions, invoice/receipt footers and the signature label. The
/// logo comes from Settings → Branding (same logo as the website).
class DocBrandingScreen extends ConsumerStatefulWidget {
  const DocBrandingScreen({super.key});

  @override
  ConsumerState<DocBrandingScreen> createState() =>
      _DocBrandingScreenState();
}

class _DocBrandingScreenState extends ConsumerState<DocBrandingScreen> {
  final _terms = TextEditingController();
  final _invoiceFooter = TextEditingController();
  final _receiptFooter = TextEditingController();
  final _signature = TextEditingController();
  bool _loaded = false;
  bool _saving = false;

  @override
  void dispose() {
    _terms.dispose();
    _invoiceFooter.dispose();
    _receiptFooter.dispose();
    _signature.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.admin) return const _AdminOnly();
    final settings = ref.watch(docSettingsProvider).value;
    if (!_loaded && settings != null) {
      _terms.text = settings['terms'] as String? ?? '';
      _invoiceFooter.text = settings['invoiceFooter'] as String? ?? '';
      _receiptFooter.text = settings['receiptFooter'] as String? ?? '';
      _signature.text = settings['signatureLabel'] as String? ?? '';
      _loaded = true;
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Document Branding', style: AppType.h3()),
            const SizedBox(height: 4),
            Text(
                'Applied to every invoice, receipt, statement and '
                'report PDF. The company logo is taken from Settings → '
                'Branding. Leave a field empty to use the built-in '
                'default.',
                style: AppType.bodySmall()),
            const SizedBox(height: AppSpace.lg),
            TextField(
                controller: _terms,
                maxLines: 4,
                decoration: const InputDecoration(
                    labelText: 'Terms & conditions (on invoices and '
                        'receipts)')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _invoiceFooter,
                decoration: const InputDecoration(
                    labelText: 'Invoice footer line')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _receiptFooter,
                decoration: const InputDecoration(
                    labelText: 'Receipt footer line')),
            const SizedBox(height: AppSpace.md),
            TextField(
                controller: _signature,
                decoration: const InputDecoration(
                    labelText:
                        'Signature label (default "Authorized '
                        'Signature")')),
            const SizedBox(height: AppSpace.lg),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      setState(() => _saving = true);
                      try {
                        await ref
                            .read(adminRepoProvider)
                            .saveSettings('docs', {
                          'terms': _terms.text.trim(),
                          'invoiceFooter': _invoiceFooter.text.trim(),
                          'receiptFooter': _receiptFooter.text.trim(),
                          'signatureLabel': _signature.text.trim(),
                        });
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text(
                                      'Saved — applies to all new '
                                      'PDFs.')));
                        }
                      } finally {
                        if (mounted) setState(() => _saving = false);
                      }
                    },
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Finance users & permissions
// ---------------------------------------------------------------------------

/// Accounts Admin creates finance sub-users (accounts-department staff)
/// and assigns granular permissions. Sub-users see only what they're
/// allowed; their vouchers post as PENDING unless they can approve.
class FinanceUsersScreen extends ConsumerWidget {
  const FinanceUsersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final perms = ref.watch(finPermsProvider);
    if (!perms.admin) return const _AdminOnly();
    final users = ref.watch(financeUsersProvider).value ?? const [];
    final staff = (ref.watch(staffListProvider).value ?? const [])
        .where((s) => s.department == Department.accounts)
        .toList();

    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Finance Users & Permissions', style: AppType.h3()),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => _editUser(context, ref, null, staff),
              icon: const Icon(Icons.person_add_alt_outlined, size: 18),
              label: const Text('Add Finance User'),
            ),
          ]),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Step 1: add the person under Staff with department '
              '"Accounts Department" (they sign up at /admin with their '
              'own password). Step 2: assign their permissions here. '
              'Accounts-dept staff without a record here get full '
              'access until configured.',
              style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: users.isEmpty
                ? Center(
                    child: Text(
                        'No finance sub-users configured yet.',
                        style: AppType.bodySmall()))
                : ListView.separated(
                    itemCount: users.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, i) {
                      final u = users[i];
                      final grantCount = u.admin
                          ? FinanceUser.allPerms.length
                          : u.perms.values.where((v) => v).length;
                      return Card(
                        child: ListTile(
                          dense: true,
                          onTap: () =>
                              _editUser(context, ref, u, staff),
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor: u.admin
                                ? AppColors.gold100
                                : AppColors.ink100,
                            child: Icon(
                                u.admin
                                    ? Icons.admin_panel_settings_outlined
                                    : Icons.person_outline,
                                size: 16,
                                color: u.admin
                                    ? AppColors.gold700
                                    : AppColors.ink800),
                          ),
                          title: Text(u.email,
                              style:
                                  AppType.h3().copyWith(fontSize: 14)),
                          subtitle: Text(
                              u.admin
                                  ? 'ACCOUNTS ADMIN — full control'
                                  : '$grantCount/${FinanceUser.allPerms.length} '
                                      'permissions granted'
                                      '${u.enabled ? '' : ' · DISABLED'}',
                              style: AppType.bodySmall()
                                  .copyWith(fontSize: 11)),
                          trailing:
                              const Icon(Icons.edit_outlined, size: 16),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _editUser(BuildContext context, WidgetRef ref,
      FinanceUser? existing, List<StaffMember> staff) {
    final email = TextEditingController(text: existing?.email);
    var admin = existing?.admin ?? false;
    var enabled = existing?.enabled ?? true;
    final perms = Map<String, bool>.from(existing?.perms ??
        {for (final (key, _) in FinanceUser.allPerms) key: false});
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(existing == null
              ? 'Add Finance User'
              : existing.email),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (existing == null) ...[
                    if (staff.isNotEmpty)
                      DropdownButtonFormField<String>(
                        decoration: const InputDecoration(
                            labelText:
                                'Accounts-department staff member'),
                        items: [
                          for (final s in staff)
                            DropdownMenuItem(
                                value: s.email, child: Text(s.email)),
                        ],
                        onChanged: (v) => email.text = v ?? '',
                      )
                    else
                      TextField(
                        controller: email,
                        decoration: const InputDecoration(
                            labelText: 'Staff email (add them under '
                                'Staff first)'),
                      ),
                    const SizedBox(height: AppSpace.md),
                  ],
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: admin,
                    activeThumbColor: AppColors.gold600,
                    onChanged: (v) => setDialogState(() => admin = v),
                    title: Text('Accounts Admin (full control)',
                        style: AppType.h3().copyWith(fontSize: 14)),
                    subtitle: Text(
                        'Manages chart of accounts, costing, users '
                        'and approvals.',
                        style:
                            AppType.bodySmall().copyWith(fontSize: 11)),
                  ),
                  SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    activeThumbColor: AppColors.gold600,
                    onChanged: (v) =>
                        setDialogState(() => enabled = v),
                    title: Text('Account enabled',
                        style: AppType.h3().copyWith(fontSize: 14)),
                  ),
                  if (!admin) ...[
                    const Divider(height: AppSpace.lg * 2),
                    Text('PERMISSIONS',
                        style:
                            AppType.eyebrow(color: AppColors.gold600)),
                    const SizedBox(height: AppSpace.sm),
                    for (final (key, label) in FinanceUser.allPerms)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: perms[key] ?? false,
                        onChanged: (v) => setDialogState(
                            () => perms[key] = v ?? false),
                        title: Text(label,
                            style: AppType.bodySmall(
                                color: AppColors.textPrimary)),
                      ),
                  ],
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
                final e = email.text.trim().toLowerCase();
                if (e.isEmpty) return;
                await ref.read(adminRepoProvider).saveDoc(
                    'financeUsers',
                    e,
                    FinanceUser(
                            email: e,
                            admin: admin,
                            perms: perms,
                            enabled: enabled)
                        .toMap(),
                    logAs: 'Finance user $e updated');
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
