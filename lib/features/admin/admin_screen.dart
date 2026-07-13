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

/// /admin entry: shows login (or first-run account creation) until an
/// authenticated session exists, then the dashboard. Write privileges are
/// enforced by Firestore rules bound to the owner's email.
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
      data: (user) =>
          user == null ? const _AdminLogin() : const AdminDashboard(),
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

  Future<void> _run(Future<UserCredential> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } catch (e) {
      setState(() => _error = '$e');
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
                    child: Text('ADMIN PANEL',
                        style: AppType.eyebrow(color: AppColors.gold600)),
                  ),
                  const SizedBox(height: AppSpace.xl),
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        const InputDecoration(hintText: 'Admin email'),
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
                  // Accounts are created by the administrator inside
                  // the panel (Staff section) — no self-registration.
                  TextButton(
                    onPressed: _busy ? null : _resetPassword,
                    child: const Text('Forgot password?'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _signIn() => _run(() => FirebaseAuth.instance
      .signInWithEmailAndPassword(
          email: _email.text.trim(), password: _password.text));

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(
          () => _error = 'Enter your email above, then tap Forgot '
              'password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        setState(() =>
            _error = 'Password reset link sent to $email — check '
                'your inbox.');
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
