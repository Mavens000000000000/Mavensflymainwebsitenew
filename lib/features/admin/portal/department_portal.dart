/// The department entrance to the staff console (owner brief, 2026-12-08).
///
/// The console is ONE system on ONE database. A "department" here is a
/// working view over it — which sections the rail offers and which
/// dashboard opens first — never a second copy of the data.
///
/// What this file is NOT: the access control. Who may read or write a
/// record is decided by firestore.rules and the API's staff checks, and
/// nothing here loosens or replaces them. The Accounting screens stay
/// gated on the Accounts department exactly as before (`_accountsDept`
/// in admin_dashboard.dart, `isAccounts()` in the rules). This file only
/// decides which door a login may use, from the SAME staff record those
/// checks read, so the door can never offer more than the server allows.
library;

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/theme/app_theme.dart' show AppTheme;
import '../../../core/storage/local_store_stub.dart'
    if (dart.library.js_interop) '../../../core/storage/local_store_web.dart';
import '../../../core/widgets/brand_logo.dart';
import '../../../data/firebase/firebase_bootstrap.dart';
import '../../../data/models/cms_models.dart';

/// The two working departments of the console.
enum Workspace {
  salesOps(
    'salesOps',
    'Sales & Operations',
    'Leads, quotations, bookings, visas, hotels, transport, vouchers '
        'and sales invoices.',
    Icons.travel_explore_outlined,
  ),
  finance(
    'finance',
    'Accounts & Finance',
    'Ledgers, receipts and payments, bank and cash, statements and '
        'financial reports.',
    Icons.account_balance_outlined,
  );

  const Workspace(this.id, this.label, this.blurb, this.icon);

  final String id;
  final String label;
  final String blurb;
  final IconData icon;

  static Workspace? byId(String? id) {
    for (final w in Workspace.values) {
      if (w.id == id) return w;
    }
    return null;
  }
}

/// The department this browser is working in, or null when none has
/// been chosen yet. A [ValueNotifier] so the console root can rebuild
/// when it changes, exactly as it does for brightness.
final portalWorkspace = ValueNotifier<Workspace?>(null);

const _workspaceKey = 'mf.console.workspace';

/// Reads the remembered department. Best-effort: a private window or
/// blocked site data simply means the choice is asked again.
void loadPortalWorkspace() {
  try {
    portalWorkspace.value = Workspace.byId(readLocal(_workspaceKey));
  } catch (_) {}
}

/// Sets the department and remembers it for the next visit.
void setPortalWorkspace(Workspace? w) {
  portalWorkspace.value = w;
  try {
    writeLocal(_workspaceKey, w?.id ?? '');
  } catch (_) {}
}

/// Whether [m] may work in [w].
///
/// Accounts & Finance: the Accounts department and the owner accounts —
/// the same two the finance rules admit (`isAccounts()`), so the door
/// and the server agree. Sales & Operations: everyone else, and the
/// owner accounts. An Accounts login keeps the sales records it could
/// already read (invoices, quotations, leads) inside its own
/// department's view; it is not offered the Sales & Operations door.
bool canEnterWorkspace(StaffMember m, Workspace w) {
  final owner = m.department == Department.superAdmin;
  return switch (w) {
    Workspace.finance => owner || m.department == Department.accounts,
    Workspace.salesOps => owner || m.department != Department.accounts,
  };
}

/// Every department [m] may enter, in display order.
List<Workspace> workspacesFor(StaffMember m) => [
      for (final w in Workspace.values)
        if (canEnterWorkspace(m, w)) w,
    ];

// ───────────────────────────── signed-out entrance ─────────────────────

/// The first screen of the console: choose a department, then sign in.
class DepartmentGateway extends StatelessWidget {
  const DepartmentGateway({super.key});

