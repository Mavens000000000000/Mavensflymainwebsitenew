// The Accounts side of a sale: confirmed bookings with no invoice wait
// in the Posting Center, with what they are worth and who sold them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/admin/booking_providers.dart';
import 'package:mavensfly/features/admin/posting_waiting_bookings.dart';

import 'booking_lens_test.dart' show b;

void main() {
  Future<void> pump(WidgetTester t, List bookings) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(
        overrides: [
          myBookingsProvider.overrideWithValue(List.from(bookings)),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: SingleChildScrollView(child: WaitingBookingsPanel())))));
    await t.pump();
  }

  testWidgets('bookings without an invoice wait, each with a Post button',
      (t) async {
    await pump(t, [
      b(number: 'BK-1', invoice: ''),
      b(number: 'BK-2', invoice: ''),
      b(number: 'BK-3'),
    ]);
    expect(find.text('2 waiting'), findsOneWidget);
    expect(find.byKey(const ValueKey('waiting-post-BK-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('waiting-post-BK-2')), findsOneWidget);
    // Already invoiced: not offered again.
    expect(find.byKey(const ValueKey('waiting-post-BK-3')), findsNothing);
  });

  testWidgets('nothing waiting says where a sale is entered', (t) async {
    await pump(t, [b(number: 'BK-3')]);
    expect(find.text('0 waiting'), findsOneWidget);
    expect(find.byKey(const ValueKey('waiting-empty')), findsOneWidget);
  });
}
