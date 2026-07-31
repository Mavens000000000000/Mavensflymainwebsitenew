import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/reveal.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/hotel_procurement.dart';

/// Customer accounts: sign in with email & password and see every
/// request and booking made with that email, live-statused, in one
/// premium hub. Uses the same Firebase Auth project as the admin —
/// the email/password provider is already enabled, so no console
/// changes are needed.
class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    if (!FirebaseBootstrap.initialized) {
      return const _OfflineNote();
    }
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        final user = snap.data;
        return Column(
          children: [
            PageHeader(
              eyebrow: 'My MavensFly',
              title: user == null ? 'Sign In' : 'My Travel Hub',
              subtitle: user == null
                  ? 'One account for every request, booking and quote'
                  : (user.email ?? ''),
            ),
            const SizedBox(height: 40),
            if (user == null)
              const ContentContainer(
                  maxWidth: 460, child: Reveal(child: _AuthCard()))
            else
              ContentContainer(
                  maxWidth: 860, child: _Hub(email: user.email ?? '')),
            const SizedBox(height: 64),
          ],
        );
      },
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      const PageHeader(
          eyebrow: 'My MavensFly',
          title: 'Sign In',
          subtitle: 'One account for every request, booking and quote'),
      const SizedBox(height: 40),
      ContentContainer(
        maxWidth: 460,
        child: Text(
            'Accounts are unavailable right now — please try again '
            'shortly, or reach us on WhatsApp.',
            style: AppType.body(color: AppColors.textSecondary)),
      ),
      const SizedBox(height: 64),
    ]);
  }
}

/// Email/password sign-in + registration + password reset.
class _AuthCard extends StatefulWidget {
  const _AuthCard();

  @override
  State<_AuthCard> createState() => _AuthCardState();
}

class _AuthCardState extends State<_AuthCard> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  String _friendly(Object e) {
    final code = e is FirebaseAuthException ? e.code : '';
    switch (code) {
      case 'invalid-email':
        return 'That email address doesn\'t look right.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Email or password is incorrect. New here? Tap '
            '"Create account".';
      case 'email-already-in-use':
        return 'An account with this email already exists — sign in '
            'instead.';
      case 'weak-password':
        return 'Please choose a password of at least 6 characters.';
      case 'too-many-requests':
        return 'Too many attempts — please wait a minute and try again.';
      default:
        return 'Could not sign you in right now. Please try again.';
    }
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _password.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      if (_register) {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: email, password: pass);
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
            email: email, password: pass);
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    final email = _email.text.trim();
    if (email.isEmpty) {
      setState(
          () => _error = 'Enter your email first, then tap reset.');
      return;
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (mounted) {
        setState(() {
          _error = null;
          _info = 'Password reset link sent to $email.';
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _friendly(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      padding: const EdgeInsets.all(AppSpace.lg + 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sign-in / register toggle.
          Row(children: [
            for (final (label, register) in const [
              ('Sign in', false),
              ('Create account', true)
            ])
              Padding(
                padding: const EdgeInsets.only(right: AppSpace.sm),
                child: ChoiceChip(
                  label: Text(label),
                  selected: _register == register,
                  onSelected: (_) => setState(() {
                    _register = register;
                    _error = null;
                    _info = null;
                  }),
                  selectedColor: AppColors.ink800,
                  labelStyle: AppType.button().copyWith(
                      fontSize: 13,
                      color: _register == register
                          ? Colors.white
                          : AppColors.ink700),
                ),
              ),
          ]),
          const SizedBox(height: AppSpace.md + 4),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: AppSpace.md),
          TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'Password',
              helperText: _register ? 'At least 6 characters' : null,
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_error!,
                style: AppType.bodySmall(color: AppColors.error)),
          ],
          if (_info != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_info!,
                style: AppType.bodySmall(color: AppColors.success)),
          ],
          const SizedBox(height: AppSpace.lg),
          SizedBox(
            width: double.infinity,
            child: GoldButton(
              label: _busy
                  ? 'Please wait…'
                  : _register
                      ? 'Create My Account'
                      : 'Sign In',
              icon: _register
                  ? Icons.person_add_alt
                  : Icons.login,
              onPressed: _busy ? () {} : _submit,
            ),
          ),
          const SizedBox(height: AppSpace.sm),
          TextButton(
            onPressed: _busy ? null : _reset,
            child: const Text('Forgot password? Send reset link'),
          ),
          const Divider(height: AppSpace.lg * 2),
          Text(
            'Use the same email you gave with your booking or request '
            'and everything appears here automatically.',
            style: AppType.bodySmall(color: AppColors.textTertiary),
          ),
        ],
      ),
    );
  }
}

/// The signed-in hub: requests + bookings tied to this email.
class _Hub extends StatelessWidget {
  const _Hub({required this.email});

