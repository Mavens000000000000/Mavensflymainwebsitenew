/// The safeguards on screen: a record's history, approvals, overdue
/// invoices, the month-end lock with its settings, and WhatsApp.
library;

import '../../data/service_posting.dart' show linkInvoiceTravellers;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/utils/export/file_ready_sheet.dart';
import '../../core/utils/format.dart' show count, money2;
import '../../core/utils/export/csv_download_stub.dart'
    if (dart.library.js_interop) '../../core/utils/export/csv_download_web.dart';
import '../../core/widgets/package_card.dart' show formatPkr;
import '../../data/document_vault.dart' show docSize;
import '../../data/invoice_money_move.dart';
import '../../data/models/cms_models.dart';
import '../../data/safeguards_api.dart';
import 'admin_providers.dart';
import '../../data/invoice_payment.dart' show receiptSeenFromMap;
import 'widgets/admin_ui.dart' show confirmDialog, failureText, showFailure;

void _say(BuildContext context, String text, {bool error = false}) {
  if (!context.mounted) return;
  // One at a time: what was done never waits behind "Preparing…".
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        backgroundColor: error ? cc.error : null,
        duration: Duration(seconds: error ? 8 : 4),
        content: Text(text)));
}

String _when(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '' : DateFormat('d MMM yyyy, h:mm a').format(d.toLocal());
}

/// What the CEO reads about the automatic copies, a line for each place:
/// when its last good copy was made, or in red why there is none since and
/// what to do about it. The reasons come from the server
/// (functions/offsite-backup.js), each with its next step.
List<({String text, bool bad})> backupLines(Map<String, dynamic> b) {
  final d = b['drive'] is Map ? b['drive'] as Map : null;
  final files = b['files'] is List ? b['files'] as List : const [];
  final newest = files.isNotEmpty && files.first is Map
      ? files.first as Map
      : const {};
  final onServer = b['configured'] == true;
  final driveAt = _when(d?['at']);
  final driveError = '${d?['error'] ?? ''}';

  ({String text, bool bad}) failed(String where, String at, String error) => (
        text: at.isEmpty
            ? 'There is no copy $where yet. $error'
            : 'The last good copy $where is from $at. $error',
        bad: true
      );
  String size(Object? bytes) => docSize((bytes as num? ?? 0).toInt());

  return [
    if (driveError.isNotEmpty)
      failed('in Google Drive', driveAt, driveError)
    else if (d?['connected'] == true)
      (
        text: 'Every night a full copy goes to the company Google Drive, in '
            'the folder “${d!['folder']}”. '
            '${driveAt.isEmpty ? 'The first copy has not been made yet.' : 'Last copy: $driveAt, ${count(d['records'] as num?)} records, ${size(d['bytes'])}.'}',
        bad: false
      )
    else if (!onServer)
      (
        text: 'Not set up: the company Google Drive is not connected. '
            'Connect it in Documents and a copy is made every night. Until '
            'then, use Download full backup in Settings.',
        bad: false
      )
    else if (d != null)
      (
        text: 'No copy goes to Google Drive: it is not connected. Connect it '
            'in Documents, so that a copy is kept away from the server too.',
        bad: false
      ),
    if (onServer)
      if ('${b['error'] ?? ''}'.isNotEmpty)
        failed('on the server', _when(newest['at']), '${b['error']}')
      else
        (
          text: 'Every night a full copy is kept on the server, the last 30 '
              'of them. '
              '${newest.isEmpty ? 'The first copy has not been made yet.' : 'Last copy: ${_when(newest['at'])}, ${size(newest['bytes'])}.'}',
          bad: false
        ),
  ];
}

/// A dialog that loads a list once and shows it, or the reason it
/// could not.
class _Loaded<T> extends StatelessWidget {
  const _Loaded(
      {required this.title,
      required this.future,
      required this.builder,
      this.width = 720});
  final String title;
  final Future<T> future;
  final Widget Function(BuildContext, T) builder;
  final double width;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: width,
          child: FutureBuilder<T>(
            future: future,
            builder: (context, snap) {
              if (snap.hasError) {
                return Text('${snap.error}',
                    key: const ValueKey('safeguard-error'),
                    style: AppType.body(color: cc.error));
              }
              if (!snap.hasData) {
                return const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()));
              }
              return SingleChildScrollView(
                  child: builder(context, snap.data as T));
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close')),
        ],
      );
}

