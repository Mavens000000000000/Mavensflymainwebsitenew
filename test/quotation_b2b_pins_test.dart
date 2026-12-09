/// B2B pins for multi-currency step 1 (design 6.4).
///
/// The owner's word: "agents (B2B) inside quotations keep it". Every
/// pin below was written FIRST and run green on the code before step 1
/// (9ea430e1), and must stay green after it:
///
///  * the new-quotation flow hands back a B2B header when "B2B —
///    Travel agent" is tapped;
///  * a B2B quotation's master picks take the B2B rates (and the B2B
///    child rate on a child visa line), a B2C quotation's the B2C ones;
///  * the agent fields, their readiness item and the rail's
///    "Add agent + code";
///  * reopening a stored B2B payload (which has never carried the
///    agent) gives empty agent fields and the B2B item missing;
///  * Duplicate keeps the client type and the lines' rates;
///  * the B2B invoice prefill of a riyal and rupee quotation;
///  * the PDF client line and the trade tag, in English and Urdu;
///  * a B2B riyal and rupee quotation prices exactly like the same
///    B2C one.
///
/// The fake adapter here is NOT a rate-table source, so step 1 treats
/// it exactly as before (design 2.1): riyal and rupee lines only, the
/// riyal ROE starts at 77, no new readiness rows.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_bookings.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_builder.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_list.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_models.dart';
import 'package:mavensfly/features/admin/quotation/document/document_strings.dart';
import 'package:mavensfly/features/admin/quotation/document/document_wiring.dart';
import 'package:mavensfly/features/admin/quotation/quotation_adapter.dart';
import 'package:mavensfly/features/admin/quotation/quotation_draft_store.dart';
import 'package:mavensfly/features/admin/quotation/quotation_new_flow.dart';
import 'package:mavensfly/features/admin/quotation/quotation_to_invoice.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

// ── Fake adapter ─────────────────────────────────────────────────────────

class _PinAdapter implements QuotationAdapter {
  _PinAdapter({
    this.masters = const {},
    this.listRows = const [],
    this.savedQuotation,
  });

  final Map<MasterKind, List<MasterRow>> masters;
  final List<QuotationRow> listRows;
  final SavedQuotation? savedQuotation;

  @override
  Future<List<QuotationRow>> listQuotations() async => listRows;

  @override
  Future<SavedQuotation?> getQuotation(String number) async =>
      savedQuotation;

  @override
  Future<List<MasterRow>> getMasters(MasterKind kind) async =>
      masters[kind] ?? const [];

  @override
  Future<List<AdminBooking>> listBookings() async => const [];

  @override
  Future<QuotationSaveResult> saveQuotation(
    QuotationDraft draft, {
    String? retryQuotationNo,
    void Function(QuotationSaveStage stage)? onStage,
  }) async =>
      const QuotationSaveResult(quotationNo: 'MFLY-UMR-2026-0299');

  @override
  Future<QuotationSaveResult> saveQuotationJson(
    Map<String, dynamic> quotationJson, {
    DocumentTheme theme = DocumentTheme.premium,
    String? retryQuotationNo,
  }) async =>
      const QuotationSaveResult(quotationNo: 'MFLY-UMR-2026-0299');

  @override
  Future<QuotationPdfResult> savePdfToDrive({
    required String quotationNo,
    required DocumentTheme theme,
    required QuotationDraft draft,
    void Function(QuotationSaveStage stage)? onStage,
  }) async =>
      throw const QuotationAdapterException('not used');

  @override
  Future<QuotationVoucherResult> issueVoucher({
    required String quotationNo,
    required VoucherScope scope,
    required bool carriesAmounts,
  }) async =>
      throw const QuotationAdapterException('not used');

  @override
  Future<QuotationStatusResult> changeStatus({
    required String quotationNo,
    required QuotationStatus status,
  }) async =>
      throw const QuotationAdapterException('not used');

  /// Native masters answered: real rows with real rates.
  @override
  bool get mastersIsMock => false;

  @override
  int get lastListSkipped => 0;

  @override
  int get lastBookingsSkipped => 0;
}

// ── Fixtures ─────────────────────────────────────────────────────────────

const _staff = StaffMember(
  email: 'test@example.com',
  name: 'Test User',
  department: Department.superAdmin,
);

