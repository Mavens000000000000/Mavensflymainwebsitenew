/// The accounting safeguards on the server: closed months, the approval
/// limit, record history, overdue invoices, automatic backups and the
/// company WhatsApp number.
library;

import '../core/utils/format.dart';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import 'api_base.dart';
import 'models/cms_models.dart';

/// What the server holds about the books.
class Books {
  const Books(
      {this.closedThrough = '',
      this.approvalLimitPkr = 1000000,
      this.accountsMayReopen = false,
      this.overdueDays = 7,
      this.whatsapp = false,
      this.canApprove = false,
      this.isCeo = false,
      this.isAccounts = false});

  factory Books.fromMap(Map<String, dynamic> m) => Books(
      closedThrough: '${m['closedThrough'] ?? ''}',
      approvalLimitPkr: (m['approvalLimitPkr'] as num?)?.round() ?? 1000000,
      accountsMayReopen: m['accountsMayReopen'] == true,
      overdueDays: (m['overdueDays'] as num?)?.round() ?? 7,
      whatsapp: m['whatsapp'] == true,
      canApprove: m['canApprove'] == true,
      isCeo: m['isCeo'] == true,
      isAccounts: m['isAccounts'] == true);

  /// The last closed month, `2026-11`; '' when none is.
  final String closedThrough;
  final num approvalLimitPkr;
  final bool accountsMayReopen;
  final int overdueDays;

  /// The company WhatsApp number is set up on the server.
  final bool whatsapp;
  final bool canApprove;
  final bool isCeo;
  final bool isAccounts;

  /// True when [date] falls in a closed month (Pakistan time).
  bool isClosed(DateTime? date) =>
      date != null &&
      closedThrough.isNotEmpty &&
      monthKey(date).compareTo(closedThrough) <= 0;

  /// True when a change of [amountPkr] must wait for an approver.
  bool needsApproval(num amountPkr) =>
      !canApprove && amountPkr.abs() > approvalLimitPkr;
}

/// `2026-11` for a date, in Pakistan time.
String monthKey(DateTime d) =>
    DateFormat('yyyy-MM').format(d.toUtc().add(const Duration(hours: 5)));

/// `November 2026` for `2026-11`.
String monthName(String key) => key.length == 7
    ? DateFormat('MMMM yyyy').format(DateTime.parse('$key-15'))
    : key;

/// The server said no, in words the screen can show.
class SafeguardRefused implements Exception {
  const SafeguardRefused(this.message, [this.status = 0]);
  final String message;
  final int status;
  @override
  String toString() => message;
}

Future<Map<String, dynamic>> _call(String path,
    {Map<String, dynamic>? body,
    Duration timeout = const Duration(seconds: 60)}) async {
  final user = FirebaseAuth.instance.currentUser;
  if (user == null) throw const SafeguardRefused('You are signed out.');
  final headers = {
    'Authorization': 'Bearer ${await user.getIdToken()}',
    if (body != null) 'Content-Type': 'application/json',
  };
  final uri = Uri.parse('$kApiBase/admin/$path');
  final http.Response r;
  try {
    r = await (body == null
            ? http.get(uri, headers: headers)
            : http.post(uri, headers: headers, body: json.encode(body)))
        .timeout(timeout);
  } catch (_) {
    throw const SafeguardRefused('The server could not be reached.');
  }
  Object? decoded;
  try {
    decoded = json.decode(r.body);
  } catch (_) {}
  final map = decoded is Map
      ? Map<String, dynamic>.from(decoded)
      : <String, dynamic>{};
  if (r.statusCode != 200) {
    throw SafeguardRefused(
        '${map['error'] ?? 'The server refused (${r.statusCode}).'}',
        r.statusCode);
  }
  return map;
}

Future<Books> fetchBooks() async => Books.fromMap(await _call('books'));

Future<Books> closeMonth(String month) async =>
    Books.fromMap(await _call('books/close', body: {'month': month}));

Future<Books> reopenMonth(String month, String reason) async => Books.fromMap(
    await _call('books/reopen', body: {'month': month, 'reason': reason}));

Future<Books> saveBooksSettings(Map<String, dynamic> settings) async =>
    Books.fromMap(await _call('books/settings', body: settings));

/// One line of a record's history.
typedef FieldChange = ({String field, String from, String to});

