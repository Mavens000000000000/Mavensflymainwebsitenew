// The department entrance (owner brief 2026-12-08).
//
// What these pin:
//  - which department a staff record may enter (the same split the
//    finance rules make: Accounts department or an owner account);
//  - the signed-out entrance shows the three doors in the owner's order
//    (Accounts & Finance, Sales & Operations, CEO) and opens the
//    sign-in popup for the one tapped;
//  - the CEO door admits the Super Admin department and nobody else,
//    and opens the whole menu;
//  - inside the console, a login sees its own department's rail, a
//    login in the wrong department is told so and offered the right
//    one, and an owner account chooses and can switch;
//  - nobody loses a screen: an Accounts login keeps the sales records
//    it could already read, filed under SALES RECORDS.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

const _owner = StaffMember(
  email: 'owner@example.test',
  name: 'Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);
const _accountant = StaffMember(
  email: 'accounts@example.test',
  name: 'Amna',
  department: Department.accounts,
);
const _salesAgent = StaffMember(
  email: 'sales@example.test',
  name: 'Bilal',
  department: Department.sales,
);
const _hr = StaffMember(
  email: 'hr@example.test',
  name: 'Hira',
  department: Department.hr,
);

Widget _console(StaffMember me) => ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) => Stream.value(me)),
        leadsProvider
            .overrideWith((ref) => const AsyncValue.data(<Lead>[])),
        activityProvider
            .overrideWith((ref) => Stream.value(<ActivityEntry>[])),
        notificationsProvider.overrideWith(
            (ref, me) => Stream.value(<AppNotification>[])),
        deskMetricsProvider.overrideWith((ref) => const DeskMetrics(
              byStatus: {},
              total: 0,
              quotesReceived: 0,
              awaitingVendors: 0,
              available: 0,
              notAvailable: 0,
              responseRate: null,
              medianResponse: null,
              lowestQuotePkr: 0,
              highestQuotePkr: 0,
            )),
        finTxnsProvider.overrideWith((ref) => Stream.value(<FinTxn>[])),
        partiesProvider.overrideWith((ref) => Stream.value(<Party>[])),
        finAccountsProvider
            .overrideWith((ref) => Stream.value(<FinAccount>[])),
      ],
      child: const MaterialApp(home: AdminDashboard()),
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 50));
}

void _wide(WidgetTester t) {
  t.view.physicalSize = const Size(1440, 900);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  addTearDown(() => portalWorkspace.value = null);
}

/// The test font draws every letter one em wide, which overflows rows
/// that fit with the console's real fonts. Layout-overflow reports are
/// not what these tests are about; every other error still fails.
void _ignoreOverflow() {
  final prior = FlutterError.onError;
  FlutterError.onError = (details) {
    if (details.exceptionAsString().contains('overflowed')) return;
    prior?.call(details);
  };
  addTearDown(() => FlutterError.onError = prior);
}

