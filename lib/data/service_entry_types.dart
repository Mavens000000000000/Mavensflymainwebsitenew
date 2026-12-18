/// The service types of Posting Center › Add entry. Seven are built
/// in; staff add more (and more visa types) without a new build: those
/// are kept in `settings/serviceEntryTypes`, written by the API server.
library;

import 'server_status.dart';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import 'api_base.dart';
import 'firebase/firebase_bootstrap.dart';

class EntryField {
  const EntryField(this.key, this.label, this.type, {this.required = false});
  final String key;
  final String label;

  /// text | date | int | airport | visaType
  final String type;
  final bool required;
}

class EntryType {
  const EntryType(this.id, this.label, this.dept, this.fields,
      {this.custom = false});
  final String id;
  final String label;

  /// The ledger department its sale is credited to; '' = other income.
  final String dept;
  final List<EntryField> fields;
  final bool custom;
}

const kEntryDepartments = <String, String>{
  'umrah': 'Umrah & Hajj',
  'tours': 'Tours',
  'visas': 'Visa',
  'ticketing': 'Ticketing',
  'hotels': 'Hotels',
  'transport': 'Transport',
  '': 'Other income',
};

const kDefaultVisaTypes = [
  'Visit visa',
  'Work visa',
  'Umrah visa',
  'Hajj visa',
  'Family visa',
  'Business visa',
  'Student visa',
  'Tourist visa',
  'Transit visa',
];

const _name = EntryField('name', 'Traveller name', 'text', required: true);

const kBuiltInEntryTypes = <EntryType>[
  EntryType('ticket', 'Air ticket', 'ticketing', [
    EntryField('name', 'Passenger name', 'text', required: true),
    EntryField('from', 'From (city or code)', 'airport', required: true),
    EntryField('to', 'To (city or code)', 'airport', required: true),
    EntryField('travelDate', 'Travel date', 'date', required: true),
    EntryField('returnDate', 'Return date', 'date'),
    EntryField('airline', 'Airline', 'text'),
    EntryField('pnr', 'PNR', 'text'),
    EntryField('ticketNumber', 'Ticket number', 'text'),
  ]),
  EntryType('visa', 'Visa', 'visas', [
    _name,
    EntryField('passport', 'Passport number', 'text', required: true),
    EntryField('nationality', 'Nationality', 'text', required: true),
    EntryField('passportExpiry', 'Passport expiry', 'date', required: true),
    EntryField('visaType', 'Visa type', 'visaType', required: true),
    EntryField('country', 'Visa country', 'text', required: true),
    EntryField('applicationDate', 'Application date', 'date'),
    EntryField('visaNumber', 'Visa number', 'text'),
    EntryField('issueDate', 'Visa issue date', 'date'),
    EntryField('visaExpiry', 'Visa expiry', 'date'),
    EntryField('travelDate', 'Travel date', 'date', required: true),
    EntryField('returnDate', 'Return date', 'date'),
  ]),
  EntryType('umrah', 'Umrah package', 'umrah', [
    EntryField('name', 'Lead pilgrim', 'text', required: true),
    EntryField('pilgrims', 'Pilgrims', 'int'),
    EntryField('package', 'Package', 'text', required: true),
    EntryField('departure', 'Departure date', 'date'),
    EntryField('nights', 'Nights', 'int'),
    EntryField('hotels', 'Hotels', 'text'),
  ]),
  EntryType('hajj', 'Hajj package', 'umrah', [
    EntryField('name', 'Lead pilgrim', 'text', required: true),
    EntryField('pilgrims', 'Pilgrims', 'int'),
    EntryField('package', 'Package', 'text', required: true),
    EntryField('departure', 'Departure date', 'date'),
    EntryField('nights', 'Nights', 'int'),
    EntryField('maktab', 'Maktab or category', 'text'),
  ]),
  EntryType('hotel', 'Hotel', 'hotels', [
    EntryField('name', 'Guest name', 'text', required: true),
    EntryField('hotel', 'Hotel', 'text', required: true),
    EntryField('city', 'City', 'text', required: true),
    EntryField('checkIn', 'Check-in', 'date', required: true),
    EntryField('checkOut', 'Check-out', 'date', required: true),
    EntryField('rooms', 'Rooms', 'int'),
    EntryField('adults', 'Adults', 'int'),
    EntryField('children', 'Children', 'int'),
    EntryField('roomType', 'Room category', 'text'),
    EntryField('mealPlan', 'Meal plan', 'text'),
    EntryField('bookingRef', 'Booking reference', 'text'),
  ]),
  EntryType('transport', 'Transport', 'transport', [
    EntryField('name', 'Passenger name', 'text', required: true),
    EntryField('pickup', 'Pickup', 'text', required: true),
    EntryField('dropoff', 'Drop-off', 'text', required: true),
    EntryField('vehicle', 'Vehicle', 'text'),
    EntryField('vehicles', 'Vehicles', 'int'),
    EntryField('date', 'Date', 'date', required: true),
    EntryField('passengers', 'Passengers', 'int'),
  ]),
  EntryType('tour', 'International tour', 'tours', [
    EntryField('name', 'Lead traveller', 'text', required: true),
    EntryField('destination', 'Destination', 'text', required: true),
    EntryField('travellers', 'Travellers', 'int'),
    EntryField('departure', 'Departure date', 'date'),
    EntryField('nights', 'Nights', 'int'),
    EntryField('package', 'Package', 'text'),
  ]),
];

