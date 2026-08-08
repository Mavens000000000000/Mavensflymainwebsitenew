import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/firebase/firebase_bootstrap.dart';

/// "Share Your Journey" — public review submission (ported from the
/// owner's original site). Submissions land DISABLED in the `reviews`
/// collection; the team approves them in Admin → CMS before they show.
class ShareJourneyButton extends StatelessWidget {
  const ShareJourneyButton({super.key});

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (_) => const _ShareJourneyDialog(),
      ),
      icon: const Icon(Icons.rate_review_outlined, size: 17),
      label: const Text('Share Your Journey'),
    );
  }
}

class _ShareJourneyDialog extends StatefulWidget {
  const _ShareJourneyDialog();

  @override
  State<_ShareJourneyDialog> createState() => _ShareJourneyDialogState();
}

class _ShareJourneyDialogState extends State<_ShareJourneyDialog> {
  final _name = TextEditingController();
  final _detail = TextEditingController();
  final _quote = TextEditingController();
  int _stars = 5;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _detail.dispose();
    _quote.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final quote = _quote.text.trim();
    if (name.isEmpty || quote.isEmpty) {
      setState(() => _error = 'Please add your name and your review.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      if (!FirebaseBootstrap.initialized) {
        throw Exception('offline');
      }
      await FirebaseFirestore.instance.collection('reviews').add({
        'name': name,
        'detail': _detail.text.trim(),
        'quote': quote,
        'stars': _stars,
        'order': 999,
        'enabled': false, // approved by the team before display
        'createdAt': FieldValue.serverTimestamp(),
      });
      if (mounted) setState(() => _sent = true);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not send right now — please try again, or share '
            'your review on WhatsApp.');
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.all(AppSpace.lg + 4),
          child: _sent ? _thanks(context) : _form(context),
        ),
      ),
    );
  }

  Widget _thanks(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle,
            size: 48, color: AppColors.success),
        const SizedBox(height: AppSpace.md),
        Text('Thank You!', style: AppType.h2().copyWith(fontSize: 24)),
        const SizedBox(height: AppSpace.sm),
        Text(
          'Your story has been sent successfully. It appears on the '
          'site once our team reviews it.',
          textAlign: TextAlign.center,
          style: AppType.body(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpace.lg),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Widget _form(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Share Your Journey',
              style: AppType.h2().copyWith(fontSize: 22)),
          const SizedBox(height: 4),
          Text('Your feedback helps us craft better experiences.',
              style: AppType.bodySmall(color: AppColors.textSecondary)),
          const SizedBox(height: AppSpace.md + 4),
          // Star rating.
          Row(children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                onPressed: () => setState(() => _stars = i),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
                icon: Icon(
                  i <= _stars
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  size: 30,
                  color: i <= _stars
                      ? AppColors.gold500
                      : AppColors.ink200,
                ),
              ),
          ]),
          const SizedBox(height: AppSpace.sm),
          TextField(
            controller: _name,
            maxLength: 80,
            decoration: const InputDecoration(
                labelText: 'Your name *', counterText: ''),
          ),
          const SizedBox(height: AppSpace.md),
          TextField(
            controller: _detail,
            decoration: const InputDecoration(
                labelText: 'Trip (optional)',
                hintText: 'e.g. Umrah with family, March 2026'),
          ),
          const SizedBox(height: AppSpace.md),
          TextField(
            controller: _quote,
            maxLines: 4,
            maxLength: 1200,
            decoration: const InputDecoration(
                labelText: 'Your review *',
                hintText: 'Share your honest thoughts about our service',
                counterText: '',
                alignLabelWithHint: true),
          ),
          if (_error != null) ...[
            const SizedBox(height: AppSpace.sm),
            Text(_error!,
                style: AppType.bodySmall(color: AppColors.error)),
          ],
          const SizedBox(height: AppSpace.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed:
                    _sending ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: AppSpace.sm),
              FilledButton.icon(
                onPressed: _sending ? null : _submit,
                icon: _sending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.send, size: 16),
                label: Text(_sending ? 'Sending…' : 'Submit Review'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
