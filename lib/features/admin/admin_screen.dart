import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/brand_logo.dart';
import '../../core/widgets/geometric_pattern.dart';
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
  @override
  void initState() {
    super.initState();
    FirebaseBootstrap.state.addListener(_onChange);
    // The boot in main() has already given up by the time this screen
    // is reached; this is the retry the operator never had to ask for.
    unawaited(FirebaseBootstrap.retryUntilUp());
  }

  @override
  void dispose() {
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

class _AdminLogin extends StatefulWidget {
  const _AdminLogin();

  @override
  State<_AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<_AdminLogin> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  /// useAuthEmulator throws if called twice on one instance.
  bool _emulatorWired = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  /// Firebase's raw strings are unusable at a login box. The worst is
  /// `invalid-credential` — "The supplied auth credential is incorrect,
  /// malformed or has expired" — which Firebase now returns for BOTH a
  /// wrong password AND an account that does not exist (deliberately, so
  /// the form cannot be used to enumerate staff emails). Staff read that
  /// as "the system is broken" and call the office. Say what to do next
  /// instead, without revealing which of the two it was.
  static String _friendly(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'Email or password is incorrect. If your account was just '
            'created, use “Forgot password?” below to set your own.';
      case 'invalid-email':
        return 'That does not look like an email address.';
      case 'user-disabled':
        return 'This account has been suspended. Contact the CEO office.';
      case 'too-many-requests':
        return 'Too many attempts from this device. Wait a few minutes, '
            'or reset your password with “Forgot password?”.';
      case 'network-request-failed':
        return 'Could not reach the server. Check your connection and '
            'try again.';
      case 'operation-not-allowed':
        // Configuration fault, not a user error — name the exact switch.
        return 'Email sign-in is switched off for this project. Enable it '
            'in Firebase Console › Authentication › Sign-in method › '
            'Email/Password.';
      default:
        return e.message ?? e.code;
    }
  }

  Future<void> _signIn() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Only ever set in an emulator build (see FirebaseBootstrap), and
      // idempotent — calling it twice on the same instance throws.
      if (FirebaseBootstrap.authEmulator.isNotEmpty && !_emulatorWired) {
        final parts = FirebaseBootstrap.authEmulator.split(':');
        await FirebaseAuth.instance
            .useAuthEmulator(parts.first, int.tryParse(parts.last) ?? 9099);
        _emulatorWired = true;
      }
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(), password: _password.text);
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _friendly(e));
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
        // With email-enumeration protection on (Firebase's default), this
        // call SUCCEEDS even when no such account exists — so promising
        // "email sent" is a claim we cannot actually make, and it sends
        // people to wait for a mail that will never arrive. Say the
        // honest version, and point at spam, which is where it usually is.
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('If an account exists for $email, a reset link '
                'is on its way. Check the spam folder too.')));
      }
    } on FirebaseAuthException catch (e) {
      setState(() => _error = _friendly(e));
    }
  }

  /// One labelled field. Labels sit ABOVE the input, never as a
  /// placeholder — placeholder-as-label disappears the moment you type,
  /// so anyone interrupted mid-form loses the only cue about what the
  /// box wanted, and screen readers get nothing to announce.
  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    bool obscure = false,
    bool autofocus = false,
    TextInputType? keyboard,
    List<String>? autofill,
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(),
            style: AppType.eyebrow(color: AppColors.textTertiary)
                .copyWith(fontSize: 10.5, letterSpacing: 1.6)),
        const SizedBox(height: 7),
        TextField(
          controller: controller,
          obscureText: obscure,
          autofocus: autofocus,
          enabled: !_busy,
          keyboardType: keyboard,
          // Without autofill hints the browser's password manager will
          // not offer to save or fill these — staff end up retyping a
          // generated password on every shift.
          autofillHints: autofill,
          // Submit from EITHER field. Previously only the password field
          // responded to Enter, so tabbing back to fix the email and
          // hitting Enter did nothing.
          onSubmitted: (_) => _signIn(),
          style: AppType.body(color: AppColors.textPrimary)
              .copyWith(fontSize: 15),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 19, color: AppColors.ink400),
            suffixIcon: trailing,
            filled: true,
            // Inputs are inset — a fill slightly deeper than the card
            // says "type here" without a heavy border.
            fillColor: AppColors.paper,
            contentPadding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 16),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.line),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.line),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide:
                  const BorderSide(color: AppColors.gold500, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 940;
    return Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: wide
            ? Row(
                children: [
                  const Expanded(flex: 5, child: _OpsPanel()),
                  Expanded(flex: 4, child: _formPane(padded: true)),
                ],
              )
            : SingleChildScrollView(child: _formPane(padded: false)),
      ),
    );
  }

  Widget _formPane({required bool padded}) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
            horizontal: AppSpace.xl, vertical: padded ? AppSpace.xl : 40),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!padded) ...[
                const Center(child: BrandLogo(height: 52)),
                const SizedBox(height: AppSpace.lg),
              ],
              Text('Sign in',
                  style: AppType.h1(color: AppColors.textPrimary)
                      .copyWith(fontSize: 30)),
              const SizedBox(height: 6),
              Text('MavensFly staff and department console.',
                  style: AppType.bodySmall(
                      color: AppColors.textTertiary)),
              const SizedBox(height: AppSpace.xl),
              _field(
                label: 'Work email',
                controller: _email,
                icon: Icons.alternate_email,
                autofocus: true,
                keyboard: TextInputType.emailAddress,
                autofill: const [AutofillHints.username],
              ),
              const SizedBox(height: AppSpace.md),
              _field(
                label: 'Password',
                controller: _password,
                icon: Icons.lock_outline,
                obscure: !_showPassword,
                autofill: const [AutofillHints.password],
                trailing: IconButton(
                  onPressed: () =>
                      setState(() => _showPassword = !_showPassword),
                  icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 19),
                  color: AppColors.ink400,
                  tooltip:
                      _showPassword ? 'Hide password' : 'Show password',
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.md),
                // An alert block, not bare red text — a coloured
                // sentence floating under a field reads as decoration
                // and gets skipped.
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.35)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline,
                          size: 17, color: AppColors.error),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(_error!,
                            style: AppType.bodySmall(
                                    color: AppColors.error)
                                .copyWith(height: 1.45)),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.lg),
              // Purpose-built submit rather than GoldButton: this one
              // needs a real disabled state and an in-button spinner.
              // The old version passed an empty callback while busy, so
              // it still looked and felt pressable during sign-in.
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: _busy ? null : _signIn,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.ink800,
                    disabledBackgroundColor: AppColors.ink300,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppRadius.sm)),
                  ),
                  child: _busy
                      ? const SizedBox(
                          width: 19,
                          height: 19,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.2, color: Colors.white),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_open, size: 18),
                            const SizedBox(width: 9),
                            Text('Sign in',
                                style: AppType.button()
                                    .copyWith(fontSize: 15)),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: AppSpace.sm),
              Align(
                alignment: Alignment.center,
                child: TextButton(
                  onPressed: _busy ? null : _forgotPassword,
                  child: Text('Forgot password?',
                      style: AppType.button().copyWith(
                          fontSize: 13.5, color: AppColors.gold700)),
                ),
              ),
              const SizedBox(height: AppSpace.md),
              const Divider(color: AppColors.line, height: 1),
              const SizedBox(height: AppSpace.md),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.shield_outlined,
                      size: 15, color: AppColors.textTertiary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Accounts are created by an administrator. There is '
                      'no public sign-up — if you need access, contact '
                      'your department admin or the CEO office.',
                      style: AppType.bodySmall(
                              color: AppColors.textTertiary)
                          .copyWith(fontSize: 12, height: 1.5),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Left-hand operations panel (desktop only).
