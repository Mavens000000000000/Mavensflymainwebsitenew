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

import '../../core/utils/app_messenger.dart' show showRootSnack;
import '../../core/debug/mobile_before.dart';
import '../../data/server_status.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/utils/phone.dart';
import '../../data/api_base.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import '../../data/models/permissions.dart';
import 'portal/department_portal.dart' show kOperationsDesks;
import 'admin_providers.dart';
import 'cost_access.dart';
import 'widgets/admin_responsive.dart';
import 'widgets/admin_ui.dart';

/// Creates the Firebase Auth account without touching the admin's own
/// session (secondary app instance). Returns an error message or null.
/// Sets [email]'s login to [password] on the server: creates the login
/// when there is none, replaces the password when there is, and marks
/// the address verified so the account can open its screens. The staff
/// record must already be saved. Null on success, else what to tell
/// the operator.
Future<String?> createAuthAccount(String email, String password) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) return 'Sign in again.';
  try {
    final token = await user.getIdToken() ?? '';
    final r = await http
        .post(
          Uri.parse('$kApiBase/admin/staff-login'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: json.encode({'email': email, 'password': password}),
        )
        .timeout(const Duration(seconds: 30));
    if (r.statusCode == 200) return null;
    var said = '';
    try {
      said = '${(json.decode(r.body) as Map)['error'] ?? ''}';
    } catch (_) {}
    noteGatewayStatus(r.statusCode);
    return switch (r.statusCode) {
      401 => 'Sign in again.',
      403 => 'Your account is not allowed to set this login.',
      400 || 404 when said.isNotEmpty => said,
      _ => 'The server could not set the password. Try again.',
    };
  } catch (_) {
    noteServerUnreachable();
    return 'Could not reach the server. Check your connection and try again.';
  }
}

String generateTempPassword() {
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghjkmnpqrstuvwxyz23456789';
  final r = math.Random.secure();
  final body = List.generate(8, (_) => chars[r.nextInt(chars.length)]).join();
  return 'Mf@$body';
}

class AdminStaffSection extends ConsumerStatefulWidget {
  const AdminStaffSection({super.key});

