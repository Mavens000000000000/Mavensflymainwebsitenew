/// User Management — enterprise account administration.
///
/// There is NO public registration: every account is created here, by
/// the Super Admin/CEO, a System Admin, or a Department Admin who was
/// granted `users.create`. Department Admins can only create users in
/// their own department and can only grant permissions they themselves
/// hold — privilege escalation is impossible by construction.
///
/// New users receive a temporary password and must change it on first
/// login.
library;

import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// Creates the Firebase Auth account without touching the admin's own
/// session (secondary app instance). Returns an error message or null.
Future<String?> createAuthAccount(String email, String password) async {
  FirebaseApp? app;
  try {
    app = await Firebase.initializeApp(
        name: 'mf-user-admin-${DateTime.now().microsecondsSinceEpoch}',
        options: Firebase.app().options);
    final auth = FirebaseAuth.instanceFor(app: app);
    await auth.createUserWithEmailAndPassword(
        email: email, password: password);
    await auth.signOut();
    return null;
  } on FirebaseAuthException catch (e) {
    // Already registered is fine — the staff doc grants/limits access.
    if (e.code == 'email-already-in-use') return null;
    return e.message ?? e.code;
  } catch (e) {
    return '$e';
  } finally {
    await app?.delete();
  }
}

String generateTempPassword() {
  const chars =
      'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  final r = math.Random.secure();
  final body =
      List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
  return 'Mf@$body';
}

class AdminStaffSection extends ConsumerStatefulWidget {
  const AdminStaffSection({super.key});

  @override
  ConsumerState<AdminStaffSection> createState() =>
      _AdminStaffSectionState();
}

class _AdminStaffSectionState extends ConsumerState<AdminStaffSection> {
  String _search = '';

