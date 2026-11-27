// "MavensFLY — quotation NATIVE engine, Batch 5", server-side tests.
//
// Batch 5 (web-native programme): migration tooling + dry-run
// (PLAN.md §3). The engine (functions/quotation-migrate.js) reads a
// sheet EXPORT (row objects keyed by the S1-documented headers —
// never a live sheet connection) and transforms it into the native
// shapes. Dry-run by default; apply writes only to a test namespace
// (production hard-refused). Fixtures below are SYNTHETIC, built
// from the documented column shapes (S1-WORKBOOK-TABS.md) — never
// real customer data, never real rates.
//
// Covers:
//  1. CSV parser (quotes, commas, newlines, CRLF) + value parsers.
//  2. Clean migration: masters (Dart row keys), types, lists,
//     settings, quotations + lines, bookings + services, vouchers,
//     agents merge, audit era flag, rate log, counters, gaps doc.
//  3. TEST-flag handling (quotations, master fixtures, agents).
//  4. Duplicate detection: booking id in both tabs -> BLOCKED;
//     duplicate quotation number -> conflict, first row wins.
//  5. Gap handling: documented dispositions, deleted tombstone,
//     new gap UNEXPLAINED, unresolved full number reported.
//  6. Counter seeding: next native issue = sheet's Next (proven
//     with the Batch 1 issuer); seeded counter never re-issues a
//     migrated number; never lowered on re-apply.
//  7. Idempotency: apply twice -> identical doc counts.
//  8. Dry-run writes nothing; production targets refused.
//  9. Money: Net PKR sum gate; payments[] empty + aggregates;
//     PAYMENTS-rows surprise mapped + flagged; never invented.
// 10. Data JSON: parsed -> sheetSnapshot; broken -> raw + conflict.
// 11. Native docs are never clobbered by apply.
// 12. Report renders with the §3 gates + conflicts.
//
// No network, no token anywhere. All figures are TEST values.

import { createRequire } from 'node:module';
import { memDb } from './mem-db.mjs';

const require = createRequire(import.meta.url);
const {
  parseCsv, csvToRows, parseNum, parseBool, parseDay, parseTimestamp,
  buildMigration, applyMigration, assertTestTarget, renderReport,
} = require('../../functions/quotation-migrate.js');
const { nextMflyNumber } = require('../../functions/quotation-native.js');

let pass = 0;
let fail = 0;
function check(name, cond, extra = '') {
  if (cond) {
    pass++;
    console.log(`  ok — ${name}`);
  } else {
    fail++;
    console.log(`  FAIL — ${name} ${extra}`);
  }
}

const NOW = new Date('2026-11-26T10:00:00Z'); // 15:00 PKT, 26 Nov 2026

/* ── 1. Parsers ─────────────────────────────────────────────────── */
{
  const rows = parseCsv('a,b,c\r\n"1, one","say ""hi""","line1\nline2"\r\n3,4,5\n');
  check('csv: quoted commas/quotes/newlines/CRLF',
    rows.length === 3 && rows[1][0] === '1, one' &&
    rows[1][1] === 'say "hi"' && rows[1][2] === 'line1\nline2');
  const { headers, rows: objs } = csvToRows('Quotation No,Net PKR\nMFLY-UMR-2026-0001,"1,234"');
  check('csvToRows: header-keyed objects',
    headers[0] === 'Quotation No' && objs[0]['Net PKR'] === '1,234');
  check('parseNum: commas + blank + junk',
    parseNum('1,234.5').value === 1234.5 && parseNum('').value === null &&
    parseNum('abc').ok === false);
  check('parseBool: TRUE/FALSE/Yes/blank/unknown',
    parseBool('TRUE') === true && parseBool('FALSE') === false &&
    parseBool('Yes') === true && parseBool('') === null &&
    parseBool('maybe') === null);
  check('parseDay: ISO + en_US + text month',
    parseDay('2026-11-10') === '2026-11-10' &&
    parseDay('11/10/2026') === '2026-11-10' &&
    parseDay('10 Nov 2026') === '2026-11-10' &&
    parseDay('not a date') === null);
  check('parseTimestamp: PKT wall-clock -> UTC ISO; date-only stays',
    parseTimestamp('11/10/2026 19:33:54') === '2026-11-10T14:33:54.000Z' &&
    parseTimestamp('2026-11-10') === '2026-11-10');
}

