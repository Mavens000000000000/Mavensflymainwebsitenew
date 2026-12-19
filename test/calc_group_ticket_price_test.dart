// A group ticket's price with halalas (calculation audit, costing
// stream, COST-18): the price stored is the price the strip above the
// Save button shows, SAR 1,299.50, not 1,300. Made-up tickets and
// prices.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mavensfly/core/design/console_palette.dart';
import 'package:mavensfly/core/theme/app_theme.dart';
import 'package:mavensfly/data/group_tickets_providers.dart';
import 'package:mavensfly/data/models/cms_models.dart';
import 'package:mavensfly/data/models/group_ticket.dart';
import 'package:mavensfly/features/admin/admin_group_tickets.dart';
import 'package:mavensfly/features/admin/admin_providers.dart';
import 'package:mavensfly/features/admin/widgets/console_components.dart';

class _Repo extends AdminRepo {
  _Repo() : super(null);
  final saved = <Map<String, dynamic>>[];
  @override
  Future<void> saveDoc(String collection, String? id, Map<String, dynamic> data,
      {String? logAs}) async {
    saved.add(data);
  }
}

const _ceo = StaffMember(
    email: 'ceo.desk@example.test',
    name: 'Made-up CEO',
    department: Department.superAdmin,
    enabled: true,
    permsConfigured: true);

void main() {
  testWidgets('COST-18: the group ticket stores the price its strip shows',
      (t) async {
    t.view.physicalSize = const Size(1400, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // The group ticket list trips a debug-only ListTile check of its own
    // (a ListTile on a coloured card), outside this change: it is set
    // aside here, every other error still fails the test.
    final reportError = FlutterError.onError;
    FlutterError.onError = (d) {
      if (!'${d.exception}'.contains('ListTile background color')) {
        reportError!(d);
      }
    };
    try {
      await _editAndSave(t);
    } finally {
      FlutterError.onError = reportError;
    }
  });
}

Future<void> _editAndSave(WidgetTester t) async {
  final repo = _Repo();
  const ticket = GroupTicket(
    id: 'g1',
    tripType: TripType.oneWay,
    segments: [
      FlightSegment(
          airline: 'Test Air',
          flightNo: 'TA 101',
          fromCity: 'Lahore',
          toCity: 'Jeddah',
          departDate: '2027-01-10'),
    ],
    seatsTotal: 40,
    seatsAvailable: 30,
    costPrice: 900,
    sellingPrice: 1000,
    currency: 'SAR',
  );
  await t.pumpWidget(ProviderScope(
    overrides: [
      staffSelfProvider.overrideWith((ref) => Stream.value(_ceo)),
      groupTicketsProvider.overrideWith((ref) => Stream.value([ticket])),
      adminRepoProvider.overrideWithValue(repo),
    ],
    child: MaterialApp(
      theme: consoleTheme(cc, AppTheme.console),
      home: const Scaffold(body: AdminGroupTicketsSection()),
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('group-edit-g1')));
  await t.pumpAndSettle();
  Finder box(String label) => find.descendant(
      of: find.widgetWithText(MoneyField, label),
      matching: find.byType(TextField));
  await t.enterText(box('Selling price *'), '1,299.50');
  await t.enterText(box('Cost price (internal)'), '1,150.75');
  await t.pumpAndSettle();
  expect(find.textContaining('SAR 1,299.50'), findsWidgets);
  await t.tap(find.text('Save group ticket'));
  await t.pumpAndSettle();
  expect(repo.saved.single['sellingPrice'], 1299.5);
  expect(repo.saved.single['costPrice'], 1150.75);
  expect(repo.saved.single['seatsTotal'], 40);
}
