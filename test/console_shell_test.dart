// The console's shell: the top bar, the side menu and the shared table
// header (follow-up to the 2026-12-08 release).
//
// What these pin:
//  - the top bar decides what it shows by its OWN width, so nothing
//    overflows and the title keeps real room at tablet and half-window
//    widths, even with a long page title, a long name and a long
//    department; the search pill is whole or absent, never a stub,
//    and never takes the title below 120 px, at touch or desktop size;
//    the name beside the avatar joins above 760 px, where it always did;
//  - on a phone the landing title "Finance Dashboard" is not cut;
//  - a menu group folds and unfolds from its heading, by pointer and
//    by keyboard; every group starts open; the group of the open
//    screen cannot be folded; the icon rail ignores folding;
//  - the open screen's row carries a real marker (a bar, and the
//    selected state a screen reader hears), not a faint tint alone;
//  - the shared table header is the quiet one: the page ground with
//    secondary type, in both brightnesses.
//
// Unlike most widget tests here, these lay text out in the REAL Inter
// files. The test font draws every letter one em wide; a width test in
// it would be measuring a different bar, and would have to ignore
// overflow errors, which are exactly what this file is for.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/design/tokens.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/features/admin/widgets/admin_nav_config.dart';
import 'package:mavensfly/features/admin/widgets/admin_sidebar.dart';
import 'package:mavensfly/features/admin/widgets/admin_topbar.dart';
import 'package:mavensfly/features/admin/widgets/app_table.dart';

const _longTitle = 'Customer & Supplier Ledgers';

// The longest name and the longest department label on the staff list.
const _longName = StaffMember(
  email: '',
  name: 'Muhammad Abdullah Rehman',
  department: Department.transport,
);
const _owner = StaffMember(
  email: '',
  name: 'Owner',
  department: Department.superAdmin,
  role: 'systemAdmin',
);

/// The bar alone, exactly as wide as the window, so the width under
/// test is the bar's own.
Future<void> _pumpBar(
  WidgetTester t,
  double width, {
  String title = _longTitle,
  String group = 'CONTENT & SYSTEM',
  StaffMember me = _longName,
  bool menuButton = true,
  bool search = true,
  bool desktop = false,
}) async {
  t.view.physicalSize = Size(width, 600);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    // A desktop browser draws the bar's buttons smaller than a touch
    // screen does (the test default): 40 px against 48, the trail
    // arrows 34 against 40. The room left for the title and the
    // search pill differs, so both are pumped. The key makes the
    // change take effect at once: without it MaterialApp fades from
    // one theme to the next and the first frame is still the old one.
    key: ValueKey(desktop),
    theme: desktop ? ThemeData(platform: TargetPlatform.windows) : null,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: AdminTopBar(
          title: title,
          group: group,
          me: me,
          showMenuButton: menuButton,
          onMenuPressed: () {},
          onBack: () {},
          onForward: null,
          onGroup: () {},
          onSearch: search ? () {} : null,
          dueCount: 3,
          onOpenNotifications: () {},
          isDark: false,
          onToggleBrightness: () {},
          onViewWebsite: () {},
          onSignOut: () {},
        ),
      ),
    ),
  ));
  await t.pump();
}

/// The search pill's outer box, found from the "Ctrl K" chip in it.
Finder get _pill => find
    .ancestor(of: find.text('Ctrl K'), matching: find.byType(InkWell))
    .first;

/// The room the title was given, read off the boxes the bar laid out
/// (so the date chip, when it is there, is not counted as title room).
/// Beside the pill the title is stretched to its share; alone it sits
/// in a box that fills the space up to the gap before the next thing.
double _titleRoom(WidgetTester t, String title) {
  if (find.text('Ctrl K').evaluate().isNotEmpty) {
    return t.getSize(find.text(title)).width;
  }
  return t
      .getSize(find
          .ancestor(of: find.text(title), matching: find.byType(Align))
          .first)
      .width;
}

