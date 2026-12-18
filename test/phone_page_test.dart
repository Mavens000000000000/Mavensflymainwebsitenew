import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/scroll/chained_scroll.dart';
import 'package:mavensfly/features/admin/widgets/admin_responsive.dart';
import 'package:mavensfly/features/admin/widgets/admin_ui.dart';

Widget _page(double header) => MaterialApp(
      scrollBehavior: const ChainedScrollBehavior(),
      home: Scaffold(
        body: TablePageColumn(children: [
          SizedBox(height: header, child: const Text('header')),
          Expanded(
            child: ListView(key: const ValueKey('list'), children: [
              for (var i = 0; i < 40; i++)
                SizedBox(height: 50, child: Text('row $i')),
            ]),
          ),
          const SizedBox(height: 30, child: Text('footer')),
        ]),
      ),
    );

void _size(WidgetTester t, double w, double h) {
  t.view.physicalSize = Size(w, h);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  for (final (w, h) in const [
    (320.0, 568.0),
    (360.0, 640.0),
    (390.0, 844.0),
    // The same phone on its side.
    (844.0, 390.0),
  ]) {
    testWidgets('$w x $h: a header taller than the screen scrolls away and '
        'the list takes the screen', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_page(h + 200));
      expect(t.takeException(), isNull);
      // Nothing of the list is on screen yet, and a pinned header would
      // have left it that way for good.
      expect(find.text('row 0').hitTestable(), findsNothing);
      for (var i = 0; i < 24; i++) {
        await t.dragFrom(Offset(w / 2, h * 0.7), Offset(0, -h * 0.5));
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
      final list = t.getRect(find.byKey(const ValueKey('list')));
      expect(list.top, lessThan(40), reason: 'the header has left');
      expect(list.height, h - 30, reason: 'all but the footer');
      expect(find.text('footer').hitTestable(), findsOneWidget);
      expect(find.text('row 39').hitTestable(), findsOneWidget,
          reason: 'the same drags went on into the rows');
      // And all the way back.
      for (var i = 0; i < 40; i++) {
        await t.dragFrom(Offset(w / 2, h * 0.3), Offset(0, h * 0.5));
        await t.pumpAndSettle();
      }
      expect(t.getTopLeft(find.text('header')).dy, 0);
    });

    testWidgets('$w x $h: a short header leaves the list the rest', (t) async {
      _size(t, w, h);
      await t.pumpWidget(_page(80));
      final list = t.getRect(find.byKey(const ValueKey('list')));
      expect(list.top, 80);
      expect(find.text('row 0').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('on a desktop it is the same Column as before', (t) async {
    _size(t, 1280, 1000);
    await t.pumpWidget(_page(300));
    await t.drag(find.text('header'), const Offset(0, -200));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('header')).dy, 0, reason: 'pinned');
    expect(t.getRect(find.byKey(const ValueKey('list'))).bottom, 970);
  });

  // The screen that "got stuck": on a laptop the pinned header took
  // the page and the wheel above the list moved nothing.
  testWidgets('on a short laptop screen the header scrolls away',
      (t) async {
    _size(t, 1366, 768);
    await t.pumpWidget(_page(600));
    await t.drag(find.text('header'), const Offset(0, -200));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('header')).dy, lessThan(0));
  });

  testWidgets('row actions: icons on a desktop, one menu on a phone',
      (t) async {
    var ran = '';
    Widget app() => MaterialApp(
          home: Scaffold(
            body: RowActions([
              RowAction('Edit', Icons.edit_outlined, () => ran = 'edit',
                  id: 'a-edit'),
              RowAction('Delete', Icons.delete_outline, () => ran = 'delete',
                  id: 'a-delete'),
            ]),
          ),
        );
    _size(t, 1280, 800);
    await t.pumpWidget(app());
    await t.tap(find.byKey(const ValueKey('a-edit')));
    expect(ran, 'edit');
    expect(find.byType(PopupMenuButton<int>), findsNothing);

    _size(t, 390, 844);
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('a-edit')), findsNothing);
    await t.tap(find.byType(PopupMenuButton<int>));
    await t.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('a-delete')));
    await t.pumpAndSettle();
    expect(ran, 'delete');
    // Big enough for a finger.
    expect(t.getSize(find.byType(PopupMenuButton<int>)).height,
        greaterThanOrEqualTo(44));
  });
}