// ── History ───────────────────────────────────────────────────────
Future<void> showRecordHistory(BuildContext context,
        {required String recordId,
        required String number,
        Future<List<Map<String, dynamic>>> Function(String)? load}) =>
    showDialog<void>(
        context: context,
        builder: (_) => _Loaded<List<Map<String, dynamic>>>(
              title: 'History of $number',
              future: (load ?? fetchRecordHistory)(recordId),
              builder: (context, entries) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (entries.isEmpty)
                      Text(
                          'No change has been recorded since history began '
                          '(15 December 2026).',
                          key: const ValueKey('history-empty'),
                          style: AppType.body(color: cc.textSecondary)),
                    for (final e in entries) ...[
                      Text(
                          '${_when(e['at'])} · ${e['byName'] ?? e['by']} · '
                          '${e['action']}',
                          style: AppType.bodySmall()
                              .copyWith(fontWeight: FontWeight.w700)),
                      if ('${e['note'] ?? ''}'.isNotEmpty)
                        Text('${e['note']}', style: AppType.bodyDense()),
                      for (final c in (e['changes'] as List? ?? const []))
                        if (c is Map)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: SelectableText(
                                '${c['field']}: ${c['from']}  ›  ${c['to']}',
                                style: AppType.bodyDense()),
                          ),
                      Divider(height: AppSpace.md, color: cc.line),
                    ],
                  ]),
            ));

// ── WhatsApp ──────────────────────────────────────────────────────
/// Sends [message] (and the PDF) from the company number when it is
/// set up; otherwise downloads the PDF and opens WhatsApp with the
/// message ready, for the member of staff to press Send.
Future<void> sendOnWhatsapp(BuildContext context,
    {required String phone,
    required String message,
    required String label,
    Future<Uint8List> Function()? buildPdf,
    String filename = 'document.pdf'}) async {
  if (whatsappNumber(phone).isEmpty) {
    _say(context, 'There is no WhatsApp number on this record. Add the '
        'phone number with its country code first.', error: true);
    return;
  }
  // One at a time: a second press while the first is on its way made a
  // second PDF, and sent the customer a second message.
  if (_sendingNow) {
    _say(context, 'Already preparing: please wait.');
    return;
  }
  _sendingNow = true;
  _say(context, 'Preparing $label…');
  try {
    await _handOver(context,
        phone: phone, message: message, label: label,
        buildPdf: buildPdf, filename: filename);
  } finally {
    _sendingNow = false;
  }
}

bool _sendingNow = false;

Future<void> _handOver(BuildContext context,
    {required String phone,
    required String message,
    required String label,
    Future<Uint8List> Function()? buildPdf,
    required String filename}) async {
  Uint8List? pdf;
  try {
    pdf = await buildPdf?.call();
  } catch (_) {
    if (context.mounted) {
      _say(context, 'The PDF could not be made.', error: true);
    }
    return;
  }
  String? why;
  try {
    await sendWhatsappFromCompany(
        to: phone, message: message, label: label, pdf: pdf, filename: filename);
    if (context.mounted) {
      _say(context, '$label sent on WhatsApp from the company number.');
    }
    return;
  } on SafeguardRefused catch (e) {
    // 503: no company number yet. Anything else is said, then the
    // same hand-over happens so the customer still gets it.
    if (e.status != 503) why = e.message;
  }
  if (pdf != null) await downloadBytesFile(filename, pdf, 'application/pdf');
  final opened = await launchUrl(Uri.parse(whatsappLink(phone, message)),
      mode: LaunchMode.externalApplication);
  if (!context.mounted) return;
  _say(
      context,
      '${why == null ? '' : '$why '}'
      '${opened ? 'WhatsApp is open with the message ready' : 'WhatsApp could not be opened'}'
      '${pdf == null ? '.' : savesThroughSheet ? '; send $filename from the "Your file is ready" box.' : '; $filename is being downloaded: attach it from your downloads.'}',
      error: !opened);
}

