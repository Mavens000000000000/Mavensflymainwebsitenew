/// Debit and credit notes: an adjustment to what a customer, agent or
/// vendor account stands at, posted as a balanced journal with its own
/// number, date, reason and the user who made it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/typography.dart';
import '../../core/utils/format.dart';
import '../../data/finance_providers.dart';
import '../../data/invoice_payment.dart' show takenReceiptText;
import '../../data/models/finance_models.dart';
import '../../data/document_vault.dart';
import 'documents/document_widgets.dart';
import 'admin_providers.dart';
import 'posted_card.dart' show PostedEntry, PostedKind, PostedPlace;
import 'widgets/admin_ui.dart' show connectionFailed, rs;
import 'widgets/entry_shell.dart';
import 'widgets/search_picker.dart';
import 'widgets/unsaved_work.dart' show TypedWindow;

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

/// What was posted is said on a card, which this waits for.
Future<void> showNoteDialog(BuildContext context,
    {required bool credit}) async {
  final place = PostedPlace.of(context);
  final posted = await showDialog<PostedEntry>(
      context: context,
      barrierDismissible: false,
      builder: (_) => NoteDialog(credit: credit));
  if (posted != null) await place.show(posted);
}

class NoteDialog extends ConsumerStatefulWidget {
  const NoteDialog({super.key, required this.credit});
  final bool credit;

  @override
  ConsumerState<NoteDialog> createState() => _NoteState();
}

class _NoteState extends ConsumerState<NoteDialog> {
  final _amount = TextEditingController();
  final _reason = TextEditingController();
  final _against = TextEditingController();
  late final String _number = noteNumber(widget.credit, DateTime.now());
  late final _ref = TextEditingController(text: _number);
  Party? _party;
  String _dept = 'visas';
  DateTime _date = DateTime.now();
  String _error = '';
  bool _saving = false;