const _menu = <AdminNavItem>[
  AdminNavItem(
      icon: Icons.dashboard_outlined,
      label: 'Dashboard',
      builderKey: 'Dashboard',
      permissionKey: '',
      group: 'OVERVIEW'),
  AdminNavItem(
      icon: Icons.people_outline,
      label: 'Website Leads',
      builderKey: 'Website Leads',
      permissionKey: '',
      group: 'SALES',
      badge: 3,
      badgeAmber: true),
  AdminNavItem(
      icon: Icons.request_quote_outlined,
      label: 'Quotations',
      builderKey: 'Quotations',
      permissionKey: '',
      group: 'SALES'),
  AdminNavItem(
      icon: Icons.account_tree_outlined,
      label: 'Chart of Accounts',
      builderKey: 'Chart of Accounts',
      permissionKey: '',
      group: 'FINANCE'),
  AdminNavItem(
      icon: Icons.menu_book_outlined,
      label: 'Journal',
      builderKey: 'Journal',
      permissionKey: '',
      group: 'FINANCE'),
];

/// The side menu alone. [selected] is the open screen's place in
/// [_menu]; the widget rebuilds when a group is folded.
Widget _sidebar({int selected = 0, bool collapsed = false}) => ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: AdminSidebar(
              items: _menu,
              selected: selected,
              onSelect: (_) {},
              onNewQuotation: () {},
              collapsed: collapsed,
              onToggleCollapse: () {},
              me: _owner,
            ),
          ),
        ),
      ),
    );

void _menuView(WidgetTester t) {
  t.view.physicalSize = const Size(600, 900);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  // Folding is remembered for the session; each test starts unfolded,
  // as a browser that has already made its own choice.
  navFoldsChosen = true;
  addTearDown(() => navFoldedGroups.value = const {});
}

/// The 3 px bar that marks the open screen's row.
Finder get _activeBar => find.byWidgetPredicate((w) =>
    w is Container &&
    w.constraints == const BoxConstraints.tightFor(width: 3, height: 20));

Color? _barColor(WidgetTester t) =>
    (t.widget<Container>(_activeBar).decoration! as BoxDecoration).color;

/// The dot a folded heading wears when an amber count is hidden in it.
Finder get _attentionDot => find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'needs attention');

class _Row {
  const _Row(this.id, this.name);
  final String id;
  final String name;
}

Widget _table() => MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: AppTable<_Row>(
            rows: const [_Row('a', 'Ayesha Khan'), _Row('b', 'Bilal Ahmed')],
            columns: [
              AppColumn(id: 'name', label: 'Customer', text: (r) => r.name),
            ],
            rowId: (r) => r.id,
            initialSortId: 'name',
            // A bulk action puts the select-all checkbox in the header.
            bulkActions: [
              AppBulkAction(
                  label: 'Archive',
                  icon: Icons.archive_outlined,
                  onRun: (_) async {}),
            ],
          ),
        ),
      ),
    );

/// The header band: the nearest decorated box around a column label.
BoxDecoration _headerBand(WidgetTester t) {
  final boxes = t.widgetList<Container>(find.ancestor(
      of: find.text('Customer'), matching: find.byType(Container)));
  return boxes
      .map((c) => c.decoration)
      .whereType<BoxDecoration>()
      .firstWhere((d) => d.color != null);
}

