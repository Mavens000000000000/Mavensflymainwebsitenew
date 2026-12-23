// A traveller whose name is on an invoice already, and whom no passport
// number tells apart, was billed a second time from the invoice form: only
// the Posting Center said so (review of Release 4, 22 Dec). Both pickers say
// it now, the clerk is asked, and the answer goes to the server.
//
// Every traveller, agent and invoice is made up.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/repositories.dart'
    show packagesProvider, paymentSettingsProvider;
import 'package:mavensfly/data/service_posting.dart';
import 'package:mavensfly/data/traveller_lists.dart';
import 'package:mavensfly/features/admin/admin_invoices.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/imported_traveller_picker.dart';
import 'package:mavensfly/features/admin/traveller_register.dart';

import 'support/made_up_sign_in.dart';
import 'support/test_output.dart';

const _check = 'Same name as Test Traveller One on invoice '
    'MF-INV-20261222-0901 (Test Agent One), and there is no passport number '
    'to compare. Add only a different person: the same one would be charged '
    'twice.';
const _question = 'Is this a different person?';

/// What the server says of one imported ticket.
Map<String, Object?> _ticket(String id, String name, {bool marked = false}) => {
      'id': 'row:$id',
      'source': 'sheet',
      'service': 'ticket',
      'serviceLabel': 'Air ticket',
      'name': name,
      'passport': '',
      'nationality': '',
      'type': 'LHE-JED',
      'batch': 'tickets-dec.xlsx',
      'importedAt': '2026-12-22T05:00:00.000Z',
      'account': '',
      'note': '',
      'status':
          marked ? 'Check: same name on MF-INV-20261222-0901' : 'Unallocated',
      'salePkr': 145000,
      'title': '',
      'details': const <Object>[],
      if (marked) 'linkCheck': _check,
      if (marked) 'linkInvoice': 'MF-INV-20261222-0901',
    };
final _one = _ticket('one', 'Test Traveller One', marked: true);
final _two = _ticket('two', 'Test Traveller Two');
final _three = _ticket('three', 'Test Traveller Three');

/// What the server says of one person of the Traveller Register.
Map<String, Object?> _person(String key, String name,
        {bool mark = false, String status = 'Imported'}) =>
    {
      'key': key,
      'name': name,
      'services': ['Air ticket'],
      'batches': ['tickets-dec.xlsx'],
      'status': mark && status != 'Posted'
          ? 'Check: same name on MF-INV-20261222-0901'
          : status,
      if (mark) 'linkCheck': _check,
      if (mark) 'linkInvoice': 'MF-INV-20261222-0901',
    };

/// Everything written on the screen.
String _words(WidgetTester t) => [
      for (final e in find.byType(RichText).evaluate())
        (e.widget as RichText).text.toPlainText(includePlaceholders: false),
    ].join('\n');

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester t, String key) async {
  await t.ensureVisible(_key(key));
  await t.pumpAndSettle();
  await t.tap(_key(key));
  await t.pumpAndSettle();
}