/// The reminder sent to a party that owes money.
String reminderMessage(Map<String, dynamic> party, {String company = 'MavensFLY'}) {
  final lines = [
    for (final i in (party['invoices'] as List? ?? const []))
      if (i is Map)
        '• ${i['number']} — ${formatPkr((i['duePkr'] as num))} '
            '(${i['days']} days)',
  ];
  return 'Assalam o Alaikum ${party['name']},\n'
      'This is a kind reminder from $company. The following '
      '${lines.length == 1 ? 'invoice is' : 'invoices are'} still '
      'outstanding:\n${lines.join('\n')}\n'
      'Total due: ${formatPkr((party['duePkr'] as num))}.\n'
      'Kindly arrange the payment at your earliest. Thank you.';
}

// ── Overdue ───────────────────────────────────────────────────────
Future<void> showOverdue(BuildContext context,
        {Future<Map<String, dynamic>> Function()? load}) =>
    showDialog<void>(
        context: context,
        builder: (_) => _Loaded<Map<String, dynamic>>(
              title: 'Overdue invoices',
              width: 820,
              future: (load ?? fetchOverdue)(),
              builder: (context, data) {
                final parties = [
                  for (final p in (data['parties'] as List? ?? const []))
                    if (p is Map) Map<String, dynamic>.from(p),
                ];
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          parties.isEmpty
                              ? 'Nothing is overdue.'
                              : '${data['invoices']} invoices unpaid for '
                                  '${data['days']} days or more · '
                                  '${formatPkr((data['totalPkr'] as num))} due',
                          key: const ValueKey('overdue-summary'),
                          style: AppType.body(color: cc.textSecondary)),
                      const SizedBox(height: AppSpace.md),
                      for (final p in parties)
                        Container(
                          key: ValueKey('overdue-${p['name']}'),
                          margin: const EdgeInsets.only(bottom: AppSpace.sm),
                          padding: const EdgeInsets.all(AppSpace.md),
                          decoration: BoxDecoration(
                              border: Border.all(color: cc.line),
                              borderRadius:
                                  BorderRadius.circular(AppRadius.md)),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(children: [
                                  Expanded(
                                    child: Text(
                                        '${p['agent'] == true ? 'Agent' : 'Customer'}: '
                                        '${p['name']} · '
                                        '${formatPkr((p['duePkr'] as num))} · '
                                        'oldest ${p['oldestDays']} days',
                                        style: AppType.body().copyWith(
                                            fontWeight: FontWeight.w700)),
                                  ),
                                  OutlinedButton.icon(
                                      key: ValueKey('overdue-remind-${p['name']}'),
                                      icon: const Icon(Icons.chat_outlined,
                                          size: 16),
                                      label: const Text('Remind on WhatsApp'),
                                      onPressed: () => sendOnWhatsapp(context,
                                          phone: '${p['phone']}',
                                          message: reminderMessage(p),
                                          label: 'Reminder to ${p['name']}')),
                                ]),
                                for (final i
                                    in (p['invoices'] as List? ?? const []))
                                  if (i is Map)
                                    Text(
                                        '${i['number']} · ${i['date']} · '
                                        '${formatPkr((i['duePkr'] as num))} due of '
                                        '${formatPkr((i['totalPkr'] as num))} · '
                                        '${i['days']} days',
                                        style: AppType.bodyDense()),
                              ]),
                        ),
                    ]);
              },
            ));

