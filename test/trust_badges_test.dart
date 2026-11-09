import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/features/home/trust_badges_section.dart';

/// The five homepage trust badges (owner order 2026-11-10): the section
/// renders all five with the owner's wording verbatim, at desktop and
/// phone widths, with no overflow.
void main() {
  test('all five badge logos resolve from the asset bundle', () async {
    // Guards the pubspec directory include: a missing asset would
    // silently render as an empty box via the card's errorBuilder.
    for (final asset in [
      'assets/images/trust/iata.png',
      'assets/images/trust/secp.png',
      'assets/images/trust/dts.png',
      'assets/airlines/er.png',
      'assets/airlines/pk.png',
    ]) {
      final data = await rootBundle.load(asset);
      expect(data.lengthInBytes, greaterThan(0), reason: asset);
    }
  });

  Future<void> pumpBadges(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    // In production the section lives inside the homepage's scrollable
    // Column, so the harness must scroll too — a bare Scaffold would
    // report a bottom overflow for any section taller than the
    // viewport, which is not a bug.
    await tester.pumpWidget(
      const MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(child: TrustBadgesSection()))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets('all five badges render with verbatim text (desktop)',
      (tester) async {
    await pumpBadges(tester, const Size(1440, 900));
    for (final name in ['IATA', 'SECP', 'DTS', 'Serene Air PSA', 'PIA PSA']) {
      expect(find.text(name), findsOneWidget, reason: 'missing badge: $name');
    }
    expect(
      find.text(
          'Officially authorized by IATA for reliable and trusted travel services'),
      findsOneWidget,
    );
    expect(
      find.text(
          'Authorized by SECP Security & Exchange Commission of Pakistan.'),
      findsOneWidget,
    );
    expect(find.text('Authorized by DTS Department of Tourist Services.'),
        findsOneWidget);
    expect(
      find.text('Authorized by Serene Air PSA for seamless travel services.'),
      findsOneWidget,
    );
    expect(find.text('Authorized by PIA PSA Pakistan International Airlines'),
        findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('badges stack without overflow on a phone (390px)',
      (tester) async {
    await pumpBadges(tester, const Size(390, 844));
    for (final name in ['IATA', 'SECP', 'DTS', 'Serene Air PSA', 'PIA PSA']) {
      expect(find.text(name), findsOneWidget, reason: 'missing badge: $name');
    }
    // No overflow at phone width: a right-overflow is a real bug at
    // any width; bottom overflow cannot occur inside the scroll view.
    final error = tester.takeException();
    expect(
      error == null || !error.toString().contains('overflowed'),
      isTrue,
      reason: 'overflow at 390px: $error',
    );
  });
}
