// B2B on the New quotation form: the agent accounts appear while the
// name is typed, and choosing one fills the name, WhatsApp and email.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/features/admin/quotation/admin_quotation_models.dart';
import 'package:mavensfly/features/admin/quotation/quotation_new_flow.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

const _staff = StaffMember(
    email: 'sana@example.test', name: 'Sana Khalid', department: Department.sales);
const _agents = [
  QuotationAgent(
      name: 'Al Noor Travels',
      phone: '0300-1112223',
      email: 'alnoor@example.test',
      code: 'AG-7',
      company: 'Al Noor Group',
      city: 'Lahore',
      balancePkr: 400000,
      invoices: 3,
      lastInvoice: '2026-12-04'),
  QuotationAgent(name: 'Madina Travel'),
  QuotationAgent(name: 'Noor Hajj Services', phone: '0321-5556667'),
];

Future<NewQuotationChoice?> Function() _open(WidgetTester t,
    Future<List<QuotationAgent>> Function() load) {
  NewQuotationChoice? choice;
  t.view.physicalSize = const Size(1600, 1400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  return () async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async => choice =
                await showNewQuotationFlow(ctx, viewer: _staff, loadAgents: load),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hotel'));
    await t.pumpAndSettle();
    return choice;
  };
}

void main() {
  test('matching: by name or phone, names that start with it first', () {
    expect([for (final a in matchingAgents(_agents, 'noor')) a.name],
        ['Noor Hajj Services', 'Al Noor Travels']);
    expect([for (final a in matchingAgents(_agents, '0321')) a.name],
        ['Noor Hajj Services']);
    expect(matchingAgents(_agents, ''), isEmpty);
    expect(matchingAgents(_agents, 'zzz'), isEmpty);
    // The name is exactly one agent's: nothing left to choose.
    expect(matchingAgents(_agents, 'madina travel'), isEmpty);
  });

  testWidgets('B2C never asks for the agents and shows no list', (t) async {
    var asked = 0;
    await _open(t, () async {
      asked++;
      return _agents;
    })();
    await t.enterText(find.widgetWithText(TextField, 'Customer name'), 'Noor');
    await t.pumpAndSettle();
    expect(asked, 0);
    expect(find.byKey(const ValueKey('quotation-agent-choices')), findsNothing);
  });

  testWidgets('B2B: typing lists the agents; choosing one fills the form',
      (t) async {
    var asked = 0;
    NewQuotationChoice? choice;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (ctx) => FilledButton(
            onPressed: () async => choice = await showNewQuotationFlow(ctx,
                viewer: _staff, loadAgents: () async {
              asked++;
              return _agents;
            }),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    t.view.physicalSize = const Size(1600, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hotel'));
    await t.pumpAndSettle();
    await t.tap(find.text('B2B — Travel agent'));
    await t.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Agent name'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Name, agent code, company or phone'), 'noor');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('quotation-agent-Noor Hajj Services')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('quotation-agent-Madina Travel')),
        findsNothing);
    await t.tap(find.byKey(const ValueKey('quotation-agent-Al Noor Travels')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('quotation-agent-choices')), findsNothing);
    // The chosen account says who it is and where it stands.
    expect(
        find.text('Agent account  ·  AG-7, Al Noor Group, Lahore  ·  '
            'Owes PKR 400,000, 3 invoices, last 2026-12-04'),
        findsOneWidget);
    expect(find.text('0300-1112223'), findsOneWidget);
    expect(find.text('alnoor@example.test'), findsOneWidget);
    // Switching back and forth does not ask the server again.
    await t.tap(find.text('B2C — Direct customer'));
    await t.pumpAndSettle();
    await t.tap(find.text('B2B — Travel agent'));
    await t.pumpAndSettle();
    expect(asked, 1);
    final create = find.widgetWithText(
        GradientPrimaryButton, 'Create draft & open builder');
    await t.ensureVisible(create);
    await t.tap(create);
    await t.pumpAndSettle();
    expect(choice!.header.clientType, QuotationClientType.b2b);
    expect(choice!.header.customer, 'Al Noor Travels');
    expect(choice!.header.whatsapp, '0300-1112223');
    expect(choice!.header.email, 'alnoor@example.test');
    expect(choice!.header.agentOrAgency, 'Al Noor Travels');
    expect(choice!.header.agentCode, 'AG-7');
  });

  test('matching: by agent code and by company too', () {
    expect([for (final a in matchingAgents(_agents, 'ag-7')) a.name],
        ['Al Noor Travels']);
    expect([for (final a in matchingAgents(_agents, 'group')) a.name],
        ['Al Noor Travels']);
  });

  test('an agent this login may not open shows no balance', () {
    expect(const QuotationAgent(name: 'X').history, '');
    expect(const QuotationAgent(name: 'X', balancePkr: 0).history,
        'Nothing outstanding, no invoices yet');
    expect(
        const QuotationAgent(name: 'X', balancePkr: -1500, invoices: 1,
                lastInvoice: '2026-11-01')
            .history,
        'In credit PKR 1,500, 1 invoice, last 2026-11-01');
  });

  testWidgets('B2B: a name with no agent account cannot start a quotation',
      (t) async {
    await _open(t, () async => _agents)();
    await t.tap(find.text('B2B — Travel agent'));
    await t.pumpAndSettle();
    await t.enterText(
        find.widgetWithText(TextField, 'Name, agent code, company or phone'), 'Zamzam Tours');
    await t.pumpAndSettle();
    expect(
        find.text('No agent account with this name. Open a new account '
            'for it below.'),
        findsOneWidget);
    expect(find.text('New agent account for "Zamzam Tours"'), findsOneWidget);
    expect(
        t
            .widget<GradientPrimaryButton>(find.widgetWithText(
                GradientPrimaryButton, 'Create draft & open builder'))
            .onPressed,
        isNull);
  });

  testWidgets('B2B: when the list cannot be loaded the form says so', (t) async {
    await _open(t, () async => throw StateError('offline'))();
    await t.tap(find.text('B2B — Travel agent'));
    await t.pumpAndSettle();
    expect(
        find.text('The agent list could not be loaded. Type the name; choose '
            'the agent account in the builder before saving.'),
        findsOneWidget);
  });
}