// ── Approvals ─────────────────────────────────────────────────────
/// Applies an approved change with the requester's own login, and answers
/// what the window says about it: "Applied.", or the sentence the invoice
/// form would show when the change landed and the ledger did not follow.
///
/// The change is made FIRST and the approval marked as used after it, so a
/// refusal never uses it up: it used to be marked before the change was
/// tried, and a change refused in that very moment was gone, while the list
/// called it applied. Refused in words because the books changed while it
/// waited, the approval is of no use any more: it is withdrawn, and the
/// person who asked opens the record again or asks afresh. Refused by the
/// database, or by something that passes, it is kept. An approval is still
/// never applied twice: marked as used it leaves the list, and the same
/// approval pressed in two windows at once is refused by the change itself
/// the second time (the invoice is cancelled already, the receipt was
/// corrected in the meantime, the same invoice is saved once more). Once
/// approved, a request is not rejected any more (functions/safeguards.js,
/// decideApproval), so nothing is applied that the CEO took back.
Future<String> applyApproved(WidgetRef ref, Map<String, dynamic> a) async {
  // Refused in words, with nothing written.
  Future<Never> refuse(String why) async {
    if (approvalStillGood(why)) {
      throw StateError('$why The approval is kept.');
    }
    try {
      await withdrawApproval('${a['id']}');
    } catch (_) {
      // It stays in the list, with Withdraw request beside it.
    }
    throw StateError('$why Ask for a new approval; this one cannot be used '
        'any more.');
  }

  final repo = ref.read(adminRepoProvider);
  final type = '${a['type']}';
  if (a['status'] != 'approved' || a['mine'] != true) {
    throw StateError('This approval cannot be applied: it is '
        '${a['status'] == 'approved' ? 'not yours' : '${a['status']}'}. Only '
        'the person who asked applies an approved change.');
  }
  final held = a['payload'] is Map
      ? Map<String, dynamic>.from(a['payload'] as Map)
      : <String, dynamic>{};
  // The copy as it was opened when the approval was asked for, where the
  // window sent it along: the price corrected or the invoice given to
  // another account since, the approval would put them back.
  final openedHeld = held['opened'];
  final opened = openedHeld is Map
      ? InvoiceDoc.fromMap('${held['existingId'] ?? held['docId'] ?? ''}',
          Map<String, dynamic>.from(openedHeld))
      : null;
  // The invoice also goes to another account, and it was answered where
  // the money received on it belongs. That money has to be on it still,
  // on the same account, before anything is used up or written: the whole
  // of it, and the part applied with Excess Amount, which another desk
  // may have exchanged for a receipt of the same amount meanwhile.
  final answer = InvoiceMoneyAnswer.values.asNameMap()['${held['moneyAnswer']}'];
  InvoiceMoney? money;
  if (answer != null) {
    final id = '${held['existingId']}';
    final asked = InvoiceDoc.fromMap(
        id, Map<String, dynamic>.from(held['doc'] as Map));
    // With the copy as it was opened, the question is asked again as the
    // invoice form asks it: given to another account, cancelled, corrected
    // in price or paid further since, the answer is of no use any more.
    try {
      money = opened != null
          ? await repo.moneyOnMovedInvoice(opened, asked)
          : await repo.moneyOnStoredInvoice(id, asked);
    } on StateError catch (e) {
      await refuse(e.message);
    }
    final appliedHeld = held['moneyAppliedPkr'] as num?;
    if (money == null ||
        money.totalPkr != held['moneyPkr'] ||
        money.from.id != held['moneyFrom'] ||
        (appliedHeld != null && money.allocatedPkr != money2(appliedHeld)) ||
        // Received further since the question (the applied part exchanged
        // for a receipt, with the total unchanged): the copy would show less
        // paid than the receipts that go with the invoice.
        money2(asked.paidPkr) < money.staysPkr(answer)) {
      await refuse('The money received on ${a['number']} changed since '
          'this was sent for approval. Nothing was saved. Open the invoice '
          'and save it again.');
    }
  }
  if (held['doc'] is! Map) {
    await refuse('This approval carries no record to apply.');
  }
  final doc = InvoiceDoc.fromMap(
      '${held['docId']}', Map<String, dynamic>.from(held['doc'] as Map));
  // Paid may have changed while it waited. What cannot be done any more
  // is refused here, in words, before anything is written. (The money of an
  // invoice that changes its account was looked at above.)
  if (money == null) {
    try {
      await repo.checkApproved(type, doc,
          existingId: held['existingId'] as String?,
          paidWhenOpened: held['paidWhenOpened'] as num?,
          opened: opened,
          amountPkr: held['amountPkr'] as num?,
          paidAt: DateTime.tryParse('${held['paidAt'] ?? ''}'),
          seen: receiptSeenFromMap(held['seen']));
    } on StateError catch (e) {
      await refuse(e.message);
    }
  }
  // The imported travellers held for a discounted invoice become its
  // own before that too: one taken meanwhile stops here.
  final rowIds = [
    for (final i in doc.items)
      if (type == 'discount' && i.rowId.isNotEmpty) i.rowId,
  ];
  if (rowIds.isNotEmpty) {
    await linkInvoiceTravellers(
        number: doc.number,
        ids: rowIds,
        partyType: doc.partyType,
        agentId: doc.agentId,
        agentName: doc.customerName,
        customerName: doc.customerName,
        amounts: {
          for (final i in doc.items)
            if (i.rowId.isNotEmpty) i.rowId: i.totalPkr,
        });
  }
  var said = 'Applied.';
  try {
    switch (type) {
      case 'discount':
        // The copy is from the day the discount was asked for: Paid may
        // have changed since (none is named on an older request).
        final saved = money == null
            ? await repo.saveInvoice(doc,
                existingId: held['existingId'] as String?,
                paidWhenOpened: held['paidWhenOpened'] as num?,
                opened: opened)
            : await repo.saveInvoiceWithMoney(doc,
                money: money,
                answer: answer!,
                paidWhenOpened: held['paidWhenOpened'] as num?,
                opened: opened);
        // The same words as the invoice form: saved and posted, saved with
        // a note on its advance, or saved and NOT in the ledger.
        if (saved.reason.isNotEmpty) {
          said = saved.ledgerPosted
              ? 'Applied, and posted to the ledger. ${saved.reason}'
              : 'Applied, but not posted to the ledger. ${saved.reason}';
        }
      case 'refund':
        final done = await repo.cancelInvoiceDoc(doc,
            refund: true, refundPkr: (held['refundPkr'] as num? ?? 0));
        if (done.note.isNotEmpty) said = 'Applied. ${done.note}';
      case 'receipt':
        await repo.editReceipt(doc,
            amountPkr: (held['amountPkr'] as num),
            method: '${held['method']}',
            paidAt: DateTime.parse('${held['paidAt']}'),
            reference: '${held['reference'] ?? ''}',
            seen: receiptSeenFromMap(held['seen']));
      default:
        throw StateError('Unknown approval type "$type". Nothing was changed.');
    }
  } on StateError catch (e) {
    // Refused in words: the books changed in that very moment. Nothing was
    // written.
    await refuse(e.message);
  } catch (e) {
    // The database refused it, or did not answer. In plain words, never the
    // database's own text, and the approval is kept.
    throw StateError(e.toString().contains('permission-denied')
        ? '${failureText(e)} Nothing was changed. The approval is kept.'
        : 'The database did not answer just now, so nothing was changed. The '
            'approval is kept. Try again in a minute.');
  }
  // It is done: the approval is used up. Marked as used already (the same
  // window twice, or two windows), the change above was refused or made no
  // difference, and the list is only brought up to date.
  try {
    await takeApproval('${a['id']}');
  } on SafeguardRefused catch (e) {
    said = '$said The approval was not marked as used (${e.message}). If it '
        'still shows here, do not apply it again.';
  }
  return said;
}