  Future<void> _open(BuildContext context, Workspace w) async {
    await showDialog<void>(
      context: context,
      builder: (_) => DepartmentSignInDialog(workspace: w),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _PortalFrame(
      eyebrow: 'STAFF PORTAL',
      title: 'Choose your department',
      subtitle: 'Sign in to the department you work in. Your account '
          'opens only the work assigned to it.',
      cards: [
        for (final w in Workspace.values)
          _DepartmentCard(
            workspace: w,
            action: 'Sign in',
            onTap: () => _open(context, w),
          ),
      ],
      footer: 'Accounts are created by an administrator. There is no '
          'public sign-up. If you need access, ask your department admin '
          'or the CEO office. The owner accounts can sign in through '
          'either department.',
    );
  }
}

/// The signed-in chooser: shown to a login that may work in more than
/// one department (the owner accounts) before a department is picked.
class DepartmentChooser extends StatelessWidget {
  const DepartmentChooser({super.key, required this.me, this.onSignOut});

  final StaffMember me;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final name = me.name.isNotEmpty ? me.name : me.email.split('@').first;
    return _PortalFrame(
      eyebrow: 'SIGNED IN',
      title: 'Welcome, $name',
      subtitle: 'Your account can work in both departments. Choose where '
          'to start. You can switch at any time from the side menu.',
      cards: [
        for (final w in workspacesFor(me))
          _DepartmentCard(
            workspace: w,
            action: 'Open',
            onTap: () => setPortalWorkspace(w),
          ),
      ],
      footer: '',
      trailing: onSignOut == null
          ? null
          : TextButton(onPressed: onSignOut, child: const Text('Sign out')),
    );
  }
}

/// Shown when the signed-in account does not belong to the department
/// it tried to open. It names the right department and opens it; the
/// account is never left at a dead end.
class WrongDepartment extends StatelessWidget {
  const WrongDepartment({
    super.key,
    required this.me,
    required this.asked,
    required this.onSignOut,
  });