///
/// A staff portal is not a marketing page, and it is not a floating
/// SaaS card either — it is the staff entrance to an operations room.
/// Ops rooms show the clock, because the people using them work shifts
/// and every fare rule, visa deadline and flight change is measured in
/// hours. So the panel carries brand, live Pakistan time, and the three
/// things a signed-in user is about to be trusted with.
class _OpsPanel extends StatefulWidget {
  const _OpsPanel();

  @override
  State<_OpsPanel> createState() => _OpsPanelState();
}

class _OpsPanelState extends State<_OpsPanel> {
  Timer? _tick;
  DateTime _pkt = DateTime.now().toUtc().add(const Duration(hours: 5));

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) {
        setState(() =>
            _pkt = DateTime.now().toUtc().add(const Duration(hours: 5)));
      }
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  static const _handles = [
    (Icons.badge_outlined, 'Passenger & passport files'),
    (Icons.receipt_long_outlined, 'Invoices, payments and ledgers'),
    (Icons.confirmation_number_outlined, 'Live fares and seat blocks'),
  ];

  @override
  Widget build(BuildContext context) {
    final hh = _pkt.hour.toString().padLeft(2, '0');
    final mm = _pkt.minute.toString().padLeft(2, '0');
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.inkGradient),
      child: Stack(
        children: [
          const Positioned.fill(
              child: GeometricPattern(opacity: 0.05, cell: 120)),
          Padding(
            padding: const EdgeInsets.all(AppSpace.xxl),  // density: generous
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const BrandLogo(height: 46, onDark: true),
                const Spacer(),
                Text('STAFF PORTAL',
                    style: AppType.eyebrow(color: AppColors.gold300)
                        .copyWith(fontSize: 11, letterSpacing: 2.8)),
                const SizedBox(height: AppSpace.md),
                Text('The desk behind\nevery journey.',
                    style: AppType.display(color: Colors.white)
                        .copyWith(fontSize: 40, height: 1.12)),
                const SizedBox(height: AppSpace.lg),
                for (final (icon, label) in _handles)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(
                      children: [
                        Icon(icon, size: 17, color: AppColors.gold300),
                        const SizedBox(width: 10),
                        Text(label,
                            style: AppType.bodySmall(
                                color: AppColors.textOnDarkMuted)),
                      ],
                    ),
                  ),
                const Spacer(),
                // The ops-room clock. Tabular figures so the minute
                // ticking over never nudges the layout.
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$hh:$mm',
                        style: AppType.display(color: Colors.white)
                            .copyWith(
                                fontSize: 34,
                                height: 1,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ])),
                    const SizedBox(width: 10),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('PKT',
                          style: AppType.eyebrow(
                                  color: AppColors.gold300)
                              .copyWith(fontSize: 11)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('Lahore, Pakistan · UTC+5',
                    style: AppType.bodySmall(
                            color: AppColors.textOnDarkFaint)
                        .copyWith(fontSize: 12)),
              ],
            ),
          ),
        ],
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