Future<void> showApprovals(BuildContext context) => showDialog<void>(
    context: context, builder: (_) => const _ApprovalsDialog());

/// Whether an approval can still be applied later, after [refusal] said why
/// it was not applied now: the database did not answer, the CEO can open the
/// month again, or one thing has to be done first. After any other refusal
/// the record has moved on without it, and it is of no use any more.
bool approvalStillGood(String refusal) => const [
      'Try again',
      'reopen the month',
      'cannot change yet',
      'Un-void it',
    ].any(refusal.contains);

/// Whether [approval], as the server lists it for this login, still calls
/// for something: an answer from it, or its own request that waits or was
/// approved and is not applied yet. The server keeps what is applied,
/// rejected or withdrawn in the list; the bell has said so, or the person
/// did it himself.
bool approvalWaits(Map<String, dynamic> approval) =>
    approval['canDecide'] == true ||
    (approval['mine'] == true &&
        const ['pending', 'approved'].contains(approval['status']));

/// Whether any approval waits for this login. Outside Accounts the button
/// Approvals stands above the invoices only then. Not known, or no answer
/// from the server: no button; the bell still opens the window.
final approvalsWaitingProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return (await fetchApprovals()).any(approvalWaits);
  } catch (_) {
    return false;
  }
});

class _ApprovalsDialog extends ConsumerStatefulWidget {
  const _ApprovalsDialog();
  @override
  ConsumerState<_ApprovalsDialog> createState() => _ApprovalsDialogState();
}

