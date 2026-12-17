/// Optional hotel, transport and flight details on an Umrah invoice.
/// They are kept on the invoice and become services of its booking, so
/// the Umrah voucher is ready the moment the invoice is saved.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../core/design/console_palette.dart';
import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../data/api_base.dart';

/// The boxes of each kind: (key, label, is a date).
const kTravelBoxes = <String, List<(String, String, bool)>>{
  'hotels': [
    ('city', 'City', false),
    ('hotel', 'Hotel', false),
    ('roomType', 'Room type', false),
    ('rooms', 'Rooms', false),
    ('mealPlan', 'Meals', false),
    ('checkIn', 'Check-in', true),
    ('checkOut', 'Check-out', true),
    ('confirmNo', 'Confirmation no.', false),
  ],
  'transport': [
    ('route', 'Route', false),
    ('vehicle', 'Vehicle', false),
    ('date', 'Date', true),
  ],
  'flights': [
    ('flightNo', 'Flight no.', false),
    ('from', 'From', false),
    ('to', 'To', false),
    ('departOn', 'Departs', true),
    ('returnFlightNo', 'Return flight no.', false),
    ('returnOn', 'Returns', true),
  ],
};

const _titles = {
  'hotels': ('Hotel stay', Icons.hotel_outlined),
  'transport': ('Transport', Icons.directions_bus_outlined),
  'flights': ('Flight', Icons.flight_outlined),
};

/// What the invoice holds: only rows with something typed.
Map<String, dynamic> cleanTravel(Map<String, List<Map<String, String>>> t) {
  final out = <String, dynamic>{};
  for (final kind in kTravelBoxes.keys) {
    final rows = [
      for (final r in t[kind] ?? const <Map<String, String>>[])
        {
          for (final e in r.entries)
            if (e.value.trim().isNotEmpty) e.key: e.value.trim(),
        },
    ].where((r) => r.isNotEmpty).toList();
    if (rows.isNotEmpty) out[kind] = rows;
  }
  return out;
}

/// The editable copy of an invoice's saved travel details.
Map<String, List<Map<String, String>>> travelDraft(Map<String, dynamic> saved) =>
    {
      for (final kind in kTravelBoxes.keys)
        kind: [
          for (final r in (saved[kind] as List? ?? const []))
            if (r is Map)
              {for (final e in r.entries) '${e.key}': '${e.value ?? ''}'},
        ],
    };

/// Makes the invoice's travel details services of its booking (which
/// is created if the invoice has none yet). Null when done.
Future<String?> syncInvoiceTravel(String invoiceId) async {
  try {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return 'You are signed out.';
    final r = await http
        .post(Uri.parse('$kApiBase/admin/invoice-travel'),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer ${await user.getIdToken() ?? ''}',
            },
            body: json.encode({'id': invoiceId}))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode == 200) return null;
    final m = json.decode(r.body);
    return m is Map && m['error'] != null ? '${m['error']}' : 'Not synced.';
  } catch (_) {
    return 'The server did not answer.';
  }
}

class InvoiceTravelDetails extends StatefulWidget {
  const InvoiceTravelDetails({super.key, required this.travel});

  /// Edited in place; the invoice reads it back when it is saved.
  final Map<String, List<Map<String, String>>> travel;

  @override
  State<InvoiceTravelDetails> createState() => _State();
}

class _State extends State<InvoiceTravelDetails> {
  Future<void> _pick(Map<String, String> row, String key) async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context,
        initialDate: DateTime.tryParse(row[key] ?? '') ?? now,
        firstDate: DateTime(now.year - 1),
        lastDate: DateTime(now.year + 3));
    if (d == null) return;
    setState(() => row[key] = '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}');
  }

  Widget _box(String kind, int i, Map<String, String> row,
      (String, String, bool) b) {
    final (key, label, isDate) = b;
    final id = ValueKey('travel-$kind-$i-$key');
    if (isDate) {
      return SizedBox(
        width: 150,
        child: InkWell(
          key: id,
          onTap: () => _pick(row, key),
          child: InputDecorator(
            decoration: InputDecoration(
                isDense: true,
                labelText: label,
                suffixIcon: const Icon(Icons.event_outlined, size: 16)),
            child: Text((row[key] ?? '').isEmpty ? 'Pick' : row[key]!,
                style: AppType.bodySmall(
                    color: (row[key] ?? '').isEmpty
                        ? cc.textTertiary
                        : cc.textPrimary)),
          ),
        ),
      );
    }
    return SizedBox(
      width: key == 'rooms' ? 80 : 170,
      child: TextFormField(
        key: id,
        initialValue: row[key] ?? '',
        keyboardType: key == 'rooms' ? TextInputType.number : null,
        onChanged: (v) => row[key] = v,
        decoration: InputDecoration(isDense: true, labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.travel;
    final count = kTravelBoxes.keys.fold<int>(0, (a, k) => a + t[k]!.length);
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpace.sm),
      decoration: BoxDecoration(
        color: cc.mist,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: cc.line),
      ),
      child: ExpansionTile(
        key: const ValueKey('invoice-travel-details'),
        initiallyExpanded: count > 0,
        shape: const Border(),
        tilePadding: const EdgeInsets.symmetric(horizontal: AppSpace.sm),
        childrenPadding:
            const EdgeInsets.fromLTRB(AppSpace.sm, 0, AppSpace.sm, AppSpace.sm),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        title: Text(
            'TRAVEL DETAILS FOR THE UMRAH VOUCHER'
            '${count > 0 ? ' · $count' : ' (optional)'}',
            style: AppType.eyebrow(color: cc.textTertiary)),
        subtitle: Text(
            'Hotel, transport and flight. They print on the voucher with '
            'no price, and the voucher is ready when the invoice is saved.',
            style: AppType.bodySmall(color: cc.textSecondary)),
        children: [
          for (final kind in kTravelBoxes.keys) ...[
            for (var i = 0; i < t[kind]!.length; i++)
              Padding(
                // Rebuilt from scratch when a row above it is removed.
                key: ObjectKey(t[kind]![i]),
                padding: const EdgeInsets.only(top: 8, bottom: AppSpace.sm),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 10, right: 6),
                        child: Icon(_titles[kind]!.$2,
                            size: 16, color: cc.textSecondary),
                      ),
                      Expanded(
                        child: Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final b in kTravelBoxes[kind]!)
                            _box(kind, i, t[kind]![i], b),
                        ]),
                      ),
                      IconButton(
                        tooltip: 'Remove this ${_titles[kind]!.$1}',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () =>
                            setState(() => t[kind]!.removeAt(i)),
                      ),
                    ]),
              ),
          ],
          Wrap(spacing: AppSpace.sm, runSpacing: 6, children: [
            for (final kind in kTravelBoxes.keys)
              OutlinedButton.icon(
                key: ValueKey('travel-add-$kind'),
                icon: Icon(_titles[kind]!.$2, size: 16),
                label: Text('Add ${_titles[kind]!.$1.toLowerCase()}'),
                onPressed: () =>
                    setState(() => t[kind]!.add(<String, String>{})),
              ),
          ]),
        ],
      ),
    );
  }
}
