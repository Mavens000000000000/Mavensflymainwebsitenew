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
//    it could already read, filed under SALES RECORDS;
//  - the second review's fixes (8 Dec 2026): one row per door on a
//    tablet, the icon beside the title on a phone, keyboard focus that
//    can be seen, and what a screen reader is told.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/core/widgets/brand_logo.dart';
import 'package:mavensfly/data/finance_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/finance_models.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/admin_dashboard.dart';
import 'package:mavensfly/features/admin/admin_hotel_desk.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/portal/department_portal.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';
import 'package:mavensfly/features/procurement/desk_metrics.dart';

// One of the listed owner accounts: the CEO door, like the server,
// knows an owner by address. Read from the constant, never typed here.
final _owner = StaffMember(
  email: kSuperAdminEmails.first,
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

// A staff record that SAYS Super Admin, under a login that is not on
// the owner list: it opens both departments and not the CEO door.
const _claimed = StaffMember(
  email: 'not-on-the-owner-list',
  name: 'Sana',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

/// Which login the fake staff record below belongs to: 0 is the first
/// person in the tab, 1 the next one, whose own record never arrives
/// (a login that is not staff, or whose read the server refuses).
class _Who extends Notifier<int> {
  @override
  int build() => 0;
  void nextPerson() => state = 1;
}

final _whoProvider = NotifierProvider<_Who, int>(_Who.new);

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

/// The console with the owner signed in first; when [_whoProvider]
/// moves on, the next person's staff record is [next].
Widget _consoleChangingLogin(Stream<StaffMember?> next) => ProviderScope(
      overrides: [
        staffSelfProvider.overrideWith((ref) =>
            ref.watch(_whoProvider) == 0 ? Stream.value(_owner) : next),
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
      expect(canEnterWorkspace(_accountant, Workspace.sales), isFalse);
    });

    test('every other department enters Sales & Operations only', () {
      for (final d in Department.values) {
        if (d == Department.accounts || d == Department.superAdmin) continue;
        final m = StaffMember(email: 'x@example.test', name: 'X', department: d);
        expect(
            workspacesFor(m),
            d == Department.operations
                ? [Workspace.operations]
                : d == Department.digitalMarketing
                    // The website team has its own door, and no other.
                    ? [Workspace.website]
                    : kOperationsDesks.contains(d)
                    ? [Workspace.sales, Workspace.operations]
                    : [Workspace.sales],
            reason: d.id);
      }
    });

    test('an owner account enters both departments and the CEO view, '
        'listed in the owner\'s order', () {
      expect(workspacesFor(_owner),
          [
            Workspace.finance,
            Workspace.sales,
            Workspace.operations,
            Workspace.website,
            Workspace.ceo
          ]);
    });

    test('Accounts never enters the Website door on its defaults; a login '
        'given website editing by name does', () {
      const acc = StaffMember(
          email: 'a@example.test', name: 'A', department: Department.accounts);
      expect(canEnterWorkspace(acc, Workspace.website), isFalse);
      const named = StaffMember(
          email: 'b@example.test',
          name: 'B',
          department: Department.operations,
          perms: {'bookings.view': true, 'content.view': true, 'content.edit': true});
      expect(canEnterWorkspace(named, Workspace.website), isTrue);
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

    test('a staff record that only SAYS Super Admin is not an owner: the '
        'server knows owners by address, and so does the CEO door', () {
      const claimed = StaffMember(
        email: 'someone@example.test',
        name: 'Someone',
        department: Department.superAdmin,
        role: 'systemAdmin',
      );
      expect(canEnterWorkspace(claimed, Workspace.ceo), isFalse);
      // It keeps the two departments it could already open.
      expect(workspacesFor(claimed), [
        Workspace.finance,
        Workspace.sales,
        Workspace.operations,
        Workspace.website
      ]);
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

    test('signing out forgets the remembered door, so the next person '
        'at this computer is not met by it', () async {
      // Firebase is not started in a test and the page reload is the
      // do-nothing stand-in, so this runs the helper's own steps only.
      addTearDown(() => portalWorkspace.value = null);
      portalWorkspace.value = Workspace.ceo;

      await signOutOfConsole();

      expect(portalWorkspace.value, isNull);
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
      expect(find.text('Sales Department'), findsOneWidget);
      expect(find.text('Accounts & Finance'), findsOneWidget);
      expect(find.text('CEO'), findsOneWidget);
      // Who the CEO door is for is said on the door.
      expect(find.text('SUPER ADMIN'), findsOneWidget);
      expect(find.byType(DepartmentSignInDialog), findsNothing);
      // Side by side on a desktop, in the order the owner listed them.
      final dx = [
        for (final label in const [
          'Accounts & Finance',
          'Sales Department',
          'Operations Department'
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
      await t.tap(find.text('Sales Department'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      await t.tap(find.text('Sign in to Sales Department'));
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
      final card = t.element(find.text('Sales Department'));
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
        'of a card that sits on the band still takes the tap',
        (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      // The card's icon tile sits in the strip that lies over the
      // band's overhang. A tap there must land on the card.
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
      expect(Workspace.byId('salesOps'), Workspace.sales);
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
      final b = t.getTopLeft(find.text('Sales Department'));
      final c = t.getTopLeft(find.text('CEO'));
      expect(b.dy, greaterThan(a.dy), reason: 'stacked, not side by side');
      expect(c.dy, greaterThan(b.dy), reason: 'stacked, not side by side');
      expect(a.dx, b.dx);
      expect(b.dx, c.dx);

      // The icon shares the title's line. On a line of its own it cost
      // every card 62 px and the third door began at the fold.
      final title = t.getRect(find.text('Accounts & Finance'));
      final icon = t.getRect(find.byIcon(Icons.account_balance_outlined));
      expect(icon.right, lessThan(title.left));
      expect(icon.center.dy, inInclusiveRange(title.top, title.bottom));
      // Who the CEO door is for, at the end of its title's line.
      final ceo = t.getRect(find.text('CEO'));
      final pill = t.getRect(find.text('SUPER ADMIN'));
      expect(pill.left, greaterThan(ceo.right));
      expect(pill.center.dy, inInclusiveRange(ceo.top, ceo.bottom));
      // The line under the title runs the card's full width, from the
      // icon's edge.
      final blurb = t.getRect(find.text(Workspace.ceo.blurb));
      expect(blurb.top, greaterThan(ceo.bottom));
      expect(blurb.left, lessThan(ceo.left));
      // Five doors: the last one is within a short scroll.
      expect(blurb.bottom, lessThan(1250));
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

      // Each door is one row: icon, title and line, then the button at
      // the row's end (a 160 px button, not one as wide as the window).
      final signIns = find.text('Sign in');
      expect(signIns, findsNWidgets(5));
      for (final (i, w) in const [
        Workspace.finance,
        Workspace.sales,
        Workspace.operations,
        Workspace.website,
        Workspace.ceo
      ].indexed) {
        final title = t.getRect(find.text(w.label));
        final blurb = t.getRect(find.text(w.blurb));
        final icon = t.getRect(find.byIcon(w.icon));
        final signIn = t.getRect(signIns.at(i));
        expect(icon.right, lessThan(title.left), reason: w.label);
        expect(signIn.left, greaterThan(blurb.right), reason: w.label);
        expect(signIn.center.dy, inInclusiveRange(title.top, blurb.bottom),
            reason: w.label);
        // The button itself (its Container), not the words inside it.
        final button = t.getSize(find
            .ancestor(of: signIns.at(i), matching: find.byType(Container))
            .first);
        expect(button.width, 160, reason: w.label);
      }
      // The buttons line up down the right-hand side.
      expect(t.getCenter(signIns.at(0)).dx, t.getCenter(signIns.at(2)).dx);
      // Nothing squeezed: a title stays on one line.
      expect(t.getSize(find.text('Sales Department')).height,
          lessThan(40));
    });

    testWidgets('on a desktop the logo starts on the heading\'s left '
        'edge, the three buttons are level, and the footer says which '
        'door the other teams use', (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();
      expect(t.takeException(), isNull);

      // The logo row sits in the same centred column as the heading
      // (it used to sit in the page gutter, 148 px to the left here).
      final heading = t.getTopLeft(find.text('Choose your department'));
      expect(t.getTopLeft(find.byType(BrandLogo)).dx, heading.dx);
      // Five doors sit three to a row, in the narrower column.
      expect(heading.dx, (1440 - 1080) / 2);

      // Side by side the cards are one height and each button sits at
      // the foot of its card, whatever the text above it wraps to.
      final signIns = find.text('Sign in');
      expect(signIns, findsNWidgets(5));
      final dy = t.getTopLeft(signIns.at(0)).dy;
      expect(t.getTopLeft(signIns.at(1)).dy, dy);
      expect(t.getTopLeft(signIns.at(2)).dy, dy);

      final footer = find.textContaining('Sales and HR sign in through '
          'Sales; the booking desks through Operations; the website team '
          'through Website & Digital Content.');
      expect(footer, findsOneWidget);

      // The page ends 32 px under its last line. The cards used to be
      // lifted onto the band with a Transform, which left a dead strip
      // of scrolling as tall as the lift under the footer.
      final page = t.getRect(find
          .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Column))
          .first);
      expect(page.bottom, t.getRect(footer).bottom + 32);

      // A narrower desktop, where the cards' text does NOT come to the
      // same height: the CEO door's first point wraps to a second line.
      t.view.physicalSize = const Size(1010, 768);
      await t.pump();
      expect(t.takeException(), isNull);
      final wrapped = find.text('Sales, operations and accounts together');
      expect(t.getSize(wrapped).height,
          greaterThan(t.getSize(find.text('Bookings and sales invoices')).height));
      // The buttons are level all the same.
      final narrowDy = t.getTopLeft(signIns.at(0)).dy;
      expect(t.getTopLeft(signIns.at(1)).dy, narrowDy);
      expect(t.getTopLeft(signIns.at(2)).dy, narrowDy);
      // And the wrapped point keeps its tick on its first line, not
      // centred between the two.
      final tick = t.getRect(find.descendant(
          of: find.ancestor(of: wrapped, matching: find.byType(Row)).first,
          matching: find.byIcon(Icons.check_circle_outline)));
      final firstLine = t.getRect(wrapped).top +
          t.getSize(find.text('Bookings and sales invoices')).height;
      expect(tick.top, greaterThanOrEqualTo(t.getRect(wrapped).top));
      expect(tick.bottom, lessThanOrEqualTo(firstLine));
    });

    testWidgets('a tick sits in the middle of its line at every text '
        'size, not only the normal one', (t) async {
      _wide(t);
      addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
      for (final scale in [1.0, 1.3, 1.6]) {
        t.platformDispatcher.textScaleFactorTestValue = scale;
        await t.pumpWidget(const ProviderScope(
            child: MaterialApp(home: DepartmentGateway())));
        await t.pump();
        // A point that stays on one line at 1440 px, so the middle of
        // its text is the middle of its line.
        final point = find.text('Statements and reports');
        final tick = t.getRect(find.descendant(
            of: find.ancestor(of: point, matching: find.byType(Row)).first,
            matching: find.byIcon(Icons.check_circle_outline)));
        expect(tick.center.dy, closeTo(t.getRect(point).center.dy, 0.5),
            reason: 'text size x$scale');
      }
    });

    testWidgets('a screen reader is told what each door is, that the '
        'title is a heading, and the name of the sign-in popup',
        (t) async {
      _wide(t);
      final semantics = t.ensureSemantics();
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();

      // The door: ONE button, with its description, that can take the
      // keyboard focus (a screen reader on the web only stops at a
      // control that says so).
      final door = find.bySemanticsLabel('Sign in to Accounts & Finance');
      expect(door, findsOneWidget);
      expect(
          t.getSemantics(door),
          containsSemantics(
            label: 'Sign in to Accounts & Finance',
            hint: Workspace.finance.blurb,
            isButton: true,
            isFocusable: true,
            isFocused: false,
            hasTapAction: true,
            hasFocusAction: true,
          ));
      // The card's insides are not read a second time.
      expect(find.bySemanticsLabel('Accounts & Finance'), findsNothing);
      expect(t.getSemantics(find.text('Choose your department')),
          containsSemantics(isHeader: true));

      // The door says so when the keyboard is on it.
      Focus.of(t.element(find.text('Accounts & Finance'))).requestFocus();
      await t.pump();
      await t.pump();
      expect(t.getSemantics(door), containsSemantics(isFocused: true));

      await t.tap(find.text('CEO'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      // The popup's title names it, once, as a heading.
      final popup = find.descendant(
          of: find.byType(DepartmentSignInDialog),
          matching: find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.namesRoute == true));
      expect(popup, findsOneWidget);
      expect(
          t.getSemantics(popup),
          containsSemantics(
              namesRoute: true, isHeader: true, label: 'Sign in to CEO'));
      semantics.dispose();
    });

    testWidgets('keyboard focus can be seen on the popup\'s Sign in '
        'button and on Forgot password', (t) async {
      _wide(t);
      await t.pumpWidget(const ProviderScope(
          child: MaterialApp(home: DepartmentGateway())));
      await t.pump();
      await t.tap(find.text('Accounts & Finance'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));

      const focused = {WidgetState.focused};
      // A navy button: the console's navy focus ring cannot be seen on
      // it, so its ring is bright blue and 3 px.
      final signIn = t.widget<FilledButton>(find.widgetWithText(
          FilledButton, 'Sign in to Accounts & Finance'));
      expect(signIn.style!.side!.resolve(focused),
          const BorderSide(color: AppColors.gold400, width: 3));
      expect(signIn.style!.side!.resolve(const {}), BorderSide.none);
      // A text button: an edge, not only the faint tint behind it.
      final forgot = t.widget<TextButton>(
          find.widgetWithText(TextButton, 'Forgot password?'));
      expect(forgot.style!.side!.resolve(focused),
          const BorderSide(color: AppColors.gold700, width: 2));
      expect(forgot.style!.side!.resolve(const {}), BorderSide.none);

      // The link is a 48 px touch target and the last thing in the
      // popup, so the popup adds only 14 px under it (it added 28, and
      // the space under the link was half as much again as the sides).
      final popup = t.getRect(find
          .descendant(
              of: find.byType(Dialog), matching: find.byType(Material))
          .first);
      final link = t.getRect(
          find.widgetWithText(TextButton, 'Forgot password?'));
      expect(link.height, greaterThanOrEqualTo(48));
      expect(popup.bottom - link.bottom, 14);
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
      await t.scrollUntilVisible(find.text('Quotations'), 200,
          scrollable: rail.first);
      await t.pump();
      expect(find.text('SALES RECORDS'), findsOneWidget);
      expect(find.text('Quotations'), findsOneWidget);
      // Owner brief 12 Dec 2026: no other department's work screens.
      expect(find.text('Website Leads'), findsNothing);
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

      expect(find.text('SALES DEPARTMENT'), findsWidgets);
      expect(find.text('Website Leads'), findsOneWidget);
      expect(find.text('FINANCE'), findsNothing);
      expect(find.text('Finance Dashboard'), findsNothing);
      expect(find.text('Switch department'), findsNothing);
    });

    // Owner, 19 Dec 2026: the sale agent's own console carries the
    // Sales performance link; Accounts' does not.
    testWidgets('a Sales login\'s dashboard opens My sales performance; '
        'an Accounts login\'s has no Sales performance link', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_salesAgent));
      await _settle(t);
      expect(find.byKey(const ValueKey('dashboard-my-sales-performance')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('dashboard-sales-performance')),
          findsNothing);

      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(_console(_accountant));
      await _settle(t);
      expect(find.byKey(const ValueKey('dashboard-my-sales-performance')),
          findsNothing);
      expect(find.byKey(const ValueKey('dashboard-sales-performance')),
          findsNothing);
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
      // Which login the refusal is about.
      expect(find.text('Signed in as Bilal'), findsOneWidget);
      expect(find.text('Finance Dashboard'), findsNothing);

      await t.tap(find.text('Open Sales Department'));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsNothing);
      expect(find.text('SALES DEPARTMENT'), findsWidgets);
    });

    testWidgets('an Accounts login that asked for Sales & Operations is '
        'refused the same way', (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.sales;
      await t.pumpWidget(_console(_accountant));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      expect(find.text('Open Accounts & Finance'), findsOneWidget);
      expect(find.text('Open Sales Department'), findsNothing);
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

      await t.tap(find.text('Sales Department'));
      await _settle(t);
      expect(find.text('SALES DEPARTMENT'), findsWidgets);
      expect(find.text('Chart of Accounts'), findsNothing);
      expect(find.text('Website Leads'), findsOneWidget);
    });

    testWidgets('an owner account opens the CEO view: the whole menu, '
        'both departments in one rail', (t) async {
      _wide(t);
      // The whole menu: a browser that has already unfolded its groups.
      navFoldsChosen = true;
      _ignoreOverflow();
      await t.pumpWidget(_console(_owner));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsOneWidget);
      await t.tap(find.text('CEO'));
      await _settle(t);

      expect(find.byType(DepartmentChooser), findsNothing);
      // The RAIL names the view. Scoped to the rail, and counted: that
      // text is also on the owner's user card in every door and on the
      // dashboard band, so an unscoped check passed with the rail's
      // own label missing. Two in the rail here (its heading and the
      // user card); one in the other doors.
      final inRail = find.byType(AdminSidebar);
      expect(
          find.descendant(
              of: inRail, matching: find.text('CEO · SUPER ADMIN')),
          findsNWidgets(2));
      // The rail's own New quotation button (the band has one too).
      expect(
          find.descendant(of: inRail, matching: find.text('New quotation')),
          findsOneWidget);
      expect(find.text('Switch department'), findsOneWidget);
      // Sales work and the books in the same menu (a lazy list, so it
      // is scrolled to each, as a person would).
      final rail = find.descendant(
          of: find.byType(AdminSidebar),
          matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.text('Quotations'), 200,
          scrollable: rail.first);
      expect(find.text('Website Leads'), findsOneWidget);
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

      await t.tap(find.text('Open Sales Department'));
      await _settle(t);
      expect(find.byType(WrongDepartment), findsNothing);
      expect(find.text('SALES DEPARTMENT'), findsWidgets);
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
      expect(find.text('Open Sales Department'), findsNothing);
      expect(find.text('Open CEO'), findsNothing);
    });

    testWidgets('a record that says Super Admin under a login that is '
        'not an owner is told the CEO door is for the owner accounts, '
        'and offered both departments', (t) async {
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(_console(_claimed));
      await _settle(t);

      expect(find.byType(WrongDepartment), findsOneWidget);
      // "Not a Super Admin account, assigned to Accounts & Finance"
      // would be untrue of this record twice over.
      expect(find.text('The CEO door is for the owner accounts'),
          findsOneWidget);
      expect(find.text('This is not a Super Admin account'), findsNothing);
      expect(
          find.text('This account can open Accounts & Finance and Sales '
              'Department and Operations Department and Website & Digital '
              'Content. The CEO view was not opened.'),
          findsOneWidget);
      expect(find.text('Signed in as Sana'), findsOneWidget);
      expect(find.text('Open Accounts & Finance'), findsOneWidget);
      expect(find.text('Open Sales Department'), findsOneWidget);
      expect(find.text('Open CEO'), findsNothing);
      expect(find.byType(AdminSidebar), findsNothing);

      await t.tap(find.text('Open Sales Department'));
      await _settle(t);
      expect(find.byType(WrongDepartment), findsNothing);
      expect(find.text('SALES DEPARTMENT'), findsWidgets);
    });

    testWidgets('the refusal names the login by its address only when '
        'the staff record has no name', (t) async {
      _wide(t);
      addTearDown(() => portalWorkspace.value = null);
      await t.pumpWidget(MaterialApp(
        home: WrongDepartment(
          me: const StaffMember(
              email: 'login-without-a-name',
              name: '',
              department: Department.sales),
          asked: Workspace.finance,
          onSignOut: () {},
        ),
      ));
      await t.pump();

      expect(find.text('Signed in as login-without-a-name'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('keyboard focus can be seen on the refusal\'s buttons',
        (t) async {
      _wide(t);
      _ignoreOverflow();
      const focused = {WidgetState.focused};
      portalWorkspace.value = Workspace.finance;
      await t.pumpWidget(_console(_salesAgent));
      await _settle(t);

      // The navy button: a bright-blue 3 px ring (the console's navy
      // ring cannot be seen on a navy button).
      final open = t.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Open Sales Department'));
      expect(open.style!.side!.resolve(focused),
          const BorderSide(color: AppColors.gold400, width: 3));
      // Sign out: no fixed edge of its own, so the console theme's
      // focus edge (navy, 2 px) is the one drawn.
      final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
      expect(t.widget<OutlinedButton>(signOut).style!.side, isNull);
      expect(
          Theme.of(t.element(signOut))
              .outlinedButtonTheme
              .style!
              .side!
              .resolve(focused),
          const BorderSide(color: AppColors.ink800, width: 2));

    });

    testWidgets('keyboard focus can be seen on the chooser\'s Sign out, '
        'which sits on the navy band', (t) async {
      _wide(t);
      await t.pumpWidget(_console(_owner));
      await _settle(t);
      expect(find.byType(DepartmentChooser), findsOneWidget);

      // A solid white edge under focus (a text button's faint tint
      // could not be found on the band).
      final signOut = find.widgetWithText(OutlinedButton, 'Sign out');
      expect(
          t
              .widget<OutlinedButton>(signOut)
              .style!
              .side!
              .resolve(const {WidgetState.focused}),
          const BorderSide(color: Colors.white, width: 2));
      expect(t.getSize(signOut).height, greaterThanOrEqualTo(44));
      expect(t.takeException(), isNull);
    });

    testWidgets('an owner who switches door from Leads & CRM lands on '
        'the new door\'s first section, with nothing to go back to',
        (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_owner));
      await _settle(t);
      await t.tap(find.text('Sales Department'));
      await _settle(t);

      final bar = find.byType(AdminTopBar);
      final rail = find.descendant(
          of: find.byType(AdminSidebar),
          matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.text('Quotations'), 200,
          scrollable: rail.first);
      await t.tap(find.text('Website Leads'));
      await _settle(t);
      // Away from the first section, with a trail behind.
      expect(find.descendant(of: bar, matching: find.text('Website Leads')),
          findsOneWidget);
      expect(find.byTooltip('Back'), findsWidgets);

      await t.scrollUntilVisible(find.text('Switch department'), 200,
          scrollable: rail.first);
      await t.tap(find.text('Switch department'));
      await _settle(t);
      expect(find.byType(DepartmentChooser), findsOneWidget);
      await t.tap(find.text('Accounts & Finance'));
      await _settle(t);

      // The other door's rail is a different list: the place kept from
      // the last door would point at some other screen in it.
      expect(
          find.descendant(of: bar, matching: find.text('Finance Dashboard')),
          findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text('Website Leads')),
          findsNothing);
      expect(find.byTooltip('Back'), findsNothing);
      expect(find.byTooltip('Nothing to go back to'), findsWidgets);
    });

    testWidgets('when the login in a tab changes, the console is never '
        'judged on the previous person\'s staff record', (t) async {
      // Found by the access review (SEC-1). When the signed-in account
      // changes, the staff-record provider re-runs, and until the new
      // record arrives (or for good, if the server refuses it) its
      // value is still the PREVIOUS person's. An owner signs out on the
      // office computer, the next person presses the CEO door, and the
      // door opened on the owner's record with the owner's name on it.
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(
          _consoleChangingLogin(const Stream<StaffMember?>.empty()));
      await _settle(t);
      // The owner is in the CEO view.
      expect(find.byType(AdminSidebar), findsOneWidget);
      expect(find.text('CEO · SUPER ADMIN'), findsWidgets);

      // The login changes; the next person's record has not arrived.
      ProviderScope.containerOf(t.element(find.byType(AdminDashboard)))
          .read(_whoProvider.notifier)
          .nextPerson();
      await _settle(t);

      expect(find.text('Checking your access…'), findsOneWidget);
      expect(find.byType(AdminSidebar), findsNothing,
          reason: 'the owner\'s menu must not stay up for the next person');
      expect(find.text('CEO · SUPER ADMIN'), findsNothing);
      expect(find.text('Owner'), findsNothing,
          reason: 'nor the owner\'s name');
    });

    testWidgets('when the login changes and the next person\'s staff '
        'record cannot be read, the console says so and shows nothing '
        'of the last person\'s', (t) async {
      // The same change of login, ending the other way: the server
      // refuses the read (or the connection drops), so the record
      // never arrives and the provider holds an error with the OWNER'S
      // record still attached to it.
      _wide(t);
      _ignoreOverflow();
      portalWorkspace.value = Workspace.ceo;
      await t.pumpWidget(_consoleChangingLogin(
          Stream<StaffMember?>.error(StateError('read refused'))));
      await _settle(t);
      expect(find.byType(AdminSidebar), findsOneWidget);

      ProviderScope.containerOf(t.element(find.byType(AdminDashboard)))
          .read(_whoProvider.notifier)
          .nextPerson();
      await _settle(t);

      expect(find.text('Could not check your access'), findsOneWidget);
      expect(find.byType(AdminSidebar), findsNothing,
          reason: 'the owner\'s menu must not stay up for the next person');
      expect(find.text('CEO · SUPER ADMIN'), findsNothing);
      expect(find.text('Owner'), findsNothing,
          reason: 'nor the owner\'s name');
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

      portalWorkspace.value = Workspace.sales;
      await _settle(t);
      expect(find.textContaining('Search quotations'), findsOneWidget);
    });

    testWidgets('an HR login still reaches User Management', (t) async {
      _wide(t);
      _ignoreOverflow();
      await t.pumpWidget(_console(_hr));
      await _settle(t);

      expect(find.text('SALES DEPARTMENT'), findsWidgets);
      expect(find.text('User Management'), findsOneWidget);
    });
  });
}
