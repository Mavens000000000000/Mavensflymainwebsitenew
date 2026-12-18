/// Who may add, see, edit, approve and post purchase / vendor costs.
/// The CEO grants each action to one login at a time; every change is
/// kept in the audit trail.
library;

import '../../data/booking_costs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';

Future<void> showCostAccess(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const CostAccessDialog());

class CostAccessDialog extends ConsumerStatefulWidget {
  const CostAccessDialog({super.key});

  @override
  ConsumerState<CostAccessDialog> createState() => _CostAccessState();
}

class _CostAccessState extends ConsumerState<CostAccessDialog> {
  String _search = '';
  bool _holdersOnly = false;
  bool _history = false;
  String _busy = '';

  Future<void> _set(StaffMember u, String action, bool on) async {
    setState(() => _busy = '${u.email}/$action');
    final messenger = ScaffoldMessenger.of(context);
    try {
      // The first switch on a login that held everything by default
      // (Accounts, or the costing permission) fixes the other four as
      // they stand, so only the one touched changes.
      await ref.read(adminRepoProvider).setCostAccess(u, {
        if (holdsAllCostAccess(u))
          for (final (id, _, _) in kCostActions) id: true
        else
          ...u.costAccess,
        'custom': true,
        action: on,
      });
      ref.invalidate(costAccessAuditProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('Not saved. '
              '${e is BookingCostsFailure ? e.message : 'Try again.'}')));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  /// Every cost action off for [u], after a yes.
  Future<void> _revokeAll(StaffMember u) async {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('Switch off every cost permission?'),
              content: Text('${u.name} will not be able to add, view, edit, '
                  'approve or post a cost until you switch one on again.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('cost-access-revoke-all-yes'),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Switch all off')),
              ],
            ));
    if (yes != true || !mounted) return;
    setState(() => _busy = '${u.email}/all');
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminRepoProvider).setCostAccess(u, const {});
      ref.invalidate(costAccessAuditProvider);
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text('Not saved. '
              '${e is BookingCostsFailure ? e.message : 'Try again.'}')));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final phone = MediaQuery.sizeOf(context).width < 600;
    final all = [...ref.watch(staffListProvider).value ?? const <StaffMember>[]]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final q = _search.trim().toLowerCase();
    final users = [
      for (final u in all)
        if (u.department != Department.superAdmin &&
            (q.isEmpty ||
                u.name.toLowerCase().contains(q) ||
                u.email.toLowerCase().contains(q) ||
                u.department.label.toLowerCase().contains(q)) &&
            (!_holdersOnly ||
                kCostActions.any((a) => canCost(u, a.$1))))
          u,
    ];
    final holders = all
        .where((u) =>
            u.enabled && kCostActions.any((a) => canCost(u, a.$1)) &&
            u.department != Department.superAdmin)
        .length;
    return AlertDialog(
      insetPadding: phone ? const EdgeInsets.all(AppSpace.sm) : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Cost entry permissions', style: AppType.h2Page()),
          const SizedBox(height: AppSpace.xs),
          Text(
              'The CEO and the Accounts desk enter costs. Nobody else can '
              'until you switch it on for that person here. Each switch '
              'stands alone, and none of them shows profit. '
              '$holders login${holders == 1 ? '' : 's'} can work with '
              'costs now.',
              style: AppType.bodySmall(color: cc.textSecondary)),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 560,
        child: me?.department != Department.superAdmin
            ? const Center(child: Text('Only the CEO can open this.'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 260,
                        child: TextField(
                          key: const ValueKey('cost-access-search'),
                          decoration: const InputDecoration(
                              isDense: true,
                              prefixIcon: Icon(Icons.search, size: 18),
                              labelText: 'Search a user'),
                          onChanged: (v) => setState(() => _search = v),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('cost-access-holders'),
                        label: const Text('Only users with access'),
                        selected: _holdersOnly && !_history,
                        onSelected: (v) => setState(() {
                          _holdersOnly = v;
                          _history = false;
                        }),
                      ),
                      FilterChip(
                        key: const ValueKey('cost-access-history'),
                        label: const Text('Change history'),
                        selected: _history,
                        onSelected: (v) => setState(() => _history = v),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Expanded(
                    child: _history
                        ? _historyList()
                        : users.isEmpty
                            ? Center(
                                child: Text('No user matches.',
                                    style: AppType.body(
                                        color: cc.textSecondary)))
                            : ListView.separated(
                                itemCount: users.length,
                                separatorBuilder: (_, _) =>
                                    Divider(height: 1, color: cc.line),
                                itemBuilder: (_, i) => _row(users[i]),
                              ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }

  Widget _row(StaffMember u) {
    final always = holdsAllCostAccess(u);
    return Padding(
      key: ValueKey('cost-access-${u.email}'),
      padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${u.name} · ${u.department.label}'
              '${u.enabled ? '' : ' · login disabled'}',
              style: AppType.body(color: cc.textPrimary)
                  .copyWith(fontWeight: FontWeight.w600)),
          Text(
              always
                  ? '${u.email} · has every cost action by default '
                      '(${u.worksAccounts ? 'Accounts' : 'costing permission'}). '
                      'Tap one to switch it off.'
                  : u.costAccess['custom'] == true
                      ? '${u.email} · set by you: only what is switched on'
                      : u.email,
              style: AppType.bodySmall(color: cc.textTertiary)),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final (id, label, hint) in kCostActions)
                Tooltip(
                  message: hint,
                  child: FilterChip(
                    key: ValueKey('cost-access-${u.email}-$id'),
                    label: Text(label),
                    selected: always || u.costAccess[id] == true,
                    onSelected:
                        _busy.isNotEmpty ? null : (v) => _set(u, id, v),
                  ),
                ),
              if (kCostActions.any((a) => canCost(u, a.$1)))
                TextButton.icon(
                    key: ValueKey('cost-access-${u.email}-revoke-all'),
                    icon: const Icon(Icons.block, size: 16),
                    style: TextButton.styleFrom(foregroundColor: cc.error),
                    onPressed: _busy.isNotEmpty ? null : () => _revokeAll(u),
                    label: const Text('Switch all off')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _historyList() {
    final log = ref.watch(costAccessAuditProvider).value;
    if (log == null) return const Center(child: CircularProgressIndicator());
    if (log.isEmpty) {
      return Center(
          child: Text('No permission has been granted or revoked yet.',
              style: AppType.body(color: cc.textSecondary)));
    }
    String label(Object? id) => kCostActions
        .firstWhere((a) => a.$1 == id, orElse: () => ('', '$id', ''))
        .$2;
    return ListView.separated(
      itemCount: log.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: cc.line),
      itemBuilder: (_, i) {
        final e = log[i];
        final at = DateTime.tryParse('${e['at']}')?.toLocal();
        final when = at == null
            ? ''
            : '${at.toIso8601String().substring(0, 10)} '
                '${at.toIso8601String().substring(11, 16)}';
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in (e['changes'] as List? ?? const []))
                if (c is Map)
                  Text(
                      '${c['granted'] == true ? 'Granted' : 'Revoked'}: '
                      '${label(c['action'])} · ${e['userName']} '
                      '(${e['user']})',
                      style: AppType.body(color: cc.textPrimary)),
              Text('$when · by ${e['byName']} (${e['by']})',
                  style: AppType.bodySmall(color: cc.textTertiary)),
            ],
          ),
        );
      },
    );
  }
}
