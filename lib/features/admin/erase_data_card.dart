/// Settings, CEO only: erase every lead, booking, quotation and the
/// money records made from them. Asked for by the owner; it cannot be
/// undone, so the word must be typed.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/app_messenger.dart';
import '../../data/api_base.dart';
import '../../data/models/cms_models.dart' show Department;
import 'admin_providers.dart';
import 'widgets/admin_ui.dart';

/// Sends the erase. Returns how many records went.
typedef EraseTradingData = Future<int> Function({bool restartNumbers});

final eraseTradingDataProvider = Provider<EraseTradingData>((ref) => ({bool restartNumbers = false}) async {
      final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
      final r = await http
          .post(Uri.parse('$kApiBase/admin/erase-trading-data'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer $token',
              },
              body: json.encode(
                  {'confirm': 'ERASE', 'restartNumbers': restartNumbers}))
          .timeout(const Duration(minutes: 5));
      final m = json.decode(r.body);
      if (r.statusCode != 200 || m is! Map || m['ok'] != true) {
        throw Exception('refused');
      }
      return (m['total'] as num?)?.toInt() ?? 0;
    });

class EraseDataCard extends ConsumerWidget {
  const EraseDataCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(staffSelfProvider).value;
    if (me?.department != Department.superAdmin) {
      return const SizedBox.shrink();
    }
    return AdminPanel(
      padding: const EdgeInsets.all(AppSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Erase leads, bookings and quotations',
              style: AppType.h3().copyWith(fontSize: 18)),
          const SizedBox(height: AppSpace.sm),
          Text(
              'Removes every lead, booking and quotation, every imported '
              'traveller (visa entry), and every invoice, '
              'receipt, payment and ledger entry. Staff, customers, vendors, '
              'packages, rates and settings stay. This cannot be undone and '
              'no backup is made.',
              style: AppType.bodySmall(color: cc.textSecondary)),
          const SizedBox(height: AppSpace.md),
          OutlinedButton.icon(
            key: const ValueKey('erase-data-open'),
            style: OutlinedButton.styleFrom(foregroundColor: cc.error),
            icon: const Icon(Icons.delete_forever_outlined, size: 18),
            label: const Text('Erase all trading data'),
            onPressed: () => showDialog<void>(
                context: context, builder: (_) => const _Confirm()),
          ),
        ],
      ),
    );
  }
}

class _Confirm extends ConsumerStatefulWidget {
  const _Confirm();

  @override
  ConsumerState<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends ConsumerState<_Confirm> {
  final _word = TextEditingController();
  bool _busy = false;
  bool _restart = true;
  String? _error;

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  Future<void> _erase() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final navigator = Navigator.of(context);
    try {
      final total = await ref
          .read(eraseTradingDataProvider)(restartNumbers: _restart);
      navigator.pop();
      showRootSnack('Erased $total record${total == 1 ? '' : 's'}.'
          '${_restart ? ' Numbers start again from 0001.' : ''}');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Nothing may have been erased. Check your connection, '
            'look at the lists, and try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Erase all trading data?'),
        content: SingleChildScrollView(child: SizedBox(
          width: dialogWidth(context, 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'Every lead, booking, quotation, imported traveller (visa '
                  'entry), invoice, receipt, payment '
                  'and ledger entry will be removed for everyone. It cannot '
                  'be brought back.'),
              CheckboxListTile(
                key: const ValueKey('erase-data-restart'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _restart,
                onChanged:
                    _busy ? null : (v) => setState(() => _restart = v ?? true),
                title: const Text('Start document numbers again from 0001'),
                subtitle: const Text(
                    'Invoices, receipts, bookings, quotations and vouchers. '
                    'Untick to carry on from the last number.'),
              ),
              const SizedBox(height: AppSpace.md),
              TextField(
                key: const ValueKey('erase-data-word'),
                controller: _word,
                enabled: !_busy,
                onChanged: (_) => setState(() {}),
                decoration:
                    const InputDecoration(labelText: 'Type ERASE to confirm'),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppSpace.sm),
                Text(_error!, style: AppType.bodySmall(color: cc.error)),
              ],
            ],
          ),
        )),
        actions: [
          TextButton(
              onPressed: _busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
            key: const ValueKey('erase-data-confirm'),
            style: FilledButton.styleFrom(backgroundColor: cc.error),
            onPressed: _busy || _word.text.trim() != 'ERASE' ? null : _erase,
            child: Text(_busy ? 'Erasing…' : 'Erase everything'),
          ),
        ],
      );
}