class _ApprovalsDialogState extends ConsumerState<_ApprovalsDialog> {
  late Future<List<Map<String, dynamic>>> _list = fetchApprovals();
  bool _busy = false;

  /// [done] is said unless [work] answers its own words.
  Future<void> _do(Future<Object?> Function() work, String done) async {
    setState(() => _busy = true);
    try {
      final said = await work();
      if (mounted) {
        _say(context, said is String && said.isNotEmpty ? said : done);
      }
    } catch (e) {
      if (mounted) {
        // Inside this window a bar at the bottom of the page lies behind
        // it, unseen on a phone and dimmed on a laptop: the refusal is
        // said on top, in a small "Not done" window with one OK button.
        await showFailure(
            context, e is StateError ? e.message : failureText(e));
      }
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _list = fetchApprovals();
      });
      ref.invalidate(approvalsWaitingProvider);
    }
  }

  /// Approved, and it will not be applied: the customer went elsewhere, say.
  /// Asked first, because the approval is gone after it.
  Future<void> _withdraw(Map<String, dynamic> a) async {
    final sure = await confirmDialog(context,
        title: 'Withdraw this request?',
        message: '${a['summary']} was approved. Withdrawn, it cannot be '
            'applied any more. Ask again if you still need it.',
        confirmLabel: 'Withdraw request');
    if (sure && mounted) {
      await _do(() => withdrawApproval('${a['id']}'),
          'Withdrawn. Nothing was changed.');
    }
  }

  @override
  Widget build(BuildContext context) => _Loaded<List<Map<String, dynamic>>>(
        title: 'Approvals',
        future: _list,
        builder: (context, list) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (list.isEmpty)
                Text('Nothing is waiting for approval.',
                    style: AppType.body(color: cc.textSecondary)),
              for (final a in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.md),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${a['summary']}',
                            style: AppType.body()
                                .copyWith(fontWeight: FontWeight.w700)),
                        Text(
                            '${'${a['status']}'.toUpperCase()} · asked by '
                            '${a['requestedByName']} · ${_when(a['at'])}'
                            '${a['decidedBy'] == null ? '' : ' · decided by ${a['decidedBy']}'}'
                            '${'${a['decisionNote'] ?? ''}'.isEmpty ? '' : ' · ${a['decisionNote']}'}',
                            style: AppType.bodySmall(color: cc.textSecondary)),
                        Wrap(
                            spacing: AppSpace.sm,
                            runSpacing: AppSpace.sm,
                            children: [
                          if (a['canDecide'] == true) ...[
                            FilledButton(
                                key: ValueKey('approve-${a['id']}'),
                                onPressed: _busy
                                    ? null
                                    : () => _do(
                                        () => decideApproval('${a['id']}',
                                            approve: true),
                                        'Approved. The person who asked can '
                                            'now apply it.'),
                                child: const Text('Approve')),
                            OutlinedButton(
                                key: ValueKey('reject-${a['id']}'),
                                onPressed: _busy
                                    ? null
                                    : () => _do(
                                        () => decideApproval('${a['id']}',
                                            approve: false),
                                        'Rejected.'),
                                child: const Text('Reject')),
                          ],
                          if (a['mine'] == true &&
                              a['status'] == 'approved') ...[
                            FilledButton(
                                key: ValueKey('apply-${a['id']}'),
                                onPressed: _busy
                                    ? null
                                    : () => _do(
                                        () => applyApproved(ref, a),
                                        'Applied.'),
                                child: const Text('Apply the change')),
                            OutlinedButton(
                                key: ValueKey('withdraw-${a['id']}'),
                                onPressed: _busy ? null : () => _withdraw(a),
                                child: const Text('Withdraw request')),
                          ],
                        ]),
                      ]),
                ),
            ]),
      );
}

