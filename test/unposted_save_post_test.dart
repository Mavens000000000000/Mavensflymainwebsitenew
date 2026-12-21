// Owner, 22 Dec (02:46 PKT): in the Posting Center "back to
// Unposted" popup he clicks a traveller, selects the Agent Account,
// adds the travelling dates and saves — but the row stayed stuck in
// Unposted: no green Saved/Posted confirmation, the row did not
// leave the popup, and the list below did not update. Saving with
// an account chosen must post the row into that account at once.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/visa_travel.dart';
import 'package:mavensfly/features/admin/service_posting_screen.dart';

import 'support/test_output.dart';

/// One visa as it is stored: back to Unposted, its account cleared and
/// its selling amount kept.
Map<String, dynamic> _stored(int i,
        {num sale = 45000,
        String agent = '',
        String travelDate = '',
        String returnDate = ''}) =>
    {
      'line': i,
      'fields': <String, dynamic>{
        'name': 'Traveller $i',
        'passportNumber': 'ZZ${1000000 + i}',
        'visaType': 'Umrah',
        'gender': 'Male',
        'travelDate': travelDate,
        'returnDate': returnDate,
        'salePkr': sale,
      },
      'errors': <String>[],
      'state': 'imported',
      'agentId': agent,
      'agentName': _accounts[agent] ?? '',
      'travel': <String, String>{},
      'reversals': [
        {
          'invoice': 'MF-INV-20261220-0009',
          'by': 'Test Accounts',
          'at': '2026-12-21T10:00:00Z',
          'reason': 'Removed from invoice MF-INV-20261220-0009 by Test '
              'Accounts; back to Unposted, account cleared, selling '
              'amount retained.',
        },
      ],
    };

const _accounts = {'AG1': 'Test Tours One', 'AG2': 'Test Tours Two'};

/// The server as far as the entry card needs it, by the rules of
/// functions/service-posting.js and the routes /admin/posting/update,
/// /allocate and /post: it keeps the fields, the rate and the account it
/// is sent, reads an amount as money() does, takes the account off a row
/// that fails its checks, and posts a row at the rate sent with the
/// posting or, when none is sent, at the rate it has stored.
class _Server implements ServicePostingApi {
  _Server(List<Map<String, dynamic>> rows, {this.canPost = true})
      : rows = {for (final r in rows) '${r['line']}': r};
  final Map<String, Map<String, dynamic>> rows;
  final invoices = <({String number, String agent, num amountPkr})>[];
  final calls = <String>[];

  /// False for a service desk: it imports and allocates, Accounts posts.
  bool canPost;

  /// The posting's transaction fails for this reason.
  String failPost = '';

  /// The next save of the details is done, but its answer never comes.
  bool loseAnswer = false;

  Map<String, dynamic> fieldsOf(String id) =>
      rows[id]!['fields'] as Map<String, dynamic>;

  static const _columns = [
    PostingField('name', 'Passenger name', 'text', true),
    PostingField('passportNumber', 'Passport number', 'passport', true),
    PostingField('visaType', 'Visa type', 'text', true),
    PostingField('gender', 'Gender', 'gender', false),
    PostingField('travelDate', 'Travel date', 'date', false),
    PostingField('returnDate', 'Return date', 'date', false),
    PostingField('agent', 'Agent', 'text', false),
    PostingField('salePkr', 'Sale amount (PKR)', 'money', false),
  ];

  /// "PKR 52,000", "Rs 52000" and "52 000" are 52000; nothing is 0; null
  /// when it is no amount.
  static num? _money(String typed) {
    final n = typed.replaceAll(
        RegExp(r'(rs\.?|pkr|,|\s)', caseSensitive: false), '');
    return n.isEmpty ? 0 : num.tryParse(n);
  }

  static String _block(Map<String, dynamic> r) => [
        if (r['posting'] == null) ...[
          if (r['state'] != 'imported') 'Validation required',
          if ('${r['agentId']}'.isEmpty) 'Agent not selected',
          if (!((r['fields'] as Map)['salePkr'] as num > 0)) 'Rate required',
        ],
      ].join('. ');