/* ── Synthetic export (documented column shapes, TEST values) ──── */
function fixtureTabs() {
  return {
    'HOTEL MASTER': [
      { 'Hotel Name': 'Fixture Hotel Alpha', 'City': 'Makkah', 'Stars': '3',
        'Meters from Haram': '500', 'Room Type': 'Double-Twin',
        'B2B Rate': '100', 'B2C Rate': '115', 'Currency': 'SAR',
        'Rate Basis': 'Per Person', 'B2B Child Rate': '50',
        'B2B Infant Rate': '0', 'B2C Child Rate': '60',
        'B2C Infant Rate': '0', 'Child Pricing': 'Own rate',
        'Infant Pricing': 'Free', 'Meal Plan': 'Room Only',
        'Season': 'Test season', 'Valid From': '2026-01-01',
        'Valid To': '2026-12-31', 'Notes': 'fixture', 'Active': 'TRUE',
        'Extra Bed Rate': '25' },
      { 'Hotel Name': 'TEST — Fixture Hotel', 'City': 'Madinah',
        'Stars': '4', 'Meters from Haram': '300', 'Room Type': 'Quad',
        'B2B Rate': '80', 'B2C Rate': '90', 'Currency': 'SAR',
        'Rate Basis': 'Per Person', 'B2B Child Rate': '',
        'B2B Infant Rate': '', 'B2C Child Rate': '', 'B2C Infant Rate': '',
        'Child Pricing': 'Same as adult', 'Infant Pricing': 'Same as adult',
        'Meal Plan': '', 'Season': '', 'Valid From': '', 'Valid To': '',
        'Notes': 'V3 fixture', 'Active': 'TRUE', 'Extra Bed Rate': '' },
    ],
    'VISA MASTER': [
      { 'Visa Name': 'Umrah Visa 15 Days', 'Visa Type': 'Umrah',
        'Duration (days)': '15', 'BRN Required': 'No',
        'B2B Adult Rate': '450', 'B2B Child Rate': '450',
        'B2B Infant Rate': '450', 'B2C Adult Rate': '470',
        'B2C Child Rate': '470', 'B2C Infant Rate': '470',
        'Child Pricing': 'Own rate', 'Infant Pricing': 'Own rate',
        'Currency': 'SAR', 'Valid From': '', 'Valid To': '',
        'Notes': '', 'Active': 'TRUE' },
    ],
    'TRANSPORT MASTER': [
      { 'Service Name': 'Jeddah Airport to Makkah', 'Category': 'Transport',
        'Route / Details': 'JED -> Makkah Hotel', 'Vehicle Type': 'Camry',
        'Capacity': '4', 'Rate Basis': 'Per Vehicle', 'B2B Rate': '300',
        'B2C Rate': '330', 'Currency': 'SAR', 'B2B Child Rate': '',
        'B2C Child Rate': '', 'B2C Infant Rate': '',
        'Child Pricing': 'Same as adult', 'Infant Pricing': 'Same as adult',
        'Notes': '', 'Active': 'TRUE' },
    ],
    'ZIYARAT MASTER': [
      { 'Service Name': 'Makkah Sightseeing', 'Category': 'Ziyarat',
        'Route / Details': 'Makkah Ziyarat', 'Vehicle Type': 'Hiace',
        'Capacity': '12', 'Rate Basis': 'Per Vehicle', 'B2B Rate': '200',
        'B2C Rate': '', 'Currency': 'SAR', 'B2B Child Rate': '',
        'B2C Child Rate': '', 'B2C Infant Rate': '',
        'Child Pricing': 'Same as adult', 'Infant Pricing': 'Same as adult',
        'Notes': '', 'Active': 'TRUE' },
    ],
    'SERVICE CATALOG': [
      { 'Service Name': 'Travel Insurance', 'Category': 'Insurance',
        'Section': 'Other', 'Destination': '', 'Details': 'per person',
        'Rate Basis': 'Per Person', 'B2B Adult Rate': '50',
        'B2B Child Rate': '50', 'B2B Infant Rate': '50',
        'B2C Adult Rate': '60', 'B2C Child Rate': '60',
        'B2C Infant Rate': '60', 'Child Pricing': 'Own rate',
        'Infant Pricing': 'Own rate', 'Currency': 'SAR', 'Unit': 'person',
        'Voucher Category': 'OTHER', 'Terms': '', 'Display Order': '1',
        'Notes': '', 'Active': 'TRUE', 'Service ID': 'SVC-0001' },
      { 'Service Name': 'TEST — Air Ticket — Fixture Air',
        'Category': 'Flight', 'Section': 'Other', 'Destination': '',
        'Details': 'fixture', 'Rate Basis': 'Per Person',
        'B2B Adult Rate': '1', 'B2B Child Rate': '1', 'B2B Infant Rate': '1',
        'B2C Adult Rate': '1', 'B2C Child Rate': '1', 'B2C Infant Rate': '1',
        'Child Pricing': 'Own rate', 'Infant Pricing': 'Own rate',
        'Currency': 'PKR', 'Unit': 'ticket', 'Voucher Category': 'FLIGHT',
        'Terms': '', 'Display Order': '2', 'Notes': 'keep Inactive',
        'Active': 'FALSE', 'Service ID': 'SVC-0007' },
    ],
    'QUOTATION TYPES': [
      { 'Quotation Type': 'Umrah Full Package', 'Code': 'UMR',
        'Document Title': 'UMRAH PACKAGE QUOTATION', 'Sections': 'HVTO',
        'PDF Kicker': 'Umrah Package', 'Active': 'TRUE', 'Order': '1',
        'Notes': '' },
      { 'Quotation Type': 'Hotel Quotation', 'Code': 'HTL',
        'Document Title': 'HOTEL QUOTATION', 'Sections': 'H',
        'PDF Kicker': 'Hotel Accommodation', 'Active': 'TRUE',
        'Order': '2', 'Notes': '' },
    ],
    'LISTS': [
      { 'Room Type': 'Single', 'Status': 'Draft', 'Currency': 'SAR' },
      { 'Room Type': 'Double-Twin', 'Status': 'Sent', 'Currency': 'PKR' },
      { 'Room Type': '', 'Status': 'Confirmed', 'Currency': '' },
    ],
    'COMPANY SETTINGS': [
      { 'Setting': 'Company Name', 'Value': 'MavensFLY Travel & Tours', 'Notes': '' },
      { 'Setting': 'Default ROE', 'Value': '77', 'Notes': '' },
      { 'Setting': 'Default Quotation Validity', 'Value': '3', 'Notes': '' },
      { 'Setting': 'Shared Cost Allocation', 'Value': 'Adults & children', 'Notes': '' },
      { 'Setting': 'Brand Primary Colour', 'Value': '#0F2547', 'Notes': '' },
      { 'Setting': 'Brand Accent Colour', 'Value': '#C9A961', 'Notes': '' },
      { 'Setting': 'Term 1', 'Value': 'Rates subject to availability.', 'Notes': '' },
    ],
    'SYSTEM SETTINGS': [
      { 'Setting': 'Rate Version', 'Value': 'd729b5a038', 'Notes': '' },
      { 'Setting': 'PDF Renderer Key', 'Value': 'SHOULD-NEVER-BE-COPIED', 'Notes': '' },
    ],
    'CENTRAL QUOTATION DATABASE': [
      { 'Quotation No': 'MFLY-UMR-2026-0002', 'Quotation Date': '9/12/2026',
        'Quotation Type': 'Umrah Full Package', 'Status': 'Confirmed',
        'Customer Name': 'Fixture Customer One', 'Contact': '0300-1111111',
        'WhatsApp': '0300-1111111', 'Email': 'one@example.com',
        'Nationality': 'Pakistani', 'Departure City': 'Lahore',
        'Adults': '2', 'Children': '1', 'Infants': '0', 'Total Pax': '3',
        'Travel Date': '10/6/2026', 'Return Date': '10/19/2026',
        'Days': '13', 'Hotel Nights': '12', 'Makkah Hotel(s)': 'Fixture Hotel Alpha',
        'Madinah Hotel(s)': '', 'Visa Type': 'Umrah Visa 15 Days',
        'Gross SAR': '1,000', 'ROE': '77', 'SAR in PKR': '77,000',
        'PKR Items': '0', 'Gross PKR': '77,000', 'Discount Type': 'None',
        'Discount Value': '0', 'Discount PKR': '0', 'Net PKR': '77,000',
        'Per Person PKR': '25,667', 'Payment Received': '10,000',
        'Remaining': '67,000', 'Prepared By': 'EMP-001',
        'Created At': '9/12/2026 10:00:00', 'Last Updated': '9/13/2026 11:00:00',
        'Valid Until': '9/15/2026', 'Remarks': '',
        'Data JSON': '{"fixture":"snapshot","net":77000}',
        'Client Type': 'B2C',
        'Last PDF': 'https://drive.google.com/file/d/FIXTUREFILEID123/view',
        'Staff ID': 'EMP-001', 'Staff Name': 'Fixture Staff',
        'Workspace Code': 'MFLY-Q-01', 'Source': 'workspace',
        'Central Synced At': '', 'Sync Status': 'Synced', 'Net SAR': '1,000',
        'Engine': '3.7.1', 'Adult Rate PKR': '', 'Child Rate PKR': '',
        'Infant Rate PKR': '', 'Adult Rate SAR': '', 'Child Rate SAR': '',
        'Infant Rate SAR': '', 'Adult SAR': '', 'Child SAR': '',
        'Infant SAR': '', 'Shared SAR': '', 'Allocation': 'Adults & children',
        'Agent Code': '', 'Agency Name': '', 'Packages': 'PKG-01',
        'Package Summary': '', 'DELETE': '' },
      { 'Quotation No': 'MFLY-HTL-2026-0003', 'Quotation Date': '9/14/2026',
        'Quotation Type': 'HTL', 'Status': 'Draft',
        'Customer Name': 'TEST Customer Two', 'Contact': '', 'WhatsApp': '',
        'Email': '', 'Nationality': '', 'Departure City': '',
        'Adults': '1', 'Children': '0', 'Infants': '0', 'Total Pax': '1',
        'Travel Date': '', 'Return Date': '', 'Days': '', 'Hotel Nights': '',
        'Makkah Hotel(s)': '', 'Madinah Hotel(s)': '', 'Visa Type': '',
        'Gross SAR': '0', 'ROE': '77', 'SAR in PKR': '0', 'PKR Items': '0',
        'Gross PKR': '0', 'Discount Type': 'None', 'Discount Value': '0',
        'Discount PKR': '0', 'Net PKR': '0', 'Per Person PKR': '0',
        'Payment Received': '0', 'Remaining': '0', 'Prepared By': 'ADMIN',
        'Created At': '9/14/2026 09:00:00', 'Last Updated': '9/14/2026 09:00:00',
        'Valid Until': '9/17/2026', 'Remarks': '', 'Data JSON': '{broken json',
        'Client Type': 'B2C', 'Last PDF': '', 'Staff ID': 'ADMIN',
        'Staff Name': 'Admin', 'Workspace Code': 'ADMIN', 'Source': 'ADMIN',
        'Central Synced At': '', 'Sync Status': 'Synced', 'Net SAR': '0',
        'Engine': '3.7.1', 'Adult Rate PKR': '', 'Child Rate PKR': '',
        'Infant Rate PKR': '', 'Adult Rate SAR': '', 'Child Rate SAR': '',
        'Infant Rate SAR': '', 'Adult SAR': '', 'Child SAR': '',
        'Infant SAR': '', 'Shared SAR': '', 'Allocation': '',
        'Agent Code': '', 'Agency Name': '', 'Packages': '',
        'Package Summary': '', 'DELETE': '' },
    ],
    'LINE ITEMS': [
      { 'Quotation No': 'MFLY-UMR-2026-0002', 'Quotation Date': '9/12/2026',
        'Customer': 'Fixture Customer One', 'Section': 'Hotel',
        'Category': 'Hotel', 'Item': 'Fixture Hotel Alpha', 'Details': '',
        'City': 'Makkah', 'Stars': '3', 'Meters': '500',
        'Room Type': 'Double-Twin', 'Rooms': '1', 'Persons / Qty': '3',
        'Check-in / Date': '10/6/2026', 'Check-out': '10/12/2026',
        'Nights': '6', 'Basis': 'Per Person', 'Rate': '115',
        'Currency': 'SAR', 'Total (SAR)': '690', 'Saved At': '9/12/2026 10:00:00',
        'Master Rate': '115', 'Rate Note': '', 'Original Amount': '',
        'ROE Used': '77', 'Rate (SAR)': '115', 'Pax Category': '',
        'Package': 'PKG-01', 'Package Name': 'Main package' },
      { 'Quotation No': 'MFLY-UMR-2026-0002', 'Quotation Date': '9/12/2026',
        'Customer': 'Fixture Customer One', 'Section': 'Visa',
        'Category': 'Visa', 'Item': 'Umrah Visa 15 Days', 'Details': '15 days',
        'City': '', 'Stars': '', 'Meters': '', 'Room Type': '', 'Rooms': '',
        'Persons / Qty': '2', 'Check-in / Date': '', 'Check-out': '',
        'Nights': '', 'Basis': 'Per Adult', 'Rate': '470', 'Currency': 'SAR',
        'Total (SAR)': '940', 'Saved At': '9/12/2026 10:00:00',
        'Master Rate': '450', 'Rate Note': 'Manual override (master 450)',
        'Original Amount': '', 'ROE Used': '77', 'Rate (SAR)': '470',
        'Pax Category': 'Adult', 'Package': 'PKG-01',
        'Package Name': 'Main package' },
      { 'Quotation No': 'MFLY-UMR-2026-9999', 'Quotation Date': '9/1/2026',
        'Customer': 'Orphan', 'Section': 'Hotel', 'Category': 'Hotel',
        'Item': 'Orphan Hotel', 'Details': '', 'City': 'Makkah',
        'Stars': '', 'Meters': '', 'Room Type': '', 'Rooms': '1',
        'Persons / Qty': '1', 'Check-in / Date': '', 'Check-out': '',
        'Nights': '', 'Basis': '', 'Rate': '1', 'Currency': 'SAR',
        'Total (SAR)': '1', 'Saved At': '', 'Master Rate': '',
        'Rate Note': '', 'Original Amount': '', 'ROE Used': '',
        'Rate (SAR)': '', 'Pax Category': '', 'Package': '',
        'Package Name': '' },
    ],
    'PAYMENTS': [],
    'B2C CONFIRMED BOOKINGS': [
      { 'Booking ID': 'MFLY-BKG-2026-0001', 'Quotation No': 'MFLY-UMR-2026-0002',
        'Booking Type': 'B2C', 'Booking Status': 'Confirmed',
        'Confirmation Date': '9/13/2026', 'Agent Name': '', 'Agent ID': '',
        'Customer Name': 'Fixture Customer One',
        'Customer Phone': '0300-1111111', 'Customer WhatsApp': '0300-1111111',
        'Customer Email': 'one@example.com', 'Passenger Names': 'Fixture One',
        'Adults': '2', 'Children': '1', 'Infants': '0', 'Total Pax': '3',
        'Service Type': 'Umrah', 'Hotel Name(s)': 'Fixture Hotel Alpha',
        'City': 'Makkah', 'Room Type': 'Double-Twin', 'Rooms': '1',
        'Check-in Date': '10/6/2026', 'Check-out Date': '10/12/2026',
        'Nights': '6', 'Visa Info': '', 'Transport Info': '',
        'Ziyarat Info': '', 'Flight Info': '', 'Tour Info': '',
        'Travel Date': '10/6/2026', 'Return Date': '10/19/2026',
        'Payment Status': 'Partially Paid', 'Voucher Status': '',
        'Last Voucher No': '', 'Voucher Count': '0',
        'Special Instructions': 'Fixture instructions', 'Notes': '',
        'Staff / Prepared By': 'EMP-001', 'Staff ID': 'EMP-001',
        'Workspace Code': 'MFLY-Q-01', 'Quotation Date': '9/12/2026',
        'Created Date': '9/13/2026 10:00:00', 'Last Updated': '9/13/2026 10:00:00',
        'Search Key': 'fixture', 'Reference No': 'REF-1', 'Packages': 'PKG-01',
        'Agent Code': '' },
    ],
    'B2B CONFIRMED BOOKINGS': [],
    'BOOKING SERVICES': [
      { 'Booking ID': 'MFLY-BKG-2026-0001', 'Service No': '1',
        'Quotation No': 'MFLY-UMR-2026-0002', 'Booking Type': 'B2C',
        'Category': 'Hotel', 'Service': 'Fixture Hotel Alpha', 'Details': '',
        'City': 'Makkah', 'Room Type': 'Double-Twin', 'Rooms': '1',
        'Pax / Qty': '3', 'Check-in / Date': '10/6/2026',
        'Check-out': '10/12/2026', 'Nights': '6', 'Vehicle': '',
        'Stars': '3', 'Distance': '500', 'Customer Name': 'Fixture Customer One',
        'Agent Name': '', 'Hotel Name': 'Fixture Hotel Alpha',
        'Staff Name': 'Fixture Staff', 'Booking Status': 'Confirmed',
        'Confirmation Date': '9/13/2026', 'Search Key': 'fixture',
        'Confirmation No': 'HCN-1', 'Package': 'PKG-01' },
    ],
    'VOUCHER LOG': [
      { 'Voucher No': 'MFLY-VCH-2026-0001', 'Booking ID': 'MFLY-BKG-2026-0001',
        'Quotation No': 'MFLY-UMR-2026-0002', 'Booking Type': 'B2C',
        'Scope': 'FULL', 'Document': 'UMRAH PACKAGE VOUCHER',
        'Booking Status At Issue': 'Confirmed', 'Stamp': 'APPROVED',
        'Issued By': 'ADMIN', 'Workspace': 'ADMIN',
        'Issued At': '9/14/2026 12:00:00',
        'PDF URL': 'https://drive.google.com/file/d/VOUCHERFILE1/view',
        'Voucher Status': 'Issued', 'Notes': '', 'Layout': 'Plain',
        'Reference No': 'REF-1' },
    ],
    'AGENT MASTER': [
      { 'Agent Code': 'AG-0001', 'Agency Name': 'Fixture Travels',
        'Contact Person': 'Fixture Person', 'Phone': '0300-2222222',
        'WhatsApp': '0300-2222222', 'Email': 'agent@example.com',
        'City': 'Lahore', 'Country': 'Pakistan', 'Payment Terms': '',
        'Credit Limit (PKR)': '', 'Default Markup %': '', 'Status': 'Active',
        'Registered On': '9/13/2026', 'Notes': '' },
    ],
    'AGENT REGISTER': [
      { 'Agent ID': 'AGT-0001', 'Agent Name': 'Fixture Travels (variant)',
        'Phone': '0300-2222222', 'Phone Key': '3002222222',
        'WhatsApp': '', 'Email': '', 'City': 'Lahore',
        'First Booking': '9/13/2026', 'Last Booking': '9/13/2026',
        'Bookings': '1', 'Notes': '', 'Agent Code': 'AG-0001' },
      { 'Agent ID': 'AGT-0002', 'Agent Name': 'Unmatched Agency',
        'Phone': '0300-3333333', 'Phone Key': '3003333333',
        'WhatsApp': '', 'Email': '', 'City': '', 'First Booking': '',
        'Last Booking': '', 'Bookings': '0', 'Notes': '', 'Agent Code': '' },
    ],
    'AUDIT LOG': [
      { 'Date/Time': '9/3/2026 08:38:42', 'Staff ID': 'ADMIN',
        'Staff Name': 'Admin', 'Workspace': 'ADMIN', 'Action': 'PROVISION',
        'Quotation No': '', 'Details': 'fixture provision', 'Source': 'script' },
      { 'Date/Time': '9/12/2026 10:00:00', 'Staff ID': 'EMP-001',
        'Staff Name': 'Fixture Staff', 'Workspace': 'MFLY-Q-01',
        'Action': 'CREATE', 'Quotation No': 'MFLY-UMR-2026-0002',
        'Details': 'fixture create', 'Source': 'workspace' },
    ],
    'RATE CHANGE LOG': [
      { 'Date/Time': '9/7/2026 15:22:05', 'Admin User': 'Admin',
        'Master': 'HOTEL MASTER', 'Service': 'Fixture Hotel Alpha',
        'Column': 'B2C Rate', 'Old Value': '110', 'New Value': '115',
        'Change Type': 'edit' },
    ],
    'QUOTATION NUMBER CONTROL': [
      { 'Year': '2026', 'Next Number': '4', 'Issued This Year': '3',
        'Last Issued': 'MFLY-HTL-2026-0003', 'Issued To': 'ADMIN',
        'Issued At': '9/14/2026 09:00:00', 'Series': 'Quotations' },
      { 'Year': '2026', 'Next Number': '2', 'Issued This Year': '1',
        'Last Issued': 'MFLY-BKG-2026-0001', 'Issued To': 'MFLY-Q-01',
        'Issued At': '9/13/2026 10:00:00', 'Series': 'Bookings' },
      { 'Year': '2026', 'Next Number': '2', 'Issued This Year': '1',
        'Last Issued': 'MFLY-VCH-2026-0001', 'Issued To': 'ADMIN',
        'Issued At': '9/14/2026 12:00:00', 'Series': 'Vouchers' },
    ],
    '_DELETED QUOTATIONS': [
      { 'Quotation No': 'MFLY-UMR-2026-0001', 'Deleted At': '9/15/2026 02:35:28',
        'Deleted By': 'Admin', 'Workspace Code': 'ADMIN',
        'Customer': 'TEST Deleted', 'Reason': 'Deleted by Admin' },
    ],
    '_HELPERS': [],
  };
}