  final StaffMember me;
  final Workspace asked;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final allowed = workspacesFor(me);
    // The console's own light theme, whatever brightness the console
    // was left in: these screens paint fixed light surfaces, and a
    // dark console theme would put light-blue button text on white.
    return Theme(
      data: AppTheme.console,
      child: Scaffold(
      backgroundColor: AppColors.paper,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpace.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.line),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.info_outline,
                      size: 30, color: AppColors.ink400),
                  const SizedBox(height: AppSpace.md),
                  Text('This account is not in ${asked.label}',
                      textAlign: TextAlign.center,
                      style: AppType.h3(color: AppColors.textPrimary)),
                  const SizedBox(height: AppSpace.sm),
                  Text(
                    allowed.isEmpty
                        ? 'It has not been given a department yet. Ask '
                            'an administrator to assign one.'
                        : 'It is assigned to ${allowed.first.label}. '
                            'Nothing was opened in ${asked.label}.',
                    textAlign: TextAlign.center,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpace.lg),
                  for (final w in allowed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpace.sm),
                      child: SizedBox(
                        height: 48,
                        child: FilledButton(
                          onPressed: () => setPortalWorkspace(w),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.ink800,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppRadius.sm)),
                          ),
                          child: Text('Open ${w.label}'),
                        ),
                      ),
                    ),
                  SizedBox(
                    height: 48,
                    child: OutlinedButton(
                      onPressed: onSignOut,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.ink800,
                        side: const BorderSide(color: AppColors.lineStrong),
                        shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(AppRadius.sm)),
                      ),
                      child: const Text('Sign out'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

// ───────────────────────────── shared frame ────────────────────────────

class _PortalFrame extends StatelessWidget {
  const _PortalFrame({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.cards,
    required this.footer,
    this.trailing,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final List<Widget> cards;
  final String footer;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 760;
    // Fixed light surfaces, so the console's light theme regardless of
    // the brightness the console was left in (see WrongDepartment).
    return Theme(
      data: AppTheme.console,
      child: Scaffold(
      backgroundColor: AppColors.paper,
      body: SafeArea(
        child: Column(
          children: [
            // A calm brand bar: the logo and the Lahore clock. The page
            // below stays white and neutral; navy is kept for the two
            // things you act on.
            Container(
              height: 68,
              padding: EdgeInsets.symmetric(horizontal: wide ? 32 : 16),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(bottom: BorderSide(color: AppColors.line)),
              ),
              child: Row(
                children: [
                  const SizedBox(
                      width: 122, height: 45, child: BrandLogo(height: 45)),
                  const Spacer(),
                  if (width >= 360) const _LahoreClock(),
                  if (trailing != null) ...[
                    const SizedBox(width: AppSpace.sm),
                    trailing!,
                  ],
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                      horizontal: wide ? 32 : 16, vertical: 28),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 880),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(eyebrow,
                            style: AppType.eyebrow(color: AppColors.ink500)
                                .copyWith(
                                    fontSize: 11, letterSpacing: 2.2)),
                        const SizedBox(height: AppSpace.sm),
                        Text(title,
                            style: AppType.h1(color: AppColors.textPrimary)
                                .copyWith(fontSize: wide ? 34 : 26)),
                        const SizedBox(height: AppSpace.sm),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 620),
                          child: Text(subtitle,
                              style: AppType.body(
                                  color: AppColors.textSecondary)),
                        ),
                        const SizedBox(height: 28),
                        if (wide)
                          IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment:
                                  CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < cards.length; i++) ...[
                                  if (i > 0) const SizedBox(width: 20),
                                  Expanded(child: cards[i]),
                                ],
                              ],
                            ),
                          )
                        else
                          for (var i = 0; i < cards.length; i++) ...[
                            if (i > 0) const SizedBox(height: 14),
                            cards[i],
                          ],
                        if (footer.isNotEmpty) ...[
                          const SizedBox(height: 28),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.shield_outlined,
                                  size: 15,
                                  color: AppColors.textTertiary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(footer,
                                    style: AppType.bodySmall(
                                            color: AppColors.textTertiary)
                                        .copyWith(
                                            fontSize: 12.5, height: 1.5)),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _DepartmentCard extends StatefulWidget {
  const _DepartmentCard({
    required this.workspace,
    required this.action,
    required this.onTap,
  });

  final Workspace workspace;
  final String action;
  final VoidCallback onTap;

  @override
  State<_DepartmentCard> createState() => _DepartmentCardState();
}

class _DepartmentCardState extends State<_DepartmentCard> {
  bool _hover = false;
  bool _focus = false;

  static const _points = <Workspace, List<String>>{
    Workspace.salesOps: [
      'Leads and customers',
      'Quotations and bookings',
      'Hotels, transport, visas and vouchers',
    ],
    Workspace.finance: [
      'Customer and supplier ledgers',
      'Receipts, payments, bank and cash',
      'Statements and reports',
    ],
  };

  @override
  Widget build(BuildContext context) {
    final w = widget.workspace;
    final lit = _hover || _focus;
    // A phone shows both departments without scrolling: the three
    // points repeat the line above them, so they go first.
    final compact = MediaQuery.sizeOf(context).width < 760;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: widget.action == 'Open'
          ? 'Open ${w.label}'
          : 'Sign in to ${w.label}',
      child: FocusableActionDetector(
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        mouseCursor: SystemMouseCursors.click,
        // Both: Space is ActivateIntent everywhere, and on the web
        // Enter is ButtonActivateIntent. A card that answers to one
        // and not the other is a button that half works.
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) => widget.onTap()),
          ButtonActivateIntent: CallbackAction<ButtonActivateIntent>(
              onInvoke: (_) => widget.onTap()),
        },
        child: GestureDetector(
          onTap: widget.onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: EdgeInsets.all(compact ? 18 : 24),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.md),
              // One width in every state, so focus changes the colour
              // and never nudges the content.
              border: Border.all(
                color: _focus
                    ? AppColors.gold500
                    : (lit ? AppColors.ink400 : AppColors.line),
                width: 2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink800
                      .withValues(alpha: lit ? 0.12 : 0.05),
                  blurRadius: lit ? 28 : 14,
                  offset: Offset(0, lit ? 10 : 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: AppColors.ink50,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Icon(w.icon, size: 24, color: AppColors.ink500),
                ),
                const SizedBox(height: 18),
                Text(w.label,
                    style: AppType.h3(color: AppColors.textPrimary)
                        .copyWith(fontSize: 20)),
                const SizedBox(height: 6),
                Text(w.blurb,
                    style: AppType.bodySmall(
                        color: AppColors.textSecondary)),
                SizedBox(height: compact ? 2 : 16),
                if (!compact)
                for (final p in _points[w]!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_outline,
                            size: 15, color: AppColors.ink400),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(p,
                              style: AppType.bodySmall(
                                      color: AppColors.textTertiary)
                                  .copyWith(fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 14),
                Container(
                  height: 46,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: lit ? AppColors.ink700 : AppColors.ink800,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.action,
                          style: AppType.button().copyWith(
                              fontSize: 14.5, color: Colors.white)),
                      const SizedBox(width: 8),
                      const Icon(Icons.chevron_right,
                          size: 18, color: Colors.white),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lahore time, ticking each half minute. Staff work shifts; the clock
/// is information, not decoration.
class _LahoreClock extends StatefulWidget {
  const _LahoreClock();

  @override
  State<_LahoreClock> createState() => _LahoreClockState();
}

class _LahoreClockState extends State<_LahoreClock> {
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

  @override
  Widget build(BuildContext context) {
    final hh = _pkt.hour.toString().padLeft(2, '0');
    final mm = _pkt.minute.toString().padLeft(2, '0');
    return Text('$hh:$mm Lahore',
        semanticsLabel: 'Lahore time $hh:$mm',
        style: AppType.bodySmall(color: AppColors.textTertiary).copyWith(
            fontSize: 13,
            fontFeatures: const [FontFeature.tabularFigures()]));
  }
}

// ───────────────────────────── sign-in popup ───────────────────────────

/// The department sign-in popup. The sign-in itself is the console's
/// existing Firebase email-and-password sign-in, unchanged; the chosen
/// department is recorded first so the console opens there.
class DepartmentSignInDialog extends StatefulWidget {
  const DepartmentSignInDialog({super.key, required this.workspace});

  final Workspace workspace;

  @override
  State<DepartmentSignInDialog> createState() =>
      _DepartmentSignInDialogState();
}

class _DepartmentSignInDialogState extends State<DepartmentSignInDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _busy = false;
  bool _showPassword = false;
  String? _error;
  String? _notice;

  /// useAuthEmulator throws if called twice on one instance.
  static bool _emulatorWired = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  /// Firebase's raw strings are unusable at a login box. The worst is
  /// `invalid-credential`, which Firebase returns for BOTH a wrong
  /// password AND an account that does not exist (deliberately, so the
  /// form cannot be used to list staff emails). Say what to do next
  /// instead, without revealing which of the two it was.
  static String friendlyAuthError(FirebaseAuthException e) {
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
        return 'Email sign-in is switched off for this project. Enable it '
            'in Firebase Console › Authentication › Sign-in method › '
            'Email/Password.';
      default:
        return e.message ?? e.code;
    }
  }

  Future<void> _signIn() async {
    if (_busy) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your work email and your password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    final navigator = Navigator.of(context);
    // This popup's own route: on success it is the one removed, never
    // "whatever is on top" (a browser Back mid sign-in can change that).
    final route = ModalRoute.of(context);
    // A failed sign-in must leave the department as it was: the popup
    // can sit above a console that is already open.
    final prior = portalWorkspace.value;
    try {
      // Only ever set in an emulator build (see FirebaseBootstrap).
      if (FirebaseBootstrap.authEmulator.isNotEmpty && !_emulatorWired) {
        final parts = FirebaseBootstrap.authEmulator.split(':');
        await FirebaseAuth.instance
            .useAuthEmulator(parts.first, int.tryParse(parts.last) ?? 9099);
        _emulatorWired = true;
      }
      // The department first, so the console that appears the moment
      // the sign-in lands already knows where to open.
      setPortalWorkspace(widget.workspace);
      await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: _email.text.trim(), password: _password.text);
      if (route != null && route.isActive) {
        if (route.isCurrent) {
          navigator.pop();
        } else {
          navigator.removeRoute(route);
        }
      }
    } on FirebaseAuthException catch (e) {
      setPortalWorkspace(prior);
      if (mounted) setState(() => _error = friendlyAuthError(e));
    } catch (_) {
      setPortalWorkspace(prior);
      if (mounted) {
        setState(() => _error = 'Could not sign in. Check your connection '
            'and try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() {
        _notice = null;
        _error = 'Enter your email above, then tap “Forgot password?”.';
      });
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      // With email-enumeration protection on, this call succeeds even
      // when no such account exists, so "email sent" is a claim we
      // cannot make. Say the honest version.
      setState(() {
        _error = null;
        _notice = 'If an account exists for $email, a reset link is on '
            'its way. Check the spam folder too.';
      });
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = friendlyAuthError(e));
    }
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    bool obscure = false,
    bool autofocus = false,
    TextInputType? keyboard,
    List<String>? autofill,
    Widget? trailing,
    FocusNode? focusNode,
    TextInputAction? action,
    VoidCallback? onSubmit,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: AppType.labelSmall(color: AppColors.textSecondary)
                .copyWith(fontSize: 12.5)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          focusNode: focusNode,
          textInputAction: action,
          obscureText: obscure,
          autofocus: autofocus,
          enabled: !_busy,
          keyboardType: keyboard,
          autofillHints: autofill,
          onSubmitted: (_) => (onSubmit ?? _signIn)(),
          style: AppType.body(color: AppColors.textPrimary)
              .copyWith(fontSize: 15),
          decoration: InputDecoration(
            prefixIcon: Icon(icon, size: 19, color: AppColors.ink400),
            suffixIcon: trailing,
            filled: true,
            fillColor: AppColors.paper,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            // lineStrong, not line: an input's edge must be seen
            // (3:1), which the hairline token is not (tokens.dart).
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.lineStrong),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              borderSide: const BorderSide(color: AppColors.lineStrong),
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

  Widget _banner(String text, {required bool error}) {
    final colour = error ? AppColors.error : AppColors.success;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colour.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: colour.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline : Icons.mark_email_read_outlined,
              size: 17, color: colour),
          const SizedBox(width: 9),
          Expanded(
            child: Text(text,
                style: AppType.bodySmall(color: colour)
                    .copyWith(height: 1.45)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.workspace;
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < 520;
    return PopScope(
      // A sign-in in flight is not interrupted by Esc or a stray tap.
      canPop: !_busy,
      child: Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: EdgeInsets.symmetric(
            horizontal: phone ? 12 : 40, vertical: phone ? 12 : 24),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: EdgeInsets.all(phone ? 20 : 28),
            child: AutofillGroup(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AppColors.ink50,
                          borderRadius:
                              BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Icon(w.icon,
                            size: 22, color: AppColors.ink500),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Sign in',
                                style: AppType.bodySmall(
                                    color: AppColors.textTertiary)),
                            Text(w.label,
                                style: AppType.h3(
                                        color: AppColors.textPrimary)
                                    .copyWith(fontSize: 20)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: _busy
                            ? null
                            : () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close, size: 20),
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  _field(
                    label: 'Work email',
                    controller: _email,
                    icon: Icons.alternate_email,
                    autofocus: true,
                    keyboard: TextInputType.emailAddress,
                    autofill: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    // A phone's keyboard key moves on to the password
                    // instead of submitting half a form.
                    action: TextInputAction.next,
                    onSubmit: () => _passwordFocus.requestFocus(),
                  ),
                  const SizedBox(height: AppSpace.md),
                  _field(
                    label: 'Password',
                    controller: _password,
                    icon: Icons.lock_outline,
                    obscure: !_showPassword,
                    autofill: const [AutofillHints.password],
                    focusNode: _passwordFocus,
                    action: TextInputAction.done,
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
                    _banner(_error!, error: true),
                  ],
                  if (_notice != null) ...[
                    const SizedBox(height: AppSpace.md),
                    _banner(_notice!, error: false),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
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
                          : Text('Sign in to ${w.label}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppType.button()
                                  .copyWith(fontSize: 14.5)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.center,
                    child: TextButton(
                      onPressed: _busy ? null : _forgotPassword,
                      child: Text('Forgot password?',
                          style: AppType.button().copyWith(
                              fontSize: 13.5, color: AppColors.gold700)),
                    ),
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
