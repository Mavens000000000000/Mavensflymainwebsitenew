import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';

/// Super-admin only: department staff management. Flow: whitelist an email
/// here → staff member opens /admin → "Create the admin account" with that
/// email and their own password → access activates with department scope.
class AdminStaffSection extends ConsumerWidget {
  const AdminStaffSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final staff = ref.watch(staffListProvider);
    final repo = ref.read(adminRepoProvider);
    return Padding(
      padding: const EdgeInsets.all(AppSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text('Staff & Departments', style: AppType.h2()),
            const Spacer(),
            FilledButton.icon(
              onPressed: () => _edit(context, repo, null),
              icon: const Icon(Icons.person_add_alt),
              label: const Text('Add staff'),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              'Whitelist an email + department. The staff member then opens '
              '/admin and creates their own password with that email. Each '
              'department sees only its own leads and sections.',
              style: AppType.bodySmall()),
          const SizedBox(height: AppSpace.md),
          Expanded(
            child: staff.when(
              loading: () =>
                  const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('$e')),
              data: (list) => list.isEmpty
                  ? Center(
                      child: Text('No staff yet.',
                          style: AppType.body()))
                  : ListView.separated(
                      itemCount: list.length,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: 6),
                      itemBuilder: (context, i) {
                        final s = list[i];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: s.enabled
                                  ? AppColors.ink100
                                  : AppColors.mist,
                              child: Text(
                                  s.name.isEmpty
                                      ? '?'
                                      : s.name[0].toUpperCase(),
                                  style: AppType.h3(
                                      color: AppColors.ink800)),
                            ),
                            title: Text(s.name,
                                style: AppType.h3()
                                    .copyWith(fontSize: 15)),
                            subtitle: Text(
                                '${s.email} · ${s.department.label}'
                                '${s.enabled ? '' : ' · DISABLED'}',
                                style: AppType.bodySmall()),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Switch(
                                  value: s.enabled,
                                  activeThumbColor: AppColors.gold600,
                                  onChanged: (v) => repo.saveStaff(
                                      StaffMember(
                                          email: s.email,
                                          name: s.name,
                                          department: s.department,
                                          enabled: v,
                                          createdAt: s.createdAt)),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      _edit(context, repo, s),
                                  icon: const Icon(Icons.edit_outlined,
                                      size: 18),
                                ),
                                IconButton(
                                  onPressed: () =>
                                      repo.deleteStaff(s.email),
                                  icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                      color: AppColors.error),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _edit(
      BuildContext context, AdminRepo repo, StaffMember? existing) async {
    final email = TextEditingController(text: existing?.email);
    final name = TextEditingController(text: existing?.name);
    var dept = existing?.department ?? Department.umrah;
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title:
            Text(existing == null ? 'Add Staff Member' : 'Edit Staff'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: email,
              enabled: existing == null,
              decoration:
                  const InputDecoration(labelText: 'Staff email'),
            ),
            const SizedBox(height: AppSpace.md),
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: AppSpace.md),
            StatefulBuilder(
              builder: (context, setLocal) =>
                  DropdownButtonFormField<Department>(
                initialValue: dept,
                decoration:
                    const InputDecoration(labelText: 'Department'),
                items: [
                  for (final d in Department.values)
                    if (d != Department.superAdmin)
                      DropdownMenuItem(value: d, child: Text(d.label)),
                ],
                onChanged: (v) => setLocal(() => dept = v ?? dept),
              ),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final e = email.text.trim().toLowerCase();
              if (e.isEmpty || !e.contains('@')) return;
              await repo.saveStaff(StaffMember(
                email: e,
                name: name.text.trim(),
                department: dept,
                enabled: existing?.enabled ?? true,
                createdAt: existing?.createdAt,
              ));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