/* ── 2–5. Clean migration + TEST flags + gaps ──────────────────── */
const plan = buildMigration(fixtureTabs(), { now: NOW });
const byId = (col, id) => plan.docs.find((d) => d.collection === col && d.id === id);
{
  const hotel = byId('quotationMasters', 'hotel');
  check('masters: hotel rows in workbook order with Dart keys',
    hotel && hotel.data.rows.length === 2 &&
    hotel.data.rows[0].name === 'Fixture Hotel Alpha' &&
    hotel.data.rows[0].b2cAdult === 115 &&
    hotel.data.rows[0].childInfantRule === 'Own rate' &&
    hotel.data.rows[0].extraBedRateSar === 25 &&
    hotel.data.rows[0].active === true);
  check('masters: TEST fixture flagged + forced inactive (plan §3.1)',
    hotel.data.rows[1].isTest === true && hotel.data.rows[1].active === false);
  const svc = byId('quotationMasters', 'service');
  check('masters: service keeps Service ID; SVC-0007 TEST inactive',
    svc.data.rows[0].id === 'SVC-0001' &&
    svc.data.rows[1].id === 'SVC-0007' && svc.data.rows[1].isTest === true &&
    svc.data.rows[1].active === false);
  check('settings: proven fields + sheet fingerprint recorded',
    byId('settings', 'quotation').data.roeDefault === 77 &&
    byId('settings', 'quotation').data.validityDays === 3 &&
    byId('settings', 'quotation').data.sheetRateVersion === 'd729b5a038' &&
    byId('settings', 'quotation').data.brand.navy === '#0F2547');
  check('settings: SYSTEM SETTINGS secrets never copied',
    !JSON.stringify(plan.docs).includes('SHOULD-NEVER-BE-COPIED'));
  check('settings: allocation conflict flagged, value carried',
    plan.conflicts.some((c) => c.kind === 'allocation_rule_conflict') &&
    byId('settings', 'quotation').data.allocationRule === 'Adults & children');

  const q2 = byId('quotations', 'MFLY-UMR-2026-0002');
  check('quotation: full native doc (summary + payload + aggregates)',
    q2 && q2.data.customer === 'Fixture Customer One' &&
    q2.data.type === 'UMR' && q2.data.netTotalPkr === 77000 &&
    q2.data.paymentReceivedPkr === 10000 && q2.data.remainingPkr === 67000 &&
    q2.data.totalsSource === 'migrated' && q2.data.source === 'migrated' &&
    q2.data.validUntil === '2026-09-15' && q2.data.isTest === false);
  check('quotation: lines rebuilt into Dart buckets with masterRate/overrideNote',
    q2.data.quotation.lines.hotels.length === 1 &&
    q2.data.quotation.lines.hotels[0].hotel === 'Fixture Hotel Alpha' &&
    q2.data.quotation.lines.visas[0].masterRate === 450 &&
    q2.data.quotation.lines.visas[0].overrideNote === 'Manual override (master 450)' &&
    q2.data.quotation.lines.visas[0].category === 'Adult');
  check('quotation: Data JSON parsed + raw preserved; Drive id extracted',
    q2.data.sheetSnapshot.net === 77000 &&
    q2.data.sheetSnapshotRaw.includes('snapshot') &&
    q2.data.driveFileId === 'FIXTUREFILEID123');
  check('quotation: payments[] empty (tab empty), nothing invented',
    q2.data.payments.length === 0);
  check('quotation: bookingNo stamped from bookings import',
    q2.data.bookingNo === 'MFLY-BKG-2026-0001');

  const q3 = byId('quotations', 'MFLY-HTL-2026-0003');
  check('quotation: TEST-named flagged; broken Data JSON -> raw + conflict',
    q3.data.isTest === true && q3.data.sheetSnapshot === undefined &&
    q3.data.sheetSnapshotRaw === '{broken json' &&
    plan.conflicts.some((c) => c.kind === 'snapshot_parse_failure'));
  check('orphan line items reported, not resurrected',
    plan.conflicts.some((c) => c.kind === 'orphan_line_items') &&
    !byId('quotations', 'MFLY-UMR-2026-9999'));

  const b1 = byId('quotationBookings', 'MFLY-BKG-2026-0001');
  check('booking: Batch 2 shape, money-free services, tab clientType',
    b1 && b1.data.clientType === 'B2C' && b1.data.services.length === 1 &&
    b1.data.services[0].confirmationNo === 'HCN-1' &&
    !('rate' in b1.data.services[0]) && b1.data.referenceNo === 'REF-1');
  check('booking: type parsed from quotation number (sheet Booking Type is B2B/B2C)',
    b1 && b1.data.type === 'UMR');
  check('booking: V-29 lifts (passenger names, instructions, confirmation date)',
    b1 && b1.data.passengerNames === 'Fixture One' &&
    b1.data.specialInstructions === 'Fixture instructions' &&
    b1.data.confirmationDate === '2026-09-13',
    JSON.stringify(b1 && {
      p: b1.data.passengerNames, s: b1.data.specialInstructions,
      c: b1.data.confirmationDate }));
  const v1 = byId('voucherLog', 'MFLY-VCH-2026-0001');
  check('voucher: Batch 2 shape, no invented viewModel',
    v1 && v1.data.scope === 'FULL' && v1.data.layout === 'Plain' &&
    v1.data.viewModel === undefined && v1.data.pdfUrl.includes('VOUCHERFILE1'));

  const agent = byId('agents', 'AG-0001');
  check('agents: MASTER keyed, REGISTER attached, unmatched reported',
    agent && agent.data.registerRows.length === 1 &&
    plan.conflicts.some((c) => c.kind === 'unmatched_register_agent'));

  const auditDocs = plan.docs.filter((d) => d.collection === 'quotationAudit');
  check('audit: era flag on pre-reset entry only; deterministic ids',
    auditDocs.length === 2 &&
    auditDocs[0].data.era === 'pre-reset' &&
    auditDocs[1].data.era === undefined &&
    auditDocs[0].id.startsWith('migrated-'));
  check('rate log migrated', plan.stats.rateLog.migrated === 1);

  const gaps = byId('settings', 'quotationNumberGaps');
  check('gaps: seq 1 explained by _DELETED tombstone, full number resolved',
    gaps && gaps.data.quotation.length === 1 &&
    gaps.data.quotation[0].number === 'MFLY-UMR-2026-0001' &&
    gaps.data.quotation[0].disposition.includes('tombstone') &&
    gaps.data.deleted.length === 1);
  check('counters: seeds = Issued per series',
    byId('counters', 'quotation-2026').data.n === 3 &&
    byId('counters', 'booking-2026').data.n === 1 &&
    byId('counters', 'voucher-2026').data.n === 1);
  check('counter gates pass (Issued = present + gaps)',
    plan.gates.every((g) => g.ok));
  check('money gate: Net PKR sum = 77000', plan.stats.quotations.netPkrSum === 77000);
  check('per-type counts', plan.stats.quotations.perType.UMR === 1 &&
    plan.stats.quotations.perType.HTL === 1);
  check('TEST count = 1', plan.stats.quotations.testCount === 1);
}

