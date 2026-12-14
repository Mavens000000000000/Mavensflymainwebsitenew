import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/quotation_agents.dart';
import 'package:mavensfly/features/admin/quotation/new_agent_dialog.dart';
import 'package:mavensfly/features/admin/widgets/file_viewer.dart';

// A 1x1 transparent PNG.
final _png = base64.decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
    '60e6kgAAAABJRU5ErkJggg==');

Future<void> _host(WidgetTester t, Future<void> Function(BuildContext) open) async {
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (c) => TextButton(
                  onPressed: () => open(c), child: const Text('go'))))));
  await t.tap(find.text('go'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('the customer popup asks for the customer and hands back the '
      'account', (t) async {
    QuotationAgent? made;
    Map<String, String>? sent;
    await _host(t, (c) async {
      made = await showNewAgentDialog(c,
          prefillName: 'Azam Ali',
          customer: true,
          create: (
              {required name,
              phone = '',
              email = '',
              city = '',
              company = ''}) async {
            sent = {'name': name, 'phone': phone, 'cnic': company};
            return QuotationAgent(id: 'c1', name: name, phone: phone);
          });
    });
    expect(find.text('New customer account'), findsOneWidget);
    expect(find.text('Customer name *'), findsOneWidget);
    expect(find.text('CNIC / passport no.'), findsOneWidget);
    expect(find.text('Agency / company'), findsNothing);
    await t.enterText(
        find.byKey(const ValueKey('new-agent-phone')), '0333-4445556');
    await t.tap(find.byKey(const ValueKey('new-agent-save')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(sent, {'name': 'Azam Ali', 'phone': '0333-4445556', 'cnic': ''});
    expect(made?.id, 'c1');
  });

  testWidgets('a customer needs a name', (t) async {
    await _host(t, (c) => showNewAgentDialog(c, customer: true));
    await t.tap(find.byKey(const ValueKey('new-agent-save')));
    await t.pump();
    expect(find.text("Write the customer's name."), findsOneWidget);
  });

  testWidgets('a picture opens in the viewer with zoom, download and close',
      (t) async {
    await _host(
        t,
        (c) => showFileViewer(c,
            name: 'umrah-poster.png',
            bytes: Uint8List.fromList(_png),
            mime: 'image/png'));
    expect(find.byKey(const ValueKey('file-viewer')), findsOneWidget);
    expect(find.text('umrah-poster.png'), findsOneWidget);
    expect(find.byKey(const ValueKey('file-viewer-image')), findsOneWidget);
    expect(find.byType(Scrollbar), findsWidgets);
    expect(find.text('100%'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('file-viewer-zoom-in')));
    await t.pump();
    expect(find.text('125%'), findsOneWidget);
    expect(find.byKey(const ValueKey('file-viewer-download')), findsOneWidget);
    expect(find.byKey(const ValueKey('file-viewer-new-tab')), findsNothing);
    await t.tap(find.byKey(const ValueKey('file-viewer-close')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('file-viewer')), findsNothing);
  });
}