Future<void> _show(WidgetTester t, Size size,
    void Function(BuildContext context) open,
    {ProviderContainer? container}) async {
  await t.runAsync(loadConsoleFonts);
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final app = MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: consoleTheme(ConsolePalette.light, AppTheme.console),
    home: Scaffold(
        body: Builder(
            builder: (context) => TextButton(
                onPressed: () => open(context), child: const Text('open')))),
  );
  await t.pumpWidget(container == null
      ? ProviderScope(child: app)
      : UncontrolledProviderScope(container: container, child: app));
  await t.pumpAndSettle();
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(signInMadeUp);

  group('"Select imported travellers"', () {
    Future<List<List<ImportedTraveller>?>> open(
        WidgetTester t, List<Map<String, Object?>> travellers,
        {Size size = const Size(1366, 650), String service = 'ticket'}) async {
      final given = <List<ImportedTraveller>?>[];
      await _show(
          t,
          size,
          (context) => showImportedTravellerPicker(context,
              service: service,
              load: () async => [
                    for (final m in travellers) ImportedTraveller.fromMap(m),
                  ]).then(given.add));
      return given;
    }

    String count(WidgetTester t) =>
        t.widget<Text>(_key('imported-count')).data!;

    testWidgets('says under the name whose invoice has it, and asks before it '
        'is ticked', (t) async {
      final given = await open(t, [_one, _two]);
      expect(find.text(_check), findsOneWidget);
      expect(find.text('Check: same name'), findsOneWidget);

      await _tap(t, 'imported-row-row:one');
      expect(find.text(_question), findsOneWidget);
      expect(find.text(_check), findsNWidgets(2), reason: 'whole, in both');
      await t.tap(find.text('Leave out'));
      await t.pumpAndSettle();
      expect(count(t), '0 selected');

      await _tap(t, 'imported-row-row:one');
      await t.tap(find.text('A different person'));
      await t.pumpAndSettle();
      expect(count(t), '1 selected');

      await _tap(t, 'imported-review');
      expect(find.text(_check), findsOneWidget, reason: 'at the last look too');
      await _tap(t, 'imported-confirm');
      expect(given.single!.single.linkCheck, _check);
      expect(given.single!.single.linkInvoice, 'MF-INV-20261222-0901');
    });

    testWidgets('"Select all" is no answer: he is left, and it says so',
        (t) async {
      await open(t, [_one, _two, _three]);
      expect(find.text('Select all 2 shown'), findsOneWidget);
      expect(
          find.text('1 more has a name that is on an invoice already: tick '
              'that one by itself.'),
          findsOneWidget);
      await _tap(t, 'imported-all');
      expect(count(t), '2 selected');
      // Ticked by itself, and all ticks taken away: he goes too.
      await _tap(t, 'imported-row-row:one');
      await t.tap(find.text('A different person'));
      await t.pumpAndSettle();
      expect(count(t), '3 selected');
      await _tap(t, 'imported-all');
      expect(count(t), '0 selected');
    });

    testWidgets('on an invoice of no single service they are all there, as its '
        'box says', (t) async {
      await open(t, [_one, _two], service: '');
      expect(find.text('Service: All services'), findsOneWidget);
      expect(_key('imported-row-row:one'), findsOneWidget);
      expect(_key('imported-row-row:two'), findsOneWidget);
    });

    testWidgets('a server that sends no such mark changes nothing', (t) async {
      await open(t, [_two, _three]);
      expect(find.text('Select all 2 shown'), findsOneWidget);
      expect(_key('imported-asked'), findsNothing);
      await _tap(t, 'imported-row-row:two');
      expect(find.text(_question), findsNothing);
      expect(count(t), '1 selected');
    });

    for (final size in [
      const Size(1366, 650), const Size(1280, 650), const Size(390, 844),
      const Size(360, 640), //
    ]) {
      testWidgets('fits a window of ${size.width.toInt()}', (t) async {
        await open(t, [_one, _two], size: size);
        expect(t.takeException(), isNull);
        await _tap(t, 'imported-row-row:one');
        expect(t.takeException(), isNull);
        for (final b in ['Leave out', 'A different person']) {
          expect(t.getRect(find.text(b)).bottom, lessThan(size.height));
        }
      });
    }
  });

  group('the Traveller Register', () {
    Future<List<List<ListedTraveller>?>> open(WidgetTester t,
        {Size size = const Size(1366, 650),
        String pickFor = 'this invoice',
        bool marked = true,
        List<ListedTraveller> chosen = const []}) async {
      final given = <List<ListedTraveller>?>[];
      final container = ProviderContainer(overrides: [
        travellerRegisterLoaderProvider.overrideWithValue(() async => [
              for (final m in [
                _person('N:one', 'Test Traveller One', mark: marked),
                _person('N:two', 'Test Traveller Two'),
                _person('N:three', 'Test Traveller Three',
                    mark: marked, status: 'Posted'),
              ])
                RegisterTraveller.fromMap(m),
            ]),
      ]);
      addTearDown(container.dispose);
      await _show(
          t,
          size,
          (context) => showTravellerRegister(context,
                  pickFor: pickFor, chosen: chosen)
              .then(given.add),
          container: container);
      return given;
    }

    testWidgets('says it too, and asks before he is ticked', (t) async {
      final given = await open(t);
      expect(find.text(_check), findsNWidgets(2));
      expect(find.text('Check: same name'), findsOneWidget);
      expect(find.text('Posted'), findsOneWidget,
          reason: 'one who is on an invoice keeps that word');
      await _tap(t, 'register-row-N:one');
      expect(find.text(_question), findsOneWidget);
      await t.tap(find.text('Leave out'));
      await t.pumpAndSettle();
      expect(find.textContaining('0 chosen'), findsOneWidget);
      await _tap(t, 'register-row-N:one');
      await t.tap(find.text('A different person'));
      await t.pumpAndSettle();
      expect(find.textContaining('1 chosen'), findsOneWidget);
      await _tap(t, 'register-row-N:two');
      expect(find.text(_question), findsNothing);
      await _tap(t, 'register-use');
      expect([for (final p in given.single!) p.name],
          ['Test Traveller One', 'Test Traveller Two']);
      expect([for (final p in given.single!) p.otherThan],
          ['MF-INV-20261222-0901', ''],
          reason: 'the answer goes along with him');
    });

    testWidgets('asks once for one invoice: whoever was chosen for it before '
        'with that answer is ticked at once', (t) async {
      final given = await open(t, chosen: const [
        ListedTraveller(
            id: 'N:one',
            name: 'Test Traveller One',
            otherThan: 'MF-INV-20261222-0901'),
        // Of him nobody was asked then, or about another invoice.
        ListedTraveller(
            id: 'N:three',
            name: 'Test Traveller Three',
            otherThan: 'MF-INV-20261222-0777'),
      ]);
      await _tap(t, 'register-row-N:one');
      expect(find.text(_question), findsNothing);
      await _tap(t, 'register-row-N:three');
      expect(find.text(_question), findsOneWidget);
      await t.tap(find.text('Leave out'));
      await t.pumpAndSettle();
      await _tap(t, 'register-use');
      expect(given.single!.single.otherThan, 'MF-INV-20261222-0901');
    });

    testWidgets('can be filtered for them', (t) async {
      await open(t);
      await _tap(t, 'register-filter-Status');
      await t.tap(find.text('Check: same name').last);
      await t.pumpAndSettle();
      expect(_key('register-row-N:one'), findsOneWidget);
      expect(_key('register-row-N:two'), findsNothing);
    });

    testWidgets('a server that sends no such mark changes nothing', (t) async {
      await open(t, marked: false);
      expect(_words(t), isNot(contains('same name')));
      await _tap(t, 'register-row-N:one');
      expect(find.text(_question), findsNothing);
      await _tap(t, 'register-filter-Status');
      expect(find.text('Check: same name'), findsNothing);
    });

    testWidgets('says all the numbers of a traveller on a phone, not the first '
        'of them', (t) async {
      final container = ProviderContainer(overrides: [
        travellerRegisterLoaderProvider.overrideWithValue(() async => [
              RegisterTraveller.fromMap({
                'key': 'N:one',
                'name': 'Test Traveller One',
                'account': 'Test Agent One',
                'services': ['Visa', 'Hotel', 'Air ticket'],
                'invoices': [
                  for (var i = 1; i < 5; i++) 'MF-INV-20261222-000$i',
                ],
                'bookings': ['MF-BKG-20261222-0001', 'MF-BKG-20261222-0002'],
                'batches': ['tickets-dec.xlsx'],
                'status': 'Posted',
              }),
            ]),
      ]);
      addTearDown(container.dispose);
      await _show(t, const Size(360, 640),
          (context) => showTravellerRegister(context, pickFor: ''),
          container: container);
      final line = find.textContaining('File tickets-dec.xlsx');
      expect(t.widget<Text>(line).data, contains('MF-BKG-20261222-0002'));
      final drawn = t.renderObject<RenderParagraph>(
          find.descendant(of: line, matching: find.byType(RichText)));
      expect(drawn.didExceedMaxLines, isFalse);
      expect(t.takeException(), isNull);
    });

    for (final size in [
      const Size(1366, 650), const Size(1280, 650), const Size(390, 844),
      const Size(360, 640), //
    ]) {
      testWidgets('fits a window of ${size.width.toInt()}', (t) async {
        await open(t, size: size);
        expect(t.takeException(), isNull);
        await _tap(t, 'register-row-N:one');
        expect(t.takeException(), isNull);
      });
    }
  });

  group('the invoice', () {
    testWidgets('is saved with the answer, for the ones who were asked about '
        'and stand on it', (t) => _onServer(t, (s) async {
          await s.pick(['one', 'two']);
          await s.save();
          final body = s.links.single;
          expect(body['ids'], ['row:one', 'row:two']);
          expect(body['different'], ['row:one']);
          expect(s.saved.single.items, hasLength(2));
        }));

    testWidgets('is saved with the answer given in the Traveller Register: '
        'there it is asked once for one invoice, and not again at the save',
        (t) => _onServer(t, (s) async {
          await s.fromRegister(['one', 'two'], asked: ['one']);
          // The register again, for the same invoice.
          await _tap(t, 'invoice-add-travellers');
          await _tap(t, 'register-row-N:one');
          expect(find.text(_question), findsNothing);
          await t.tap(find.descendant(
              of: _key('traveller-register'), matching: find.text('Cancel')));
          await t.pumpAndSettle();

          await s.save();
          expect(find.text(_question), findsNothing);
          expect(s.saved.single.items, hasLength(2));
          expect(s.links, isEmpty, reason: 'nobody of an imported list');
          expect(s.used.single['invoice'], 'MF-INV-20261222-0950');
          expect({
            for (final p in s.used.single['travellers'] as List)
              p['name']: p['otherThan'],
          }, {
            'Test Traveller One': 'MF-INV-20261222-0901',
            'Test Traveller Two': null,
          });
        }));

    testWidgets('keeps that answer from one service of the invoice to the next',
        (t) => _onServer(t, (s) async {
              await s.fromRegister(['one'], asked: ['one']);
              await _tap(t, 'invoice-add-airTicket');
              await _tap(t, 'svc-pick-travellers');
              await _tap(t, 'register-row-N:one');
              expect(find.text(_question), findsNothing);
              expect(find.textContaining('1 chosen'), findsOneWidget);
              await _tap(t, 'register-use');
              // And within the one form, which has him now.
              await _tap(t, 'svc-pick-travellers');
              await _tap(t, 'register-row-N:one');
              expect(find.text(_question), findsNothing);
            }));

    testWidgets('says nothing of the kind when nobody was asked about',
        (t) => _onServer(t, (s) async {
              await s.pick(['two']);
              await s.save();
              expect(s.links.single, isNot(contains('different')));
            }));

    testWidgets('asks by itself when the server knows of a name that was put '
        'on an invoice after the list was read', (t) => _onServer(t, (s) async {
          s.late = true;
          await s.pick(['two']);
          await s.save();
          expect(find.text(_question), findsOneWidget);
          expect(find.text(_check.replaceAll('One', 'Two')), findsOneWidget);
          expect(s.saved, isEmpty);
          await t.tap(find.text('A different person'));
          await t.pumpAndSettle();
          expect([for (final l in s.links) l['different']], [
            null,
            ['row:two'],
          ]);
          expect(s.saved, hasLength(1));
        }));

    testWidgets('is not saved when he is left out then: the line is to go',
        (t) => _onServer(t, (s) async {
              s.late = true;
              await s.pick(['two']);
              await s.save();
              await t.tap(find.text('Leave out'));
              await t.pumpAndSettle();
              expect(s.links, hasLength(1));
              expect(s.saved, isEmpty);
              expect(
                  _words(t),
                  contains('Not saved. MF-INV-20261222-0901 may bill Test '
                      'Traveller Two already. Take that line off, then save '
                      'again.'));
              expect(_key('invoice-save'), findsOneWidget);
            }));

    testWidgets('a server that asks again after the answer is not asked for '
        'ever: its words are shown', (t) => _onServer(t, (s) async {
          s.late = s.deaf = true;
          await s.pick(['two']);
          await s.save();
          await t.tap(find.text('A different person'));
          await t.pumpAndSettle();
          expect(find.text(_question), findsNothing);
          expect(s.links, hasLength(2));
          expect(s.saved, isEmpty);
          expect(_words(t), contains('Not saved. Test Traveller Two has the '
              'same name'));
        }));
  });
}

