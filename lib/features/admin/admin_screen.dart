import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/gold_button.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import 'admin_dashboard.dart';
import 'admin_providers.dart';

/// /admin entry — sign-in only. There is NO public registration:
/// accounts are created exclusively from User Management inside the
/// portal. New users must change their temporary password before the
/// dashboard opens.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!FirebaseBootstrap.initialized) {
      return Scaffold(
        body: Center(
          child: Text('Backend not connected — admin unavailable.',
              style: AppType.body()),
        ),
      );
    }
    final auth = ref.watch(authStateProvider);
    return auth.when(
      data: (user) {
        if (user == null) return const _AdminLogin();
        final me = ref.watch(staffSelfProvider).value;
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

class _AdminLogin extends StatefulWidget {
  const _AdminLogin();

  @override
  State<_AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<_AdminLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(), password: _password.text);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } catch (e) {
      setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() =>
          _error = 'Enter your email above, then tap "Forgot password".');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      setState(() => _error = null);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('Password-reset email sent to $email.')));
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.inkGradient),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: BrandLogo(height: 64)),
                  const SizedBox(height: AppSpace.sm),
                  Center(
                    child: Text('STAFF PORTAL',
                        style: AppType.eyebrow(color: AppColors.gold600)),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(hintText: 'Work email'),
                  ),
                  const SizedBox(height: AppSpace.md),
                  TextField(
                    controller: _password,
                    obscureText: true,
                    onSubmitted: (_) => _signIn(),
                    decoration:
                        const InputDecoration(hintText: 'Password'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(_error!,
                        style:
                            AppType.bodySmall(color: AppColors.error)),
                  ],
                  const SizedBox(height: AppSpace.lg),
                  GoldButton(
                    label: _busy ? 'Please wait…' : 'Sign In',
                    icon: Icons.lock_open,
                    onPressed: _busy ? () {} : _signIn,
                  ),
                  const SizedBox(height: AppSpace.sm),
                  TextButton(
                    onPressed: _busy ? null : _forgotPassword,
                    child: const Text('Forgot password?'),
                  ),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    'Accounts are created by the administrator only. '
                    'If you don\'t have credentials, contact your '
                    'department admin or the CEO office.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(color: AppColors.textTertiary)
                        .copyWith(fontSize: 12),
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
    try {
      await FirebaseAuth.instance.currentUser!
          .updatePassword(_password.text);
      await FirebaseFirestore.instance
          .doc('staff/${widget.email}')
          .set({'mustChangePassword': false}, SetOptions(merge: true));
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.code == 'requires-recent-login'
          ? 'Session expired — sign out and back in, then set your '
              'new password.'
          : (e.message ?? e.code));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppColors.inkGradient),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(AppSpace.lg),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.xl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.password_outlined,
                      color: AppColors.gold600, size: 38),
                  const SizedBox(height: AppSpace.md),
                  Center(
                      child: Text('Set your own password',
                          style: AppType.h2())),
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
                    onPressed: () => FirebaseAuth.instance.signOut(),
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
