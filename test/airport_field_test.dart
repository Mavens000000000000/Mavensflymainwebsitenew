import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/data/airports.dart';
import 'package:mavensfly/data/invoice_service_lines.dart';
import 'package:mavensfly/features/admin/widgets/airport_field.dart';

const _all = [
  Airport('LHE', 'Lahore', 'Allama Iqbal Intl', 'PK'),
  Airport('ISB', 'Islamabad', 'Islamabad Intl', 'PK'),
  Airport('JED', 'Jeddah', 'King Abdulaziz Intl', 'SA'),
];

void main() {
  test('a picked airport prints city first, code in brackets', () {
    expect(airportLabel('LHE Lahore'), 'Lahore (LHE)');
    expect(airportLabel('Lahore (LHE)'), 'Lahore (LHE)');
    expect(airportLabel('Lahore'), 'Lahore');
  });

  test('the airports the desk sells come first', () {
    const all = [
      Airport('GPS', 'Isla Baltra', 'Seymour', 'EC'),
      Airport('ISB', 'Islamabad', 'Islamabad Intl', 'PK'),
    ];
    expect(matchingAirports(all, 'isl').first.code, 'ISB');
    // An exact code still wins.
    expect(matchingAirports(all, 'gps').first.code, 'GPS');
  });

  test('the bundled list names an airport by the city the desk uses', () {
    final all = parseAirports('ISB|Attock|Islamabad International Airport|PK\n'
        'GPS|Isla Baltra|Seymour Airport|EC');
    expect(all.first.city, 'Islamabad');
    expect(matchingAirports(all, 'isl').first.code, 'ISB');
  });

  test('only a three-letter code that is no airport is a problem', () {
    expect(airportProblem(_all, 'ISV'), 'No airport has the code ISV');
    expect(airportProblem(_all, 'isb'), isNull);
    expect(airportProblem(_all, 'Jed'), isNull);
    expect(airportProblem(_all, 'Lahore'), isNull);
    expect(airportProblem(_all, ''), isNull);
    expect(airportProblem(const [], 'ISV'), isNull);
  });

  testWidgets('typing lists the airports, a tap fills the box, a wrong code '
      'is flagged', (t) async {
    final c = TextEditingController();
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: AirportField(
                controller: c, label: 'From *', fieldKey: 'f', airports: _all))));
    await t.enterText(find.byKey(const ValueKey('f')), 'isl');
    await t.pump();
    expect(find.text('Islamabad, PK'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('f-ISB')));
    await t.pump();
    expect(c.text, 'Islamabad (ISB)');
    expect(find.byKey(const ValueKey('f-ISB')), findsNothing);
    await t.enterText(find.byKey(const ValueKey('f')), 'ISV');
    await t.pump();
    expect(find.text('No airport has the code ISV'), findsOneWidget);
  });
}