/// The invoice form over a made-up server that keeps what is sent to it.
class _Server {
  _Server(this.t);
  final WidgetTester t;
  final links = <Map<String, dynamic>>[];
  final saved = <InvoiceDoc>[];

  /// Those of the Traveller Register whom an invoice used, as it was told.
  final used = <Map<String, dynamic>>[];

  /// Test Traveller Two got onto another invoice after the list was read.
  bool late = false;

  /// The routes do not pass the answer on yet.
  bool deaf = false;

  http.Client client() => MockClient((r) async {
        final path = r.url.path;
        http.Response say(int status, Object body) =>
            http.Response(jsonEncode(body), status);
        if (path.endsWith('/admin/books')) return say(200, const {});
        if (path.endsWith('/admin/next-invoice-number')) {
          return say(200, {'number': 'MF-INV-20261222-0950'});
        }
        if (path.endsWith('/admin/posting/eligible')) {
          return say(200, {
            'ok': true,
            'travellers': [_one, _two, _three],
          });
        }
        if (path.endsWith('/admin/traveller-register')) {
          return say(200, {
            'ok': true,
            'travellers': [
              _person('N:one', 'Test Traveller One', mark: true),
              _person('N:two', 'Test Traveller Two'),
            ],
          });
        }
        if (path.endsWith('/admin/travellers/post-use')) {
          used.add(jsonDecode(r.body) as Map<String, dynamic>);
          return say(200, {'ok': true, 'posted': 1});
        }
        if (path.endsWith('/admin/posting/link-invoice')) {
          final body = jsonDecode(r.body) as Map<String, dynamic>;
          links.add(body);
          final said = deaf ? const [] : (body['different'] as List? ?? []);
          if (late &&
              (body['ids'] as List).contains('row:two') &&
              !said.contains('row:two')) {
            return say(409, {
              'error': 'Test Traveller Two has the same name as a traveller '
                  'on MF-INV-20261222-0901 (Test Agent One), and there is no '
                  'passport number to compare. Pick the name again and say '
                  'whether it is a different person.',
              'taken': [
                {
                  'id': 'row:two',
                  'name': 'Test Traveller Two',
                  'invoice': '',
                  'reason': 'has the same name',
                  'sameName': true,
                  'linkCheck': _check.replaceAll('One', 'Two'),
                  'linkInvoice': 'MF-INV-20261222-0901',
                },
              ],
            });
          }
          return say(200, {'ok': true, 'linked': 1});
        }
        return say(404, {'error': 'not in this test'});
      });

