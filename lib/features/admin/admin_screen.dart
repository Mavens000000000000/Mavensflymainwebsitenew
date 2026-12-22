import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/page_reload_stub.dart'
    if (dart.library.js_interop) '../../core/utils/page_reload_web.dart';
import '../../core/widgets/gold_button.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'admin_dashboard.dart';
import 'admin_providers.dart';
import 'portal/department_portal.dart';

/// /admin entry — the department entrance, then sign-in. There is NO
/// public registration: accounts are created exclusively from User
/// Management inside the portal. New users must change their temporary
/// password before the dashboard opens.
///
/// Signed out, the first screen is the department choice (Sales &
/// Operations, Accounts & Finance); the sign-in popup opens from the
/// chosen card. See portal/department_portal.dart.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FirebaseBootstrap.initialized) {
      // NOT a dead end, and not a static read.
      //
      // This used to be one line — `if (!initialized) return "Backend
      // not connected — admin unavailable."` — read once at build time
      // off a static bool. On the owner's own machine in Lahore the
      // Firebase SDK took nine seconds to arrive from Google's CDN, the
      // four-second boot timeout fired, and this painted. The backend
      // came up moments later and the screen never heard about it,
      // because nothing was listening: the message sat there for about
      // forty seconds, which is long enough for any member of staff to
      // report the system as down.
      return const _Connecting();
    }
    final auth = ref.watch(authStateProvider);
    return auth.when(
      data: (user) {
        if (user == null) return const DepartmentGateway();
        // Not a kept record from the previous login in this tab (see
        // AdminDashboard._console): the forced password change must be
        // judged on THIS person's record.
        final me = ref.watch(staffSelfProvider).unwrapPrevious().value;
        if (me != null && me.mustChangePassword) {
          return _ForcePasswordChange(email: me.email);
        }
        return const AdminDashboard();
      },
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) =>
          Scaffold(body: Center(child: Text('Auth error: $e'))),
    );
  }
}

/// "Still connecting", and only then "could not connect".
///
/// Listens to [FirebaseBootstrap.state] so it repaints the moment the
/// backend is up, and keeps retrying with a widening gap rather than
/// giving a verdict on one slow fetch.
class _Connecting extends StatefulWidget {
  const _Connecting();
  @override
  State<_Connecting> createState() => _ConnectingState();
}

class _ConnectingState extends State<_Connecting> {
  // Shown after a wait nobody should sit through: a way out.
  bool _long = false;
  Timer? _longTimer;