/// Built-in types, then the ones staff added, and every visa type.
class EntryTypeBook {
  const EntryTypeBook({this.custom = const [], this.extraVisaTypes = const []});
  final List<EntryType> custom;
  final List<String> extraVisaTypes;

  List<EntryType> get types => [...kBuiltInEntryTypes, ...custom];
  List<String> get visaTypes => [
        ...kDefaultVisaTypes,
        for (final v in extraVisaTypes)
          if (!kDefaultVisaTypes
              .any((d) => d.toLowerCase() == v.toLowerCase()))
            v,
      ];

  factory EntryTypeBook.fromMap(Map<String, dynamic>? m) => EntryTypeBook(
        custom: [
          for (final t in (m?['types'] as List? ?? const []))
            if (t is Map)
              EntryType(
                  '${t['id']}',
                  '${t['label']}',
                  '${t['dept'] ?? ''}',
                  [
                    for (final f in (t['fields'] as List? ?? const []))
                      if (f is Map)
                        EntryField('${f['key']}', '${f['label']}',
                            '${f['type'] ?? 'text'}'),
                  ],
                  custom: true),
        ],
        extraVisaTypes: [
          for (final v in (m?['visaTypes'] as List? ?? const [])) '$v',
        ],
      );
}

/// What a custom field's label says about its kind.
String fieldTypeForLabel(String label) {
  final l = label.toLowerCase();
  if (l.contains('date') || l.contains('check-in') || l.contains('check-out')) {
    return 'date';
  }
  if (l.contains('airport')) return 'airport';
  if (RegExp(r'\b(nights|rooms|passengers|travellers|persons|pax|quantity)\b')
      .hasMatch(l)) {
    return 'int';
  }
  return 'text';
}

/// The filled fields as label and value, in the type's order.
List<({String l, String v})> entryDetails(
        EntryType type, Map<String, String> values) =>
    [
      for (final f in type.fields)
        if ((values[f.key] ?? '').trim().isNotEmpty)
          (l: f.label, v: values[f.key]!.trim()),
    ];

/// One line for the ledger: `Air ticket: Ali Raza, LHE Lahore, JED Jeddah`.
String entrySummary(EntryType type, Map<String, String> values) {
  final parts = [
    for (final d in entryDetails(type, values).take(4)) d.v,
  ];
  return parts.isEmpty ? type.label : '${type.label}: ${parts.join(', ')}';
}

/// Why the entry cannot be saved; '' when it can.
String entryProblem(EntryType type, Map<String, String> values) {
  for (final f in type.fields) {
    final v = (values[f.key] ?? '').trim();
    if (f.required && v.isEmpty) return '${f.label} is missing.';
    if (v.isEmpty) continue;
    if (f.type == 'int' && int.tryParse(v) == null) {
      return '${f.label} must be a whole number.';
    }
    if (f.type == 'date' && DateTime.tryParse(v) == null) {
      return '${f.label} is not a date.';
    }
  }
  for (final (a, b, what) in [
    ('checkIn', 'checkOut', 'Check-out is before check-in.'),
    ('travelDate', 'returnDate', 'The return date is before the travel date.'),
  ]) {
    final x = values[a] ?? '', y = values[b] ?? '';
    if (x.isNotEmpty && y.isNotEmpty && y.compareTo(x) < 0) return what;
  }
  if (type.id == 'ticket' &&
      (values['from'] ?? '').isNotEmpty &&
      values['from'] == values['to']) {
    return 'From and To are the same airport.';
  }
  return '';
}

final entryTypeBookProvider = StreamProvider<EntryTypeBook>((ref) {
  if (!FirebaseBootstrap.initialized) {
    return Stream.value(const EntryTypeBook());
  }
  return FirebaseFirestore.instance
      .doc('settings/serviceEntryTypes')
      .snapshots()
      .map((d) => EntryTypeBook.fromMap(d.data()));
});

/// Adds a service type or a visa type; returns '' or why it could not.
typedef EntryTypeAdder = Future<String> Function(
    {String? visaType, Map<String, Object?>? type});

Future<String> _add({String? visaType, Map<String, Object?>? type}) async {
  try {
    final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
    final r = await http
        .post(Uri.parse('$kApiBase/admin/entry-types'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: json.encode({
              'visaType': ?visaType,
              'type': ?type,
            }))
        .timeout(const Duration(seconds: 30));
    if (r.statusCode == 200) return '';
    Object? said;
    try {
      said = (json.decode(r.body) as Map)['error'];
    } catch (_) {}
    noteGatewayStatus(r.statusCode);
    return switch (r.statusCode) {
      400 when said != null => '$said',
      403 => 'Your login is not allowed to add this.',
      404 => 'This needs the latest server. Ask for the API to be deployed.',
      _ => 'That did not work. Try again.',
    };
  } catch (_) {
    noteServerUnreachable();
    return 'Could not reach the server. Check your connection and try again.';
  }
}

final entryTypeAdderProvider = Provider<EntryTypeAdder>((ref) => _add);