  @override
  ConsumerState<AdminStaffSection> createState() => _AdminStaffSectionState();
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
          users = users.where((u) => u.department == me?.department).toList();
        }
        if (_search.isNotEmpty) {
          final q = _search.toLowerCase();
          users = users
              .where(
                (u) =>
                    u.name.toLowerCase().contains(q) ||
                    u.email.toLowerCase().contains(q) ||
                    u.department.label.toLowerCase().contains(q),
              )
              .toList();
        }
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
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
                  if (isSuper)
                    OutlinedButton.icon(
                      key: const ValueKey('open-cost-access'),
                      onPressed: () => showCostAccess(context),
                      icon: const Icon(Icons.price_change_outlined, size: 16),
                      label: const Text('Cost entry permissions'),
                    ),
                  if (isSuper &&
                      users.any(
                        (u) =>
                            // NOT perms.isEmpty: an account deliberately
                            // configured to hold NOTHING (permsConfigured
                            // + empty map — how a departing employee is
                            // parked) must never be silently re-granted
                            // its department's defaults.
                            !u.permsConfigured &&
                            u.perms.isEmpty &&
                            u.department != Department.superAdmin,
                      ))
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () =>
                              _applyDepartmentDefaults(context, ref, users),
                          icon: const Icon(Icons.shield_outlined, size: 16),
                          // Same filter as the dialog's pending list —
                          // the label used to count deliberately-emptied
                          // accounts the action would then skip, so the
                          // number on the button never matched the list.
                          label: Text(
                            'Apply department defaults ('
                            '${users.where((u) => !u.permsConfigured && u.perms.isEmpty && u.department != Department.superAdmin).length})',
                          ),
                        ),
                        const InfoHint(
                          'Accounts with no permission map are treated '
                          'as they were before permissions existed — '
                          'effectively unrestricted. This stamps each '
                          'one with the standard set for its '
                          'department. Accounts an admin deliberately '
                          'emptied are left alone.',
                        ),
                      ],
                    ),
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
                      icon: const Icon(Icons.science_outlined, size: 16),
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
                    padding: const EdgeInsets.only(bottom: AppSpace.sm),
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
    // The owner's own record: it has no role to show and is never
    // suspended, deleted or given a password from this screen. Nobody
    // suspends or deletes the account they are signed in on either.
    final owner = u.department == Department.superAdmin;
    final self = u.email == me?.email;
    // The console's own narrow breakpoint (640): at 600–640 the laptop
    // row (name, pills, five icon actions) overflowed by up to 42 px.
    final phone = !kMobileBefore && context.isNarrow;
    final pills = <Widget>[
      StatusPill(u.department.label, cc.ink500),
      if (!owner) ...[
        StatusPill(
          role.label,
          role == StaffRole.systemAdmin ? cc.gold600 : cc.textTertiary,
        ),
      ],
      if (self) ...[StatusPill('You', cc.success)],
      if (!u.enabled) ...[StatusPill('suspended', cc.error)],
      if (u.isTestAccount) ...[StatusPill('TEST — dev only', cc.error)],
    ];
    final details = Text(
      [
        u.email,
        if (u.jobTitle.isNotEmpty) u.jobTitle,
        if (u.branch.isNotEmpty) u.branch,
        if (u.phone.isNotEmpty)
          '${u.phone}${u.phoneVerified ? ' (verified)' : ''}',
        if (u.reportingManager.isNotEmpty) 'reports to ${u.reportingManager}',
      ].join(' · '),
      // On a phone the line (address, title, phone, manager) wraps
      // instead of cutting the phone number off.
      maxLines: phone ? 4 : 1,
      overflow: TextOverflow.ellipsis,
      style: AppType.bodySmall(),
    );
    return AdminPanel(
      child: ListTile(
        onTap: canEdit ? () => _edit(context, u) : null,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpace.md,
          vertical: 4,
        ),
        leading: CircleAvatar(
          radius: 21,
          backgroundColor: u.enabled ? cc.gold100 : cc.mist,
          child: Text(
            (u.name.isNotEmpty ? u.name : u.email)[0].toUpperCase(),
            style: AppType.h3(color: u.enabled ? cc.gold700 : cc.textTertiary),
          ),
        ),
        title: phone
            ? Text(
                u.name.isEmpty ? u.email : u.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.h3().copyWith(fontSize: 15),
              )
            // A Wrap: a long name with three pills falls onto a second
            // line instead of overflowing beside the actions.
            : Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    u.name.isEmpty ? u.email : u.name,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3().copyWith(fontSize: 15),
                  ),
                  ...pills,
                ],
              ),
        subtitle: phone
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  details,
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, runSpacing: 4, children: pills),
                ],
              )
            : details,
        trailing: RowActions([
          if (canEdit)
            RowAction(
              'Edit user',
              Icons.edit_outlined,
              () => _edit(context, u),
              id: 'staff-edit-${u.email}',
              iconSize: 18,
            ),
          if (!owner && (isSuper || staffCan(me, 'users.resetPassword')))
            RowAction(
              'Set a temporary password',
              Icons.key_outlined,
              () => showDialog<void>(
                context: context,
                builder: (_) => _SetPassword(email: u.email),
              ),
              id: 'staff-set-password-${u.email}',
              iconSize: 18,
            ),
          if (isSuper || staffCan(me, 'users.resetPassword'))
            RowAction(
              'Send password-reset email',
              Icons.lock_reset_outlined,
              () async {
                final messenger = ScaffoldMessenger.of(context);
                // Success is claimed only on success: the old handler
                // showed "sent" unconditionally, so a network failure
                // or an unknown address read as a delivered email and
                // the operator stopped investigating.
                try {
                  await FirebaseAuth.instance.sendPasswordResetEmail(
                    email: u.email,
                  );
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Password-reset email sent to ${u.email}.'),
                    ),
                  );
                } on FirebaseAuthException catch (e) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        e.code == 'user-not-found'
                            ? '${u.email} has no login yet — create the '
                                  'user first.'
                            : 'Could not send the reset email: '
                                  '${e.message ?? e.code}',
                      ),
                    ),
                  );
                } catch (e) {
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Could not send the reset email: $e'),
                    ),
                  );
                }
              },
              iconSize: 18,
            ),
          if (!owner && !self && (isSuper || staffCan(me, 'users.suspend')))
            RowAction(
              u.enabled ? 'Suspend' : 'Activate',
              u.enabled ? Icons.toggle_on_outlined : Icons.toggle_off_outlined,
              () => repo.saveDoc('staff', u.email, {
                'enabled': !u.enabled,
              }, logAs: '${u.email} ${u.enabled ? 'suspended' : 'activated'}'),
              color: u.enabled ? cc.success : cc.textTertiary,
              iconSize: 20,
            ),
          if (isSuper && !owner && !self)
            RowAction(
              'Delete',
              Icons.delete_outline,
              () async {
                final ok = await confirmDialog(
                  context,
                  title: 'Delete ${u.email}?',
                  message:
                      'The account loses all access immediately. '
                      'The Firebase Auth login should also be '
                      'removed from the Firebase console.',
                );
                if (!ok || !mounted) return;
                await runGuarded(
                  context,
                  () => repo.deleteStaff(u.email),
                  success: '${u.email} removed.',
                );
              },
              color: cc.error,
              iconSize: 18,
            ),
        ]),
      ),
    );
  }

  void _edit(BuildContext context, StaffMember? existing) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _UserEditor(existing: existing),
    );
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
        .where(
          (u) =>
              !u.permsConfigured &&
              u.perms.isEmpty &&
              u.department != Department.superAdmin,
        )
        .toList();
    if (pending.isEmpty) return;

    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Apply department defaults'),
        content: SizedBox(
          width: dialogWidth(context, 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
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
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('Apply to ${pending.length}'),
          ),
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
          logAs:
              'Applied ${u.department.label} default permissions '
              'to ${u.email}',
        );
        done++;
      } catch (_) {
        // Keep going: one failed write must not leave the rest without
        // a map, which is the state this is here to end.
      }
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            done == pending.length
                ? 'Applied defaults to $done account(s).'
                : 'Applied to $done of ${pending.length}. Re-run for the rest.',
          ),
        ),
      );
    }
  }

  Future<void> _seedTestUsers(BuildContext context) async {
    final ok = await confirmDialog(
      context,
      title: 'Create development test users?',
      message:
          'One clearly-marked TEST account per department will be '
          'created (see docs/TESTING_CREDENTIALS.md for the list). '
          'Remove them before going live.',
      confirmLabel: 'Create test users',
      destructive: false,
    );
    if (!ok || !context.mounted) return;
    const password = 'MavensFly@Test2026';
    final repo = ref.read(adminRepoProvider);
    final me = ref.read(staffSelfProvider).value;
    var created = 0;
    final failures = <String>[];
    Future<void> make(
      String email,
      String name,
      Department dept,
      String role,
      List<String> profile,
    ) async {
      await repo.saveStaff(
        StaffMember(
          email: email,
          name: name,
          department: dept,
          role: role,
          perms: {for (final p in profile) p: true},
          mustChangePassword: false, // test accounts keep the shared pwd
          createdBy: me?.email ?? '',
          isTestAccount: true,
        ),
      );
      final err = await createAuthAccount(email, password);
      if (err != null) {
        failures.add('$email — $err');
        return;
      }
      created++;
    }

    await make(
      'sysadmin.test@mavensfly.dev',
      'TEST System Admin',
      Department.sales,
      StaffRole.systemAdmin.id,
      const [],
    );
    for (final d in Department.values) {
      if (d == Department.superAdmin) continue;
      await make(
        '${d.id.toLowerCase()}.test@mavensfly.dev',
        'TEST ${d.label}',
        d,
        StaffRole.deptAdmin.id,
        recommendedPerms(d, StaffRole.deptAdmin.id),
      );
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failures.isEmpty
              ? '$created test users created. Shared password: $password'
              : '$created created; failed: ${failures.join('; ')}',
        ),
      ),
    );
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
  late final _manager = TextEditingController(text: e?.reportingManager);
  late final _password = TextEditingController(text: generateTempPassword());
  late Department _dept = e?.department ?? Department.sales;
  late String _role = e?.role ?? StaffRole.staff.id;
  late bool _phoneVerified = e?.phoneVerified ?? false;

  /// What the mobile field currently holds, checked. Read by the field's
  /// own error text and by the verified switch, so the two cannot
  /// disagree about whether there is a number.
  PhoneCheck get _phoneCheck => checkPhone(_phone.text);
  late bool _enabled = e?.enabled ?? true;
  late final Map<String, bool> _perms = {...e?.perms ?? const {}};

  /// False while the ticks still follow the department and role; a
  /// hand-ticked box, or a saved map, makes them the editor's own.
  late bool _custom = e?.perms.isNotEmpty ?? false;
  bool _seeded = false;
  bool _busy = false;

  void _recommend(bool Function(String) grantable) {
    _perms
      ..clear()
      ..addAll({
        for (final p in recommendedPerms(_dept, _role))
          if (grantable(p)) p: true,
      });
    _custom = false;
  }

  Widget _section(String title, String hint) => Padding(
    padding: const EdgeInsets.only(top: AppSpace.md, bottom: AppSpace.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: AppType.eyebrow(
            color: cc.textSecondary,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
        if (hint.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(hint, style: AppType.bodySmall(color: cc.textTertiary)),
          ),
      ],
    ),
  );

  Widget _module(PermModule module, bool Function(String) grantable) {
    final on = module.actions
        .where((a) => _perms['${module.id}.${a.$1}'] ?? false)
        .length;
    return Container(
      key: ValueKey('perm-module-${module.id}'),
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      padding: const EdgeInsets.all(AppSpace.smd),
      decoration: BoxDecoration(
        color: on > 0 ? cc.surface : cc.paper,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  module.label,
                  style: AppType.body(
                    color: cc.textPrimary,
                  ).copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              Text(
                on == 0 ? 'No access' : '$on of ${module.actions.length}',
                style: AppType.bodySmall(
                  color: on == 0 ? cc.textTertiary : cc.success,
                ).copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (action, label) in module.actions)
                _permChip('${module.id}.$action', label, grantable),
            ],
          ),
        ],
      ),
    );
  }

  Widget _permChip(String perm, String label, bool Function(String) grantable) {
    final allowed = grantable(perm);
    final needs = permRequires(perm);
    final dependents = permDependents(perm);
    return FilterChip(
      label: Text(
        label,
        style: AppType.bodySmall().copyWith(
          fontSize: 12,
          color: allowed ? cc.textPrimary : cc.textTertiary,
        ),
      ),
      selected: _perms[perm] ?? false,
      visualDensity: VisualDensity.compact,
      selectedColor: cc.gold100,
      onSelected: allowed
          ? (v) => setState(() {
              _custom = true;
              _perms[perm] = v;
              // Grant the prerequisite rather than refusing: making
              // the grantor hunt for a second box is how it is missed.
              if (v && needs != null) _perms[needs] = true;
              // Removing a read right removes what it was holding up.
              if (!v) {
                for (final d in dependents) {
                  _perms[d] = false;
                }
              }
            })
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(staffSelfProvider).value;
    final isSuper = me?.department == Department.superAdmin;
    final isSystemAdmin = isSuper || me?.role == StaffRole.systemAdmin.id;
    // Delegated administration: dept admins stay inside their own
    // department and can only grant permissions they hold themselves.
    // Owner decision 2026-12-16: permissions, role and department are
    // the CEO's alone (firestore.rules refuses anyone else). A manager
    // may still open an account, which starts on its department's
    // defaults, and suspend one.
    final lockDept = !isSystemAdmin || (!isSuper && e != null);
    if (!isSystemAdmin && me != null) _dept = me.department;
    bool grantable(String perm) => isSuper;
    // A new account, or one saved with no map, starts on what its
    // department and role need: the ticks show what it will really hold.
    if (!_seeded && me != null) {
      _seeded = true;
      if (!_custom) _recommend((_) => true);
    }
    final everything = _role == StaffRole.systemAdmin.id;
    final recommended = recommendedPerms(_dept, _role).toSet();
    bool inUse(PermModule m) => m.actions.any(
      (a) =>
          (_perms['${m.id}.${a.$1}'] ?? false) ||
          recommended.contains('${m.id}.${a.$1}'),
    );
    int held(PermModule m) =>
        m.actions.where((a) => recommended.contains('${m.id}.${a.$1}')).length;
    // The areas the role works in most come first.
    final mine = [
      for (final m in kPermCatalog)
        if (inUse(m)) m,
    ]..sort((a, b) => held(b).compareTo(held(a)));
    final others = [
      for (final m in kPermCatalog)
        if (!inUse(m)) m,
    ];

    return AlertDialog(
      title: Text(e == null ? 'Create User' : 'Edit ${e!.email}'),
      content: SizedBox(
        width: dialogWidth(context, 760),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _section('Person', ''),
              AdaptiveRow(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      decoration: const InputDecoration(
                        labelText: 'Full name *',
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _email,
                      enabled: e == null,
                      decoration: const InputDecoration(labelText: 'Email *'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _phone,
                      keyboardType: TextInputType.phone,
                      // Re-checked on every keystroke so the state of
                      // the verified switch below can never disagree
                      // with the number above it.
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: 'Mobile number',
                        errorText: phoneFieldError(_phone.text),
                        errorMaxLines: 3,
                        helperText: _phoneCheck.wasNormalised
                            ? 'Will be saved as ${_phoneCheck.e164}'
                            : null,
                        helperMaxLines: 2,
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _jobTitle,
                      decoration: const InputDecoration(labelText: 'Job title'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.sm),
              // WhatsApp routing gate: the delivery server only ever
              // messages VERIFIED numbers. Without this switch every
              // departmental WhatsApp fell back to the CEO number alone.
              //
              // ── IT CANNOT OUTLIVE THE NUMBER ──────────────────────
              //
              // On production, Areeba's record had this ON with the
              // mobile field EMPTY. The record asserted a verified
              // WhatsApp for somebody who had no number at all, which
              // reads as "she is reachable" to every report and every
              // send path that trusts the flag. The switch's own helper
              // text said "confirm the number above" and there was no
              // number above.
              //
              // Now the control is dead unless the field holds a
              // deliverable number, and `_save` forces the flag off
              // regardless — the UI is the courtesy, the save is the
              // rule.
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _phoneVerified && _phoneCheck.isValid,
                onChanged: _phoneCheck.isValid
                    ? (v) => setState(() => _phoneVerified = v)
                    : null,
                title: Text(
                  'Verified mobile — receives WhatsApp '
                  'notifications for their department',
                ),
                subtitle: Text(
                  _phoneCheck.isValid
                      ? 'Turn on only after confirming the number '
                            'above is this person\'s own WhatsApp.'
                      : _phone.text.trim().isEmpty
                      ? 'Add a mobile number above to turn this on.'
                      : 'The number above cannot receive WhatsApp. '
                            'Correct it to turn this on.',
                  style: AppType.bodySmall(
                    color: _phoneCheck.isValid || _phone.text.trim().isEmpty
                        ? cc.textTertiary
                        : cc.warning,
                  ),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              AdaptiveRow(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _branch,
                      decoration: const InputDecoration(
                        labelText: 'Branch / office',
                      ),
                    ),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _manager,
                      decoration: const InputDecoration(
                        labelText: 'Reporting manager (email)',
                      ),
                    ),
                  ),
                ],
              ),
              _section(
                'Department and role',
                'These decide which screens the person works in.',
              ),
              if (kOperationsDesks.contains(_dept)) ...[
                DropdownButtonFormField<Department>(
                  key: const ValueKey('staff-desk'),
                  initialValue: _dept,
                  decoration: const InputDecoration(
                    labelText: 'Desk inside Operations',
                    helperText:
                        'The desk decides which bookings and '
                        'boards this person works on.',
                  ),
                  items: [
                    for (final (d, label) in const [
                      (Department.operations, 'All desks'),
                      (Department.visas, 'Visa desk'),
                      (Department.hotels, 'Hotel desk'),
                      (Department.transport, 'Transport desk'),
                      (Department.ticketing, 'Ticketing desk'),
                      (Department.groupTickets, 'Group tickets desk'),
                      (Department.umrah, 'Umrah packages desk'),
                      (Department.tours, 'International tours desk'),
                    ])
                      if (!lockDept || d == me?.department)
                        DropdownMenuItem(value: d, child: Text(label)),
                  ],
                  onChanged: lockDept
                      ? null
                      : (v) => setState(() {
                          _dept = v ?? Department.operations;
                          if (!_custom) _recommend((_) => true);
                        }),
                ),
                const SizedBox(height: AppSpace.md),
              ],
              AdaptiveRow(
                spacing: AppSpace.sm,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<Department>(
                      // The four departments. A desk inside Operations
                      // is chosen below; HR shows only on an account
                      // that is already in it.
                      key: const ValueKey('staff-department'),
                      // Expanded: a dropdown is otherwise as wide as
                      // its longest item, and the two together ran
                      // 190 px past a phone-width dialog.
                      isExpanded: true,
                      initialValue: kOperationsDesks.contains(_dept)
                          ? Department.operations
                          : _dept,
                      decoration: const InputDecoration(
                        labelText: 'Department',
                      ),
                      items: [
                        for (final d in [
                          Department.sales,
                          Department.operations,
                          Department.accounts,
                          Department.digitalMarketing,
                          if (_dept == Department.hr) Department.hr,
                        ])
                          if (!lockDept ||
                              d == me?.department ||
                              (d == Department.operations &&
                                  kOperationsDesks.contains(me?.department)))
                            DropdownMenuItem(value: d, child: Text(d.label)),
                      ],
                      onChanged: lockDept
                          ? null
                          : (v) => setState(() {
                              _dept = v ?? Department.sales;
                              if (!_custom) _recommend((_) => true);
                            }),
                    ),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _role,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Role'),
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
                              enabled: r != StaffRole.systemAdmin || isSuper,
                              child: Text(r.label),
                            ),
                      ],
                      onChanged: !isSuper && e != null
                          ? null
                          : (v) => setState(() {
                              _role = v ?? 'staff';
                              if (!_custom) _recommend((_) => true);
                            }),
                    ),
                  ),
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
                ],
              ),
              if (e == null) ...[
                const SizedBox(height: AppSpace.md),
                Row(
                  // The two buttons beside the box, not beside the box
                  // and the line under it.
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _password,
                        // The instruction is helper text: as part of
                        // the label it was cut to "Temporary password
                        // (us…" beside the two buttons on a phone.
                        decoration: const InputDecoration(
                          labelText: 'Temporary password',
                          helperText:
                              'The user must change it on first login',
                          // Three lines: beside the two buttons a 360
                          // px phone leaves the helper ~110 px.
                          helperMaxLines: 3,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Generate new',
                      icon: const Icon(Icons.casino_outlined, size: 18),
                      onPressed: () => setState(
                        () => _password.text = generateTempPassword(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy',
                      icon: const Icon(Icons.copy_outlined, size: 18),
                      onPressed: () => Clipboard.setData(
                        ClipboardData(text: _password.text),
                      ),
                    ),
                  ],
                ),
              ],
              if (!isSuper)
                Container(
                  key: const ValueKey('perm-ceo-only'),
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: AppSpace.md),
                  padding: const EdgeInsets.all(AppSpace.smd),
                  decoration: BoxDecoration(
                    color: cc.gold100,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Text(
                    e == null
                        ? 'This account starts on the usual permissions '
                              'of its department. Only the CEO can add or '
                              'remove a permission.'
                        : 'Only the CEO can change this person\'s '
                              'permissions, role or department.',
                    style: AppType.body(color: cc.textPrimary),
                  ),
                ),
              _section(
                'Permissions',
                everything || !isSuper
                    ? ''
                    : _custom
                    ? 'Changed by hand. Ticking an action also '
                          'ticks the view right it needs.'
                    : 'Set for ${_dept.label}, '
                          '${StaffRole.byId(_role).label}. Tick or '
                          'untick to change.',
              ),
              if (isSuper && !everything && !_perms.values.any((v) => v))
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.sm),
                  child: Text(
                    'With nothing ticked this person gets the usual rights '
                    'of ${_dept.label}. To stop somebody, switch Active off.',
                    key: const ValueKey('perm-nothing'),
                    style: AppType.body(color: cc.error),
                  ),
                ),
              if (everything) ...[
                Container(
                  key: const ValueKey('perm-everything'),
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.smd),
                  decoration: BoxDecoration(
                    color: cc.gold100,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: cc.line),
                  ),
                  child: Text(
                    _dept == Department.accounts
                        ? 'An Admin (Manager) can open and change '
                              'everything in the console. Individual '
                              'permissions do not apply to this role.'
                        : 'An Admin (Manager) can open and change '
                              'everything in the console except the '
                              'cost and profit reports kept for the CEO '
                              'and Accounts. Individual permissions do '
                              'not apply to this role.',
                    style: AppType.body(color: cc.textPrimary),
                  ),
                ),
                // What a manager does not hold unless the CEO says so.
                if (isSuper)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.sm),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (_dept != Department.accounts) ...[
                          _permChip(
                            'accounts.costing',
                            'Also: costing and missing costs',
                            grantable,
                          ),
                          _permChip(
                            'accounts.reports',
                            'Also: financial reports',
                            grantable,
                          ),
                          _permChip(
                            'accounts.desk',
                            'Also: work as Accounts',
                            grantable,
                          ),
                        ],
                        _permChip(
                          'accounts.profit',
                          'Also: view profit & profitability',
                          grantable,
                        ),
                      ],
                    ),
                  ),
              ] else ...[
                if (_custom && isSuper)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const ValueKey('perm-reset'),
                      onPressed: () => setState(() => _recommend(grantable)),
                      icon: const Icon(Icons.restart_alt, size: 16),
                      label: Text('Reset to ${_dept.label} defaults'),
                    ),
                  ),
                for (final m in mine) _module(m, grantable),
                if (others.isNotEmpty)
                  Theme(
                    data: Theme.of(
                      context,
                    ).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      key: const ValueKey('perm-other-areas'),
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: EdgeInsets.zero,
                      title: Text(
                        'Other areas (${others.length}), no access',
                        style: AppType.body(
                          color: cc.textSecondary,
                        ).copyWith(fontWeight: FontWeight.w600),
                      ),
                      children: [for (final m in others) _module(m, grantable)],
                    ),
                  ),
              ],
              if (isSuper && !isSystemAdmin)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.sm),
                  child: Text(
                    'You can only grant permissions you hold '
                    'yourself, inside your own department.',
                    style: AppType.bodySmall(color: cc.textTertiary),
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : () => _save(context, me),
          child: Text(
            _busy
                ? (e == null ? 'Creating…' : 'Saving…')
                : (e == null ? 'Create user' : 'Save changes'),
          ),
        ),
      ],
    );
  }

  Future<void> _save(BuildContext context, StaffMember? me) async {
    final isSuper = me?.department == Department.superAdmin;
    final isSuperSaving = isSuper;
    final email = _email.text.trim().toLowerCase();
    if (_name.text.trim().isEmpty || !email.contains('@')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a full name and a valid email.')),
      );
      return;
    }
    if (isSuper &&
        _role != StaffRole.systemAdmin.id &&
        !_perms.values.any((v) => v)) {
      final usual = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: const Text('Nothing is ticked'),
          content: Text('${_name.text.trim()} will get the usual rights of '
              '${_dept.label}. To stop this person, go back and switch '
              'Active off.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(d, false),
                child: const Text('Back')),
            FilledButton(
                onPressed: () => Navigator.pop(d, true),
                child: const Text('Give the usual rights')),
          ],
        ),
      );
      if (usual != true || !context.mounted) return;
    }
    setState(() => _busy = true);
    try {
      if (e == null) {
        if (_password.text.length < 8) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Temporary password must be at least 8 '
                'characters.',
              ),
            ),
          );
          return;
        }
      }
      await ref
          .read(adminRepoProvider)
          .saveStaff(
            StaffMember(
              email: email,
              name: _name.text.trim(),
              department: isSuper || e == null ? _dept : e!.department,
              enabled: _enabled,
              createdAt: e?.createdAt,
              // E.164 or nothing. Storing what was typed is how
              // "03174398143" sat in a staff record for weeks looking
              // valid while Twilio could not deliver to it.
              phone: _phoneCheck.e164,
              jobTitle: _jobTitle.text.trim(),
              branch: _branch.text.trim(),
              reportingManager: _manager.text.trim(),
              role: isSuper ? _role : (e?.role ?? _role),
              // Prerequisites applied at the SAVE, not only in the
              // editor. On production one account held bookings.cancel
              // and NOT bookings.view — a right to press a button on a
              // screen it could not open — and nothing said a word.
              perms: !isSuperSaving
                  ? (e?.perms ?? const {})
                  : _role == StaffRole.systemAdmin.id && !_custom
                  ? const {}
                  : withPermPrerequisites({
                      for (final entry in _perms.entries)
                        if (entry.value) entry.key: true,
                    }),
              // A human has now decided what this account holds, even if
              // the answer is "nothing". Without this marker an empty map
              // is indistinguishable from an account nobody has configured
              // yet — and the server treats the latter as "allow", so
              // locking someone down to nothing granted them everything.
              permsConfigured: isSuper ? true : (e?.permsConfigured ?? true),
              // Granted on the cost access screen, never here.
              costAccess: e?.costAccess ?? const {},
              mustChangePassword: e == null ? true : e!.mustChangePassword,
              // Enforced here as well as in the UI: validation that
              // only exists in a widget is validation a future caller
              // walks straight past.
              phoneVerified: _phoneVerified && _phoneCheck.isValid,
              photoData: e?.photoData,
              createdBy: e?.createdBy.isNotEmpty == true
                  ? e!.createdBy
                  : (me?.email ?? ''),
              isTestAccount: e?.isTestAccount ?? false,
              // Theirs, not the editor's: the preferences the member set
              // on the notification matrix survive an HR edit.
              notify: e?.notify,
            ),
          );
      if (e == null) {
        final err = await createAuthAccount(email, _password.text);
        if (err != null) {
          if (context.mounted) {
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                duration: const Duration(seconds: 12),
                content: Text(
                  '$email is saved, but the password was '
                  'not set: $err Use the key button on their row to '
                  'set it.',
                ),
              ),
            );
          }
          return;
        }
      }
      if (context.mounted) {
        Navigator.pop(context);
        if (e == null) {
          showDialog<void>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('User created'),
              content: SelectableText(
                'The login is ready. Share these with the new user '
                'privately:\n\nEmail: $email\nTemporary password: '
                '${_password.text}\n\nThey sign in through their '
                'department door and are asked to choose their own '
                'password.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Clipboard.setData(
                    ClipboardData(
                      text:
                          'Email: $email\nTemporary password: ${_password.text}',
                    ),
                  ),
                  child: const Text('Copy'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
          );
        }
      }
      showRootSnack('${_name.text.trim()} saved.');
    } catch (x) {
      if (context.mounted) {
        await showDialog<void>(
            context: context,
            builder: (c) => AlertDialog(
                  title: const Text('Not saved'),
                  content: Text('$x'.contains('permission')
                      ? 'You do not have permission to change this user. '
                          'Nothing was saved.'
                      : 'Nothing was saved. Check your connection and try '
                          'again.'),
                  actions: [
                    FilledButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Back to the form')),
                  ],
                ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// Sets a temporary password for one staff login and shows it once.
class _SetPassword extends StatefulWidget {
  const _SetPassword({required this.email});

  final String email;

  @override
  State<_SetPassword> createState() => _SetPasswordState();
}

class _SetPasswordState extends State<_SetPassword> {
  final _password = TextEditingController(text: generateTempPassword());
  bool _busy = false;
  bool _done = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _set() async {
    if (_password.text.length < 8) {
      setState(
        () => _error = 'The temporary password must be 8 characters or more.',
      );
      return;
    }
    setState(() => _busy = true);
    final err = await createAuthAccount(widget.email, _password.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
      _done = err == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_done ? 'Password set' : 'Set a temporary password'),
      content: SingleChildScrollView(child: SizedBox(
        width: dialogWidth(context, 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _done
                  ? 'Share these with ${widget.email} privately. They '
                        'are asked to choose their own password at the '
                        'next sign-in, and any device signed in on the '
                        'old password is signed out.'
                  : 'This replaces the password of ${widget.email} '
                        'straight away. No email is sent.',
              style: AppType.body(color: cc.textSecondary),
            ),
            const SizedBox(height: AppSpace.md),
            if (_done)
              SelectableText(
                'Email: ${widget.email}\n'
                'Temporary password: ${_password.text}',
                key: const ValueKey('staff-password-result'),
                style: AppType.body(
                  color: cc.textPrimary,
                ).copyWith(fontWeight: FontWeight.w700),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('staff-password-field'),
                      controller: _password,
                      decoration: InputDecoration(
                        labelText: 'Temporary password',
                        errorText: _error,
                        errorMaxLines: 3,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Generate new',
                    icon: const Icon(Icons.casino_outlined, size: 18),
                    onPressed: () =>
                        setState(() => _password.text = generateTempPassword()),
                  ),
                ],
              ),
          ],
        ),
      )),
      actions: [
        if (_done)
          TextButton(
            onPressed: () => Clipboard.setData(
              ClipboardData(
                text:
                    'Email: ${widget.email}\n'
                    'Temporary password: ${_password.text}',
              ),
            ),
            child: const Text('Copy'),
          ),
        if (!_done)
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        FilledButton(
          key: const ValueKey('staff-password-submit'),
          onPressed: _busy
              ? null
              : _done
              ? () => Navigator.pop(context)
              : _set,
          child: Text(
            _done
                ? 'Done'
                : _busy
                ? 'Setting…'
                : 'Set password',
          ),
        ),
      ],
    );
  }
}