  /// Ticks [who] in "Select imported travellers" and adds their lines.
  Future<void> pick(List<String> who) async {
    await _tap(t, 'invoice-pick-imported');
    for (final id in who) {
      await _tap(t, 'imported-row-row:$id');
      if (find.text(_question).evaluate().isEmpty) continue;
      await t.tap(find.text('A different person'));
      await t.pumpAndSettle();
    }
    await _tap(t, 'imported-review');
    await _tap(t, 'imported-confirm');
    await _tap(t, 'traveller-line-add');
  }

  /// Ticks [who] in the Traveller Register and adds their lines. [asked] are
  /// those it asks about: each is a different person.
  Future<void> fromRegister(List<String> who,
      {List<String> asked = const []}) async {
    await _tap(t, 'invoice-add-travellers');
    for (final id in who) {
      await _tap(t, 'register-row-N:$id');
      expect(find.text(_question),
          asked.contains(id) ? findsOneWidget : findsNothing);
      if (!asked.contains(id)) continue;
      await t.tap(find.text('A different person'));
      await t.pumpAndSettle();
    }
    await _tap(t, 'register-use');
    await t.enterText(_key('traveller-line-rate'), '45000');
    await _tap(t, 'traveller-line-add');
  }

  /// Presses Save and answers the last question before it.
  Future<void> save() async {
    await _tap(t, 'invoice-save');
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
    await t.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.widgetWithText(FilledButton, 'Save invoice')).last);
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pumpAndSettle();
  }
}

