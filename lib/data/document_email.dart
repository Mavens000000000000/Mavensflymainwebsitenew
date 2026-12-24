/// Sending a document to a customer or an agent by email.
///
/// The console renders the PDF it prints, and the API server sends it
/// (`POST /admin/send-document-email`) from the mailbox the staff member
/// chose. The server checks the login's permission for the document's
/// own kind; nothing here is trusted by it.
library;

import 'server_status.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';

/// The kinds the server knows (`functions/document-email.js`).
enum DocEmailKind {
  invoice('invoice', 'Invoice', 'Please find your invoice attached.'),
  receipt('receipt', 'Payment receipt',
      'Thank you for your payment. Your receipt is attached.'),
  paymentReminder(
      'paymentReminder',
      'Payment reminder',
      'This is a friendly reminder that the attached invoice is awaiting '
          'payment.'),
  customerStatement('customerStatement', 'Statement of account',
      'Please find your statement of account attached.'),
  agentStatement('agentStatement', 'Agent statement',
      'Please find your agency statement of account attached.'),
  accountStatement('accountStatement', 'Statement of account',
      'Please find your statement of account attached.'),
  quotation('quotation', 'Quotation', 'Please find your quotation attached.'),
  umrahVoucher(
      'umrahVoucher',
      'Umrah voucher',
      'Please find your Umrah voucher attached. Keep it with you when '
          'you travel.'),
  bookingVoucher(
      'bookingVoucher',
      'Booking voucher',
      'Please find your booking voucher attached. Keep it with you when '
          'you travel.');

  const DocEmailKind(this.id, this.label, this.line);
  final String id;
  final String label;
  final String line;
}

/// The two mailboxes a document can leave from.
enum DocMailbox {
  company('company', 'Company mailbox'),
  gmail('gmail', 'MavensFly Gmail');

  const DocMailbox(this.id, this.label);
  final String id;
  final String label;
}

const kDocEmailCompany = 'MavensFly Travel & Tours';

/// The subject a send starts with; staff may change it.
String defaultDocEmailSubject(DocEmailKind kind, String number) =>
    '${kind.label} $number from $kDocEmailCompany';

/// The message a send starts with; staff may change it.
String defaultDocEmailMessage(
  DocEmailKind kind, {
  String customerName = '',
  String amountText = '',
  String dueText = '',
  String periodText = '',
}) {
  final name = customerName.trim();
  return [
    'Dear ${name.isEmpty ? 'Customer' : name},',
    '',
    kind.line,
    if (periodText.isNotEmpty) 'Period: $periodText.',
    // A quotation says its Summary, a figure a line
    // (QuotationSummary.words), in a paragraph of its own.
    if (amountText.isNotEmpty && kind == DocEmailKind.quotation) ...[
      '',
      amountText,
    ] else if (amountText.isNotEmpty)
      switch (kind) {
        DocEmailKind.receipt => 'Amount received: $amountText.',
        DocEmailKind.invoice ||
        DocEmailKind.paymentReminder =>
          'Invoice total: $amountText.',
        _ => 'Amount: $amountText.',
      },
    if (dueText.isNotEmpty) 'Balance due: $dueText.',
    if (kind == DocEmailKind.paymentReminder) ...[
      '',
      'If you have already paid, please disregard this reminder, with our '
          'thanks.',
    ],
    '',
    'If you have any question, reply to this email and our team will '
        'help you.',
  ].join('\n');
}

/// True for one plain address (the server asks the same question).
bool isDocEmailAddress(String raw) {
  final s = raw.trim();
  if (s.length > 254 || RegExp(r'[\s,;<>"]').hasMatch(s)) return false;
  return RegExp(r'^[^@]+@[^@]+\.[^@]+$').hasMatch(s);
}

/// Splits a Cc box on commas, semicolons and spaces.
List<String> splitDocEmailCc(String raw) => raw
    .split(RegExp(r'[,;\s]+'))
    .map((e) => e.trim())
    .where((e) => e.isNotEmpty)
    .toList();

class DocumentEmailRequest {
  const DocumentEmailRequest({
    required this.kind,
    required this.number,
    required this.to,
    required this.mailbox,
    required this.subject,
    required this.message,
    required this.filename,
    required this.pdf,
    this.cc = const [],
    this.customerName = '',
  });

  final DocEmailKind kind;
  final String number;
  final String to;
  final List<String> cc;
  final DocMailbox mailbox;
  final String subject;
  final String message;
  final String customerName;
  final String filename;
  final Uint8List pdf;

  Map<String, dynamic> toJson() => {
        'kind': kind.id,
        'number': number,
        'to': to,
        'cc': cc,
        'mailbox': mailbox.id,
        'subject': subject,
        'message': message,
        'customerName': customerName,
        'attachment': {'filename': filename, 'base64': base64Encode(pdf)},
      };
}

/// A send that did not happen, in words a staff member can act on.
class DocumentEmailFailure implements Exception {
  const DocumentEmailFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Which mailboxes are set up. Null = the server could not be asked.
typedef MailboxStatus = ({bool company, bool gmail});

/// One past send of a document.
class DocEmailRecord {
  const DocEmailRecord({
    required this.to,
    required this.at,
    this.cc = const [],
    this.by = '',
    this.byName = '',
    this.mailbox = DocMailbox.company,
  });

