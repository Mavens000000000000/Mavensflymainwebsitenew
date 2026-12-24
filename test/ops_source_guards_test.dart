// Source guards for the two boards (design 6.4, items 1-14). Each one
// reads source text, because each protects a rule a behavioural test
// cannot see: what a file never writes, which files never change, and
// that no transaction body can throw on the web (M1).
//
// server/app.js and server/index.js are never opened here.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/booking_spec.dart';

const _opsDir = 'lib/features/admin/ops';
const _repo = 'lib/features/admin/booking_repo.dart';
const _merge = 'lib/features/admin/booking_line_merge.dart';
const _plan = '$_opsDir/ops_plan.dart';
const _writer = '$_opsDir/ops_writer.dart';
const _sources = '$_opsDir/ops_sources.dart';

String _read(String path) => File(path).readAsStringSync();

List<String> _opsFiles() {
  final files = [
    for (final f in Directory(_opsDir).listSync())
      if (f is File && f.path.endsWith('.dart')) f.path.replaceAll(r'\', '/'),
  ]..sort();
  expect(files, isNotEmpty);
  return files;
}

// ── A small Dart lexer: comments, string literals, brackets ─────────────

final _identChar = RegExp(r'[A-Za-z0-9_$]');

/// A string literal starts at [i]: a quote, or the `r` of a raw string.
bool _stringStart(String s, int i) {
  final c = s[i];
  if (c == "'" || c == '"') return true;
  return c == 'r' &&
      i + 1 < s.length &&
      (s[i + 1] == "'" || s[i + 1] == '"') &&
      (i == 0 || !_identChar.hasMatch(s[i - 1]));
}

/// The index just past the string literal that starts at [i].
int _stringEnd(String s, int i) {
  var raw = false;
  if (s[i] == 'r') {
    raw = true;
    i++;
  }
  final q = s[i];
  final close = s.startsWith(q * 3, i) ? q * 3 : q;
  i += close.length;
  while (i < s.length) {
    if (!raw && s[i] == r'\') {
      i += 2;
      continue;
    }
    if (s.startsWith(close, i)) return i + close.length;
    if (!raw && s.startsWith(r'${', i)) {
      i = _closeOf(s, i + 1) + 1;
      continue;
    }
    i++;
  }
  return s.length;
}

/// The index of the bracket that closes the one at [open], skipping
/// strings and comments; -1 when it never closes.
int _closeOf(String s, int open) {
  var depth = 0;
  var i = open;
  while (i < s.length) {
    if (s.startsWith('//', i)) {
      final e = s.indexOf('\n', i);
      i = e < 0 ? s.length : e;
      continue;
    }
    if (s.startsWith('/*', i)) {
      final e = s.indexOf('*/', i + 2);
      i = e < 0 ? s.length : e + 2;
      continue;
    }
    if (_stringStart(s, i)) {
      i = _stringEnd(s, i);
      continue;
    }
    final c = s[i];
    if (c == '(' || c == '[' || c == '{') depth++;
    if (c == ')' || c == ']' || c == '}') {
      depth--;
      if (depth == 0) return i;
    }
    i++;
  }
  return -1;
}

/// [s] without its comments; string literals kept as written.
String _code(String s) {
  final out = StringBuffer();
  var i = 0;
  while (i < s.length) {
    if (s.startsWith('//', i)) {
      final e = s.indexOf('\n', i);
      i = e < 0 ? s.length : e;
      continue;
    }
    if (s.startsWith('/*', i)) {
      final e = s.indexOf('*/', i + 2);
      i = e < 0 ? s.length : e + 2;
      out.write(' ');
      continue;
    }
    if (_stringStart(s, i)) {
      final e = _stringEnd(s, i);
      out.write(s.substring(i, e));
      i = e;
      continue;
    }
    out.write(s[i]);
    i++;
  }
  return out.toString();
}

/// Every string literal of [s] outside comments, as written.
List<String> _stringLiterals(String s) {
  final out = <String>[];
  var i = 0;
  while (i < s.length) {
    if (s.startsWith('//', i)) {
      final e = s.indexOf('\n', i);
      i = e < 0 ? s.length : e;
      continue;
    }
    if (s.startsWith('/*', i)) {
      final e = s.indexOf('*/', i + 2);
      i = e < 0 ? s.length : e + 2;
      continue;
    }
    if (_stringStart(s, i)) {
      final e = _stringEnd(s, i);
      out.add(s.substring(i, e));
      i = e;
      continue;
    }
    i++;
  }
  return out;
}

/// The text from the first [opener] after [signature] to its matching
/// bracket, inclusive (comments removed first).
String _bodyOf(String code, String signature, {String opener = 'async {'}) {
  final at = code.indexOf(signature);
  expect(at, greaterThanOrEqualTo(0), reason: 'missing: $signature');
  final open = code.indexOf(opener, at) + opener.length - 1;
  final close = _closeOf(code, open);
  expect(close, greaterThan(open), reason: 'never closes: $signature');
  return code.substring(open, close + 1);
}

int _count(String s, String part) => part.allMatches(s).length;

// ── SHA-256, so the frozen files are checked without a package ─────────

const _k = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

String _sha256(List<int> data) {
  const mask = 0xffffffff;
  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final bits = data.length * 8;
  final m = <int>[...data, 0x80];
  while (m.length % 64 != 56) {
    m.add(0);
  }
  for (var i = 7; i >= 0; i--) {
    m.add((bits >> (8 * i)) & 0xff);
  }
  int rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & mask;
  final w = List<int>.filled(64, 0);
  for (var at = 0; at < m.length; at += 64) {
    for (var i = 0; i < 16; i++) {
      final j = at + 4 * i;
      w[i] = (m[j] << 24) | (m[j + 1] << 16) | (m[j + 2] << 8) | m[j + 3];
    }
    for (var i = 16; i < 64; i++) {
      final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & mask;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final sigma1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      final choose = (e & f) ^ ((~e & mask) & g);
      final t1 = (hh + sigma1 + choose + _k[i] + w[i]) & mask;
      final sigma0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      final majority = (a & b) ^ (a & c) ^ (b & c);
      final t2 = (sigma0 + majority) & mask;
      hh = g;
      g = f;
      f = e;
      e = (d + t1) & mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & mask;
    }
    final next = [a, b, c, d, e, f, g, hh];
    for (var i = 0; i < 8; i++) {
      h[i] = (h[i] + next[i]) & mask;
    }
  }
  return [for (final v in h) v.toRadixString(16).padLeft(8, '0')].join();
}

/// The sha256 of each frozen file at the branch point 2f8aa30c (the
/// design's values at d0ad7486, unchanged since; 6.4 item 12).
///
/// Re-frozen 2026-12-12 for the department walls (owner request):
/// `firestore.rules` scopes bookings, invoices and activity by
/// department, and `booking_providers.dart` asks only for what a
/// department may read. Nothing else moved.
///
/// `firestore.rules` re-frozen 2026-12-14 (owner decision: only Accounts
/// and the CEO set a party's Chart of Accounts sub-head): `accountId`
/// on a party is refused from every other desk.
/// And for the owner decision of the same day that the Sales desk
/// edits the invoices it may see: `invoices.edit` joins the Sales
/// defaults.
/// Re-frozen 2026-12-15 (owner: month-end lock): a voucher dated in
/// a closed month cannot be created, changed or voided, and
/// `settings/books` is written by the server alone.
/// And `salesAgent` on a party (owner: the CEO links an account to
/// its sales agent) is the super admin's to set.
/// Vouchers re-frozen 2026-12-18 (owner: papers must carry the whole
/// booking): every voucher prints how many travel, by age.
/// Hotel voucher re-frozen 2026-12-18 (owner: hotel papers must show
/// nights, the country, the check-in clock, the Nusuk reference and
/// special requests). Still nothing priced.
/// `firestore.rules` re-frozen 2026-12-18 (owner: purchase-cost access
/// is the CEO's to grant by name). `costAccess` on a staff record is
/// the super admin's to set, and `costAccessAudit` is written with it.
/// `booking_providers.dart` with it: `canSeeBookingCosts` is the View
/// grant, and no role carries it.
/// `app_table.dart` re-frozen 2026-12-17 (owner: tick boxes and bulk
/// actions on the rows of Service Rate Management). Rows can be ticked
/// and acted on together; nothing else in the table moved.
/// `app_table.dart` re-frozen 2026-12-21: the owner accepted (21 Dec,
/// decision D18) the change fa75c5bb made on 20 Dec, when a long
/// statement sat waiting — the table remembers its searched and sorted
/// rows instead of filtering and sorting them about ten times a frame.
/// Nothing else in the table moved, and no other frozen file changed.
/// `app_table.dart` re-frozen 2026-12-22 (owner approved the downloads
/// repair, 22 Dec): after Export the table says "Download started",
/// because the page cannot see whether the browser finishes a download;
/// on a phone the "Your file is ready" sheet speaks instead. Nothing
/// else in the table moved.
/// `app_table.dart` re-frozen 2026-12-22 (audit 29, shell-E14 and
/// SALES-E8): a screen may hand the table the focus of its search box,
/// so Ctrl + K puts the cursor there, and a remembered table opens in
/// the order its screen asks for, no longer with the oldest row first.
/// `functions/booking-alerts.js` re-frozen 2026-12-22 (audit 29,
/// BOOKINGS-E12, E14 and E15): the sweep reads every trip that is not
/// over and not the 120 last changed bookings alone; nothing is asked
/// of a cancelled service, nor a ticketing limit of an issued ticket.
/// `functions/booking-voucher.js` re-frozen 2026-12-22 (audit 29,
/// BOOKINGS-E10): a traveller typed as "Name · Passport … · Male"
/// prints with the name alone, never with the words after the dot.
/// `functions/notify-outbox.js` and `server/triggers.js` re-frozen
/// 2026-12-23 (permissions release: the messages of Accounts reach
/// whoever the CEO gave the Accounts desk). That person gets a copy in
/// his own bell: of a queued message before it is sent, and when a
/// payment is handed in, from one listener more. A bell that fails
/// stops nothing. Nothing else in the two files moved.
/// `functions/notify-outbox.js` re-frozen 2026-12-24 (permissions
/// release): a login is known by the name its record is filed under,
/// as everywhere on the server. One line; nothing else in it moved.
const _frozen = <String, String>{
  'firestore.rules':
      '40c60a930d1f56a9287510efcf01ba1912ea1872cb0ea1e18aa8de3787523595',
  'firestore.indexes.json':
      '5dc8e2074fbbd0b25c2e39fea91f6d0eb0d74b96e3e3280f22eaa175020437d9',
  'functions/booking-alerts.js':
      '569bf6626c85201ebfa5d9f01d4ea59da9e25b57dbd436c04a2233bb2b96c9eb',
  'functions/booking-voucher.js':
      '7782982a3a9d4f4e0089ed09e0ff07125673151141ef913f9ba09044498844f5',
  'functions/voucher-model.js':
      '3cf536c85dc6c73ec9431d3fd15d8fa1b948729dd12a9d24b9413a30a4ce4106',
  'functions/voucher-pdf.js':
      '9dfb89313c5bd05900207cf181afe59a4b1dd5d8093df904555cfae671ee5c58',
  'functions/booking-mirror.js':
      '6d5cfae1f24853b35b3c8d1e6ad865cedb1c34b5efd6810a9f74b17e1adee75d',
  'functions/notify-outbox.js':
      'a2832f924e7d2684ace12cca36dc2186abb4c40e894d226ed92611e7ca478794',
  'server/triggers.js':
      'a95e0411787b29d93f352588904f6ad94d75778547a8e1023f60e7124342eab0',
  'lib/features/admin/booking_providers.dart':
      '166c014b1f7907750cbdb97015086470c16c2c3f75deab18c42beed39e7b8d62',
  'lib/features/admin/widgets/app_table.dart':
      '1e3a167cf9eca39d7be3a51560978dc9655cbe6d54674ca5fad1fdd212b6e920',
};

const _newEvents = {'transfer.noDriver', 'stay.unmarked'};

/// The stream-phase switch. Two guards read files another stream brings:
/// item 11 (stream C's server files) and the costing half of item 14
/// (stream E's costing panel). On a stream branch, before those streams
/// land, run the suite with `BOARDS_STREAM_PHASE` set (any value) and
/// each of the two skips while its files are not there. Integration
/// (design 7.4) runs without the switch, so both always run there and
/// fail when stream C or E did not land.
final bool _streamPhase =
    (Platform.environment['BOARDS_STREAM_PHASE'] ?? '').trim().isNotEmpty;

void main() {
  test('the lexer finds bodies, strings and comments as Dart does', () {
    const src = '''
int f(String a) { // a comment with ( and '
  final s = 'x(\${a.length})' "y{" r'\\(';
  /* ) */ return g(a, [1, (2)]);
}
''';
    final code = _code(src);
    expect(code.contains('comment'), isFalse);
    expect(code.contains('/*'), isFalse);
    expect(_bodyOf(code, 'int f(', opener: '{').trim().endsWith('}'), isTrue);
    expect(_stringLiterals(src),
        [r"'x(${a.length})'", '"y{"', r"r'\('"]);
    final call = code.indexOf('g(') + 1;
    expect(code.substring(call, _closeOf(code, call) + 1), '(a, [1, (2)])');
  });

  test('the sha256 here is the standard one', () {
    expect(_sha256(utf8.encode('')),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
    expect(_sha256(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    expect(
        _sha256(utf8.encode(
            'abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq')),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1');
  });

  test('1. toMap() of a booking and of a line never writes ops', () {
    final code = _code(_read('lib/data/models/booking_crm.dart'));
    for (final (cls, firstKey) in [
      ('class ConfirmedBooking', "'number'"),
      ('class BookingComponent', "'id'"),
    ]) {
      final at = code.indexOf(cls);
      expect(at, greaterThanOrEqualTo(0), reason: cls);
      final sig = code.indexOf('Map<String, dynamic> toMap()', at);
      final body = _bodyOf(code.substring(sig), 'Map<String, dynamic> toMap()',
          opener: '=> {');
      expect(body, contains(firstKey), reason: '$cls: the body was found');
      expect(body.contains("'ops'"), isFalse, reason: cls);
    }
  });

  test('2. a line status is written in two places only, and Undo cancel '
      'restores only one of four statuses', () {
    final code = _code(_read(_plan));
    final writes =
        RegExp(r'copyWith\(\s*status:\s*([A-Za-z_.]+)').allMatches(code);
    expect(writes.length, 2);
    final values = [for (final m in writes) m[1]!]..sort();
    expect(values.first, 'ComponentStatus.cancelled');
    final restored = values.last;
    expect(code, contains('final $restored = _restorableStatus('));

    final fn = code.indexOf('ComponentStatus? _restorableStatus(String id)');
    expect(fn, greaterThanOrEqualTo(0));
    final body = _bodyOf(code.substring(fn), 'ComponentStatus? _restorableStatus(',
        opener: 'switch (id) {');
    expect(
        _stringLiterals(body).toSet(),
        {"'draft'", "'requested'", "'confirmed'", "'waitlisted'"});
    expect(
        {for (final m in RegExp(r'ComponentStatus\.(\w+)').allMatches(body)) m[1]},
        {'draft', 'requested', 'confirmed', 'waitlisted'});
    expect(body, contains('_ => null'));
  });

  test('3. the board code never names a line, a voucher, money, a '
      'cancellation or an invoice', () {
    final banned = RegExp(
        r'''['"](components|vouchers|costPkr|sellPkr|otherCosts|cancellation|invoiceNumber)['"]''');
    for (final f in _opsFiles()) {
      final hits = [for (final m in banned.allMatches(_code(_read(f)))) m[0]];
      expect(hits, isEmpty, reason: f);
    }
  });

  test('4. the plan changes only the driver fields, through _withDriver', () {
    final code = _code(_read(_plan));
    final fieldWrites = RegExp(r'\bfields:').allMatches(code).length;
    expect(fieldWrites, greaterThan(0));
    expect(_count(code, 'fields: _withDriver('), fieldWrites,
        reason: 'every fields write goes through _withDriver');
    final fn = code.indexOf('Map<String, dynamic> _withDriver(');
    expect(fn, greaterThanOrEqualTo(0));
    final body = _bodyOf(code.substring(fn), '_withDriver(', opener: '}) {');
    expect(_stringLiterals(body).toSet(), {"'driverName'", "'driverContact'"});
    expect(code.contains("'notes'"), isFalse,
        reason: 'a note is board state, never a service field');
  });

  test('5. no ledger call in the board code or the booking writes', () {
    for (final f in [..._opsFiles(), _merge, _repo]) {
      final code = _code(_read(f));
      for (final banned in [
        'autoPost(',
        'FinTxn(',
        "collection('finTxns')",
        'partyIdFor(',
      ]) {
        expect(code.contains(banned), isFalse, reason: '$f: $banned');
      }
    }
  });

  test('6. bell alerts come only from the server', () {
    for (final f in _opsFiles()) {
      final code = _code(_read(f));
      for (final banned in [
        'pushNotification(',
        "collection('notifications')",
        "'notificationOutbox'",
        'settings/notifications',
      ]) {
        expect(code.contains(banned), isFalse, reason: '$f: $banned');
      }
    }
  });

  test('7. one range query, on travelEndAt only', () {
    final code = _code(_read(_sources));
    expect(_count(code, "'confirmedBookings'"), 1);
    final start = code.indexOf(".collection('confirmedBookings')");
    expect(start, greaterThanOrEqualTo(0));
    final end = code.indexOf('.snapshots()', start);
    expect(end, greaterThan(start));
    final chain = code.substring(start, end);
    final wheres = RegExp(r'\.where\(\s*([^,)]+)').allMatches(chain).toList();
    final orders = RegExp(r'\.orderBy\(\s*([^,)]+)').allMatches(chain).toList();
    expect(wheres, isNotEmpty);
    expect(orders, isNotEmpty);
    for (final m in [...wheres, ...orders]) {
      expect(m[1]!.trim(), "'travelEndAt'", reason: m[0]);
    }
    // One chain: nothing but the query between the two ends.
    expect(chain.contains(';'), isFalse);
  });

  test('8. no server timestamps in the new code or the booking writes', () {
    for (final f in [
      ..._opsFiles(),
      _merge,
      _repo,
      'test/support/fake_ops_writer.dart',
      'test/support/ops_sample_days.dart',
    ]) {
      expect(_read(f).contains('serverTimestamp'), isFalse, reason: f);
    }
  });

  test('9. the five transport fields, once each, after the driver\'s phone, '
      'none required, summary or a choice', () {
    const five = ['driverName', 'airport', 'terminal', 'flightNo', 'flightTime'];
    final keys = [for (final f in kTransportSpec.fields) f.key];
    final phone = keys.indexOf('driverContact');
    expect(phone, greaterThanOrEqualTo(0));
    for (final k in five) {
      expect(keys.where((x) => x == k).length, 1, reason: k);
      expect(keys.indexOf(k), greaterThan(phone), reason: k);
      final f = kTransportSpec.fields.firstWhere((x) => x.key == k);
      expect(f.required, isFalse, reason: k);
      expect(f.summary, isFalse, reason: k);
      expect(f.kind == BookingFieldKind.choice, isFalse, reason: k);
    }
  });

  test('10. no address in the board code; the owner list is read in one '
      'place', () {
    for (final f in _opsFiles()) {
      final src = _read(f);
      final withAt = [
        for (final s in _stringLiterals(src))
          if (s.contains('@')) s,
      ];
      expect(withAt, isEmpty, reason: f);
      final uses = _count(_code(src), 'kSuperAdminEmails');
      if (f.endsWith('/ops_sources.dart')) {
        expect(uses, 1, reason: f);
        final code = _code(src);
        final at = code.indexOf('bool isOwnerLogin(');
        final end = code.indexOf(';', at);
        expect(code.substring(at, end), contains('kSuperAdminEmails'));
      } else {
        expect(uses, 0, reason: f);
      }
    }
  });

  final boardAlerts = File('functions/board-alerts.js');
  final opsTime = File('functions/ops-time.js');
  final serverLanded = boardAlerts.existsSync() && opsTime.existsSync();
  test('11. the server alerts send in-app only, and only the two new events',
      () {
    for (final f in [boardAlerts, opsTime]) {
      expect(f.existsSync(), isTrue, reason: '${f.path} comes with stream C');
    }
    final catalogue = _read('functions/notify-events.js');
    final known = {
      for (final m
          in RegExp(r'''\bev\(\s*["']([^"']+)["']''').allMatches(catalogue))
        m[1]!,
    }..removeAll(_newEvents);
    expect(known, contains('booking.voucher'));
    for (final f in [boardAlerts, opsTime]) {
      final src = f.readAsStringSync();
      expect(src.contains('settings/notifications'), isFalse, reason: f.path);
      expect(src.contains('whatsapp'), isFalse, reason: f.path);
      expect(RegExp(r'''\bchannels\s*:|["']channels["']''').hasMatch(src),
          isFalse,
          reason: f.path);
      for (final id in known) {
        expect(src.contains("'$id'") || src.contains('"$id"'), isFalse,
            reason: '${f.path}: $id');
      }
      final built = {
        for (final m in RegExp(r'''\bevent\s*:\s*["']([^"']+)["']''')
            .allMatches(src))
          m[1]!,
      };
      expect(built.difference(_newEvents), isEmpty, reason: f.path);
    }
  },
      skip: _streamPhase && !serverLanded
          ? 'functions/board-alerts.js and functions/ops-time.js come with '
              'stream C; skipped only while BOARDS_STREAM_PHASE is set'
          : false);

  test('12. the frozen files are byte for byte as at the branch point', () {
    for (final MapEntry(key: path, value: sum) in _frozen.entries) {
      expect(_sha256(File(path).readAsBytesSync()), sum, reason: path);
    }
  });

  test('13. no transaction body can throw (M1)', () {
    final head = RegExp(r'^\s*\(tx\)\s*async\s*\{\s*try\s*\{');
    final tail = RegExp(
        r'^\s*catch\s*\(e,\s*st\)\s*\{\s*return\s+TxFailed\(e,\s*st\);\s*\}\s*\}\s*$');
    final thrown =
        RegExp(r'\bthrow\b|\brethrow\b|Error\.throwWithStackTrace');
    for (final (f, atLeast) in [(_writer, 2), (_repo, 3)]) {
      final code = _code(_read(f));
      final calls = RegExp(r'runTransaction\b').allMatches(code).toList();
      expect(calls.length, greaterThanOrEqualTo(atLeast), reason: f);
      for (final m in calls) {
        expect(code.startsWith('runTransaction<TxOutcome>(', m.start), isTrue,
            reason: '$f at ${m.start}');
        final open = m.start + 'runTransaction<TxOutcome>'.length;
        final close = _closeOf(code, open);
        expect(close, greaterThan(open), reason: f);
        final call = code.substring(open + 1, close);
        expect(thrown.hasMatch(call), isFalse, reason: '$f at ${m.start}');
        final h = head.firstMatch(call);
        expect(h, isNotNull, reason: '$f at ${m.start}: starts with try');
        final tryClose = _closeOf(call, h!.end - 1);
        expect(tail.hasMatch(call.substring(tryClose + 1)), isTrue,
            reason: '$f at ${m.start}: one catch that returns TxFailed');
      }
    }
  });

  test('14. the writers that used to save a captured booking change the '
      'FRESH one', () {
    final code = _code(_read(_repo));
    for (final sig in [
      'Future<void> cancel(',
      'Future<void> setTask(',
      'Future<void> setStage(',
      'Future<void> markRefundPaid(',
    ]) {
      final body = _bodyOf(code, sig);
      expect(body, contains('saveFresh('), reason: sig);
      expect(body.contains('.set('), isFalse, reason: sig);
      expect(RegExp(r'(^|[^A-Za-z])save\(').hasMatch(body), isFalse,
          reason: sig);
    }
  });

  final costing = _read('lib/features/admin/booking_costing.dart');
  test('14. the costing panel writes costs through the server only', () {
    final code = _code(costing);
    expect(code.contains('repo.'), isFalse);
    expect(code.contains('_write('), isFalse);
    expect(code, contains('bookingCostsApiProvider'));
    // And the repo has no cost writer left to call.
    final repo = _code(_read(_repo));
    expect(repo.contains('otherCosts'), isFalse);
    expect(repo.contains('costPkr'), isFalse);
  });

  test('15. toMap() of a booking never writes invoiceStays (D17)', () {
    final code = _code(_read('lib/data/models/booking_crm.dart'));
    final at = code.indexOf('class ConfirmedBooking');
    final sig = code.indexOf('Map<String, dynamic> toMap()', at);
    final body = _bodyOf(code.substring(sig), 'Map<String, dynamic> toMap()',
        opener: '=> {');
    expect(body, contains("'number'"), reason: 'the body was found');
    expect(body.contains("'invoiceStays'"), isFalse);
    // It is read once, by fromMap: with a type test, never a cast.
    expect(_count(code, "m['invoiceStays'] is Map"), 1);
  });

  test('16. the stay rules never name an invoice\'s money (D17)', () {
    // The payment is one row of the stay window and decides nothing: not
    // which list a stay is in, not its flag, not its status.
    final money = RegExp(
        r'''\b(InvoiceDoc|InvoiceItem|bookingMoney|totalPkr|subtotalPkr|paidPkr|balancePkr|discountPkr|unitPkr|unitFx|sellPkr|costPkr|payments?|unpaid|partial)\b|collection\(\s*['"]invoices['"]''');
    for (final f in [
      '$_opsDir/stay_logic.dart',
      '$_opsDir/stay_list_logic.dart',
    ]) {
      final hits = [for (final m in money.allMatches(_code(_read(f)))) m[0]];
      expect(hits, isEmpty, reason: f);
    }
  });
}
