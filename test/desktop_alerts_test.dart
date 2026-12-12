import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/notifications.dart';
import 'package:mavensfly/features/admin/desktop_alerts.dart';
import 'package:mavensfly/features/admin/desktop_alerts_toggle.dart';
import 'package:mavensfly/features/admin/portal/launch_shortcut.dart';

AppNotification _n(String id, String event,
        {String by = 'sales@x', List<String> readBy = const []}) =>
    AppNotification(
        id: id,
        title: 'T $id',
        body: 'B',
        type: event.split('.').first,
        event: event,
        byEmail: by,
        readBy: readBy);

void main() {
  test('alerts once for new action items, never for what was already there',
      () {
    final shown = <String>[];
    final a = DesktopAlerts(
        show: (t, b, {tag = ''}) => shown.add(tag), muted: () => false);
    a.offer([_n('old', 'payment.submitted')], 'me@x');
    expect(shown, isEmpty);
    final next = [
      _n('p', 'payment.submitted'),
      _n('b', 'booking.deadline'),
      _n('l', 'lead.status'),
      _n('mine', 'payment.submitted', by: 'me@x'),
      _n('read', 'booking.deadline', readBy: ['me@x']),
      _n('old', 'payment.submitted'),
    ];
    a.offer(next, 'me@x');
    a.offer(next, 'me@x');
    expect(shown, ['p', 'b']);
  });

  test('muted shows nothing', () {
    final shown = <String>[];
    final a = DesktopAlerts(
        show: (t, b, {tag = ''}) => shown.add(tag), muted: () => true);
    a.offer(const [], 'me@x');
    a.offer([_n('p', 'payment.submitted')], 'me@x');
    expect(shown, isEmpty);
  });

  test('shortcuts open the right screen for the login', () {
    captureLaunchShortcut(Uri.parse('https://x/admin?open=posting'));
    expect(takeLaunchShortcut(), 'posting');
    expect(takeLaunchShortcut(), '', reason: 'once');
    expect(shortcutSection('posting', ['Dashboard', 'Posting Center']),
        'Posting Center');
    expect(shortcutSection('posting', ['Dashboard', 'Import & Posting']),
        'Import & Posting');
    expect(shortcutSection('invoices', ['Dashboard']), isNull);
    expect(shortcutSection('new-quotation', ['Quotations']), 'Quotations');
    expect(shortcutSection('anything', ['Quotations']), isNull);
  });

  testWidgets('the toggle asks the browser, and says when it is blocked',
      (t) async {
    var asked = 0;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DesktopAlertsToggle(
      permission: () => 'default',
      ask: () async {
        asked++;
        return 'denied';
      },
    ))));
    await t.tap(find.byKey(const ValueKey('desktop-alerts-toggle')));
    await t.pump();
    expect(asked, 1);
    expect(find.textContaining('has blocked notifications'), findsOneWidget);
  });
}