  @override
  Widget build(BuildContext context) {
    final staffAsync = ref.watch(staffListProvider);
    final me = ref.watch(staffSelfProvider).value;
    final isSuper = me?.department == Department.superAdmin;
    final canCreate = isSuper || staffCan(me, 'users.create');
    return AsyncSection<List<StaffMember>>(
      value: staffAsync,
      what: 'the staff list',
      onRetry: () => ref.invalidate(staffListProvider),
      builder: (all) {
        var users = [...all]..sort((a, b) => a.name.compareTo(b.name));
        // Department Admins manage their own department only.
        if (!isSuper && me?.role != StaffRole.systemAdmin.id) {
          users = users
              .where((u) => u.department == me?.department)
              .toList();
        }
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          users = users
              .where((u) =>
                  u.name.toLowerCase().contains(q) ||
                  u.email.toLowerCase().contains(q) ||
                  u.department.label.toLowerCase().contains(q))
              .toList();
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionToolbar(
                title: 'User Management',
                subtitle:
                    'Accounts are created here only — public '
                    'registration is disabled. New users must change '
                    'their temporary password on first login.',
                count: users.length,
                actions: [
                  if (isSuper &&
                      users.any((u) =>
                          // NOT perms.isEmpty: an account deliberately
                          // configured to hold NOTHING (permsConfigured
                          // + empty map — how a departing employee is
                          // parked) must never be silently re-granted
                          // its department's defaults.
                          !u.permsConfigured &&
                          u.perms.isEmpty &&
                          u.department != Department.superAdmin))
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      OutlinedButton.icon(
                        onPressed: () => _applyDepartmentDefaults(
                            context, ref, users),
                        icon:
                            const Icon(Icons.shield_outlined, size: 16),
                        // Same filter as the dialog's pending list —
                        // the label used to count deliberately-emptied
                        // accounts the action would then skip, so the
                        // number on the button never matched the list.
                        label: Text('Apply department defaults ('
                            '${users.where((u) => !u.permsConfigured && u.perms.isEmpty && u.department != Department.superAdmin).length})'),
                      ),
                      const InfoHint(
                          'Accounts with no permission map are treated '
                          'as they were before permissions existed — '
                          'effectively unrestricted. This stamps each '
                          'one with the standard set for its '
                          'department. Accounts an admin deliberately '
                          'emptied are left alone.'),
                    ]),
                  // kDebugMode: this button creates eleven real logins
                  // sharing one password that is written down in the
                  // repository, and docs/OWNER-TODO.md Task 0 asks the
                  // owner to delete exactly those accounts. Shipping the
                  // button that re-creates them, one tap from "Create
                  // User" in the same toolbar, undoes that clean-up by
                  // accident. It cannot exist in a release build.
                  if (isSuper && kDebugMode)
                    OutlinedButton.icon(
                      onPressed: () => _seedTestUsers(context),
                      icon: const Icon(Icons.science_outlined,
                          size: 16),
                      label: const Text('Create test users (dev)'),
                    ),
                  if (canCreate)
                    FilledButton.icon(
                      onPressed: () => _edit(context, null),
                      icon: const Icon(Icons.person_add_alt),
                      label: const Text('Create User'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              ToolbarSearch(
                hint: 'Search name / email / department…',
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: AppSpace.md),
              if (users.isEmpty)
                const SizedBox(
                  height: 260,
                  child: EmptyState(
                    icon: Icons.badge_outlined,
                    title: 'No users yet',
                    message:
                        'Create accounts for every staff member — '
                        'each with a department, role and its own '
                        'permission set.',
                  ),
                )
              else
                for (final u in users)
                  Padding(
                    padding:
                        const EdgeInsets.only(bottom: AppSpace.sm),
                    child: _userTile(u, me, isSuper),
                  ),
            ],
          ),
        );
      },
    );
  }

  Widget _userTile(StaffMember u, StaffMember? me, bool isSuper) {
    final repo = ref.read(adminRepoProvider);
    final role = StaffRole.byId(u.role);
    final canEdit = isSuper || staffCan(me, 'users.edit');
    return AdminPanel(
      child: ListTile(
        onTap: canEdit ? () => _edit(context, u) : null,
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.md, vertical: 4),
        leading: CircleAvatar(
          radius: 21,
          backgroundColor: u.enabled
              ? AppColors.gold100
              : AppColors.mist,
          child: Text(
              (u.name.isNotEmpty ? u.name : u.email)[0].toUpperCase(),
              style: AppType.h3(
                  color: u.enabled
                      ? AppColors.gold700
                      : AppColors.textTertiary)),
        ),
        title: Row(children: [
          Flexible(
              child: Text(u.name.isEmpty ? u.email : u.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.h3().copyWith(fontSize: 15))),
          const SizedBox(width: 8),
          StatusPill(u.department.label, AppColors.ink500),
          const SizedBox(width: 6),
          StatusPill(
              role.label,
              role == StaffRole.systemAdmin
                  ? AppColors.gold600
                  : AppColors.textTertiary),
          if (!u.enabled) ...[
            const SizedBox(width: 6),
            const StatusPill('suspended', AppColors.error),
          ],
          if (u.isTestAccount) ...[
            const SizedBox(width: 6),
            const StatusPill('TEST — dev only', AppColors.error),
          ],
        ]),
        subtitle: Text(
            [
              u.email,
              if (u.jobTitle.isNotEmpty) u.jobTitle,
              if (u.branch.isNotEmpty) u.branch,
              if (u.phone.isNotEmpty)
                '${u.phone}${u.phoneVerified ? ' (verified)' : ''}',
              if (u.reportingManager.isNotEmpty)
                'reports to ${u.reportingManager}',
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.bodySmall()),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (isSuper || staffCan(me, 'users.resetPassword'))
            IconButton(
              tooltip: 'Send password-reset email',
              icon: const Icon(Icons.lock_reset_outlined, size: 18),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                // Success is claimed only on success: the old handler
                // showed "sent" unconditionally, so a network failure
                // or an unknown address read as a delivered email and
                // the operator stopped investigating.
                try {
                  await FirebaseAuth.instance
                      .sendPasswordResetEmail(email: u.email);
                  messenger.showSnackBar(SnackBar(
                      content: Text(
                          'Password-reset email sent to ${u.email}.')));
                } on FirebaseAuthException catch (e) {
                  messenger.showSnackBar(SnackBar(
                      content: Text(e.code == 'user-not-found'
                          ? '${u.email} has no login yet — create the '
                              'user first.'
                          : 'Could not send the reset email: '
                              '${e.message ?? e.code}')));
                } catch (e) {
                  messenger.showSnackBar(SnackBar(
                      content:
                          Text('Could not send the reset email: $e')));
                }
              },
            ),
          if (isSuper || staffCan(me, 'users.suspend'))
            IconButton(
              tooltip: u.enabled ? 'Suspend' : 'Activate',
              icon: Icon(
                  u.enabled
                      ? Icons.toggle_on_outlined
                      : Icons.toggle_off_outlined,
                  size: 20,
                  color: u.enabled
                      ? AppColors.success
                      : AppColors.textTertiary),
              onPressed: () => repo.saveDoc(
                  'staff', u.email, {'enabled': !u.enabled},
                  logAs:
                      '${u.email} ${u.enabled ? 'suspended' : 'activated'}'),
            ),
          if (isSuper)
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline,
                  size: 18, color: AppColors.error),
              onPressed: () async {
                final ok = await confirmDialog(context,
                    title: 'Delete ${u.email}?',
                    message:
                        'The account loses all access immediately. '
                        'The Firebase Auth login should also be '
                        'removed from the Firebase console.');
                if (!ok || !mounted) return;
                await runGuarded(
                    context, () => repo.deleteStaff(u.email),
                    success: '${u.email} removed.');
              },
            ),
        ]),
      ),
    );
  }

  void _edit(BuildContext context, StaffMember? existing) {
    showDialog<void>(
        context: context,
        builder: (_) => _UserEditor(existing: existing));
  }

  /// DEVELOPMENT ONLY — creates one clearly-marked test login per
  /// department plus a System Admin. (The original dev accounts were
  /// deleted on 2026-08-12; this button mints fresh ones if ever needed.)
  /// Writes each department's default permission map onto every staff
  /// document that has none.
  ///
  /// This is the migration that lets the server-side check tighten. Until
  /// an account has an explicit map, both staffCan() and firestore.rules'
  /// hasPerm() fall back to "treat them as they were treated yesterday" —
  /// which is what stops a rules deploy signing the whole team out, and
  /// which is also a door that should not stay open. Once every account
  /// carries a real map, the fallback stops matching anything and goes
  /// inert on its own. No second deploy, no flag to remember.
  ///
  /// Super admins are skipped: they hold everything unconditionally and
  /// writing them a map would only make that look negotiable.
  Future<void> _applyDepartmentDefaults(
    BuildContext context,
    WidgetRef ref,
    List<StaffMember> users,
  ) async {
    final pending = users
        .where((u) =>
            !u.permsConfigured &&
            u.perms.isEmpty &&
            u.department != Department.superAdmin)
        .toList();
    if (pending.isEmpty) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apply department defaults'),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(
              '${pending.length} account(s) have no permissions set, so '
              'they are currently treated as if they may do anything. '
              'This gives each one the standard set for its department.',
            ),
            const SizedBox(height: AppSpace.md),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final u in pending)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '· ${u.name.isEmpty ? u.email : u.name} — '
                          '${u.department.label}: '
                          '${defaultPermsFor(u.department).length} '
                          'permission(s)',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpace.md),
            const Text(
              'You can still adjust any individual afterwards. Nobody '
              'is signed out by this.',
              style: TextStyle(fontSize: 12),
            ),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text('Apply to ${pending.length}')),
        ],
      ),
    );
    if (go != true) return;

    var done = 0;
    for (final u in pending) {
      try {
        await ref.read(adminRepoProvider).saveDoc(
              'staff',
              u.email,
              {'perms': defaultPermsFor(u.department), 'permsConfigured': true},
              logAs: 'Applied ${u.department.label} default permissions '
                  'to ${u.email}',
            );
        done++;
      } catch (_) {
        // Keep going: one failed write must not leave the rest without
        // a map, which is the state this is here to end.
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(done == pending.length
            ? 'Applied defaults to $done account(s).'
            : 'Applied to $done of ${pending.length}. Re-run for the rest.'),
      ));
    }
  }

  Future<void> _seedTestUsers(BuildContext context) async {
    final ok = await confirmDialog(context,
        title: 'Create development test users?',
        message:
            'One clearly-marked TEST account per department will be '
            'created (see docs/TESTING_CREDENTIALS.md for the list). '
            'Remove them before going live.',
        confirmLabel: 'Create test users',
        destructive: false);
    if (!ok || !context.mounted) return;
    const password = 'MavensFly@Test2026';
    final repo = ref.read(adminRepoProvider);
    final me = ref.read(staffSelfProvider).value;
    var created = 0;
    final failures = <String>[];
    Future<void> make(String email, String name, Department dept,
        String role, List<String> profile) async {
      final err = await createAuthAccount(email, password);
      if (err != null) {
        failures.add('$email — $err');
        return;
      }
      await repo.saveStaff(StaffMember(
        email: email,
        name: name,
        department: dept,
        role: role,
        perms: {for (final p in profile) p: true},
        mustChangePassword: false, // test accounts keep the shared pwd
        createdBy: me?.email ?? '',
        isTestAccount: true,
      ));
      created++;
    }

    await make('sysadmin.test@mavensfly.dev', 'TEST System Admin',
        Department.sales, StaffRole.systemAdmin.id, const []);
    for (final d in Department.values) {
      if (d == Department.superAdmin) continue;
      await make(
          '${d.id.toLowerCase()}.test@mavensfly.dev',
          'TEST ${d.label}',
          d,
          StaffRole.deptAdmin.id,
          kPermissionProfiles['departmentAdmin']!.$2);
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(failures.isEmpty
            ? '$created test users created. Shared password: $password'
            : '$created created; failed: ${failures.join('; ')}')));
  }
}