/* ── 4. Duplicate booking id -> BLOCKED ────────────────────────── */
{
  const tabs = fixtureTabs();
  tabs['B2B CONFIRMED BOOKINGS'] = [
    { ...tabs['B2C CONFIRMED BOOKINGS'][0] },
  ];
  const p = buildMigration(tabs, { now: NOW });
  check('duplicate booking id (BKG-0041 pattern): blocked + reported',
    p.stats.bookings.blocked.includes('MFLY-BKG-2026-0001') &&
    !p.docs.some((d) => d.collection === 'quotationBookings' &&
      d.id === 'MFLY-BKG-2026-0001') &&
    p.conflicts.some((c) => c.kind === 'duplicate_booking_id'));
  check('blocked booking still counts as a present sequence (no false gap)',
    p.gates.find((g) => g.series === 'booking').ok === true);
}

/* ── 5. New undocumented gap ───────────────────────────────────── */
{
  const tabs = fixtureTabs();
  tabs['QUOTATION NUMBER CONTROL'][0]['Issued This Year'] = '5';
  tabs['QUOTATION NUMBER CONTROL'][0]['Next Number'] = '6';
  const p = buildMigration(tabs, { now: NOW });
  const gaps = p.docs.find((d) => d.id === 'quotationNumberGaps');
  check('new gap: detected, UNEXPLAINED, unresolved number reported',
    gaps.data.quotation.some((g) => g.seq === 4 &&
      g.disposition.startsWith('UNEXPLAINED')) &&
    p.conflicts.some((c) => c.kind === 'undocumented_gap') &&
    p.conflicts.some((c) => c.kind === 'gap_number_unresolved'));
}

