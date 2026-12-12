import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import 'admin_providers.dart' show StaffAccessError;
import 'portal/department_portal.dart' show signOutOfConsole;

/// Shown when the staff record could not be read: says why, and what
/// to do about it.
class StaffAccessProblem extends StatefulWidget {
  const StaffAccessProblem({
    super.key,
    required this.error,
    required this.email,
    required this.onRetry,
    this.sendVerification,
    this.onSignOut = signOutOfConsole,
  });

  final Object error;
  final String email;
  final VoidCallback onRetry;

  /// Sends the verification email; replaced in tests.
  final Future<void> Function()? sendVerification;
  final VoidCallback onSignOut;

  @override
  State<StaffAccessProblem> createState() => _StaffAccessProblemState();
}

class _StaffAccessProblemState extends State<StaffAccessProblem> {
  bool _sending = false;
  String _note = '';

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _note = '';
    });
    try {
      await (widget.sendVerification ??
          () => FirebaseAuth.instance.currentUser!.sendEmailVerification())();
      _note = 'Email sent to ${widget.email}. Open the link in it, then '
          'press Check again.';
    } on FirebaseAuthException catch (e) {
      _note = e.code == 'too-many-requests'
          ? 'An email was sent a moment ago. Check the inbox and the spam '
              'folder, then press Check again.'
          : 'The email could not be sent (${e.code}). Ask the CEO to set '
              'your password in User Management instead.';
    } catch (_) {
      _note = 'The email could not be sent. Ask the CEO to set your '
          'password in User Management instead.';
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.error;
    final kind = e is StaffAccessError ? e.kind : 'other';
    final detail = e is StaffAccessError ? e.detail : '';
    final unverified = kind == 'unverified';
    final (title, text) = switch (kind) {
      'unverified' => (
          'This login is not verified yet',
          '${widget.email} is signed in, but its email address has not '
              'been verified, so the system will not open it. Press Send '
              'verification email and open the link, or ask the CEO to '
              'press the key button beside your name in User Management.'
        ),
      'timeout' => (
          'No answer from the server',
          'Your access could not be checked because the server did not '
              'answer. Check the internet connection and try again.'
        ),
      _ => (
          'Could not check your access',
          'Your access could not be checked. Check the internet '
              'connection and try again. If it keeps happening, send '
              'this screen to the CEO.'
        ),
    };
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpace.md),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                      unverified
                          ? Icons.mark_email_unread_outlined
                          : Icons.cloud_off_outlined,
                      size: 40),
                  const SizedBox(height: AppSpace.md),
                  Text(title,
                      key: const ValueKey('staff-access-title'),
                      textAlign: TextAlign.center,
                      style: AppType.h2Page()),
                  const SizedBox(height: AppSpace.sm),
                  Text(text,
                      textAlign: TextAlign.center,
                      style: AppType.bodySmall()),
                  if (detail.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.sm),
                    Text('Reason: $detail',
                        key: const ValueKey('staff-access-detail'),
                        style: AppType.bodySmall()),
                  ],
                  if (_note.isNotEmpty) ...[
                    const SizedBox(height: AppSpace.md),
                    Text(_note,
                        key: const ValueKey('staff-access-note'),
                        textAlign: TextAlign.center,
                        style: AppType.bodySmall()),
                  ],
                  const SizedBox(height: AppSpace.lg),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: AppSpace.sm,
                    runSpacing: AppSpace.sm,
                    children: [
                      if (unverified)
                        FilledButton(
                          key: const ValueKey('staff-access-send'),
                          onPressed: _sending ? null : _send,
                          child: Text(_sending
                              ? 'Sending…'
                              : 'Send verification email'),
                        ),
                      OutlinedButton(
                        key: const ValueKey('staff-access-retry'),
                        onPressed: widget.onRetry,
                        child: Text(unverified ? 'Check again' : 'Try again'),
                      ),
                      TextButton(
                        key: const ValueKey('staff-access-signout'),
                        onPressed: widget.onSignOut,
                        child: const Text('Sign out'),
                      ),
                    ],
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
