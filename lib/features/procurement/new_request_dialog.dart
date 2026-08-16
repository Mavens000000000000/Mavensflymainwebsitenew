/// "New request" — the desk raises a procurement request itself (5a).
///
/// A walk-in customer, a phone call, a WhatsApp thread: most of this
/// desk's work does not arrive through the website. This gives the
/// operator the same pipeline the forms use — a backend-allocated
/// number, the universal sheet row, the fan-out — with the fields that
/// fit the service being asked for.
///
/// The composed strings come from request_intake.dart, which is pure
/// and tested; this file is only the dialog around it.
library;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/procurement.dart';
import '../../data/request_number.dart';
import 'request_intake.dart';

class NewRequestDialog extends StatefulWidget {
  const NewRequestDialog({super.key, this.initialService = 'flight'});

  final String initialService;

  @override
  State<NewRequestDialog> createState() => _NewRequestDialogState();
}

class _NewRequestDialogState extends State<NewRequestDialog> {
  late String _service = widget.initialService;
  final Map<String, TextEditingController> _fields = {};
  bool _saving = false;

  static const _serviceLabels = <String, String>{
    'hotel': 'Hotels',
    'flight': 'Air tickets',
    'transport': 'Transport & Ziyarat',
    'umrah': 'Umrah',
    'hajj': 'Hajj',
    'visa': 'Visas',
    'tour': 'Tours & holidays',
    'groupTicket': 'Group tickets',
  };

  TextEditingController _ctl(String key) =>
      _fields.putIfAbsent(key, () => TextEditingController());

  Map<String, String> get _details => {
        for (final f in intakeFields[_service] ?? const <IntakeField>[])
          f.key: _ctl(f.key).text.trim(),
      };

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final details = _details;
    if (details.values.every((v) => v.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Fill in at least one field first.')));
      return;
    }
    setState(() => _saving = true);
    final now = DateTime.now();
    final number = FirebaseBootstrap.initialized
        ? await nextRequestNumber(FirebaseFirestore.instance, now: now)
        : offlineRequestNumber(now: now);
    final destination = composeDestination(_service, details);
    final serviceType = composeServiceType(_service, details);
    final requirements = composeRequirements(_service, details);
    try {
      if (FirebaseBootstrap.initialized) {
        final db = FirebaseFirestore.instance;
        // The same shape every public form writes, so the fan-out, the
        // pull, the comparison and the tracker treat this request
        // identically. `details` keeps the structured intake for the
        // admin; the composed strings are what reach the vendor sheet.
        await db.collection('hotelRequests').add({
          'service': _service,
          'number': number,
          'requestRef': number,
          'customerName': '',
          'phone': '',
          'email': '',
          'country': destination,
          'city': destination,
          // `hotelName` is the SUBTYPE label for the services whose
          // summary line has no other home for it (a cabin class, a
          // vehicle, a visa type). For hotels it is the hotel or area,
          // and overwriting it with the composed label is how a vendor
          // sheet came to show "Area / Hotel name: BB" — the meal plan.
          'hotelName': _service == 'hotel'
              ? (details['hotelName'] ?? '').trim()
              : serviceType,
          'serviceType': serviceType,
          'notes': requirements,
          // The TYPED fields. Without these the request carries the
          // model's defaults — an epoch date and one room — and the desk
          // renders them as though they were what the operator typed.
          // The vendor sheet was right all along because it reads
          // `details`; the desk was reading fields nobody wrote.
          ...composeTypedFields(_service, details),
          'details': details,
          'source': 'desk',
          'status': RequestStatus.newRequest.id,
          'timeline': [
            {'status': RequestStatus.newRequest.id, 'at': now.toIso8601String()},
          ],
          'createdAt': now.toIso8601String(),
        });
        await db.collection('hotelRequestStatus').doc(number).set({
          'status': RequestStatus.newRequest.id,
          'hotel': serviceType,
          'city': destination,
          'updatedAt': now.toUtc().toIso8601String(),
        });
      }
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('$number raised — it fans out to the '
                '${_serviceLabels[_service]} suppliers now.')));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final fields = intakeFields[_service] ?? const <IntakeField>[];
    return AlertDialog(
      title: const Text('New procurement request'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            DropdownButtonFormField<String>(
              initialValue: _service,
              decoration: const InputDecoration(labelText: 'Service'),
              items: [
                for (final e in _serviceLabels.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _service = v ?? _service),
            ),
            const SizedBox(height: 8),
            for (final f in fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: TextField(
                  controller: _ctl(f.key),
                  decoration: InputDecoration(
                    labelText: f.label,
                    hintText: f.hint.isEmpty ? null : f.hint,
                    isDense: true,
                  ),
                ),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'No customer details here, on purpose — the vendor sheet '
                'carries the requirement, never the person. Keep the '
                'customer in Leads & CRM.',
                style: TextStyle(fontSize: 11.5),
              ),
            ),
          ]),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving…' : 'Raise request'),
        ),
      ],
    );
  }
}