/// What differs between two versions of an invoice, in words.
List<FieldChange> invoiceChanges(InvoiceDoc before, InvoiceDoc after) {
  String rs(num v) => 'Rs ${MoneyFormat().format(v)}';
  String lines(InvoiceDoc d) => [
        for (final i in d.items) '${i.title} (${rs(i.totalPkr)})',
      ].join('; ');
  final pairs = <(String, String, String)>[
    ('Customer', before.customerName, after.customerName),
    ('Phone', before.phone, after.phone),
    ('Total', rs(before.totalPkr), rs(after.totalPkr)),
    ('Discount', rs(before.discountPkr), rs(after.discountPkr)),
    ('Discount %', '${before.discountPct}', '${after.discountPct}'),
    ('Tax', rs(before.taxPkr), rs(after.taxPkr)),
    ('Paid', rs(before.paidPkr), rs(after.paidPkr)),
    ('Status', before.status, after.status),
    ('Category', before.dept, after.dept),
    ('Lines', lines(before), lines(after)),
    ('Notes', before.notes, after.notes),
  ];
  return [
    for (final (field, from, to) in pairs)
      if (from != to) (field: field, from: from, to: to),
  ];
}

/// Records a change on a record. Best effort: the change has landed.
Future<void> addRecordHistory(
    {required String recordId,
    required String number,
    required String kind,
    required String action,
    List<FieldChange> changes = const [],
    String note = ''}) async {
  if (changes.isEmpty && note.isEmpty) return;
  try {
    await _call('record-history', body: {
      'recordId': recordId,
      'number': number,
      'kind': kind,
      'action': action,
      'note': note,
      'changes': [
        for (final c in changes) {'field': c.field, 'from': c.from, 'to': c.to},
      ],
    });
  } catch (_) {}
}

Future<List<Map<String, dynamic>>> _list(String path, String key) async => [
      for (final e in ((await _call(path))[key] as List? ?? const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];

Future<List<Map<String, dynamic>>> fetchRecordHistory(String recordId) =>
    _list('record-history?id=${Uri.encodeQueryComponent(recordId)}', 'entries');

Future<void> requestApproval(
        {required String type,
        required String recordId,
        required String number,
        required num amountPkr,
        required String summary,
        required Map<String, dynamic> payload}) =>
    _call('approvals', body: {
      'type': type,
      'recordId': recordId,
      'number': number,
      'amountPkr': money2(amountPkr),
      'summary': summary,
      'payload': payload,
    });

Future<List<Map<String, dynamic>>> fetchApprovals() =>
    _list('approvals', 'approvals');

Future<void> decideApproval(String id, {required bool approve, String note = ''}) =>
    _call('approvals/decide', body: {'id': id, 'approve': approve, 'note': note});

/// Puts one's own approved request away: it will not be applied. A refusal
/// may wait for this before it is said, so it does not wait for long.
Future<void> withdrawApproval(String id) => _call('approvals/decide',
    body: {'id': id, 'withdraw': true}, timeout: const Duration(seconds: 15));

/// Uses an approved request once; returns the change that was approved.
Future<Map<String, dynamic>> takeApproval(String id) async =>
    Map<String, dynamic>.from(
        (await _call('approvals/applied', body: {'id': id}))['payload'] as Map? ??
            const {});

Future<Map<String, dynamic>> fetchOverdue() => _call('overdue');

Future<Map<String, dynamic>> fetchBackups() => _call('backups');

/// Makes a copy of every record: minutes, not seconds.
Future<Map<String, dynamic>> runBackupNow() => _call('backups/run',
    body: const {}, timeout: const Duration(minutes: 10));

/// Sends from the company number. Throws [SafeguardRefused]; status
/// 503 means the number is not set up.
Future<void> sendWhatsappFromCompany(
        {required String to,
        required String message,
        required String label,
        List<int>? pdf,
        String filename = 'document.pdf'}) =>
    _call('whatsapp/send', body: {
      'to': to,
      'message': message,
      'label': label,
      if (pdf != null) 'pdfBase64': base64.encode(pdf),
      'filename': filename,
    });

/// 0300-1234567, 300 1234567 or 0092 300 1234567 as 923001234567; ''
/// when it is no phone number.
String whatsappNumber(String phone) {
  var d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.startsWith('00')) d = d.substring(2);
  if (d.startsWith('0')) d = '92${d.substring(1)}';
  // A mobile number typed without its 0.
  if (RegExp(r'^3\d{9}$').hasMatch(d)) d = '92$d';
  return RegExp(r'^[1-9]\d{7,14}$').hasMatch(d) ? d : '';
}

/// The link that opens WhatsApp with [message] ready to send.
String whatsappLink(String phone, String message) =>
    'https://wa.me/${whatsappNumber(phone)}?text=${Uri.encodeComponent(message)}';