/// Masters whose B2C and B2B rates all differ, in riyals.
const _masters = <MasterKind, List<MasterRow>>{
  MasterKind.hotel: [
    MasterRow(
      kind: MasterKind.hotel,
      name: 'Pin Hotel Makkah',
      city: 'Makkah',
      stars: '5',
      roomType: 'Double',
      rateB2CAdult: 400,
      rateB2BAdult: 380,
      currency: 'SAR',
    ),
  ],
  MasterKind.visa: [
    MasterRow(
      kind: MasterKind.visa,
      name: 'Pin Umrah Visa',
      duration: '30 days',
      rateB2CAdult: 500,
      rateB2BAdult: 450,
      rateB2CChild: 350,
      rateB2BChild: 300,
      currency: 'SAR',
    ),
  ],
  MasterKind.transport: [
    MasterRow(
      kind: MasterKind.transport,
      name: 'Pin Airport Transfer',
      route: 'JED › MAK',
      vehicle: 'GMC',
      rateB2CAdult: 1000,
      rateB2BAdult: 900,
      currency: 'SAR',
    ),
  ],
  MasterKind.service: [
    MasterRow(
      kind: MasterKind.service,
      name: 'Pin Ziyarat Tour',
      route: 'Makkah',
      rateB2CAdult: 50,
      rateB2BAdult: 45,
      currency: 'SAR',
    ),
  ],
};

QuotationDraftStore _memStore(Map<String, String> mem) => QuotationDraftStore(
      read: (k) => mem[k],
      write: (k, v) => mem[k] = v,
    );

/// A ready B2B quotation: hotel SAR 380 x 1 room x 5 nights, a child
/// visa SAR 300, a transfer SAR 900 and a rupee pickup PKR 15,000, at
/// the ROE of today (77). The agent fields are set here; the stored
/// payload never carries them.
QuotationDraft _b2bDraft({String quotationNo = ''}) => QuotationDraft(
      type: QuotationType.umrahFullPackage,
      clientType: QuotationClientType.b2b,
      header: QuotationHeader(
        clientType: QuotationClientType.b2b,
        quotationNo: quotationNo,
        customer: 'Pin Traveller',
        contact: '0300-0000000',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test User',
        agentOrAgency: 'Pin Travels',
        agentCode: 'AGT-PIN',
      ),
      hotels: [
        HotelLine(
          hotel: 'Pin Hotel Makkah',
          city: 'Makkah',
          rooms: 1,
          rateSar: 380,
          checkIn: DateTime(2026, 12, 1),
          checkOut: DateTime(2026, 12, 6),
        ),
      ],
      visas: const [
        VisaLine(
          visaType: 'Pin Umrah Visa',
          duration: '30 days',
          category: 'Child',
          pax: 1,
          rateSar: 300,
        ),
      ],
      transport: const [
        TransportLine(
          service: 'Pin Airport Transfer',
          qty: 1,
          rate: 900,
          currency: 'SAR',
        ),
        TransportLine(
          service: 'Lahore pickup',
          qty: 1,
          rate: 15000,
          currency: 'PKR',
        ),
      ],
      services: const [],
      payments: const [],
      roe: 77,
      discountType: DiscountType.none,
      discountValue: null,
      theme: DocumentTheme.premium,
      language: DocumentLanguage.english,
      preparedBy: 'Test User',
    );

/// The draft exactly as reopen reads it back: through the stored
/// payload (`toJson`) and `fromJson`, as LiveQuotationAdapter does.
QuotationDraft _stored(QuotationDraft d, String number) =>
    QuotationDraft.fromJson(d.toJson(), quotationNo: number);