class _Repo implements AdminRepo {
  _Repo(this.server);
  final _Server server;
  @override
  Future<InvoiceSaveResult> saveInvoice(InvoiceDoc doc,
      {String? existingId, num? paidWhenOpened, InvoiceDoc? opened}) async {
    server.saved.add(doc);
    return const InvoiceSaveResult(id: 'inv-new', ledgerPosted: true);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

const _clerk = StaffMember(
  email: 'test-clerk',
  name: 'Test Clerk One',
  department: Department.ticketing,
  enabled: true,
  perms: {
    'invoices.view': true,
    'invoices.create': true,
    'invoices.edit': true,
  },
  permsConfigured: true,
);

Future<void> _onServer(
    WidgetTester t, Future<void> Function(_Server s) body) async {
  final server = _Server(t);
  await http.runWithClient(() async {
    final container = ProviderContainer(overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_clerk)),
      partiesProvider.overrideWith((ref) => Stream.value(const <Party>[])),
      docSettingsProvider.overrideWith((ref) => Stream.value(null)),
      paymentSettingsProvider.overrideWith((ref) => Stream.value(null)),
      packagesProvider.overrideWith((ref) => Stream.value(const [])),
      adminRepoProvider.overrideWithValue(_Repo(server)),
    ]);
    addTearDown(container.dispose);
    container.listen(staffSelfProvider, (_, _) {});
    container.listen(packagesProvider, (_, _) {});
    await _show(t, const Size(1280, 3200),
        (context) => showInvoiceEditor(context, container),
        container: container);
    await t.enterText(
        find.widgetWithText(TextField, 'Customer name *'), 'Test Customer One');
    await t.pumpAndSettle();
    await body(server);
  }, server.client);
}
