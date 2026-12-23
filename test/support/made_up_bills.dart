/// Vendor bills in memory, for the windows that list them: Service
/// Costing's "Costing report" and "Vendor bills sheet", and the bills a
/// booking's cost can be linked to. They load from
/// [bookingCostsApiProvider], whose real one signs in to Firebase, which
/// no test has:
///
///     bookingCostsApiProvider.overrideWithValue(const MadeUpCosts()),
///
/// The bills have the shape the server sends (functions/booking-costs.js,
/// billRow): a bill posted for an invoice belongs to that invoice whole
/// and carries its facts, a bill of no invoice carries none. Newest
/// first, as the server sorts them. Made-up vendors, customers and
/// passengers only.
library;

import 'package:mavensfly/data/booking_costs.dart';
import 'package:mavensfly/data/models/finance_models.dart' show CostLine;

const kMadeUpBills = <VendorBill>[
  // The cost of an invoice line, in riyals, for three passengers.
  VendorBill({
    'id': 'b1',
    'refNo': 'MF-INV-261219-0001-COST-1',
    'date': '2026-12-19',
    'vendorId': 'v1',
    'vendorName': 'ZZ Makkah Towers Hotel',
    'service': 'hotels',
    'invoiceNumber': 'MF-INV-261219-0001',
    'accountName': 'ZZ Ahmed Test',
    'accountType': 'b2c',
    'sellingPkr': 100000,
    'invoiceTotalPkr': 150000,
    'serviceTitle': 'Hotel Makkah · 3 nights quad',
    'passengers': 'ZZ Traveller One, ZZ Traveller Two, ZZ Traveller Three',
    'currency': 'SAR',
    'amountFx': 1410,
    'fxRate': 77,
    'amountPkr': 108570,
    'allocatedPkr': 108570,
    'remainingPkr': 0,
    'posted': true,
    'status': 'Fully allocated',
    'description': 'Cost of invoice MF-INV-261219-0001 — Line 1: Hotel '
        'Makkah · 3 nights quad — ZZ Makkah Towers Hotel',
    'allocations': [
      {'booking': 'invoice MF-INV-261219-0001', 'amountPkr': 108570},
    ],
  }),
  // The same cost entered a second time and reversed: the sheet keeps it
  // with its status, the report leaves it out.
  VendorBill({
    'id': 'b2',
    'refNo': 'MF-INV-261219-0001-COST-2',
    'date': '2026-12-19',
    'vendorId': 'v1',
    'vendorName': 'ZZ Makkah Towers Hotel',
    'service': 'hotels',
    'invoiceNumber': 'MF-INV-261219-0001',
    'accountName': 'ZZ Ahmed Test',
    'accountType': 'b2c',
    'sellingPkr': 100000,
    'invoiceTotalPkr': 150000,
    'serviceTitle': 'Hotel Makkah · 3 nights quad',
    'passengers': 'ZZ Traveller One, ZZ Traveller Two, ZZ Traveller Three',
    'currency': 'SAR',
    'amountFx': 1410,
    'fxRate': 77,
    'amountPkr': 108570,
    'allocatedPkr': 108570,
    'remainingPkr': 0,
    'posted': true,
    'status': 'Reversed',
    'description': 'Cost of invoice MF-INV-261219-0001 — Line 1: Hotel '
        'Makkah · 3 nights quad — ZZ Makkah Towers Hotel',
    'allocations': [
      {'booking': 'invoice MF-INV-261219-0001', 'amountPkr': 108570},
    ],
  }),
  // Another vendor, nothing allocated yet.
  VendorBill({
    'id': 'T3',
    'refNo': 'ZZ-SV-1204',
    'date': '2026-12-18',
    'vendorId': 'v2',
    'vendorName': 'ZZ Saudia Consolidator',
    'service': 'ticketing',
    'amountPkr': 176000,
    'allocatedPkr': 0,
    'remainingPkr': 176000,
    'posted': true,
    'status': 'Unallocated',
    'description': 'LHE-JED return · 2 seats',
    'allocations': <Object?>[],
  }),
  // A hotel's own bills, given to a booking: one whole, one in part.
  VendorBill({
    'id': 'T2',
    'refNo': 'ZZ-MKH-78',
    'date': '2026-12-12',
    'vendorId': 'v1',
    'vendorName': 'ZZ Makkah Towers Hotel',
    'service': 'hotels',
    'amountPkr': 5000,
    'allocatedPkr': 5000,
    'remainingPkr': 0,
    'posted': true,
    'status': 'Fully allocated',
    'description': 'Late check-out',
    'allocations': [
      {'booking': 'MF-BKG-261210-0009', 'amountPkr': 5000},
    ],
  }),
  VendorBill({
    'id': 'T1',
    'refNo': 'ZZ-MKH-77',
    'date': '2026-12-10',
    'vendorId': 'v1',
    'vendorName': 'ZZ Makkah Towers Hotel',
    'service': 'hotels',
    'amountPkr': 100000,
    'allocatedPkr': 60000,
    'remainingPkr': 40000,
    'posted': true,
    'status': 'Partially allocated',
    'description': 'Hotel Makkah · 3 nights quad · SAR 470 per person',
    'allocations': [
      {'booking': 'MF-BKG-261210-0009', 'amountPkr': 60000},
    ],
  }),
];

/// What a booking cost us, without a server: [kMadeUpBills] and no cost
/// entered on any booking. Nothing is written anywhere.
class MadeUpCosts implements BookingCostsApi {
  const MadeUpCosts();

  @override
  Future<Map<String, BookingCosts>> all() async => const {};

  @override
  Future<List<VendorBill>> billTrail(
          {String vendorId = '', bool open = false}) async =>
      [
        for (final v in kMadeUpBills)
          if ((vendorId.isEmpty || v.vendorId == vendorId) &&
              (!open || v.remainingPkr > 0))
            v,
      ];

  @override
  Future<List<VendorBill>> vendorBills(String vendorId) =>
      billTrail(vendorId: vendorId);

  @override
  Future<void> setComponentCost(String number, String componentId, num pkr,
      {({String currency, String amount, String rate})? fx,
      String vendorId = '',
      String vendorName = ''}) async {}
  @override
  Future<void> linkBill(
      String number, String componentId, String txnId, num amountPkr,
      {String reason = ''}) async {}
  @override
  Future<void> unlinkBill(
      String number, String componentId, String reason) async {}
  @override
  Future<void> addOther(String number, CostLine line) async {}
  @override
  Future<void> removeOther(String number, CostLine line) async {}
}