Future<void> _pumpBuilder(
  WidgetTester tester, {
  required _PinAdapter adapter,
  required QuotationDraftStore store,
  required QuotationHeader header,
}) async {
  tester.view.physicalSize = const Size(1600, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AdminQuotationBuilder(
          viewer: _staff,
          adapter: adapter,
          header: header,
          draftStore: store,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _goToStep(WidgetTester tester, String title) async {
  await tester.ensureVisible(find.text(title).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(title).first);
  await tester.pumpAndSettle();
}

/// Opens a line popup with [addButton], types [query] into its
/// type-to-search field, taps the master [name] and saves the line.
Future<void> _pickLine(
  WidgetTester tester, {
  required String addButton,
  required String query,
  required String name,
}) async {
  await tester.ensureVisible(find.text(addButton).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(addButton).first);
  await tester.pumpAndSettle();
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Type to search…'), query);
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
  // Move on from the search field before saving, as a person does:
  // the popup disposes that field's controller as soon as it closes,
  // and a focused field still repaints during the closing animation.
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save line'));
  await tester.pumpAndSettle();
}

/// The text field under a step-1 label (the label sits in the field's
/// own column, above it).
Finder _fieldUnder(String label) => find.descendant(
      of: find
          .ancestor(of: find.text(label), matching: find.byType(Column))
          .first,
      matching: find.byType(TextField),
    );

bool _readinessOk(WidgetTester tester, String label) => tester
    .widget<ConsoleSelectCard>(find.widgetWithText(ConsoleSelectCard, label))
    .selected;

/// Picks one line of each kind from the masters on a quotation of
/// client type [ct], lets the autosave write, and returns the draft it
/// wrote.
Future<QuotationDraft> _pickEveryKind(
  WidgetTester tester,
  QuotationClientType ct,
) async {
  final mem = <String, String>{};
  final store = _memStore(mem);
  await _pumpBuilder(
    tester,
    adapter: _PinAdapter(masters: _masters),
    store: store,
    header: QuotationHeader(
      clientType: ct,
      customer: 'Pin Customer',
      adults: 2,
      preparedBy: 'Test User',
    ),
  );

  await _goToStep(tester, 'Hotels');
  await _pickLine(tester,
      addButton: 'Add hotel line',
      query: 'Pin Hotel',
      name: 'Pin Hotel Makkah');

  await _goToStep(tester, 'Visas');
  await _pickLine(tester,
      addButton: 'Add Child line',
      query: 'Pin Umrah',
      name: 'Pin Umrah Visa');

  await _goToStep(tester, 'Transport & Ziyarat');
  await _pickLine(tester,
      addButton: 'Add transport line',
      query: 'Pin Airport',
      name: 'Pin Airport Transfer');

  await _goToStep(tester, 'Flights / Tours / Other');
  await _pickLine(tester,
      addButton: 'Add service line',
      query: 'Pin Ziyarat',
      name: 'Pin Ziyarat Tour');

  // The autosave tick (every 4 seconds) writes the working draft.
  await tester.pump(const Duration(seconds: 5));
  final saved = store.load('Test User');
  expect(saved, isNotNull);
  await tester.pumpWidget(const SizedBox.shrink());
  return saved!.draft;
}

void main() {
  // ── The new-quotation flow ──────────────────────────────────────────

  testWidgets('new-quotation flow: "B2B — Travel agent" returns a B2B header',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    NewQuotationChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: FilledButton(
                onPressed: () async {
                  choice = await showNewQuotationFlow(ctx, viewer: _staff);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hotel'));
    await tester.pumpAndSettle();

    // Both client types are offered, B2C first and chosen.
    expect(find.text('B2C — Direct customer'), findsOneWidget);
    expect(find.text('B2B — Travel agent'), findsOneWidget);
    expect(find.text('2 travellers · B2C'), findsOneWidget);

    await tester.tap(find.text('B2B — Travel agent'));
    await tester.pumpAndSettle();
    expect(find.text('2 travellers · B2B'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Customer name'),
      'Agent Customer',
    );
    await tester.pump();
    final create = find.widgetWithText(
        GradientPrimaryButton, 'Create draft & open builder');
    await tester.ensureVisible(create);
    await tester.tap(create);
    await tester.pumpAndSettle();

    expect(choice, isNotNull);
    expect(choice!.type, QuotationType.hotel);
    expect(choice!.header.clientType, QuotationClientType.b2b);
    expect(choice!.header.customer, 'Agent Customer');
    // The flow asks no agent details: the builder's step 1 does.
    expect(choice!.header.agentOrAgency, '');
    expect(choice!.header.agentCode, '');
    expect(choice!.header.quotationNo, '');
  });

  // ── Master picks ────────────────────────────────────────────────────

  testWidgets('a B2B quotation picks the B2B rates (child visa: B2B child)',
      (tester) async {
    final d = await _pickEveryKind(tester, QuotationClientType.b2b);
    expect(d.clientType, QuotationClientType.b2b);
    expect(d.hotels.single.hotel, 'Pin Hotel Makkah');
    expect(d.hotels.single.rateSar, 380);
    expect(d.visas.single.category, 'Child');
    expect(d.visas.single.visaType, 'Pin Umrah Visa');
    expect(d.visas.single.rateSar, 300);
    expect(d.transport.single.service, 'Pin Airport Transfer');
    expect(d.transport.single.rate, 900);
    expect(d.transport.single.currency, 'SAR');
    expect(d.services.single.service, 'Pin Ziyarat Tour');
    expect(d.services.single.rate, 45);
    expect(d.services.single.currency, 'SAR');
    expect(d.roe, 77);
  });

  testWidgets('a B2C quotation picks the B2C rates (child visa: B2C child)',
      (tester) async {
    final d = await _pickEveryKind(tester, QuotationClientType.b2c);
    expect(d.clientType, QuotationClientType.b2c);
    expect(d.hotels.single.rateSar, 400);
    expect(d.visas.single.category, 'Child');
    expect(d.visas.single.rateSar, 350);
    expect(d.transport.single.rate, 1000);
    expect(d.transport.single.currency, 'SAR');
    expect(d.services.single.rate, 50);
    expect(d.services.single.currency, 'SAR');
    expect(d.roe, 77);
  });

  // ── Agent fields, readiness and the rail ────────────────────────────

  testWidgets('B2B: agent fields, readiness item and "Add agent + code"',
      (tester) async {
    await _pumpBuilder(
      tester,
      adapter: _PinAdapter(),
      store: _memStore({}),
      header: QuotationHeader(
        clientType: QuotationClientType.b2b,
        customer: 'Pin Traveller',
        adults: 2,
        takeOff: DateTime(2026, 12, 1),
        returnDate: DateTime(2026, 12, 15),
        preparedBy: 'Test User',
      ),
    );

    // Step 1 says B2B rates apply and asks for the agent.
    expect(
      find.text(
          'Agent booking — B2B rates apply. Agent details are needed below.'),
      findsOneWidget,
    );
    expect(find.text('B2B agent'), findsOneWidget);
    expect(find.text('Agent / Agency'), findsOneWidget);
    expect(find.text('Agent code'), findsOneWidget);
    expect(find.text('Required for B2B quotations.'), findsOneWidget);

    // Away from step 1, its rail marker reads "Add agent + code".
    await _goToStep(tester, 'Hotels');
    expect(find.text('Add agent + code'), findsOneWidget);

    await _goToStep(tester, 'Payments & review');
    expect(
        _readinessOk(tester, 'Agent / Agency + Agent Code (B2B)'), isFalse);
    expect(
      find.text('To save, still needed: At least one priced line, '
          'Agent / Agency + Agent Code (B2B).'),
      findsWidgets,
    );

    // Typing both fields satisfies the item and clears the rail.
    await _goToStep(tester, 'Type & customer');
    await tester.enterText(_fieldUnder('Agent / Agency'), 'Pin Travels');
    await tester.pump();
    expect(find.text('Add agent + code'), findsNothing);
    await tester.enterText(_fieldUnder('Agent code'), 'AGT-PIN');
    await tester.pump();
    await _goToStep(tester, 'Hotels');
    expect(find.text('Add agent + code'), findsNothing);
    await _goToStep(tester, 'Payments & review');
    expect(
        _readinessOk(tester, 'Agent / Agency + Agent Code (B2B)'), isTrue);
    expect(
      find.text('To save, still needed: At least one priced line.'),
      findsWidgets,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── Reopen ──────────────────────────────────────────────────────────

  test('the stored payload has never carried the agent', () {
    final json = _b2bDraft().toJson();
    expect(json['clientType'], 'B2B');
    final text = json.toString();
    expect(text.contains('Pin Travels'), isFalse);
    expect(text.contains('AGT-PIN'), isFalse);
    final back = _stored(_b2bDraft(), 'MFLY-UMR-2026-0201');
    expect(back.clientType, QuotationClientType.b2b);
    expect(back.header.clientType, QuotationClientType.b2b);
    expect(back.header.agentOrAgency, '');
    expect(back.header.agentCode, '');
  });

  testWidgets(
      'reopening a stored B2B quotation: empty agent fields, B2B item '
      'missing (today)', (tester) async {
    const number = 'MFLY-UMR-2026-0201';
    await _pumpBuilder(
      tester,
      adapter: _PinAdapter(
        savedQuotation: SavedQuotation(
          number: number,
          draft: _stored(_b2bDraft(), number),
          status: QuotationStatus.draft,
          customer: 'Pin Traveller',
          preparedBy: 'Test User',
          theme: DocumentTheme.premium,
          pdfUrl: '',
          driveFileId: '',
        ),
      ),
      store: _memStore({}),
      header: const QuotationHeader(
        quotationNo: number,
        customer: 'Pin Traveller',
        preparedBy: 'Test User',
      ),
    );

    expect(find.text('B2B agent'), findsOneWidget);
    expect(
      tester.widget<TextField>(_fieldUnder('Agent / Agency')).controller!.text,
      '',
    );
    expect(
      tester.widget<TextField>(_fieldUnder('Agent code')).controller!.text,
      '',
    );

    await _goToStep(tester, 'Payments & review');
    expect(
        _readinessOk(tester, 'Agent / Agency + Agent Code (B2B)'), isFalse);
    expect(
      find.text('To save, still needed: Agent / Agency + Agent Code (B2B).'),
      findsWidgets,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── Duplicate ───────────────────────────────────────────────────────

  testWidgets('Duplicate keeps the client type and the lines\' rates',
      (tester) async {
    tester.view.physicalSize = const Size(1900, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const number = 'MFLY-UMR-2026-0202';
    final mem = <String, String>{};
    final store = _memStore(mem);
    final adapter = _PinAdapter(
      listRows: [
        QuotationRow(
          number: number,
          date: DateTime(2026, 11, 28),
          customer: 'Pin Traveller',
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2b,
          totalPax: 2,
          netTotalPkr: 0,
          status: QuotationStatus.sent,
          preparedBy: 'Test User',
        ),
      ],
      savedQuotation: SavedQuotation(
        number: number,
        draft: _stored(_b2bDraft(), number),
        status: QuotationStatus.sent,
        customer: 'Pin Traveller',
        preparedBy: 'Test User',
        theme: DocumentTheme.premium,
        pdfUrl: '',
        driveFileId: '',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: AdminQuotationList(
            viewer: _staff,
            adapter: adapter,
            draftStore: store,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Duplicate'));
    await tester.pumpAndSettle();

    // The copy is open in a new builder (no number) and autosaves.
    expect(find.text('New quotation — Umrah Full Package'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    final copy = store.load('Test User')!.draft;
    expect(copy.header.quotationNo, '');
    expect(copy.clientType, QuotationClientType.b2b);
    expect(copy.header.clientType, QuotationClientType.b2b);
    expect(copy.hotels.single.rateSar, 380);
    expect(copy.visas.single.rateSar, 300);
    expect([for (final t in copy.transport) (t.rate, t.currency)],
        [(900.0, 'SAR'), (15000.0, 'PKR')]);
    expect(copy.roe, 77);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  // ── Invoice prefill ─────────────────────────────────────────────────

  group('B2B invoice prefill of a riyal and rupee quotation', () {
    QuotationDraft b2bInvoiceDraft(double roe) => QuotationDraft(
          type: QuotationType.umrahFullPackage,
          clientType: QuotationClientType.b2b,
          header: const QuotationHeader(
            clientType: QuotationClientType.b2b,
            customer: 'Bilal Khan',
            contact: '+92 321 9998888',
            agentOrAgency: 'Sunrise Travels',
            agentCode: 'AGT-07',
          ),
          hotels: [
            HotelLine(
              city: 'Makkah',
              hotel: 'Test Hotel',
              roomType: 'Double',
              rooms: 2,
              checkIn: DateTime(2026, 12, 10),
              checkOut: DateTime(2026, 12, 13),
              rateSar: 36,
            ),
          ],
          visas: const [],
          transport: const [
            TransportLine(
              service: 'Lahore pickup',
              qty: 1,
              rate: 15000,
              currency: 'PKR',
            ),
          ],
          services: const [],
          payments: const [],
          roe: roe,
          discountType: DiscountType.none,
          discountValue: null,
          theme: DocumentTheme.premium,
          language: DocumentLanguage.english,
          preparedBy: 'Test',
        );

    test('ROE 77: the agent is invoiced, the traveller rides in the notes',
        () {
      final p = quotationToInvoicePrefill(b2bInvoiceDraft(77),
          quotationNo: 'MFLY-UMR-2026-0203');
      expect(p.partyType, 'b2b');
      expect(p.customerName, 'Sunrise Travels');
      expect(p.agencyName, 'Sunrise Travels');
      expect(p.phone, '+92 321 9998888');
      expect(
        p.notes,
        'Created from quotation MFLY-UMR-2026-0203 - ROE 1 SAR = PKR 77. '
        'Traveller: Bilal Khan - Agent code: AGT-07.',
      );
      // 216 SAR x 77 = 16,632; the rupee line carries over as typed.
      expect(p.items.map((i) => i.unitPkr), [16632, 15000]);
      expect(p.totalPkr, 31632);
      expect(p.totalPkr, p.quotationNetPkr);
    });

    test('ROE 76.50 prints as "76.50" in the notes', () {
      final p = quotationToInvoicePrefill(b2bInvoiceDraft(76.5),
          quotationNo: 'MFLY-UMR-2026-0204');
      expect(
        p.notes,
        'Created from quotation MFLY-UMR-2026-0204 - ROE 1 SAR = PKR 76.50. '
        'Traveller: Bilal Khan - Agent code: AGT-07.',
      );
      // 216 x 76.50 = 16,524.
      expect(p.items.map((i) => i.unitPkr), [16524, 15000]);
      expect(p.totalPkr, p.quotationNetPkr);
    });
  });

  // ── PDF strings ─────────────────────────────────────────────────────

  test('PDF client line and trade tag, English and Urdu', () {
    final en = DocStrings(DocumentLanguage.english);
    expect(en.clientTypeLine(QuotationClientType.b2b), 'TRAVEL AGENCY');
    expect(en.clientTypeLine(QuotationClientType.b2c), 'DIRECT CLIENT');
    expect(en.b2bTag, 'B2B — TRAVEL TRADE');

    final ur = DocStrings(DocumentLanguage.urdu);
    expect(ur.clientTypeLine(QuotationClientType.b2b),
        DocStrings(DocumentLanguage.urdu).rs('ٹریول ایجنسی'));
    expect(ur.b2bTag,
        DocStrings(DocumentLanguage.urdu).rs('بی ٹو بی — ٹریول ٹریڈ'));
  });

  // ── Pricing has no client-type branch ───────────────────────────────

  test('a B2B riyal and rupee quotation prices exactly like the B2C one',
      () {
    final b2b = _b2bDraft();
    final b2c = QuotationDraft(
      type: b2b.type,
      clientType: QuotationClientType.b2c,
      header: b2b.header.copyWith(clientType: QuotationClientType.b2c),
      hotels: b2b.hotels,
      visas: b2b.visas,
      transport: b2b.transport,
      services: b2b.services,
      payments: b2b.payments,
      roe: b2b.roe,
      discountType: DiscountType.percentage,
      discountValue: 5,
      theme: b2b.theme,
      language: b2b.language,
      preparedBy: b2b.preparedBy,
    );
    final b2bDiscounted = QuotationDraft(
      type: b2b.type,
      clientType: b2b.clientType,
      header: b2b.header,
      hotels: b2b.hotels,
      visas: b2b.visas,
      transport: b2b.transport,
      services: b2b.services,
      payments: b2b.payments,
      roe: b2b.roe,
      discountType: DiscountType.percentage,
      discountValue: 5,
      theme: b2b.theme,
      language: b2b.language,
      preparedBy: b2b.preparedBy,
    );
    expect(b2bDiscounted.toJson()['pricing'], b2c.toJson()['pricing']);
    final p = liveQuotationPricing(
      hotels: b2b.hotels,
      visas: b2b.visas,
      transport: b2b.transport,
      services: b2b.services,
      roe: b2b.roe,
      discountType: DiscountType.percentage,
      discountValue: 5,
    );
    // Hotel 1,900 + visa 300 + transfer 900 = SAR 3,100; the pickup is
    // PKR 15,000. Gross 3,100 x 77 + 15,000 = 253,700; 5% = 12,685.
    expect(p.grossTotalPkr.round(), 253700);
    expect(p.netTotalPkr.round(), 241015);
  });
}