  final String email;

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header row: identity + sign out.
        Reveal(
          child: Row(children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: AppColors.ink800,
              child: Text(
                  (email.isEmpty ? '?' : email[0]).toUpperCase(),
                  style: AppType.h3(color: AppColors.gold300)),
            ),
            const SizedBox(width: AppSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Assalam o Alaikum!',
                      style: AppType.h3().copyWith(fontSize: 17)),
                  Text(email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall(
                          color: AppColors.textSecondary)),
                ],
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => FirebaseAuth.instance.signOut(),
              icon: const Icon(Icons.logout, size: 16),
              label: const Text('Sign out'),
            ),
          ]),
        ),
        const SizedBox(height: AppSpace.xl),
        // Service requests (hotel / transport / flights).
        Reveal(
          child: _SectionList(
            title: 'My Requests',
            emptyText:
                'No hotel, transport or ticket requests under this '
                'email yet.',
            stream: db
                .collection('hotelRequests')
                .where('email', isEqualTo: email)
                .limit(25)
                .snapshots(),
            rowBuilder: (d) {
              final status =
                  HotelRequestStatus.byName(d['status'] as String?);
              return _Row(
                icon: switch (d['service'] as String? ?? 'hotel') {
                  'transport' => Icons.airport_shuttle_outlined,
                  'flight' => Icons.flight_takeoff,
                  _ => Icons.hotel_outlined,
                },
                title: '${d['number'] ?? ''} · ${d['hotel'] ?? ''}',
                subtitle: '${d['city'] ?? ''}',
                trailing: status.label,
                onTap: () => context.go('/track'),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpace.lg),
        // Package bookings.
        Reveal(
          delay: const Duration(milliseconds: 100),
          child: _SectionList(
            title: 'My Bookings',
            emptyText: 'No package bookings under this email yet.',
            stream: db
                .collection('bookings')
                .where('email', isEqualTo: email)
                .limit(25)
                .snapshots(),
            rowBuilder: (d) => _Row(
              icon: Icons.card_travel,
              title: d['packageTitle'] as String? ?? 'Package booking',
              subtitle: [
                if ((d['travelers'] as num?) != null)
                  '${d['travelers']} traveler'
                      '${(d['travelers'] as num) == 1 ? '' : 's'}',
                if (d['createdAt'] is String &&
                    DateTime.tryParse(d['createdAt'] as String) != null)
                  DateFormat('d MMM yyyy').format(
                      DateTime.parse(d['createdAt'] as String)
                          .toLocal()),
              ].join(' · '),
              trailing: (d['status'] as String? ?? 'pending')
                  .replaceAll('_', ' '),
              onTap: () => openWhatsApp(
                  message: 'Assalam o Alaikum! Update please on my '
                      'booking for "${d['packageTitle'] ?? ''}" '
                      '($email).'),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.xl),
        Reveal(
          delay: const Duration(milliseconds: 160),
          child: Wrap(spacing: AppSpace.md, runSpacing: AppSpace.md,
              children: [
                GoldButton(
                  label: 'Plan a New Trip',
                  icon: Icons.route_outlined,
                  onPressed: () => context.go('/plan'),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.go('/track'),
                  icon: const Icon(Icons.radar, size: 17),
                  label: const Text('Track a Request'),
                ),
              ]),
        ),
      ],
    );
  }
}

/// One titled live list backed by a Firestore stream.
class _SectionList extends StatelessWidget {
  const _SectionList({
    required this.title,
    required this.emptyText,
    required this.stream,
    required this.rowBuilder,
  });

  final String title;
  final String emptyText;
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final Widget Function(Map<String, dynamic>) rowBuilder;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      padding: const EdgeInsets.all(AppSpace.lg),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: stream,
        builder: (context, snap) {
          final docs = [...?snap.data?.docs];
          docs.sort((a, b) => (b.data()['createdAt'] as String? ?? '')
              .compareTo(a.data()['createdAt'] as String? ?? ''));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppType.h3().copyWith(fontSize: 17)),
              const SizedBox(height: AppSpace.sm),
              if (snap.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpace.lg),
                  child: Center(
                      child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: AppColors.gold500))),
                )
              else if (docs.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                      vertical: AppSpace.sm),
                  child: Text(emptyText,
                      style: AppType.bodySmall(
                          color: AppColors.textTertiary)),
                )
              else
                for (final d in docs) rowBuilder(d.data()),
            ],
          );
        },
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.sm + 2),
        child: Row(children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.ink50,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Icon(icon, size: 18, color: AppColors.ink500),
          ),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.body().copyWith(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary)),
                if (subtitle.isNotEmpty)
                  Text(subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall()
                          .copyWith(fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: AppSpace.sm),
          Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.gold100,
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: Text(trailing.toUpperCase(),
                style: AppType.eyebrow(color: AppColors.gold700)
                    .copyWith(fontSize: 9, letterSpacing: 1.1)),
          ),
        ]),
      ),
    );
  }
}