void main() {
  group('who may enter which department', () {
    test('an Accounts login enters Accounts & Finance only', () {
      expect(workspacesFor(_accountant), [Workspace.finance]);
      expect(canEnterWorkspace(_accountant, Workspace.salesOps), isFalse);
    });

    test('every other department enters Sales & Operations only', () {
      for (final d in Department.values) {
        if (d == Department.accounts || d == Department.superAdmin) continue;
        final m = StaffMember(email: 'x@example.test', name: 'X', department: d);
        expect(workspacesFor(m), [Workspace.salesOps], reason: d.id);
      }
    });

    test('an owner account enters both departments and the CEO view, '
        'listed in the owner\'s order', () {
      expect(workspacesFor(_owner),
          [Workspace.finance, Workspace.salesOps, Workspace.ceo]);
    });

    test('the CEO door admits the Super Admin department and nobody '
        'else, whatever role a login holds', () {
      for (final d in Department.values) {
        if (d == Department.superAdmin) continue;
        for (final role in const ['', 'systemAdmin']) {
          final m = StaffMember(
              email: 'x@example.test', name: 'X', department: d, role: role);
          expect(canEnterWorkspace(m, Workspace.ceo), isFalse,
              reason: '${d.id} / $role');
          expect(workspacesFor(m), isNot(contains(Workspace.ceo)),
              reason: '${d.id} / $role');
        }
      }
      expect(canEnterWorkspace(_owner, Workspace.ceo), isTrue);
    });

    test('a System Admin outside Accounts is not offered the books: the '
        'finance rules admit the Accounts department and the owner only',
        () {
      const admin = StaffMember(
        email: 'admin@example.test',
        name: 'Admin',
        department: Department.sales,
        role: 'systemAdmin',
      );
      expect(canEnterWorkspace(admin, Workspace.finance), isFalse);
    });

    test('every login has at least one department', () {
      for (final d in Department.values) {
        final m = StaffMember(email: 'x@example.test', name: 'X', department: d);
        expect(workspacesFor(m), isNotEmpty, reason: d.id);
      }
    });
  });

  group('the signed-out entrance', () {
    testWidgets('shows the three doors and opens the sign-in popup for '
        'the one tapped', (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      expect(find.text('Choose your department'), findsOneWidget);
      expect(find.text('Sales & Operations'), findsOneWidget);
      expect(find.text('Accounts & Finance'), findsOneWidget);
      expect(find.text('CEO'), findsOneWidget);
      // Who the CEO door is for is said on the door.
      expect(find.text('SUPER ADMIN'), findsOneWidget);
      expect(find.byType(DepartmentSignInDialog), findsNothing);
      // Side by side on a desktop, in the order the owner listed them.
      final dx = [
        for (final label in const [
          'Accounts & Finance',
          'Sales & Operations',
          'CEO'
        ])
          t.getTopLeft(find.text(label)).dx,
      ];
      expect(dx[0], lessThan(dx[1]));
      expect(dx[1], lessThan(dx[2]));

      await t.tap(find.text('Accounts & Finance'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      final dialog = find.byType(DepartmentSignInDialog);
      expect(dialog, findsOneWidget);
      expect(
          find.descendant(
              of: dialog, matching: find.text('Accounts & Finance')),
          findsOneWidget);
      expect(find.descendant(of: dialog, matching: find.text('Work email')),
          findsOneWidget);
      expect(find.descendant(of: dialog, matching: find.text('Password')),
          findsOneWidget);
      expect(find.text('Sign in to Accounts & Finance'), findsOneWidget);
      // Nothing is chosen until a sign-in is actually attempted.
      expect(portalWorkspace.value, isNull);
    });

    testWidgets('an empty form is refused in words, without calling the '
        'server', (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();
      await t.tap(find.text('Sales & Operations'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      await t.tap(find.text('Sign in to Sales & Operations'));
      await t.pump();

      expect(find.text('Enter your work email and your password.'),
          findsOneWidget);
      expect(portalWorkspace.value, isNull);
      expect(t.takeException(), isNull);
    });

    testWidgets('a card opens from the keyboard with Enter (the web key) '
        'and with Space', (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      // Enter on the web is ButtonActivateIntent; Space is ActivateIntent.
      final card = t.element(find.text('Sales & Operations'));
      Actions.invoke(card, const ButtonActivateIntent());
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(DepartmentSignInDialog), findsOneWidget);

      await t.tap(find.byTooltip('Close'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(DepartmentSignInDialog), findsNothing);

      Actions.invoke(card, const ActivateIntent());
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(DepartmentSignInDialog), findsOneWidget);
    });

    testWidgets('the CEO card opens the CEO sign-in popup, and the part '
        'of a card that rises into the band still takes the tap',
        (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      // The card's icon tile sits in the strip that overlaps the band
      // (the cards are shifted up into it). A tap there must land.
      await t.tap(find.byIcon(Icons.workspace_premium_outlined));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      expect(find.byType(DepartmentSignInDialog), findsOneWidget);
      expect(find.text('Sign in to CEO'), findsOneWidget);
      expect(portalWorkspace.value, isNull);
    });

    test('a saved department that is not one of the doors is ignored', () {
      expect(Workspace.byId(null), isNull);
      expect(Workspace.byId(''), isNull);
      expect(Workspace.byId('marketing'), isNull);
      expect(Workspace.byId('finance'), Workspace.finance);
      expect(Workspace.byId('salesOps'), Workspace.salesOps);
      expect(Workspace.byId('ceo'), Workspace.ceo);
    });

    testWidgets('fits a phone: the cards stack and nothing overflows',
        (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      expect(t.takeException(), isNull);
      final a = t.getTopLeft(find.text('Accounts & Finance'));
      final b = t.getTopLeft(find.text('Sales & Operations'));
      final c = t.getTopLeft(find.text('CEO'));
      expect(b.dy, greaterThan(a.dy), reason: 'stacked, not side by side');
      expect(c.dy, greaterThan(b.dy), reason: 'stacked, not side by side');
      expect(a.dx, b.dx);
      expect(b.dx, c.dx);
    });

    testWidgets('large text on a small phone: the entrance still lays '
        'out, nothing overflows, every door is reachable', (t) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      t.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      expect(t.takeException(), isNull);
      // The last door is below the fold; it scrolls into reach and
      // opens.
      await t.ensureVisible(find.text('CEO'));
      await t.pump();
      await t.tap(find.text('CEO'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(find.byType(DepartmentSignInDialog), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('three cards on a tablet-width window stack instead of '
        'squeezing into three narrow columns', (t) async {
      t.view.physicalSize = const Size(820, 1180);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      expect(t.takeException(), isNull);
      final a = t.getTopLeft(find.text('Accounts & Finance'));
      final c = t.getTopLeft(find.text('CEO'));
      expect(c.dy, greaterThan(a.dy));
      expect(a.dx, c.dx);
    });
  });

  group('inside the console', () {
    testWidgets('an Accounts login opens Accounts & Finance by itself, '
        'with the books first and its sales records kept', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_accountant));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsNothing);
      expect(find.text('ACCOUNTS & FINANCE'), findsWidgets);
      expect(find.text('Finance Dashboard'), findsWidgets);
      expect(find.text('Invoices & Receipts'), findsOneWidget);
      // What the same login could read before, filed under one heading.
      // It sits below the Accounting group, so the rail (a lazy list)
      // is scrolled to it, as a person would.
      final rail = find.descendant(
          of: find.byType(AdminSidebar),
          matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.text('Leads & CRM'), 200,
          scrollable: rail.first);
      await t.pump();
      expect(find.text('SALES RECORDS'), findsOneWidget);
      expect(find.text('Quotations'), findsOneWidget);
      expect(find.text('Leads & CRM'), findsOneWidget);
      // Not this department's work.
      expect(find.text('New quotation'), findsNothing);
      expect(find.text('Switch department'), findsNothing);
    });

    testWidgets('a Sales login opens Sales & Operations, with no '
        'Accounting group', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_salesAgent));
      await _settle(t);

      expect(find.text('SALES & OPERATIONS'), findsWidgets);
      expect(find.text('Leads & CRM'), findsOneWidget);
      expect(find.text('FINANCE'), findsNothing);
      expect(find.text('Finance Dashboard'), findsNothing);
      expect(find.text('Switch department'), findsNothing);
    });

    testWidgets('a Sales login that asked for Accounts & Finance is told '
        'so, and one tap opens its own department', (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.finance;
      await t.pumpWidget(_console(_salesAgent));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      expect(find.text('This account is not in Accounts & Finance'),
          findsOneWidget);
      expect(find.text('Finance Dashboard'), findsNothing);

      await t.tap(find.text('Open Sales & Operations'));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsNothing);
      expect(find.text('SALES & OPERATIONS'), findsWidgets);
    });

    testWidgets('an Accounts login that asked for Sales & Operations is '
        'refused the same way', (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.salesOps;
      await t.pumpWidget(_console(_accountant));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      expect(find.text('Open Accounts & Finance'), findsOneWidget);
      expect(find.text('Open Sales & Operations'), findsNothing);
    });

    testWidgets('an owner account chooses, works, and can switch',
        (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_owner));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsOneWidget);
      await t.tap(find.text('Accounts & Finance'));
      await _settle(t);

      expect(find.text('ACCOUNTS & FINANCE'), findsWidgets);
      expect(find.text('Chart of Accounts'), findsOneWidget);
      // The owner's sales screens live in the other department.
      expect(find.text('SALES RECORDS'), findsNothing);

      await t.tap(find.text('Switch department'));
      await _settle(t);
      expect(find.byType(DepartmentChooser), findsOneWidget);

      await t.tap(find.text('Sales & Operations'));
      await _settle(t);
      expect(find.text('SALES & OPERATIONS'), findsWidgets);
      expect(find.text('Chart of Accounts'), findsNothing);
      expect(find.text('Leads & CRM'), findsOneWidget);
    });

    testWidgets('an owner account opens the CEO view: the whole menu, '
        'both departments in one rail', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_owner));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsOneWidget);
      await t.tap(find.text('CEO'));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsNothing);
      // The rail names the view (the dashboard band says it too).
      expect(find.text('CEO · SUPER ADMIN'), findsWidgets);
      expect(find.text('New quotation'), findsWidgets);
      expect(find.text('Switch department'), findsOneWidget);
      // Sales work and the books in the same menu (a lazy list, so it
      // is scrolled to each, as a person would).
      final rail = find.descendant(
          of: find.byType(AdminSidebar),
          matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.text('Leads & CRM'), 200,
          scrollable: rail.first);
      expect(find.text('Leads & CRM'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Chart of Accounts'), 200,
          scrollable: rail.first);
      expect(find.text('Chart of Accounts'), findsOneWidget);
      // Nothing is re-filed in this view.
      expect(find.text('SALES RECORDS'), findsNothing);
    });

    testWidgets('a login outside the Super Admin department that asked '
        'for the CEO door is refused and offered its own department',
        (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(_console(_salesAgent));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      expect(find.text('This is not a Super Admin account'),
          findsOneWidget);
      expect(find.text('Open CEO'), findsNothing);
      // Nothing of the console is on screen behind the refusal.
      expect(find.byType(AdminSidebar), findsNothing);

      await t.tap(find.text('Open Sales & Operations'));
      await _settle(t);
      expect(find.byType(WrongDepartment), findsNothing);
      expect(find.text('SALES & OPERATIONS'), findsWidgets);
      expect(find.text('Finance Dashboard'), findsNothing);
    });

    testWidgets('an Accounts login that asked for the CEO door is '
        'offered Accounts & Finance only', (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(_console(_accountant));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      expect(find.text('Open Accounts & Finance'), findsOneWidget);
      expect(find.text('Open Sales & Operations'), findsNothing);
      expect(find.text('Open CEO'), findsNothing);
    });

    testWidgets('search is offered only where it leads somewhere',
        (t) async {
      _wide(t);
      _ignoreOverflow();
      // The owner's Accounts & Finance rail has no Quotations, which is
      // where search lands: no pill, rather than a pill that does
      // nothing.
      portalWorkspace.value = Workspace.finance;
      await t.pumpWidget(_console(_owner));
      await _settle(t);
      expect(find.textContaining('Search quotations'), findsNothing);

      portalWorkspace.value = Workspace.salesOps;
      await _settle(t);
      expect(find.textContaining('Search quotations'), findsOneWidget);
    });

    testWidgets('an HR login still reaches User Management', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_hr));
      await _settle(t);

      expect(find.text('SALES & OPERATIONS'), findsWidgets);
      expect(find.text('User Management'), findsOneWidget);
    });
  });
}