  factory DocEmailRecord.fromMap(Map<String, dynamic> m) => DocEmailRecord(
        to: m['to']?.toString() ?? '',
        cc: [
          for (final c in (m['cc'] as List? ?? const [])) c.toString(),
        ],
        by: m['by']?.toString() ?? '',
        byName: m['byName']?.toString() ?? '',
        mailbox: m['mailbox'] == 'gmail' ? DocMailbox.gmail : DocMailbox.company,
        at: DateTime.tryParse(m['at']?.toString() ?? '')?.toUtc() ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      );

  final String to;
  final List<String> cc;
  final String by;
  final String byName;
  final DocMailbox mailbox;
  final DateTime at;

  String get sender => byName.isNotEmpty ? byName : by;

  /// `9 Dec 2026, 2:05 PM · Sana Khalid › tariq@example.test · Company
  /// mailbox`, on the Pakistan clock.
  String get line => [
        docEmailStamp(at),
        '$sender › $to${cc.isEmpty ? '' : ' (Cc ${cc.join(', ')})'}',
        mailbox.label,
      ].join(' · ');
}

const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `9 Dec 2026, 2:05 PM` on the Pakistan clock (UTC+5, no summer time).
String docEmailStamp(DateTime at) {
  final t = at.toUtc().add(const Duration(hours: 5));
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final mm = t.minute.toString().padLeft(2, '0');
  return '${t.day} ${_months[t.month - 1]} ${t.year}, '
      '$h:$mm ${t.hour < 12 ? 'AM' : 'PM'}';
}

abstract class DocumentEmailApi {
  Future<void> send(DocumentEmailRequest request);
  Future<MailboxStatus?> mailboxes();

  /// Past sends of one document, newest first. Null = could not ask.
  Future<List<DocEmailRecord>?> history(DocEmailKind kind, String number);

  /// The numbers of the documents of [kind] emailed at least once.
  /// Null = could not ask.
  Future<Set<String>?> sentNumbers(DocEmailKind kind);
}

class HttpDocumentEmailApi implements DocumentEmailApi {
  const HttpDocumentEmailApi();

  Future<String> _token() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const DocumentEmailFailure('Sign in again, then send.');
    }
    return await user.getIdToken() ?? '';
  }

  @override
  Future<void> send(DocumentEmailRequest request) async {
    final token = await _token();
    http.Response r;
    try {
      r = await http
          .post(
            Uri.parse('$kApiBase/admin/send-document-email'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode(request.toJson()),
          )
          .timeout(const Duration(minutes: 5)); // big exports get time
    } catch (_) {
      noteServerUnreachable();
      throw const DocumentEmailFailure(
          'Could not reach the server. Check your connection and send '
          'again. Nothing was sent.');
    }
    Map<String, dynamic> map = const {};
    try {
      final decoded = json.decode(r.body);
      if (decoded is Map) map = Map<String, dynamic>.from(decoded);
    } catch (_) {}
    if (r.statusCode == 200 && map['ok'] == true) return;
    final said = map['error']?.toString() ?? '';
    noteGatewayStatus(r.statusCode);
    throw DocumentEmailFailure(switch (r.statusCode) {
      401 => 'Sign in again, then send.',
      403 => 'Your account is not allowed to email this document. Ask '
          'the CEO office for the permission.',
      413 => 'The PDF is too large to email.',
      _ => said.isNotEmpty ? said : 'The email was not sent. Try again.',
    });
  }

  @override
  Future<MailboxStatus?> mailboxes() async {
    try {
      final token = await _token();
      final r = await http.get(Uri.parse('$kApiBase/admin/mailboxes'),
          headers: {'Authorization': 'Bearer $token'}).timeout(
          const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final decoded = json.decode(r.body);
      if (decoded is! Map) return null;
      return (
        company: decoded['company'] == true,
        gmail: decoded['gmail'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<DocEmailRecord>?> history(
      DocEmailKind kind, String number) async {
    try {
      final token = await _token();
      final uri = Uri.parse('$kApiBase/admin/document-emails')
          .replace(queryParameters: {'kind': kind.id, 'number': number});
      final r = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final decoded = json.decode(r.body);
      if (decoded is! Map || decoded['sends'] is! List) return null;
      return [
        for (final m in decoded['sends'] as List)
          if (m is Map) DocEmailRecord.fromMap(Map<String, dynamic>.from(m)),
      ];
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Set<String>?> sentNumbers(DocEmailKind kind) async {
    try {
      final token = await _token();
      final uri = Uri.parse('$kApiBase/admin/document-emails/sent')
          .replace(queryParameters: {'kind': kind.id});
      final r = await http.get(uri, headers: {
        'Authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 10));
      if (r.statusCode != 200) return null;
      final decoded = json.decode(r.body);
      if (decoded is! Map || decoded['numbers'] is! List) return null;
      return {for (final n in decoded['numbers'] as List) n.toString()};
    } catch (_) {
      return null;
    }
  }
}

typedef DocEmailKey = ({DocEmailKind kind, String number});

/// Past sends of one document; refreshed after each send.
final docEmailHistoryProvider = FutureProvider.autoDispose
    .family<List<DocEmailRecord>?, DocEmailKey>((ref, key) =>
        ref.watch(documentEmailApiProvider).history(key.kind, key.number));

/// Which documents of a kind were emailed; refreshed after each send.
final docEmailSentNumbersProvider = FutureProvider.autoDispose
    .family<Set<String>?, DocEmailKind>((ref, kind) =>
        ref.watch(documentEmailApiProvider).sentNumbers(kind));

final documentEmailApiProvider =
    Provider<DocumentEmailApi>((ref) => const HttpDocumentEmailApi());