  PostingRow _shown(String id) {
    final r = rows[id]!;
    final travel = r['travel'] as Map;
    final f = r['fields'] as Map<String, dynamic>;
    final posted = r['posting'] != null;
    return PostingRow.fromJson({
      ...r,
      'id': id,
      'fields': {...f},
      'travel': {
        'departure': travel['departure'] ?? f['travelDate'],
        'return': travel['return'] ?? f['returnDate'],
      },
      'status': {
        'import': 'Imported',
        'allocation': '${r['agentId']}'.isEmpty ? 'Not Allocated' : 'Allocated',
        'posting':
            posted ? 'Posted to Agent Account' : 'Not Posted to Agent Account',
        'payment': posted ? 'Payment Pending' : '',
      },
      'block': _block(r),
    });
  }

  @override
  Future<PostingBoard> board(String service) async => PostingBoard(
        service: service,
        fields: _columns,
        template: const [
          ['Passenger name'],
          ['']
        ],
        rows: [for (final id in rows.keys) _shown(id)],
        agents: [
          for (final a in _accounts.entries)
            PostingAgent(a.key, a.value, code: 'AG-000${a.key.substring(2)}'),
        ],
        customers: const [],
        vendors: const [],
        batches: const [],
        services: const ['visa', 'hotel'],
        canImport: true,
        canPost: canPost,
      );

  @override
  Future<PostingSummary> summary() async {
    final posted = rows.values.where((r) => r['posting'] != null).length;
    return PostingSummary(
        all: PostingCount(
            total: rows.length,
            unposted: rows.length - posted,
            posted: posted),
        services: const {},
        labels: const {'visa': 'Visa'});
  }

  @override
  Future<({List<StuckRow> stuck, List<StuckRow> manual})> stuckRows(
          String service) async =>
      (stuck: const <StuckRow>[], manual: const <StuckRow>[]);

  @override
  Future<List<String>> update(String id, Map<String, String> fields) async {
    calls.add('update $id $fields');
    final r = rows[id]!;
    if (r['posting'] != null) {
      throw PostingFailure('This row is posted (${r['posting']['invoice']}).');
    }
    // Every field is cleaned again, the ones sent and the ones kept.
    final next = {...fieldsOf(id), ...fields};
    final errors = <String>[];
    for (final c in _columns) {
      final v = '${next[c.key] ?? ''}'.trim();
      if (c.type == 'money') {
        final n = _money(v);
        if (n == null) errors.add('${c.label} "$v" is not an amount.');
        next[c.key] = n ?? 0;
      } else if (c.required && v.isEmpty) {
        errors.add('${c.label} is missing.');
      } else if (c.type == 'passport' &&
          !RegExp(r'^[A-Z0-9]{6,12}$').hasMatch(v)) {
        errors.add('${c.label} "$v" does not look like a passport number.');
      }
    }
    r['fields'] = next;
    r['errors'] = errors;
    r['state'] = errors.isEmpty ? 'imported' : 'failed';
    if (errors.isNotEmpty) r['agentId'] = r['agentName'] = '';
    if (loseAnswer) {
      loseAnswer = false;
      throw const PostingFailure(
          'Could not reach the server. Check your connection and try again.');
    }
    return errors;
  }

  @override
  Future<({int done, int skipped})> allocate(List<String> ids, String agentId,
      {bool reject = false}) async {
    calls.add('allocate ${ids.join(',')} "$agentId"');
    if (agentId.isNotEmpty && !_accounts.containsKey(agentId)) {
      throw const PostingFailure(
          'Choose an agent or customer from the list.');
    }
    var done = 0;
    for (final id in ids) {
      final r = rows[id]!;
      if (r['posting'] != null || r['state'] != 'imported') continue;
      r['agentId'] = agentId;
      r['agentName'] = _accounts[agentId] ?? '';
      done++;
    }
    return (done: done, skipped: ids.length - done);
  }