/* ── 6–8, 11. Apply: seeding, idempotency, native protection ───── */
{
  const db = memDb();
  check('dry-run: building a plan writes nothing', db.store.size === 0);
  const r1 = await applyMigration(db, plan, { now: NOW });
  check('apply: docs written per collection',
    r1.written.quotations === 2 && r1.written.quotationBookings === 1 &&
    r1.written.counters === 3 && r1.skippedNative.length === 0);
  const next = await nextMflyNumber(db,
    { series: 'quotation', typeCode: 'UMR', now: NOW });
  check('seeded counter: next native issue = sheet Next (0004)',
    next === 'MFLY-UMR-2026-0004', next);
  const sizeAfterFirst = db.store.size;
  const r2 = await applyMigration(db, plan, { now: NOW });
  check('idempotent re-apply: same store size, no duplicates',
    db.store.size === sizeAfterFirst && r2.written.quotations === 2);
  const counter = (await db.collection('counters').doc('quotation-2026').get()).data();
  check('counter never lowered (native issue kept it ahead)',
    counter.n === 4, JSON.stringify(counter));
  // Native protection: mark one doc native, re-apply, expect skip.
  await db.collection('quotations').doc('MFLY-UMR-2026-0002')
    .set({ source: 'native', customer: 'Native Wins' }, { merge: true });
  const r3 = await applyMigration(db, plan, { now: NOW });
  const kept = (await db.collection('quotations').doc('MFLY-UMR-2026-0002').get()).data();
  check('native docs never clobbered',
    r3.skippedNative.includes('quotations/MFLY-UMR-2026-0002') &&
    kept.customer === 'Native Wins');
  check('rateVersion recomputed + stamped on apply',
    typeof r1.rateVersion === 'string' && r1.rateVersion.length === 64);
}

