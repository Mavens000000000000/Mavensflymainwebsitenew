// The shared panel and the rows inside it (console polish audit,
// 22 Dec 2026).
//
// Eight screens put a ListTile straight inside an AdminPanel (Group
// Tickets, User Management, Google Sheets, Visas, the booking calendar,
// Packages, Website Content, Marketing Pages). A ListTile paints its
// hover and pressed ink on the nearest Material, and the panel is a
// coloured Container above that Material, so the ink was painted
// underneath the panel's white and never showed: a row looked dead
// under the pointer. Flutter reports exactly this in debug mode
// ("ListTile background color or ink splashes may be invisible").
// The panel now carries its own transparent Material, so every row in
// every panel shows its feedback, and the report is gone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

void main() {
  testWidgets('a ListTile straight inside an AdminPanel paints its ink '
      'on a Material above the panel colour', (t) async {
    final reports = <String>[];
    final onError = FlutterError.onError;
    FlutterError.onError = (d) => reports.add(d.exceptionAsString());
    addTearDown(() => FlutterError.onError = onError);

    await t.pumpWidget(MaterialApp(
      theme: AppTheme.console,
      home: Scaffold(
        body: AdminPanel(
          child: ListTile(
            title: const Text('ZZ Air · Lahore – Jeddah'),
            onTap: () {},
          ),
        ),
      ),
    ));
    await t.pump();
    FlutterError.onError = onError;

    expect(
        reports.where((r) => r.contains('ink splashes may be invisible')),
        isEmpty,
        reason: 'the row\'s hover and pressed feedback must be visible');
    expect(reports, isEmpty);

    // The Material the tile paints on sits inside the panel.
    final tile = find.byType(ListTile);
    final material = find.ancestor(
        of: tile, matching: find.byType(Material));
    expect(material, findsWidgets);
    expect(
        find.descendant(
            of: find.byType(AdminPanel), matching: material.first),
        findsOneWidget,
        reason: 'the nearest Material above the tile is the panel\'s own');
  });

  testWidgets('the panel keeps its padding and still holds plain content',
      (t) async {
    await t.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: AdminPanel(
          padding: EdgeInsets.all(12),
          child: Text('ZZ content'),
        ),
      ),
    ));
    final panel = t.getRect(find.byType(AdminPanel));
    final text = t.getRect(find.text('ZZ content'));
    // The padding, inside the panel's 1 px border.
    expect(text.left - panel.left, 13);
    expect(text.top - panel.top, 13);
    expect(t.takeException(), isNull);
  });
}
