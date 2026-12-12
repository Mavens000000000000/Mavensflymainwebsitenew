/// Debit and credit notes: an adjustment to what a customer, agent or
/// vendor account stands at, posted as a balanced journal with its own
/// number, date, reason and the user who made it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/models/finance_models.dart';
import 'admin_providers.dart';

const kNoteDepartments = <String, String>{
  'visas': 'Visa',
  'ticketing': 'Ticketing',
  'hotels': 'Hotels',
  'transport': 'Transport',
  'umrah': 'Umrah',
  'tours': 'Tours',
};

/// The two accounts of a note. A credit note LOWERS what the party owes
/// us (or raises what we owe a vendor); a debit note does the reverse.
({String debit, String credit}) noteAccounts(
    {required bool credit, required bool vendor, required String dept}) {
  if (vendor) {
    return credit
        ? (debit: cosAccountFor(dept), credit: kAccountsPayableId)
        : (debit: kAccountsPayableId, credit: cosAccountFor(dept));
  }
  return credit
      ? (debit: salesAccountFor(dept), credit: kAccountsReceivableId)
      : (debit: kAccountsReceivableId, credit: salesAccountFor(dept));
}

/// `MF-CN-261212-093015`: the kind, the day and the second it was made.
String noteNumber(bool credit, DateTime now) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'MF-${credit ? 'CN' : 'DN'}-${two(now.year % 100)}${two(now.month)}'
      '${two(now.day)}-${two(now.hour)}${two(now.minute)}${two(now.second)}';
}

Future<void> showNoteDialog(BuildContext context, {required bool credit}) =>
    showDialog<void>(
        context: context, builder: (_) => NoteDialog(credit: credit));

class NoteDialog extends ConsumerStatefulWidget {
  const NoteDialog({super.key, required this.credit});
  final bool credit;

  @override
  ConsumerState<NoteDialog> createState() => _NoteState();
}

class _NoteState extends ConsumerState<NoteDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  late final _ref =
      TextEditingController(text: noteNumber(widget.credit, DateTime.now()));
  Party? _party;
  String _dept = 'visas';
  DateTime _date = DateTime.now();
  String _error = '';
  bool _saving = false;

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _ref.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount =
        int.tryParse(_amount.text.replaceAll(RegExp(r'[,\s]'), '')) ?? 0;
    final party = _party;
    final reason = _reason.text.trim();
    final ref0 = _ref.text.trim();
    final problem = party == null
        ? 'Choose the account.'
        : amount <= 0
            ? 'Enter the amount in whole rupees.'
            : reason.length < 4
                ? 'Write the reason.'
                : ref0.isEmpty
                    ? 'The note needs its number.'
                    : '';
    if (problem.isNotEmpty) return setState(() => _error = problem);
    setState(() {
      _saving = true;
      _error = '';
    });
    final kind = widget.credit ? 'Credit note' : 'Debit note';
    final a = noteAccounts(
        credit: widget.credit, vendor: party!.type == 'vendor', dept: _dept);
    try {
      final result = await ref.read(adminRepoProvider).autoPost(
            voucher: VoucherType.journal,
            refNo: ref0,
            amountPkr: amount,
            debitAccountId: a.debit,
            creditAccountId: a.credit,
            description: '$kind $ref0 — ${party.name}: $reason',
            dept: _dept,
            partyId: party.id,
            date: _date,
          );
      if (!mounted) return;
      if (result == AutoPostResult.blockedByVoid) {
        return setState(() {
          _saving = false;
          _error = 'A voided entry already has this number. Change the '
              'number.';
        });
      }
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('$kind $ref0 posted: ${moneyPkr(amount)} on '
              '${party.name}.')));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'The note was not posted. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final parties = [
      for (final p in ref.watch(partiesProvider).value ?? const <Party>[])
        if (p.enabled) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final vendor = _party?.type == 'vendor';
    final effect = _party == null
        ? ''
        : vendor
            ? widget.credit
                ? 'We will owe ${_party!.name} more.'
                : 'We will owe ${_party!.name} less.'
            : widget.credit
                ? '${_party!.name} will owe us less.'
                : '${_party!.name} will owe us more.';
    return AlertDialog(
      title: Text(widget.credit ? 'Add credit note' : 'Add debit note'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownMenu<Party>(
              key: const ValueKey('note-party'),
              width: 440,
              enableFilter: true,
              requestFocusOnTap: true,
              label: const Text('Customer, agent or vendor *'),
              onSelected: (p) => setState(() => _party = p),
              dropdownMenuEntries: [
                for (final p in parties)
                  DropdownMenuEntry(
                      value: p, label: '${p.name} (${p.type})'),
              ],
            ),
            const SizedBox(height: 10),
            DropdownMenu<String>(
              key: const ValueKey('note-dept'),
              width: 440,
              label: const Text('Service'),
              initialSelection: _dept,
              onSelected: (v) => setState(() => _dept = v ?? _dept),
              dropdownMenuEntries: [
                for (final d in kNoteDepartments.entries)
                  DropdownMenuEntry(value: d.key, label: d.value),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('note-amount'),
              controller: _amount,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                  isDense: true, labelText: 'Amount (PKR) *'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('note-reason'),
              controller: _reason,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Reason and the invoice it is against *'),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('note-ref'),
                  controller: _ref,
                  decoration: const InputDecoration(
                      isDense: true, labelText: 'Note number'),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const ValueKey('note-date'),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: Text(_date.toIso8601String().substring(0, 10)),
                onPressed: () async {
                  final d = await showDatePicker(
                      context: context,
                      initialDate: _date,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now());
                  if (d != null) setState(() => _date = d);
                },
              ),
            ]),
            if (effect.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(effect,
                    key: const ValueKey('note-effect'),
                    style: AppType.bodySmall()),
              ),
            if (_error.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error,
                    key: const ValueKey('note-error'),
                    style: AppType.bodySmall(
                        color: Theme.of(context).colorScheme.error)),
              ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
            key: const ValueKey('note-post'),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Posting…' : 'Post note')),
      ],
    );
  }
}