  /// A press never got its answer: the note may be in the ledger. The next
  /// one finds it there by its number.
  bool _unanswered = false;
  final _files = <PickedDoc>[];

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    _against.dispose();
    _ref.dispose();
    super.dispose();
  }

  /// Something is chosen or typed that closing would throw away.
  bool get _typed =>
      _party != null ||
      _files.isNotEmpty ||
      _ref.text.trim() != _number ||
      [_amount, _reason, _against].any((c) => c.text.trim().isNotEmpty);

  /// Another entry stands under [number]. Which one is said, and whether it
  /// is this very note, sent before without an answer: a second one beside it
  /// would count twice.
  String _takenWords(String number) {
    final there = (ref.read(finTxnsProvider).value ?? const <FinTxn>[])
        .where((t) => t.refNo == number && t.voucher == VoucherType.journal)
        .firstOrNull;
    final who = (ref.read(partiesProvider).value ?? const <Party>[])
        .where((p) => p.id == there?.partyId)
        .firstOrNull;
    final what = there == null
        ? ''
        : ' (${rs(there.amountPkr)}${who == null ? '' : ', ${who.name}'})';
    return _unanswered
        ? '$number is in the ledger already$what. Nothing was posted now. If '
            'it is this note, close the window and correct it in Vouchers; '
            'if not, give this one a number of its own.'
        : '$number belongs to another entry$what. Nothing was posted. Give '
            'this note a number of its own.';
  }

  Future<void> _save() async {
    final amount =
        parseAmount(_amount.text) ?? 0;
    final party = _party;
    final reason = _reason.text.trim();
    final ref0 = _ref.text.trim();
    final problem = party == null
        ? 'Choose the account.'
        : amount <= 0
            ? 'Enter the amount.'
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
    final words = '$kind $ref0 — ${party.name}: $reason'
        '${_against.text.trim().isEmpty ? '' : ' · Ref: ${_against.text.trim()}'}';
    try {
      final result = await ref.read(adminRepoProvider).autoPost(
            voucher: VoucherType.journal,
            refNo: ref0,
            amountPkr: amount,
            debitAccountId: a.debit,
            creditAccountId: a.credit,
            description: words,
            dept: _dept,
            partyId: party.id,
            date: _date,
            // The number may be typed: a note that has it already is not
            // written over.
            onlyNew: true,
          );
      if (!mounted) return;
      if (result == AutoPostResult.blockedByVoid) {
        return setState(() {
          _saving = false;
          _error = 'A voided entry already has this number. Change the '
              'number.';
        });
      }
      // The note is posted. Its proof is a separate matter: a file
      // that cannot be sent leaves the note exactly as it is.
      final by = ref.read(finPermsProvider);
      final sent = await uploadDocumentsFor(
          context, ref.read(documentVaultProvider), _files,
          category: 'invoice',
          link: DocLink('adjustment', ref0, '$kind $ref0 · ${party.name}'),
          partyId: party.id,
          partyName: party.name);
      if (!mounted) return;
      Navigator.pop(
          context,
          PostedEntry(
            kind: widget.credit
                ? PostedKind.creditNote
                : PostedKind.debitNote,
            number: ref0,
            by: by.email,
            names: {party.id: party.name},
            rows: [
              FinTxn(
                  voucher: VoucherType.journal,
                  date: _date,
                  debitAccountId: a.debit,
                  creditAccountId: a.credit,
                  amountPkr: amount,
                  partyId: party.id,
                  dept: _dept,
                  description: words,
                  refNo: ref0,
                  approved: by.can('approve')),
            ],
            says: [
              if (result == AutoPostResult.unchanged)
                '$kind $ref0 is in the ledger already. Nothing was posted '
                    'again.',
              if (sent.isNotEmpty) sent,
            ],
            again: (context) =>
                showNoteDialog(context, credit: widget.credit),
          ));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _unanswered = _unanswered || connectionFailed(e);
        _error = e is StateError
            ? e.message == takenReceiptText(ref0)
                ? _takenWords(ref0)
                : e.message
            : connectionFailed(e)
                ? 'The connection failed, so it is not known whether the note '
                    'was posted. Press Post note again: it is not posted '
                    'twice.'
                : 'The note was not posted. Try again.';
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
    final typed =
        parseAmount(_amount.text) ?? 0;
    return TypedWindow(
      typed: () => _typed,
      busy: _saving,
      what: widget.credit ? 'credit note' : 'debit note',
      unanswered: _unanswered,
      child: EntryDialogShell(
      icon: widget.credit
          ? Icons.remove_circle_outline
          : Icons.add_circle_outline,
      title: widget.credit ? 'New credit note' : 'New debit note',
      subtitle: widget.credit
          ? 'Lowers what a customer owes us: a refund or a discount.'
          : 'Raises what a customer owes us: an extra charge.',
      maxWidth: 580,
      error: _error,
      canClose: !_saving,
      info: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(effect.isEmpty ? 'Choose the account' : effect,
              key: const ValueKey('note-effect'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.bodySmall(color: cc.textSecondary)),
          Text(typed > 0 ? moneyPkr(typed) : 'PKR —',
              style: AppType.body().copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()])),
        ],
      ),
      actions: [
        TextButton(
            onPressed: _saving ? null : () => Navigator.maybePop(context),
            child: const Text('Cancel')),
        FilledButton.icon(
            key: const ValueKey('note-post'),
            onPressed: _saving ? null : _save,
            icon: const Icon(Icons.check, size: 18),
            label: Text(_saving ? 'Posting…' : 'Post note')),
      ],
      body: Theme(
        data: Theme.of(context).copyWith(
            visualDensity: VisualDensity.standard,
            inputDecorationTheme:
                Theme.of(context).inputDecorationTheme.copyWith(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 14),
                      constraints:
                          const BoxConstraints(minHeight: 48, maxHeight: 48),
                    )),
        child: SingleChildScrollView(
          child: LayoutBuilder(builder: (context, box) {
            const gap = 14.0;
            final inner = box.maxWidth - 34;
            final w = inner >= 440 ? (inner - gap) / 2 : inner;
            Widget cell(Widget child) => SizedBox(width: w, child: child);
            return Column(children: [
              EntrySection(
                'ACCOUNT',
                Icons.person_outline,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(SearchPickerField(
                    key: const ValueKey('note-party'),
                    label: 'Account *',
                    hint: 'Customer, agent or vendor',
                    icon: Icons.business_outlined,
                    value: _party?.id ?? '',
                    options: [
                      for (final p in parties)
                        PickOption(p.id, p.name,
                            subtitle: [
                              if (p.code.isNotEmpty) p.code,
                              if (p.phone.isNotEmpty) p.phone,
                            ].join(' · '),
                            tag: p.type),
                    ],
                    onChanged: (id) => setState(() {
                      _party =
                          parties.where((x) => x.id == id).firstOrNull;
                      _error = '';
                    }),
                  )),
                  cell(DropdownMenu<String>(
                    key: const ValueKey('note-dept'),
                    width: w,
                    label: const Text('Service'),
                    initialSelection: _dept,
                    onSelected: (v) => setState(() => _dept = v ?? _dept),
                    dropdownMenuEntries: [
                      for (final d in kNoteDepartments.entries)
                        DropdownMenuEntry(value: d.key, label: d.value),
                    ],
                  )),
                ]),
              ),
              EntrySection(
                'AMOUNT',
                Icons.payments_outlined,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(TextField(
                    key: const ValueKey('note-amount'),
                    controller: _amount,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    onChanged: (_) => setState(() => _error = ''),
                    decoration: const InputDecoration(
                        labelText: 'Amount *', prefixText: 'PKR  '),
                  )),
                  cell(InkWell(
                    key: const ValueKey('note-date'),
                    borderRadius: BorderRadius.circular(8),
                    onTap: () async {
                      final d = await showDatePicker(
                          context: context,
                          initialDate: _date,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now());
                      if (d != null) setState(() => _date = d);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                          labelText: 'Date *',
                          suffixIcon: Icon(Icons.event_outlined, size: 18)),
                      child: Text(_date.toIso8601String().substring(0, 10),
                          style: AppType.body()),
                    ),
                  )),
                ]),
              ),
              EntrySection(
                'REFERENCE',
                Icons.tag,
                Wrap(spacing: gap, runSpacing: gap, children: [
                  cell(TextField(
                    key: const ValueKey('note-ref'),
                    controller: _ref,
                    decoration:
                        const InputDecoration(labelText: 'Note number *'),
                  )),
                  cell(TextField(
                    key: const ValueKey('note-against'),
                    controller: _against,
                    decoration: const InputDecoration(
                        labelText: 'Against invoice or reference number',
                        hintText: 'MF-INV-… or the bank reference'),
                  )),
                  SizedBox(
                    width: inner,
                    child: TextField(
                      key: const ValueKey('note-reason'),
                      controller: _reason,
                      onChanged: (_) => setState(() => _error = ''),
                      decoration:
                          const InputDecoration(labelText: 'Reason *'),
                    ),
                  ),
                  SizedBox(
                    width: inner,
                    child: AttachDocumentsField(
                        key: const ValueKey('note-files'),
                        files: _files,
                        label: 'Attach proof (optional)'),
                  ),
                ]),
              ),
            ]);
          }),
        ),
      ),
      ),
    );
  }
}