  @override
  Future<PostingOutcome> post(List<String> ids,
      {String agentId = '',
      Map<String, num> rates = const {},
      Map<String, ({String vendorId, num costPkr})> costs = const {},
      Map<String, PostingFx> rateFx = const {},
      Map<String, PostingFx> costFx = const {},
      String departure = '',
      String returnDate = '',
      String description = ''}) async {
    calls.add('post ${ids.join(',')} "$agentId"'
        '${rates.isEmpty ? '' : ' rates=$rates'}'
        '${departure.isEmpty && returnDate.isEmpty ? '' : ' dates=$departure/$returnDate'}');
    if (!canPost) {
      throw const PostingFailure(
          "Only Accounts can post to an agent's account.");
    }
    final id = ids.single;
    final stored = rows[id]!;
    if (stored['posting'] != null) {
      return const PostingOutcome(postings: [], already: 1);
    }
    // As it would be posted, with what came along in the posting. It is
    // stored only when the posting goes through.
    final r = {
      ...stored,
      if (agentId.isNotEmpty) ...{
        'agentId': agentId,
        'agentName': _accounts[agentId],
      },
      'fields': {
        ...fieldsOf(id),
        if (rates[id] != null) 'salePkr': rates[id],
      },
    };
    final block = _block(r);
    if (block.isNotEmpty) {
      return PostingOutcome(
          postings: const [], already: 0, blocked: [(name: '', reason: block)]);
    }
    if (failPost.isNotEmpty) {
      return PostingOutcome(
          postings: const [], already: 0, failed: ['Posting failed: $failPost']);
    }
    final number = 'MF-INV-20261222-010${invoices.length + 1}';
    final amount = (r['fields'] as Map)['salePkr'] as num;
    rows[id] = r
      ..['posting'] = {
        'invoice': number,
        'ref': 'MF-PST-20261222-0001',
        'by': 'Test Accounts',
        'at': '2026-12-22T09:00:00Z',
        'amountPkr': amount,
      };
    if (departure.isNotEmpty || returnDate.isNotEmpty) {
      r['travel'] = {'departure': departure, 'return': returnDate};
    }
    invoices.add(
        (number: number, agent: '${r['agentId']}', amountPkr: amount));
    return PostingOutcome(postings: [
      PostingDone('MF-PST-20261222-0001', number, '${r['agentName']}', 1,
          amount),
    ], already: 0);
  }

  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

class _FakeTravel implements VisaTravelApi {
  @override
  dynamic noSuchMethod(Invocation i) =>
      throw UnimplementedError('${i.memberName}');
}

Future<void> _fonts() async {
  Future<void> load(String family, String file) async {
    final l = FontLoader(family)
      ..addFont(File('assets/google_fonts/$file')
          .readAsBytes()
          .then((b) => ByteData.view(b.buffer)));
    await l.load();
  }

  await load('Inter', 'Inter-Regular.ttf');
  await load('Roboto', 'Inter-Regular.ttf');
  await load('Inter_w400', 'Inter-Regular.ttf');
  await load('Inter_w500', 'Inter-Medium.ttf');
  await load('Inter_w600', 'Inter-SemiBold.ttf');
  await load('Inter_w700', 'Inter-Bold.ttf');
  await loadMaterialIconsFont();
}

Future<void> _shot(WidgetTester t, String name) async {
  final boundary =
      t.renderObject<RenderRepaintBoundary>(find.byKey(const ValueKey('shot')));
  await t.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 1);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    testOutputFile('unposted_save_post/$name')
        .writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

/// The Unposted Entries Center on [api].
Future<_Server> _pump(WidgetTester t, [_Server? api]) async {
  await t.runAsync(_fonts);
  t.view.physicalSize = const Size(1500, 1050);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  api ??= _Server([for (var i = 101; i <= 105; i++) _stored(i)]);
  await t.pumpWidget(ProviderScope(
    overrides: [
      servicePostingApiProvider.overrideWithValue(api),
      visaTravelApiProvider.overrideWithValue(_FakeTravel()),
    ],
    child: RepaintBoundary(
      key: const ValueKey('shot'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: consoleTheme(ConsolePalette.light, AppTheme.console),
        home: const Scaffold(body: ServicePostingScreen()),
      ),
    ),
  ));
  await t.pumpAndSettle();
  return api;
}

/// See Unposted, click the traveller, Edit.
Future<void> _openCard(WidgetTester t, String id) async {
  if (find.byKey(const ValueKey('returned-dialog')).evaluate().isEmpty) {
    await t.tap(find.text('See Unposted'));
    await t.pumpAndSettle();
  }
  await t.tap(find.byKey(ValueKey('returned-row-$id')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('posting-entry-edit')));
  await t.pumpAndSettle();
}

/// Chooses an account in the card; '' takes it off again.
Future<void> _account(WidgetTester t, String agentId) async {
  final box = find.byKey(const ValueKey('posting-entry-agent'));
  await t.ensureVisible(box);
  await t.pumpAndSettle();
  await t.tap(box);
  await t.pumpAndSettle();
  await t.tap(find.byKey(ValueKey('picker-option-$agentId')));
  await t.pumpAndSettle();
}

Future<void> _fill(WidgetTester t, String field, String text) async {
  final box = find.byKey(ValueKey('posting-entry-$field'));
  await t.ensureVisible(box);
  await t.enterText(box, text);
}

Future<void> _save(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('posting-entry-save')));
  await t.pumpAndSettle();
}