void main() {
  setUpAll(() async {
    // google_fonts asks for a family named `Inter_<weight>` ("regular"
    // for 400). flutter_test_config.dart primes its cache so nothing
    // loads mid-test; registering the bundled files under those names
    // is what makes the text here as wide as it is in the browser.
    Future<void> load(String variant, String file) async {
      final bytes = await File('assets/google_fonts/$file').readAsBytes();
      final loader = FontLoader('Inter_$variant')
        ..addFont(Future.value(ByteData.sublistView(bytes)));
      await loader.load();
    }

    await load('regular', 'Inter-Regular.ttf');
    await load('500', 'Inter-Medium.ttf');
    await load('600', 'Inter-SemiBold.ttf');
    await load('700', 'Inter-Bold.ttf');
    await load('800', 'Inter-ExtraBold.ttf');
  });

  group('the top bar', () {
    testWidgets('the real Inter files are in use (the test font would '
        'draw this title 272 px wide)', (t) async {
      await _pumpBar(t, 1280, title: 'Finance Dashboard');
      final w = t
          .renderObject<RenderParagraph>(find.text('Finance Dashboard'))
          .getMaxIntrinsicWidth(double.infinity);
      expect(w, greaterThan(130));
      expect(w, lessThan(160));
    });

    for (final width in const [768.0, 820.0, 900.0, 1000.0, 1280.0]) {
      testWidgets(
          'at ${width.toInt()} px a long title, a long name and a long '
          'department all fit: nothing overflows', (t) async {
        // With the menu button (a window with no side menu) and without
        // (the bar beside the side menu).
        for (final menuButton in const [true, false]) {
          await _pumpBar(t, width, menuButton: menuButton);
          // No overflow is ignored in this file: a RenderFlex that ran
          // past its edge fails the test here.
          expect(t.takeException(), isNull,
              reason: 'menu button: $menuButton');

          // The account chip ends where the bar's padding begins.
          final chip = find.byType(PopupMenuButton<String>);
          expect(t.getTopRight(chip).dx, width - AppSpace.md);
          // The name is there, on one line, inside its 150 px cap.
          final name = find.text(_longName.name);
          expect(name, findsOneWidget);
          expect(t.getSize(name).width, lessThanOrEqualTo(150));
          expect(t.getSize(find.text('TRANSPORT DEPARTMENT')).width,
              lessThanOrEqualTo(150));

          // The title keeps real room, never a few pixels.
          expect(_titleRoom(t, _longTitle), greaterThanOrEqualTo(120),
              reason: 'menu button: $menuButton');

          // The breadcrumb from 900; the date and the pill from 1000.
          expect(find.text('Content & system'),
              width >= 900 ? findsOneWidget : findsNothing);
          expect(find.byIcon(Icons.calendar_today_outlined),
              width >= 1000 ? findsOneWidget : findsNothing);
          if (width < 1000) expect(find.text('Ctrl K'), findsNothing);
          // A pill is whole or absent.
          if (find.text('Ctrl K').evaluate().isNotEmpty) {
            expect(t.getSize(_pill).width, greaterThanOrEqualTo(160));
          }
        }
      });
    }

    testWidgets('every width from 600 to 1100 px lays out without an '
        'overflow, and a search pill is never under 160 px', (t) async {
      for (var width = 600.0; width <= 1100; width += 10) {
        for (final menuButton in const [true, false]) {
          await _pumpBar(t, width, menuButton: menuButton);
          expect(t.takeException(), isNull,
              reason: '$width px, menu button: $menuButton');
          if (find.text('Ctrl K').evaluate().isNotEmpty) {
            expect(t.getSize(_pill).width, greaterThanOrEqualTo(160),
                reason: '$width px');
          }
          expect(_titleRoom(t, _longTitle), greaterThanOrEqualTo(120),
              reason: '$width px, menu button: $menuButton');
        }
      }
    });

    testWidgets('the title comes before the search pill: beside a pill '
        'it has at least 120 px, with desktop and touch buttons, from '
        '1000 to 1300 px', (t) async {
      const title = 'Twilio / WhatsApp Setup';
      for (final desktop in const [true, false]) {
        for (final menuButton in const [true, false]) {
          for (var width = 1000.0; width <= 1300; width += 5) {
            await _pumpBar(t, width,
                title: title,
                me: _owner,
                menuButton: menuButton,
                desktop: desktop);
            final at = '$width px, desktop: $desktop, menu button: $menuButton';
            expect(t.takeException(), isNull, reason: at);
            if (find.text('Ctrl K').evaluate().isEmpty) continue;
            expect(_titleRoom(t, title), greaterThanOrEqualTo(120),
                reason: at);
            expect(t.getSize(_pill).width, greaterThanOrEqualTo(160),
                reason: at);
          }
          // The rule delays the pill, it does not remove it.
          expect(find.text('Ctrl K'), findsOneWidget,
              reason: '1300 px, desktop: $desktop, menu button: $menuButton');
        }
      }
    });

    testWidgets('a 1280 px desktop window with the menu open: "Twilio / '
        'WhatsApp Setup" is whole, the pill waits', (t) async {
      // The bar beside the 248 px side menu. A 166 px pill used to
      // leave this title 111 px and cut it.
      await _pumpBar(t, 1032,
          title: 'Twilio / WhatsApp Setup',
          me: _owner,
          menuButton: false,
          desktop: true);
      expect(t.takeException(), isNull);
      expect(find.text('Ctrl K'), findsNothing);
      final title = t
          .renderObject<RenderParagraph>(find.text('Twilio / WhatsApp Setup'));
      expect(title.didExceedMaxLines, isFalse,
          reason: 'the title must not end in an ellipsis');
    });

    testWidgets('the name beside the avatar joins above 760 px, not '
        'before: a 744 px tablet keeps the room for the title', (t) async {
      for (final width in const [720.0, 744.0, 760.0]) {
        await _pumpBar(t, width, title: 'Twilio / WhatsApp Setup');
        expect(t.takeException(), isNull, reason: '$width px');
        expect(find.text(_longName.name), findsNothing, reason: '$width px');
        final title = t.renderObject<RenderParagraph>(
            find.text('Twilio / WhatsApp Setup'));
        expect(title.didExceedMaxLines, isFalse, reason: '$width px');
      }
      await _pumpBar(t, 761, title: 'Twilio / WhatsApp Setup');
      expect(t.takeException(), isNull);
      expect(find.text(_longName.name), findsOneWidget);
      // The narrowest bar that carries the name still has a real title.
      expect(_titleRoom(t, 'Twilio / WhatsApp Setup'),
          greaterThanOrEqualTo(120));
    });

    testWidgets('the search pill shows at 1280 px for a short name, and '
        'a bar with nowhere to search has none', (t) async {
      await _pumpBar(t, 1280,
          title: 'Dashboard', group: 'OVERVIEW', me: _owner, menuButton: false);
      expect(find.text('Ctrl K'), findsOneWidget);
      expect(t.getSize(_pill).width, greaterThanOrEqualTo(160));

      await _pumpBar(t, 1280,
          title: 'Dashboard',
          group: 'OVERVIEW',
          me: _owner,
          menuButton: false,
          search: false);
      expect(find.text('Ctrl K'), findsNothing);
      expect(t.takeException(), isNull);
    });

    testWidgets('the owner\'s role is spelt with the middle dot, as on '
        'the side menu and the dashboard', (t) async {
      await _pumpBar(t, 1280, me: _owner);
      expect(find.text('CEO · SUPER ADMIN'), findsOneWidget);
      expect(find.text('CEO / SUPER ADMIN'), findsNothing);
    });

    testWidgets('on a 390 px phone "Finance Dashboard" is shown in full',
        (t) async {
      await _pumpBar(t, 390, title: 'Finance Dashboard', group: 'FINANCE');
      expect(t.takeException(), isNull);
      final title =
          t.renderObject<RenderParagraph>(find.text('Finance Dashboard'));
      expect(title.didExceedMaxLines, isFalse,
          reason: 'the title must not end in an ellipsis');
      // The phone bar: menu, title, bell, brightness, account.
      expect(find.byIcon(Icons.menu), findsOneWidget);
      expect(find.byIcon(Icons.arrow_back), findsNothing);
      expect(find.text('Finance'), findsNothing);
      // The account chip is still a full 44 px target.
      final chip = t.getSize(find.byType(PopupMenuButton<String>));
      expect(chip.width, greaterThanOrEqualTo(44));
      expect(chip.height, greaterThanOrEqualTo(44));
    });

    testWidgets('a 360 px phone and a long title: cut with an ellipsis, '
        'never an overflow', (t) async {
      await _pumpBar(t, 360);
      expect(t.takeException(), isNull);
      expect(find.text(_longTitle), findsOneWidget);
    });
  });

  group('the side menu', () {
    testWidgets('every group starts open', (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar());
      for (final item in _menu) {
        expect(find.text(item.label), findsOneWidget);
      }
      expect(navFoldedGroups.value, isEmpty);
    });

    testWidgets('folding a group hides its rows; unfolding shows them',
        (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar());

      await t.tap(find.text('FINANCE'));
      await t.pump();
      expect(find.text('Chart of Accounts'), findsNothing);
      expect(find.text('Journal'), findsNothing);
      // The heading stays, and the other groups are untouched.
      expect(find.text('FINANCE'), findsOneWidget);
      expect(find.text('Website Leads'), findsOneWidget);
      expect(navFoldedGroups.value, {'FINANCE'});

      await t.tap(find.text('FINANCE'));
      await t.pump();
      expect(find.text('Chart of Accounts'), findsOneWidget);
      expect(find.text('Journal'), findsOneWidget);
      expect(navFoldedGroups.value, isEmpty);
      expect(t.takeException(), isNull);
    });

    testWidgets('the whole heading row is the target, 44 px tall, and '
        'works from the keyboard', (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar());

      final row = find
          .ancestor(of: find.text('SALES'), matching: find.byType(InkWell))
          .first;
      expect(t.getSize(row).height, 44);
      // Full menu width less the list's 12 px insets.
      expect(t.getSize(row).width, 248 - 24 - 1);

      // Enter on the web is ButtonActivateIntent; Space is ActivateIntent.
      final heading = t.element(find.text('SALES'));
      Actions.invoke(heading, const ButtonActivateIntent());
      await t.pump();
      expect(find.text('Quotations'), findsNothing);
      Actions.invoke(heading, const ActivateIntent());
      await t.pump();
      expect(find.text('Quotations'), findsOneWidget);
    });

    testWidgets('a screen reader hears a button and whether the group is '
        'open, and which row is the open screen', (t) async {
      _menuView(t);
      final handle = t.ensureSemantics();
      await t.pumpWidget(_sidebar());

      expect(
          t.getSemantics(find.text('FINANCE')),
          containsSemantics(
              isButton: true,
              hasExpandedState: true,
              isExpanded: true,
              hasTapAction: true));
      await t.tap(find.text('FINANCE'));
      await t.pump();
      expect(
          t.getSemantics(find.text('FINANCE')),
          containsSemantics(
              isButton: true, hasExpandedState: true, isExpanded: false));

      expect(t.getSemantics(find.text('Dashboard')),
          containsSemantics(isSelected: true));
      expect(t.getSemantics(find.text('Quotations')),
          isNot(containsSemantics(isSelected: true)));
      handle.dispose();
    });

    testWidgets('the open screen\'s group cannot be folded', (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar());

      // Dashboard is open: OVERVIEW is a label, not a control.
      final overview = find.ancestor(
          of: find.text('OVERVIEW'), matching: find.byType(InkWell));
      expect(overview, findsNothing);
      await t.tap(find.text('OVERVIEW'), warnIfMissed: false);
      await t.pump();
      expect(find.text('Dashboard'), findsOneWidget);
      expect(navFoldedGroups.value, isEmpty);

      // A group folded earlier opens by itself when its screen is the
      // open one (reached from a dashboard tile or the breadcrumb).
      await t.tap(find.text('FINANCE'));
      await t.pump();
      expect(find.text('Journal'), findsNothing);
      await t.pumpWidget(_sidebar(selected: 4));
      expect(find.text('Journal'), findsOneWidget);
      expect(find.text('Chart of Accounts'), findsOneWidget);
      expect(
          find.ancestor(
              of: find.text('FINANCE'), matching: find.byType(InkWell)),
          findsNothing);
    });

    test('a long menu starts with its two longest groups folded until the '
        'browser has chosen; a short one starts open', () {
      navFoldsChosen = false;
      addTearDown(() => navFoldsChosen = true);
      expect(navFoldsFor(40, const {}), {'FINANCE', 'CONTENT & SYSTEM'});
      expect(navFoldsFor(12, const {}), isEmpty);
      // Opening one keeps the other folded, and the choice is kept.
      addTearDown(() => navFoldedGroups.value = const {});
      setNavGroupFolded('FINANCE', false, from: navFoldsFor(40, const {}));
      expect(navFoldsFor(40, navFoldedGroups.value), {'CONTENT & SYSTEM'});
    });

    testWidgets('a folded group still says that something in it is '
        'waiting for a person', (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar());
      expect(_attentionDot, findsNothing);

      // SALES holds Leads & CRM with an amber count of 3.
      await t.tap(find.text('SALES'));
      await t.pump();
      expect(find.text('Website Leads'), findsNothing);
      expect(_attentionDot, findsOneWidget);

      // FINANCE has no count: no dot.
      await t.tap(find.text('SALES'));
      await t.tap(find.text('FINANCE'));
      await t.pump();
      expect(_attentionDot, findsNothing);
    });

    testWidgets('the icon rail has no headings and shows every screen, '
        'folded or not', (t) async {
      _menuView(t);
      navFoldedGroups.value = {'FINANCE', 'SALES'};
      await t.pumpWidget(_sidebar(collapsed: true));

      expect(find.text('FINANCE'), findsNothing);
      for (final item in _menu) {
        expect(find.byIcon(item.icon), findsOneWidget);
        // Each icon sits in the middle of the 72 px rail.
        expect(t.getCenter(find.byIcon(item.icon)).dx, closeTo(36, 0.5));
      }
      // The open screen is marked on the rail too.
      expect(_activeBar, findsOneWidget);
      expect(t.getCenter(_activeBar).dy,
          closeTo(t.getCenter(find.byIcon(_menu.first.icon)).dy, 0.5));
      expect(t.takeException(), isNull);
    });

    testWidgets('the open screen\'s row carries a 3 px bar in the accent '
        'ink, in both brightnesses, and no other row does', (t) async {
      _menuView(t);
      await t.pumpWidget(_sidebar(selected: 2));
      expect(_activeBar, findsOneWidget);
      expect(
          find.ancestor(of: _activeBar, matching: find.byType(InkWell)),
          findsOneWidget);
      // It is in the Quotations row, left of its icon.
      expect(
          t.getTopLeft(_activeBar).dx,
          lessThan(
              t.getTopLeft(find.byIcon(Icons.request_quote_outlined)).dx));
      expect(
          (t.getCenter(_activeBar).dy - t.getCenter(find.text('Quotations')).dy)
              .abs(),
          lessThan(2));
      expect(_barColor(t), AppColors.gold500);

      consoleBrightness.value = true;
      addTearDown(() => consoleBrightness.value = false);
      await t.pumpWidget(_sidebar(selected: 1));
      expect(_activeBar, findsOneWidget);
      expect(_barColor(t), ConsoleDark.gold500);
    });
  });

  group('the shared table header', () {
    setUp(resetTableMemory);

    testWidgets('paints on the page ground with secondary type, and the '
        'select-all box wears the theme, not white', (t) async {
      t.view.physicalSize = const Size(1280, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      await t.pumpWidget(_table());

      final band = _headerBand(t);
      expect(band.color, AppColors.mist);
      expect(band.border!.bottom.color, AppColors.lineStrong);
      expect(t.widget<Text>(find.text('Customer')).style!.color,
          AppColors.textPrimary);
      // The sort arrow of the ordering column, in the heading ink.
      expect(t.widget<Icon>(find.byIcon(Icons.arrow_upward)).color,
          AppColors.ink800);
      // The first checkbox is the header's select-all.
      final selectAll = t.widget<Checkbox>(find.byType(Checkbox).first);
      expect(selectAll.side, isNull);
      expect(selectAll.activeColor, isNull);
      expect(selectAll.checkColor, isNull);
      expect(t.takeException(), isNull);
    });

    testWidgets('follows the console at night', (t) async {
      t.view.physicalSize = const Size(1280, 800);
      t.view.devicePixelRatio = 1.0;
      addTearDown(t.view.reset);
      consoleBrightness.value = true;
      addTearDown(() => consoleBrightness.value = false);
      await t.pumpWidget(_table());

      final band = _headerBand(t);
      expect(band.color, ConsoleDark.mist);
      expect(band.border!.bottom.color, ConsoleDark.lineStrong);
      expect(t.widget<Text>(find.text('Customer')).style!.color,
          ConsoleDark.textPrimary);
      expect(t.widget<Icon>(find.byIcon(Icons.arrow_upward)).color,
          ConsoleDark.ink800);
    });
  });
}
