import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/models/cms_models.dart';
import 'admin_providers.dart';

/// Super-admin only: department staff management. Account creation is
/// fully in admin hands — the admin whitelists the email, sets a
/// temporary password (which creates the sign-in account), and shares
/// it with the staff member. No self-registration exists on the login
/// screen; staff change their password via "Forgot password".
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
              'You create every account here: email + department + a '
              'temporary password. Share the password with the staff '
              'member — they sign in at /admin and can change it via '
              '"Forgot password". Each department sees only its own '
              'leads and sections.',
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
                                IconButton(
                                  tooltip:
                                      'Send password reset email',
                                  onPressed: () =>
                                      _sendReset(context, s.email),
                                  icon: const Icon(Icons.lock_reset,
                                      size: 19,
                                      color: AppColors.ink600),
                                ),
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

  /// Password reset for any staff login — the safe way for the admin
  /// to hand control of the password back to the staff member.
  Future<void> _sendReset(BuildContext context, String email) async {
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Password reset email sent to $email.')));
      }
    } on FirebaseAuthException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(e.message ?? e.code)));
      }
    }
  }

  /// Creates the Firebase Auth account on a SECONDARY app instance so
  /// the admin's own session is never replaced by the new user's.
  static Future<String> _createAuthAccount(
      String email, String password) async {
    final existing =
        Firebase.apps.where((a) => a.name == 'staff-creator');
    final app = existing.isNotEmpty
        ? existing.first
        : await Firebase.initializeApp(
            name: 'staff-creator', options: Firebase.app().options);
    final auth = FirebaseAuth.instanceFor(app: app);
    try {
      await auth.createUserWithEmailAndPassword(
          email: email, password: password);
      return 'Login account created for $email — share the temporary '
          'password with them.';
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        return 'This email already has a login account — use the '
            'reset button to change its password.';
      }
      rethrow;
    } finally {
      await auth.signOut();
    }
  }

  Future<void> _edit(
      BuildContext context, AdminRepo repo, StaffMember? existing) async {
    final email = TextEditingController(text: existing?.email);
    final name = TextEditingController(text: existing?.name);
    final password = TextEditingController();
    var dept = existing?.department ?? Department.umrah;
    var saving = false;
    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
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
              const SizedBox(height: AppSpace.md),
              TextField(
                controller: password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: existing == null
                      ? 'Temporary password (creates their login) *'
                      : 'New temporary password (optional)',
                  helperText: existing == null
                      ? 'Min 6 characters — share it with the staff '
                          'member; they can change it later.'
                      : 'Fill only to create a login for this email '
                          'if it never had one.',
                  helperMaxLines: 2,
                ),
              ),
            ]),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final e = email.text.trim().toLowerCase();
                      final pw = password.text;
                      if (e.isEmpty || !e.contains('@')) return;
                      if (existing == null && pw.length < 6) {
                        ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                                content: Text(
                                    'Temporary password must be at '
                                    'least 6 characters.')));
                        return;
                      }
                      setLocal(() => saving = true);
                      try {
                        await repo.saveStaff(StaffMember(
                          email: e,
                          name: name.text.trim(),
                          department: dept,
                          enabled: existing?.enabled ?? true,
                          createdAt: existing?.createdAt,
                        ));
                        String? msg;
                        if (pw.isNotEmpty) {
                          msg = await _createAuthAccount(e, pw);
                        }
                        if (context.mounted) {
                          Navigator.pop(context);
                          if (msg != null) {
                            ScaffoldMessenger.of(context)
                                .showSnackBar(
                                    SnackBar(content: Text(msg)));
                          }
                        }
                      } catch (err) {
                        setLocal(() => saving = false);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text('Failed: $err')));
                        }
                      }
                    },
              child: Text(saving ? 'Saving…' : 'Save'),
            ),
          ],
        ),
      ),
    );
  }
}