class _UserEditor extends ConsumerStatefulWidget {
  const _UserEditor({this.existing});

  final StaffMember? existing;

  @override
  ConsumerState<_UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends ConsumerState<_UserEditor> {
  StaffMember? get e => widget.existing;

  late final _name = TextEditingController(text: e?.name);
  late final _email = TextEditingController(text: e?.email);
  late final _phone = TextEditingController(text: e?.phone);
  late final _jobTitle = TextEditingController(text: e?.jobTitle);
  late final _branch = TextEditingController(text: e?.branch);
  late final _manager =
      TextEditingController(text: e?.reportingManager);
  late final _password =
      TextEditingController(text: generateTempPassword());
  late Department _dept = e?.department ?? Department.sales;
  late String _role = e?.role ?? StaffRole.staff.id;
  late bool _phoneVerified = e?.phoneVerified ?? false;
  late bool _enabled = e?.enabled ?? true;
  late final Map<String, bool> _perms = {...e?.perms ?? const {}};
  String? _profile;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final isSuper = me?.department == Department.superAdmin;
    final isSystemAdmin =
        isSuper || me?.role == StaffRole.systemAdmin.id;
    // Delegated administration: dept admins stay inside their own
    // department and can only grant permissions they hold themselves.
    final lockDept = !isSystemAdmin;
    if (lockDept && me != null) _dept = me.department;
    bool grantable(String perm) =>
        isSystemAdmin || staffCan(me, perm);

    return AlertDialog(
      title: Text(e == null ? 'Create User' : 'Edit ${e!.email}'),
      content: SizedBox(
        width: dialogWidth(context, 640),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                          labelText: 'Full name *')),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextField(
                      controller: _email,
                      enabled: e == null,
                      decoration: const InputDecoration(
                          labelText: 'Email *')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _phone,
                      decoration: const InputDecoration(
                          labelText: 'Mobile number')),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextField(
                      controller: _jobTitle,
                      decoration: const InputDecoration(
                          labelText: 'Job title')),
                ),
              ]),
              const SizedBox(height: AppSpace.sm),
              // WhatsApp routing gate: the delivery server only ever
              // messages VERIFIED numbers. Without this switch every
              // departmental WhatsApp fell back to the CEO number alone.
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _phoneVerified,
                onChanged: (v) => setState(() => _phoneVerified = v),
                title: Text('Verified mobile — receives WhatsApp '
                    'notifications for their department'),
                subtitle: Text(
                    'Turn on only after confirming the number above is '
                    'this person\'s own WhatsApp.',
                    style: AppType.bodySmall(
                        color: AppColors.textTertiary)),
              ),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: TextField(
                      controller: _branch,
                      decoration: const InputDecoration(
                          labelText: 'Branch / office')),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: TextField(
                      controller: _manager,
                      decoration: const InputDecoration(
                          labelText: 'Reporting manager (email)')),
                ),
              ]),
              const SizedBox(height: AppSpace.md),
              Row(children: [
                Expanded(
                  child: DropdownButtonFormField<Department>(
                    initialValue: _dept,
                    decoration: const InputDecoration(
                        labelText: 'Department'),
                    items: [
                      for (final d in Department.values)
                        if (d != Department.superAdmin &&
                            (!lockDept || d == me?.department))
                          DropdownMenuItem(
                              value: d, child: Text(d.label)),
                    ],
                    onChanged: lockDept
                        ? null
                        : (v) => setState(
                            () => _dept = v ?? Department.sales),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _role,
                    decoration:
                        const InputDecoration(labelText: 'Role'),
                    items: [
                      for (final r in StaffRole.values)
                        // Only system admins can mint system admins —
                        // but when the EDITED user already is one, the
                        // item must exist (disabled below) or the
                        // dropdown asserts on a value not in its items
                        // and the editor crashes on open.
                        if (r != StaffRole.systemAdmin ||
                            isSystemAdmin ||
                            _role == StaffRole.systemAdmin.id)
                          DropdownMenuItem(
                              value: r.id,
                              enabled: r != StaffRole.systemAdmin ||
                                  isSystemAdmin,
                              child: Text(r.label)),
                    ],
                    onChanged: (v) =>
                        setState(() => _role = v ?? 'staff'),
                  ),
                ),
                const SizedBox(width: AppSpace.sm),
                SizedBox(
                  width: 120,
                  child: SwitchListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('Active', style: AppType.bodySmall()),
                    value: _enabled,
                    onChanged: (v) => setState(() => _enabled = v),
                  ),
                ),
              ]),
              if (e == null) ...[
                const SizedBox(height: AppSpace.md),
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _password,
                      decoration: const InputDecoration(
                          labelText:
                              'Temporary password (user must change '
                              'it on first login)'),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Generate new',
                    icon: const Icon(Icons.casino_outlined, size: 18),
                    onPressed: () => setState(() =>
                        _password.text = generateTempPassword()),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    onPressed: () => Clipboard.setData(
                        ClipboardData(text: _password.text)),
                  ),
                ]),
              ],
              const SizedBox(height: AppSpace.lg),
              Text('PERMISSION PROFILE',
                  style: AppType.eyebrow(color: AppColors.gold600)),
              const SizedBox(height: AppSpace.sm),
              DropdownButtonFormField<String>(
                initialValue: _profile,
                decoration: const InputDecoration(
                    labelText:
                        'Apply a preset, then fine-tune below'),
                items: [
                  for (final p in kPermissionProfiles.entries)
                    DropdownMenuItem(
                        value: p.key, child: Text(p.value.$1)),
                ],
                onChanged: (key) => setState(() {
                  _profile = key;
                  _perms.clear();
                  for (final perm
                      in kPermissionProfiles[key]!.$2) {
                    if (grantable(perm)) _perms[perm] = true;
                  }
                }),
              ),
              const SizedBox(height: AppSpace.md),
              for (final module in kPermCatalog) ...[
                Padding(
                  padding: const EdgeInsets.only(
                      top: AppSpace.sm, bottom: 4),
                  child: Text(module.label.toUpperCase(),
                      style: AppType.eyebrow(
                              color: AppColors.textTertiary)
                          .copyWith(fontSize: 9)),
                ),
                Wrap(spacing: 4, runSpacing: 4, children: [
                  for (final (action, label) in module.actions)
                    Builder(builder: (context) {
                      final perm = '${module.id}.$action';
                      final allowed = grantable(perm);
                      return FilterChip(
                        label: Text(label,
                            style: AppType.bodySmall().copyWith(
                                fontSize: 11,
                                color: allowed
                                    ? AppColors.textPrimary
                                    : AppColors.textTertiary)),
                        selected: _perms[perm] ?? false,
                        visualDensity: VisualDensity.compact,
                        selectedColor: AppColors.gold100,
                        onSelected: allowed
                            ? (v) =>
                                setState(() => _perms[perm] = v)
                            : null,
                      );
                    }),
                ]),
              ],
              if (!isSystemAdmin)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                      'You can only grant permissions you hold '
                      'yourself, inside your own department.',
                      style: AppType.bodySmall(
                          color: AppColors.textTertiary)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _busy ? null : () => _save(context, me),
          child: Text(_busy
              ? 'Creating…'
              : (e == null ? 'Create user' : 'Save changes')),
        ),
      ],
    );
  }

  Future<void> _save(BuildContext context, StaffMember? me) async {
    final email = _email.text.trim().toLowerCase();
    if (_name.text.trim().isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Enter a full name and a valid email.')));
      return;
    }
    setState(() => _busy = true);
    try {
      if (e == null) {
        if (_password.text.length < 8) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
              content: Text(
                  'Temporary password must be at least 8 '
                  'characters.')));
          return;
        }
        final err = await createAuthAccount(email, _password.text);
        if (err != null) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('Could not create the login: $err')));
          }
          return;
        }
      }
      await ref.read(adminRepoProvider).saveStaff(StaffMember(
            email: email,
            name: _name.text.trim(),
            department: _dept,
            enabled: _enabled,
            createdAt: e?.createdAt,
            phone: _phone.text.trim(),
            jobTitle: _jobTitle.text.trim(),
            branch: _branch.text.trim(),
            reportingManager: _manager.text.trim(),
            role: _role,
            perms: {
              for (final entry in _perms.entries)
                if (entry.value) entry.key: true
            },
            // A human has now decided what this account holds, even if
            // the answer is "nothing". Without this marker an empty map
            // is indistinguishable from an account nobody has configured
            // yet — and the server treats the latter as "allow", so
            // locking someone down to nothing granted them everything.
            permsConfigured: true,
            mustChangePassword:
                e == null ? true : e!.mustChangePassword,
            phoneVerified: _phoneVerified,
            photoData: e?.photoData,
            createdBy: e?.createdBy.isNotEmpty == true
                ? e!.createdBy
                : (me?.email ?? ''),
            isTestAccount: e?.isTestAccount ?? false,
          ));
      if (context.mounted) {
        Navigator.pop(context);
        if (e == null) {
          showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('User created'),
              content: SelectableText(
                  'Share these credentials securely with the new '
                  'user:\n\nEmail: $email\nTemporary password: '
                  '${_password.text}\n\nThey must change the password '
                  'on first login.'),
              actions: [
                TextButton(
                  onPressed: () => Clipboard.setData(ClipboardData(
                      text:
                          'Email: $email\nTemporary password: ${_password.text}')),
                  child: const Text('Copy'),
                ),
                FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done')),
              ],
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