/// Queues a change that is over the limit; true when it was queued
/// (the caller must then NOT apply it).
Future<bool> queueIfOverLimit(BuildContext context,
    {required Books books,
    required String type,
    required num amountPkr,
    required String recordId,
    required String number,
    required String summary,
    required Map<String, dynamic> payload}) async {
  if (!books.needsApproval(amountPkr)) return false;
  try {
    await requestApproval(
        type: type,
        recordId: recordId,
        number: number,
        amountPkr: amountPkr.abs(),
        summary: summary,
        payload: payload);
    if (context.mounted) {
      // The button Approvals comes up behind the form, for whoever asked.
      ProviderScope.containerOf(context, listen: false)
          .invalidate(approvalsWaitingProvider);
      _say(context, '$summary is over the limit of '
          '${formatPkr(books.approvalLimitPkr)}, so it was sent to the CEO '
          'and the manager for approval. Nothing was changed yet. Open '
          'Approvals to apply it once approved.');
    }
  } on SafeguardRefused catch (e) {
    if (context.mounted) _say(context, e.message, error: true);
  }
  return true;
}

// ── Books: month-end lock, limits, WhatsApp, backups ──────────────
Future<void> showBooks(BuildContext context,
        {Future<Books> Function() load = fetchBooks,
        Future<Map<String, dynamic>> Function() loadBackups = fetchBackups,
        Future<Map<String, dynamic>> Function() backUp = runBackupNow}) =>
    showDialog<void>(
        context: context,
        builder: (_) => _BooksDialog(
            load: load, loadBackups: loadBackups, backUp: backUp));

class _BooksDialog extends StatefulWidget {
  const _BooksDialog(
      {required this.load, required this.loadBackups, required this.backUp});
  final Future<Books> Function() load;
  final Future<Map<String, dynamic>> Function() loadBackups;
  final Future<Map<String, dynamic>> Function() backUp;
  @override
  State<_BooksDialog> createState() => _BooksDialogState();
}