/* ── 8. Production refusal ─────────────────────────────────────── */
{
  check('refuse: production project',
    assertTestTarget('mavensfly', {}).ok === false);
  check('refuse: env names production',
    assertTestTarget('mavensfly-test', { GCLOUD_PROJECT: 'mavensfly' }).ok === false);
  check('refuse: no target', assertTestTarget('', {}).ok === false);
  check('refuse: non-test-looking target',
    assertTestTarget('some-other-project', {}).ok === false);
  check('allow: test project', assertTestTarget('mavensfly-test', {}).ok === true);
  check('allow: staging project',
    assertTestTarget('mavensfly-staging', {}).ok === true);
  check('allow: emulator env',
    assertTestTarget('emulator', { FIRESTORE_EMULATOR_HOST: '127.0.0.1:8080' }).ok === true);
}

/* ── 9. PAYMENTS surprise ──────────────────────────────────────── */
{
  const tabs = fixtureTabs();
  tabs['PAYMENTS'] = [
    { 'Quotation No': 'MFLY-UMR-2026-0002', 'Customer': 'Fixture Customer One',
      'Payment Date': '9/13/2026', 'Method': 'Bank Transfer',
      'Reference': 'TXN-1', 'Amount PKR': '10,000', 'Remarks': '',
      'Recorded By': 'EMP-001' },
  ];
  const p = buildMigration(tabs, { now: NOW });
  const q2 = p.docs.find((d) => d.id === 'MFLY-UMR-2026-0002');
  check('PAYMENTS rows present: mapped + loudly flagged (never dropped)',
    q2.data.payments.length === 1 && q2.data.payments[0].amountPkr === 10000 &&
    p.conflicts.some((c) => c.kind === 'payments_tab_not_empty'));
}

/* ── 12. Report ────────────────────────────────────────────────── */
{
  const report = renderReport(plan);
  check('report: §3 gates + conflicts + decisions present',
    report.includes('## Numbering (plan §3.3)') &&
    report.includes('gate PASS') &&
    report.includes('## Conflicts') &&
    report.includes('allocation_rule_conflict') &&
    report.includes('DRY-RUN'));
}

console.log(`\nquotationnative5: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