/// The refusal the card shows; '' when it is closed or shows none.
String _refusal(WidgetTester t) {
  final line = find.byKey(const ValueKey('posting-entry-error'));
  return line.evaluate().isEmpty ? '' : t.widget<Text>(line).data!;
}

/// The owner's exact flow: See Unposted, click the traveller, Edit,
/// select the Agent Account, add travelling dates, Save.
Future<void> _ownerFlow(WidgetTester t) async {
  await t.tap(find.text('See Unposted'));
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('returned-dialog')), findsOneWidget);
  expect(find.textContaining('5 Visa rows back to Unposted'),
      findsOneWidget);
  await _openCard(t, '101');
  await _account(t, 'AG1');
  await t.tap(find.byKey(const ValueKey('travel-departure')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('travel-return')));
  await t.pumpAndSettle();
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
  await _shot(t, '01-edit-agent-and-dates.png');
  await _save(t);
}

void main() {
  testWidgets(
      'save with agent + dates posts at once: green confirmation, '
      'row leaves the Unposted popup, count drops', (t) async {
    final api = await _pump(t);
    await _ownerFlow(t);
    // The save really posted (not only allocated).
    expect(api.invoices.single.agent, 'AG1', reason: 'calls: ${api.calls}');
    // Green confirmation inside the popup, row gone, count updated.
    expect(find.byKey(const ValueKey('returned-saved')), findsOneWidget);
    expect(
        find.textContaining('Posted into Test Tours One account'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('returned-row-101')), findsNothing);
    expect(find.textContaining('4 Visa rows back to Unposted'),
        findsOneWidget);
    await _shot(t, '02-posted-green-row-gone.png');
    // Closing the popup: the board below is already updated.
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.textContaining('4 Visa rows'), findsOneWidget);
  });

  testWidgets('a blocked post says why and the row stays put', (t) async {
    final api = await _pump(
        t, _Server([for (var i = 101; i <= 105; i++) _stored(i, sale: 0)]));
    await _ownerFlow(t);
    expect(api.calls.any((c) => c.startsWith('post 101')), isTrue);
    expect(api.invoices, isEmpty);
    // Still in the entry card, with the reason on screen.
    expect(_refusal(t), 'Saved, but not posted: Rate required.');
  });

  group('the invoice is raised at the rate that is saved', () {
    for (final typed in ['PKR 52,000', 'Rs 52000', '52 000', '52000']) {
      testWidgets('typed "$typed": 52,000', (t) async {
        final api = await _pump(t);
        await _openCard(t, '101');
        await _account(t, 'AG1');
        await _fill(t, 'salePkr', typed);
        await _save(t);
        expect(api.invoices.single.amountPkr, 52000,
            reason: 'calls: ${api.calls}');
        expect(api.fieldsOf('101')['salePkr'], 52000);
        expect(find.textContaining('PKR 52,000)'), findsOneWidget);
      });
    }

    testWidgets('with paisa: 52,000.50', (t) async {
      final api = await _pump(t);
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _fill(t, 'salePkr', '52,000.50');
      await _save(t);
      expect(api.invoices.single.amountPkr, 52000.5);
    });

    testWidgets('an emptied box is refused and raises no invoice', (t) async {
      final api = await _pump(t);
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _fill(t, 'salePkr', '');
      await _save(t);
      // The server's own words.
      expect(_refusal(t), 'Saved, but not posted: Rate required.');
      expect(api.invoices, isEmpty);
      expect(api.fieldsOf('101')['salePkr'], 0);
      // The rate typed after that is the one invoiced.
      await _fill(t, 'salePkr', '52000');
      await _save(t);
      expect(api.invoices.single.amountPkr, 52000);
    });

    testWidgets('what is no amount is refused in the server\'s words',
        (t) async {
      final api = await _pump(t);
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _fill(t, 'salePkr', 'fifty two');
      await _save(t);
      expect(
          _refusal(t), 'Sale amount (PKR) "fifty two" is not an amount.');
      expect(api.invoices, isEmpty);
    });

    testWidgets(
        'a list read before a colleague\'s correction does not put the '
        'old rate back', (t) async {
      final api = await _pump(t);
      await _openCard(t, '101');
      // Meanwhile, on another desk.
      api.fieldsOf('101')
        ..['salePkr'] = 52000
        ..['name'] = 'Traveller 101 Corrected';
      await _account(t, 'AG1');
      await _save(t);
      expect(api.invoices.single.amountPkr, 52000,
          reason: 'calls: ${api.calls}');
      expect(api.fieldsOf('101')['name'], 'Traveller 101 Corrected');
    });

    testWidgets('a rate put back after a refused posting is invoiced',
        (t) async {
      final api = await _pump(t);
      api.failPost = 'the database is busy';
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _fill(t, 'salePkr', '52000');
      await _save(t);
      expect(api.fieldsOf('101')['salePkr'], 52000);
      // On second thoughts 45,000 was right: the box again says what the
      // list showed, but the server holds 52,000 now.
      api.failPost = '';
      await _fill(t, 'salePkr', '45000');
      await _save(t);
      expect(api.invoices.single.amountPkr, 45000,
          reason: 'calls: ${api.calls}');
    });

    testWidgets('and one put back after the answer was lost', (t) async {
      final api = await _pump(t);
      api.loseAnswer = true;
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _fill(t, 'salePkr', '52000');
      await _save(t);
      expect(_refusal(t), contains('Could not reach the server'));
      await _fill(t, 'salePkr', '45000');
      await _save(t);
      expect(api.invoices.single.amountPkr, 45000,
          reason: 'calls: ${api.calls}');
    });
  });

  group('the account that was chosen', () {
    testWidgets('is kept when the posting is refused', (t) async {
      final api = await _pump(t);
      api.failPost = 'invoice number is already used';
      await _openCard(t, '101');
      await _account(t, 'AG2');
      await _save(t);
      expect(_refusal(t), contains('invoice number is already used'));
      expect(api.invoices, isEmpty);
      expect(api.rows['101']!['agentId'], 'AG2');
    });

    testWidgets('is kept for a desk that may not post', (t) async {
      final api = await _pump(
          t, _Server([_stored(101)], canPost: false));
      await _openCard(t, '101');
      await _account(t, 'AG2');
      await _save(t);
      expect(_refusal(t), contains('Only Accounts can post'));
      expect(api.rows['101']!['agentId'], 'AG2');
    });

    testWidgets('is kept when the row first failed its checks', (t) async {
      // The server takes the account off a row that fails; the card still
      // shows it, so it goes back on with the correction.
      final api = await _pump(
          t, _Server([_stored(101, agent: 'AG2')], canPost: false));
      await _openCard(t, '101');
      await _fill(t, 'passportNumber', 'ZZ');
      await _save(t);
      expect(_refusal(t), contains('does not look like a passport number'));
      expect(api.rows['101']!['agentId'], '');
      await _fill(t, 'passportNumber', 'ZZ1000199');
      await _save(t);
      expect(api.fieldsOf('101')['passportNumber'], 'ZZ1000199');
      expect(api.rows['101']!['agentId'], 'AG2');
    });

    testWidgets('can be taken off again, and nothing is posted', (t) async {
      final api =
          await _pump(t, _Server([_stored(101, agent: 'AG1'), _stored(102)]));
      await _openCard(t, '101');
      await _account(t, '');
      await _save(t);
      expect(api.rows['101']!['agentId'], '');
      expect(api.invoices, isEmpty);
      expect(api.calls.any((c) => c.startsWith('post')), isFalse);
      expect(find.textContaining('Entry saved.'), findsOneWidget);
    });

    testWidgets('can be taken off again after a refused posting', (t) async {
      final api = await _pump(t);
      api.failPost = 'the database is busy';
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await _save(t);
      expect(api.rows['101']!['agentId'], 'AG1');
      await _account(t, '');
      await _save(t);
      expect(api.rows['101']!['agentId'], '');
    });
  });

  group('travelling dates', () {
    testWidgets('that were not touched are not sent', (t) async {
      final api = await _pump(
          t,
          _Server([
            _stored(101, travelDate: '2027-01-10', returnDate: '2027-01-25'),
          ]));
      await _openCard(t, '101');
      // Meanwhile the visa desk moves the flight.
      api.fieldsOf('101')['returnDate'] = '2027-02-02';
      await _account(t, 'AG1');
      await _save(t);
      expect(api.invoices, hasLength(1));
      expect(api.fieldsOf('101')['returnDate'], '2027-02-02');
      expect(api.calls, ['update 101 {}', 'allocate 101 "AG1"', 'post 101 "AG1"']);
    });

    testWidgets('that were changed are saved on the row and with the posting',
        (t) async {
      final api = await _pump(
          t,
          _Server([
            _stored(101, travelDate: '2027-01-10', returnDate: '2027-01-25'),
          ]));
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await t.tap(find.byKey(const ValueKey('travel-return')));
      await t.pumpAndSettle();
      await t.tap(find.text('28'));
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await _save(t);
      expect(api.fieldsOf('101')['returnDate'], '2027-01-28');
      expect(api.rows['101']!['travel'],
          {'departure': '2027-01-10', 'return': '2027-01-28'});
    });

    testWidgets('go with the posting that follows a refused one', (t) async {
      final api = await _pump(
          t,
          _Server([
            _stored(101, travelDate: '2027-01-10', returnDate: '2027-01-25'),
          ]));
      api.failPost = 'the database is busy';
      await _openCard(t, '101');
      await _account(t, 'AG1');
      await t.tap(find.byKey(const ValueKey('travel-return')));
      await t.pumpAndSettle();
      await t.tap(find.text('28'));
      await t.tap(find.text('OK'));
      await t.pumpAndSettle();
      await _save(t);
      api.failPost = '';
      await _save(t);
      expect(api.invoices, hasLength(1));
      expect(api.rows['101']!['travel'],
          {'departure': '2027-01-10', 'return': '2027-01-28'});
    });
  });
}