class _BooksDialogState extends State<_BooksDialog> {
  Books? _books;
  Map<String, dynamic>? _backups;
  String? _error;
  bool _busy = false;
  final _limit = TextEditingController();
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final b = await widget.load();
      final bk = b.isCeo ? await widget.loadBackups() : null;
      if (!mounted) return;
      setState(() {
        _books = b;
        _backups = bk;
        _limit.text = '${b.approvalLimitPkr}';
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  /// [showAnyway]: what is on screen has changed even when [work] fails.
  Future<void> _do(Future<Object?> Function() work, String done,
      {bool showAnyway = false}) async {
    setState(() => _busy = true);
    try {
      final out = await work();
      if (out is Books) _books = out;
      if (mounted) _say(context, done);
      await _load();
    } catch (e) {
      // The window first shows how it stands now (a failed press can still
      // have changed what is on screen), then the refusal is said where the
      // person is looking: on top of this window, in plain words, never the
      // database's own text. The small window waits for OK, so the reload
      // must not wait behind it.
      if (showAnyway) await _load();
      if (mounted) {
        await showFailure(
            context, e is StateError ? e.message : failureText(e));
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _head(String t) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.md, bottom: 4),
      child: Text(t,
          style: AppType.body().copyWith(fontWeight: FontWeight.w700)));

  @override
  Widget build(BuildContext context) {
    final b = _books;
    final lastMonth = monthKey(DateTime(DateTime.now().year, DateTime.now().month, 0));
    return AlertDialog(
      title: const Text('Books and safeguards'),
      content: SizedBox(
        width: 620,
        child: b == null
            ? (_error == null
                ? const SizedBox(
                    height: 120,
                    child: Center(child: CircularProgressIndicator()))
                : Text(_error!, style: AppType.body(color: cc.error)))
            : SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _head('Month-end lock'),
                      Text(
                          b.closedThrough.isEmpty
                              ? 'No month is closed.'
                              : 'Closed through ${monthName(b.closedThrough)}. '
                                  'No voucher dated in it can be added, '
                                  'changed or voided.',
                          key: const ValueKey('books-closed'),
                          style: AppType.bodyDense()),
                      const SizedBox(height: AppSpace.sm),
                      Wrap(spacing: AppSpace.sm, runSpacing: AppSpace.sm, children: [
                        if ((b.isAccounts || b.isCeo) &&
                            lastMonth.compareTo(b.closedThrough) > 0)
                          FilledButton(
                              key: const ValueKey('books-close'),
                              onPressed: _busy
                                  ? null
                                  : () async {
                                      final month = monthName(lastMonth);
                                      final again = b.accountsMayReopen
                                          ? 'It can be opened again with a '
                                              'reason.'
                                          : 'Only the CEO can open it again, '
                                              'with a reason.';
                                      final sure = await confirmDialog(context,
                                          title: 'Close $month?',
                                          message: 'No voucher dated in it or '
                                              'before can be added, changed or '
                                              'voided afterwards. $again',
                                          confirmLabel: 'Close $month');
                                      if (sure) {
                                        await _do(() => closeMonth(lastMonth),
                                            '$month is closed.');
                                      }
                                    },
                              child: Text('Close ${monthName(lastMonth)}')),
                        if (b.closedThrough.isNotEmpty &&
                            (b.isCeo || (b.isAccounts && b.accountsMayReopen)))
                          OutlinedButton(
                              key: const ValueKey('books-reopen'),
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () => reopenMonth(
                                          b.closedThrough, _reason.text),
                                      '${monthName(b.closedThrough)} is open '
                                          'again.'),
                              child: Text(
                                  'Reopen ${monthName(b.closedThrough)}')),
                      ]),
                      if (b.closedThrough.isNotEmpty &&
                          (b.isCeo || (b.isAccounts && b.accountsMayReopen)))
                        TextField(
                            key: const ValueKey('books-reason'),
                            controller: _reason,
                            decoration: const InputDecoration(
                                labelText: 'Reason for reopening')),
                      _head('Approval limit'),
                      Text(
                          'A discount, refund or receipt correction above '
                          '${formatPkr(b.approvalLimitPkr)} waits for the CEO '
                          'or the company manager.',
                          style: AppType.bodyDense()),
                      if (b.isCeo) ...[
                        Row(children: [
                          Expanded(
                            child: TextField(
                                key: const ValueKey('books-limit'),
                                controller: _limit,
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                    labelText: 'Limit (PKR)')),
                          ),
                          const SizedBox(width: AppSpace.sm),
                          OutlinedButton(
                              key: const ValueKey('books-limit-save'),
                              onPressed: _busy
                                  ? null
                                  : () => _do(
                                      () => saveBooksSettings({
                                            'approvalLimitPkr': int.tryParse(
                                                    _limit.text.trim()) ??
                                                0
                                          }),
                                      'Limit saved.'),
                              child: const Text('Save limit')),
                        ]),
                        SwitchListTile(
                            key: const ValueKey('books-accounts-reopen'),
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                                'Accounts may reopen a closed month'),
                            value: b.accountsMayReopen,
                            onChanged: _busy
                                ? null
                                : (v) => _do(
                                    () => saveBooksSettings(
                                        {'accountsMayReopen': v}),
                                    'Saved.')),
                      ],
                      _head('WhatsApp'),
                      Text(
                          b.whatsapp
                              ? 'The company number is set up: messages are '
                                  'sent automatically.'
                              : 'The company number is not set up yet: Send '
                                  'on WhatsApp opens WhatsApp with the message '
                                  'ready and downloads the PDF to attach.',
                          key: const ValueKey('books-whatsapp'),
                          style: AppType.bodyDense()),
                      if (_backups != null) ...[
                        _head('Automatic daily backup'),
                        for (final (i, l) in backupLines(_backups!).indexed)
                          Text(l.text,
                              key: ValueKey(
                                  i == 0 ? 'books-backup' : 'books-backup-$i'),
                              style: AppType.bodyDense(
                                  color: l.bad ? cc.error : null)),
                        for (final f
                            in ((_backups!['files'] as List?) ?? const []).take(5))
                          if (f is Map)
                            Text(
                                '${f['name']} · ${((f['bytes'] as num) / 1024).round()} KB',
                                style: AppType.bodyDense()),
                        if (_backups!['configured'] == true ||
                            (_backups!['drive'] as Map?)?['connected'] == true)
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpace.sm),
                            child: OutlinedButton(
                                key: const ValueKey('books-backup-run'),
                                onPressed: _busy
                                    ? null
                                    : () => _do(widget.backUp,
                                        'Backup made.', showAnyway: true),
                                child: const Text('Back up now')),
                          ),
                      ],
                    ]),
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
      ],
    );
  }
}
