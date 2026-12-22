// The agent of a B2B quotation, Service Rate Management, and document
// attachments: the rules and the screens over fake servers.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/utils/export/xlsx_read.dart';
import 'package:mavensfly/core/utils/export/xlsx.dart';
import 'package:mavensfly/data/document_vault.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/data/service_rates.dart';
import 'package:mavensfly/features/admin/documents/document_widgets.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_agent_picker.dart';
import 'package:mavensfly/features/admin/quotation/quotation_step_validity.dart';
import 'package:mavensfly/features/admin/service_rate_management.dart';
import 'package:mavensfly/features/admin/widgets/report_filters.dart';

class _Rates implements ServiceRatesApi {
  bool canEdit = true;
  final saved = <Map<String, Object?>>[];
  String? fail;

  @override
  Future<RateSheet> sheet(String kind) async => RateSheet.fromMap({
        'canEdit': canEdit,
        'today': '2026-12-14',
        'fields': [
          {'key': 'name', 'label': 'Hotel Name', 'type': 'text', 'required': true},
          {'key': 'city', 'label': 'City', 'type': 'text', 'required': true},
          {'key': 'roomType', 'label': 'Room Type', 'type': 'text'},
          {'key': 'b2cAdult', 'label': 'B2C Rate', 'type': 'num', 'rate': true},
          {'key': 'b2bAdult', 'label': 'B2B Rate', 'type': 'num', 'rate': true},
        ],
        'rows': kind != 'hotel'
            ? const []
            : [
                {
                  'id': 'h1', 'name': 'Hotel A', 'city': 'Makkah',
                  'roomType': 'Double', 'b2cAdult': 450, 'b2bAdult': 380,
                  'currency': 'SAR',
                  if (canEdit) 'standing': 'Current',
                  if (canEdit) 'rateUpdatedAt': '2026-12-12T05:00:00.000Z',
                  if (canEdit) 'updatedByName': 'Admin',
                },
              ],
        'imports': const [],
      });

  @override
  Future<void> save(String kind, Map<String, Object?> row) async {
    if (fail != null) throw RateFailure(fail!);
    saved.add(row);
  }

  @override
  Future<List<Map<String, dynamic>>> history(String kind, String id) async =>
      const [];
  @override
  Future<void> setState(String kind, String id, String op) async {}
  @override
  Future<Map<String, dynamic>> import(String kind,
          {required List<String> header,
          required List<List<String>> lines,
          required String mode,
          required bool dryRun,
          String fileName = '',
          String category = ''}) async =>
      const {};
}

Future<void> _pumpRates(WidgetTester t, _Rates api) async {
  t.view.physicalSize = const Size(1500, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ProviderScope(
      overrides: [serviceRatesProvider.overrideWithValue(api)],
      child: const MaterialApp(
          home: Scaffold(body: ServiceRateManagementScreen()))));
  await t.pumpAndSettle();
}