  @override
  void initState() {
    super.initState();
    _longTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) setState(() => _long = true);
    });
    FirebaseBootstrap.state.addListener(_onChange);
    // The boot in main() has already given up by the time this screen
    // is reached; this is the retry the operator never had to ask for.
    unawaited(FirebaseBootstrap.retryUntilUp());
  }

  @override
  void dispose() {
    _longTimer?.cancel();
    FirebaseBootstrap.state.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _again() async {
    await FirebaseBootstrap.retryUntilUp(attempts: 1);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // The backend came up while this screen was showing: hand over.
    // Without this line nothing did. AdminScreen does not listen to
    // the bootstrap, so a start that took longer than the boot's four
    // seconds stayed on "Connecting" for good (owner, Dec 2026).
    if (FirebaseBootstrap.initialized) return const AdminScreen();
    final trying = FirebaseBootstrap.connecting;
    final failed = !trying && FirebaseBootstrap.failures > 0;
    if (!FirebaseBootstrap.isConfigured) {
      return Scaffold(
        body: Center(
          child: Text('This build has no backend configured.',
              style: AppType.body()),
        ),
      );
    }
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!failed) ...[
                const SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.5)),
                const SizedBox(height: AppSpace.md),
                Text('Connecting to the backend…', style: AppType.h3()),
                const SizedBox(height: AppSpace.sm),
                Text(
                    'This can take a few seconds on a slow connection. '
                    'The console opens by itself as soon as it is ready '
                    '— nothing is wrong yet.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
                if (_long) ...[
                  const SizedBox(height: AppSpace.md),
                  Text(
                      'This is taking too long. The sign-in this browser '
                      'remembers may not be renewing. Signing in again '
                      'usually clears it; nothing on the server changes.',
                      key: const ValueKey('connecting-long'),
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall(
                          color: AppColors.textSecondary)),
                  const SizedBox(height: AppSpace.sm),
                  Wrap(spacing: AppSpace.sm, children: [
                    OutlinedButton(
                        key: const ValueKey('connecting-reload'),
                        onPressed: reloadPage,
                        child: const Text('Reload')),
                    FilledButton(
                        key: const ValueKey('connecting-sign-in-again'),
                        onPressed: forgetSignInAndReload,
                        child: const Text('Sign in again')),
                  ]),
                ],
              ] else ...[
                const Icon(Icons.cloud_off_outlined,
                    size: 38, color: AppColors.gold600),
                const SizedBox(height: AppSpace.md),
                Text('Could not reach the backend', style: AppType.h3()),
                const SizedBox(height: AppSpace.sm),
                Text(
                    'Tried ${FirebaseBootstrap.failures} '
                    '${FirebaseBootstrap.failures == 1 ? "time" : "times"}. '
                    'Your sign-in and your data are unaffected — this is '
                    'a connection problem between this browser and the '
                    'server.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
                const SizedBox(height: AppSpace.md),
                FilledButton.icon(
                  onPressed: _again,
                  icon: const Icon(Icons.refresh, size: 17),
                  label: const Text('Try again'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Blocks the dashboard until the temporary password is replaced.
class _ForcePasswordChange extends StatefulWidget {
  const _ForcePasswordChange({required this.email});

  final String email;

  @override
  State<_ForcePasswordChange> createState() =>
      _ForcePasswordChangeState();
}

class _ForcePasswordChangeState extends State<_ForcePasswordChange> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _change() async {
    if (_password.text.length < 8) {
      setState(
          () => _error = 'Use at least 8 characters.');
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = 'Passwords do not match.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    var changed = false;
    try {
      await FirebaseAuth.instance.currentUser!
          .updatePassword(_password.text);
      changed = true;
      await FirebaseFirestore.instance
          .doc('staff/${widget.email}')
          .set({'mustChangePassword': false}, SetOptions(merge: true));
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.code == 'requires-recent-login'
          ? 'Session expired — sign out and back in, then set your '
              'new password.'
          : (e.message ?? e.code));
    } catch (_) {
      // The second step failed: the new password counts already.
      if (mounted) {
        setState(() => _error = changed
            ? 'Your new password is saved. Press Save & Continue once more '
                'to finish.'
            : 'Nothing was saved. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // The light canvas of the entrance, not a navy wall: a new
        // member of staff meets this screen straight after the doors.
        color: AppColors.paper,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppSpace.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),  // density: generous
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.password_outlined,
                      color: AppColors.gold600, size: 38),
                  const SizedBox(height: AppSpace.md),
                  Center(
                      child: Text('Set your own password',
                          style: AppType.h2())),  // density: generous
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'You signed in with a temporary password. Choose '
                    'your own secure password to continue.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    decoration: const InputDecoration(
                        hintText: 'New password (8+ characters)'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _confirm,
                    obscureText: true,
                    onSubmitted: (_) => _change(),
                    decoration: const InputDecoration(
                        hintText: 'Confirm new password'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(_error!,
                        style:
                            AppType.bodySmall(color: AppColors.error)),
                  ],
                  const SizedBox(height: AppSpace.lg),
                  GoldButton(
                    label: _busy ? 'Saving…' : 'Save & Continue',
                    icon: Icons.check,
                    onPressed: _busy ? () {} : _change,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextButton(
                    onPressed: signOutOfConsole,
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