void main() {
  group('the agent of a B2B quotation', () {
    const b2b = QuotationClientType.b2b;
    QuotationHeader h({String id = '', String name = '', String code = ''}) =>
        QuotationHeader(
            clientType: b2b,
            customer: 'Al Hadi Travels',
            adults: 2,
            takeOff: DateTime(2026, 12, 20),
            returnDate: DateTime(2026, 12, 30),
            agentId: id,
            agentOrAgency: name,
            agentCode: code);
    bool gate(QuotationHeader header) => quotationReadinessChecks(
            header: header,
            clientType: b2b,
            hotels: const [],
            visas: const [],
            transport: const [],
            services: const [])
        .last
        .ok;

    test('an agent chosen from the list is enough: no agent code needed', () {
      expect(gate(h(id: 'ag1', name: 'Al Hadi Travels')), isTrue);
      expect(quotationAgentReady(h(id: 'ag1')), isTrue);
    });
    test('a name typed as the customer is not an agent', () {
      expect(gate(h()), isFalse);
      expect(gate(h(name: 'Al Hadi Travels')), isFalse);
    });
    test('an older quotation with its typed agency and code still saves', () {
      expect(gate(h(name: 'Al Hadi', code: 'AG-7')), isTrue);
    });
    test('the step says what is missing in plain words', () {
      final v = customerStepState(header: h(), clientType: b2b);
      expect(v.reason, 'agent details missing');
      expect(customerStepState(header: h(id: 'ag1'), clientType: b2b).reason,
          isNot('agent details missing'));
    });

    testWidgets('the picker lists Agent Management accounts and hands back '
        'the account, not a typed name', (t) async {
      QuotationAgent? picked;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: QuotationAgentPicker(
                  agentId: '',
                  agentName: '',
                  agentCode: '',
                  onPicked: (a) => picked = a,
                  onCleared: () {},
                  loadAgents: () async => const [
                        QuotationAgent(name: 'Al Hadi Travels', id: 'ag1'),
                        QuotationAgent(
                            name: 'Zam Zam Tours', id: 'ag2', code: 'AG-2'),
                      ]))));
      await t.pumpAndSettle();
      await t.enterText(
          find.byKey(const ValueKey('quotation-agent-search')), 'al hadi');
      await t.pump();
      expect(find.text('Zam Zam Tours'), findsNothing);
      await t.tap(find.byKey(const ValueKey('quotation-agent-ag1')));
      expect(picked?.id, 'ag1');
      expect(picked?.code, '');
    });

    testWidgets('a failed load says so and offers to try again', (t) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: QuotationAgentPicker(
                  agentId: '',
                  agentName: '',
                  agentCode: '',
                  onPicked: (_) {},
                  onCleared: () {},
                  loadAgents: () async => throw StateError('offline')))));
      await t.pumpAndSettle();
      expect(find.textContaining('could not be loaded'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });
  });

  group('Service Rate Management', () {
    testWidgets('Admin sees each rate with its Last Updated tag', (t) async {
      await _pumpRates(t, _Rates());
      expect(find.text('Hotel A'), findsOneWidget);
      expect(find.text('LAST UPDATED: 12 DEC 2026'), findsOneWidget);
      expect(find.byKey(const ValueKey('rate-add')), findsOneWidget);
      expect(find.byKey(const ValueKey('rate-import')), findsOneWidget);
      for (final c in kRateCategories) {
        expect(find.text(c.label), findsOneWidget);
      }
    });

    testWidgets('a desk that only reads has no tag and no controls', (t) async {
      await _pumpRates(t, _Rates()..canEdit = false);
      expect(find.text('Hotel A'), findsOneWidget);
      expect(find.textContaining('LAST UPDATED'), findsNothing);
      expect(find.textContaining('Last Rate Updated'), findsNothing);
      expect(find.byKey(const ValueKey('rate-add')), findsNothing);
      expect(find.byKey(const ValueKey('rate-import')), findsNothing);
    });

    testWidgets('a refused save shows the server\'s reason and stays open',
        (t) async {
      final api = _Rates()..fail = 'B2C Rate: "x" is not an amount.';
      await _pumpRates(t, api);
      await t.tap(find.byKey(const ValueKey('rate-add')));
      await t.pumpAndSettle();
      await t.enterText(
          find.byKey(const ValueKey('rate-field-name')), 'Hotel B');
      await t.tap(find.byKey(const ValueKey('rate-save')));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('rate-error')), findsOneWidget);
      expect(find.textContaining('not an amount'), findsOneWidget);
      api.fail = null;
      await t.tap(find.byKey(const ValueKey('rate-save')));
      await t.pumpAndSettle();
      expect(api.saved.single['name'], 'Hotel B');
      expect(find.byKey(const ValueKey('rate-save')), findsNothing);
    });

    test('the service catalogue is split by category, the rest under Other',
        () {
      final umrah = kRateCategories.firstWhere((c) => c.key == 'umrah');
      final other = kRateCategories.firstWhere((c) => c.key == 'other');
      expect(rateInCategory(umrah, {'category': 'umrah package'}), isTrue);
      expect(rateInCategory(other, {'category': 'Umrah Package'}), isFalse);
      expect(rateInCategory(other, {'category': 'Insurance'}), isTrue);
    });
  });

  group('documents', () {
    test('what may be attached', () {
      expect(docPickProblem('receipt.pdf', 1000), '');
      expect(docPickProblem('scan.JPG', 1000), '');
      expect(docPickProblem('virus.exe', 1000), contains('not accepted'));
      expect(docPickProblem('big.pdf', kDocMaxBytes + 1), contains('25 MB'));
      expect(docPickProblem('empty.pdf', 0), contains('empty'));
    });

    test('each picked file has its own upload key', () {
      final a = PickedDoc('a.pdf', Uint8List(1)), b = PickedDoc('a.pdf', Uint8List(1));
      expect(a.key, isNot(b.key));
      expect(a.key.length, greaterThanOrEqualTo(8));
    });

    testWidgets('the tags read as the owner asked', (t) async {
      await t.pumpWidget(const MaterialApp(
          home: Scaffold(
              body: Column(children: [
        DocStatusTag(DocSummary('none', 'Receipt Not Attached', 0)),
        DocStatusTag(DocSummary('uploaded', 'Receipt Uploaded', 1)),
        DocStatusTag(DocSummary('pending', 'Upload Pending', 1)),
        DocStatusTag(DocSummary('failed', 'Upload Failed', 1)),
        DocStatusTag(DocSummary('verified', 'Verified', 1)),
      ]))));
      for (final s in [
        'Receipt Not Attached', 'Receipt Uploaded', 'Upload Pending',
        'Upload Failed', 'Verified'
      ]) {
        expect(find.text(s.toUpperCase()), findsOneWidget);
      }
    });

    testWidgets('the attach field says it is optional', (t) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: AttachDocumentsField(files: <PickedDoc>[]))));
      expect(find.text('Attach receipt (optional)'), findsOneWidget);
      expect(find.textContaining('Not required'), findsOneWidget);
    });
  });

  group('date presets', () {
    final today = DateTime(2026, 12, 14);
    ({String from, String to}) r(DatePreset p) => presetRange(p, today);
    test('each preset is the days it names', () {
      expect(r(DatePreset.today), (from: '2026-12-14', to: '2026-12-14'));
      expect(r(DatePreset.yesterday), (from: '2026-12-13', to: '2026-12-13'));
      expect(r(DatePreset.last7), (from: '2026-12-08', to: '2026-12-14'));
      expect(r(DatePreset.last30), (from: '2026-11-15', to: '2026-12-14'));
      expect(r(DatePreset.thisMonth), (from: '2026-12-01', to: '2026-12-14'));
      expect(r(DatePreset.lastMonth), (from: '2026-11-01', to: '2026-11-30'));
      expect(r(DatePreset.thisQuarter), (from: '2026-10-01', to: '2026-12-14'));
      expect(r(DatePreset.thisYear), (from: '2026-01-01', to: '2026-12-14'));
      expect(r(DatePreset.all), (from: '', to: ''));
    });
  });

  test('each service has its own quotation section and rate category', () {
    expect(QuotationType.values.map((t) => t.code),
        containsAll(['UMR', 'HAJ', 'TKT', 'GRP', 'TUR']));
    expect(QuotationType.groupTicket.serviceCategory, 'Group Ticket');
    expect(QuotationType.hajjPackage.serviceCategory, 'Hajj Package');
    expect(QuotationType.hajjPackage.showsHotels, isTrue);
    expect(QuotationType.groupTicket.isFlight, isTrue);
    expect(QuotationType.hotel.serviceCategory, '');
    final line = ServiceLine(
        service: 'PIA group',
        route: 'LHE-JED-LHE',
        travelClass: 'Economy',
        date: DateTime(2027, 2, 10),
        qty: 20,
        rate: 900);
    List<String> head(QuotationType? t) {
      final s = buildQuotationSections(
          hotels: const [],
          visas: const [],
          transport: const [],
          services: [line],
          roe: 75,
          type: t).single;
      return [s.kicker, s.title, ...s.columns, s.subtotalLabel];
    }

    expect(head(QuotationType.groupTicket), [
      'GROUP TICKETS', 'Group Tickets', 'FLIGHT', 'CLASS', 'BASIS', 'SEATS',
      'GROUP TICKETS SUBTOTAL'
    ]);
    expect(head(QuotationType.airTicket).take(2), ['FLIGHTS', 'Flights']);
    expect(head(QuotationType.tourPackage).take(3), ['TOURS', 'Tours', 'TOUR']);
    expect(head(QuotationType.hajjPackage).first, 'HAJJ PACKAGE');
    expect(head(null),
        [
      'SERVICES', 'Services', 'SERVICE', 'TYPE', 'BASIS', 'QTY',
      'SERVICES SUBTOTAL'
    ]);
    final flight = buildQuotationSections(
        hotels: const [],
        visas: const [],
        transport: const [],
        services: [line],
        roe: 75,
        type: QuotationType.groupTicket).single.lines.single;
    // The class is the flight's column; the sector and date are on the line.
    expect(flight.columns.first, 'Economy');
    expect(flight.subtitle, 'LHE-JED-LHE');
    expect(flight.detail, contains('2027'));
    expect(flight.amountSar, 18000);
  });

  test('an Excel rate sheet: text, numbers and a date cell are read', () {
    final bytes = buildXlsx(const XlsxSheet(
        name: 'Hotels',
        headers: ['Hotel', 'B2C Rate', 'Valid From'],
        types: [XlsxType.text, XlsxType.number, XlsxType.date],
        rows: [
          ['فندق دار التوحيد', '455', '01/12/2026'],
        ]));
    final rows = readXlsxRows(bytes);
    expect(rows.first, ['Hotel', 'B2C Rate', 'Valid From']);
    expect(rows[1][0], 'فندق دار التوحيد');
    expect(num.parse(rows[1][1]), 455);
    // Excel keeps a date as its day number; the server reads that
    // (functions/service-rates.js toDay) as 2026-12-01.
    expect(num.parse(rows[1][2]), 46357);
  });
}
