/// The supplier box of every form: search the one Vendor Master, see
/// the vendors of this service first, or add a new vendor without
/// leaving the form. The vendor's id is kept with the name.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../data/api_base.dart';
import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';

typedef VendorName = ({String id, String name, String code, String city, List<String> services});

Future<Map<String, dynamic>> _call(String path, {Object? body}) async {
  final token = await FirebaseAuth.instance.currentUser?.getIdToken() ?? '';
  final uri = Uri.parse('$kApiBase$path');
  final headers = {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };
  final r = await (body == null
          ? http.get(uri, headers: headers)
          : http.post(uri, headers: headers, body: json.encode(body)))
      .timeout(const Duration(seconds: 30));
  final m = Map<String, dynamic>.from(json.decode(r.body) as Map);
  if (r.statusCode != 200) throw StateError('${m['error'] ?? r.statusCode}');
  return m;
}

/// The Vendor Master by name. Tests override it.
final vendorNamesProvider =
    FutureProvider.autoDispose<List<VendorName>>((ref) async => [
          for (final v
              in ((await _call('/admin/vendor-names'))['vendors'] as List? ??
                  const []))
            (
              id: '${v['id'] ?? ''}',
              name: '${v['name'] ?? ''}',
              code: '${v['code'] ?? ''}',
              city: '${v['city'] ?? ''}',
              services: [for (final s in (v['services'] as List? ?? const [])) '$s'],
            ),
        ]);

/// May this login add a vendor? Accounts, the vendor desk, an admin and
/// the CEO; the server decides and is asked again when one is added.
final vendorCanAddProvider = FutureProvider.autoDispose<bool>((ref) async =>
    (await _call('/admin/vendor-names'))['canAdd'] == true);

/// Saves a new vendor in the Vendor Master; an existing name is reused.
final vendorAdderProvider = Provider<
        Future<({String id, String name})> Function(String name,
            String service, {String city, String phone})>(
    (ref) => (name, service, {city = '', phone = ''}) async {
          final m = await _call('/admin/vendor-names', body: {
            'name': name,
            'service': service,
            'city': city,
            'phone': phone,
          });
          return (id: '${m['id']}', name: '${m['name']}');
        });

/// The Vendor Master's own name for a booking's service.
String vendorServiceOf(String kind) => switch (kind.toLowerCase()) {
      'hotel' || 'hotels' => 'hotels',
      'flight' || 'groupticket' || 'ticket' || 'ticketing' => 'ticketing',
      'visa' || 'visas' => 'visas',
      'transport' => 'transport',
      'umrah' || 'hajj' => 'umrah',
      'tour' || 'tours' => 'tours',
      _ => '',
    };

const _serviceWords = {
  'hotels': 'hotel',
  'ticketing': 'ticketing',
  'visas': 'visa',
  'transport': 'transport',
  'umrah': 'Umrah and Hajj',
  'tours': 'tour',
};

class VendorField extends ConsumerStatefulWidget {
  const VendorField(
      {super.key,
      required this.controller,
      required this.onPicked,
      this.service = '',
      this.label = 'Supplier / vendor',
      this.canAdd = true});

  /// Holds the vendor's name.
  final TextEditingController controller;

  /// The vendor's id; '' while what is typed is not in the master.
  final ValueChanged<String> onPicked;

  /// hotel, flight, visa, transport…: its vendors are listed first.
  final String service;
  final String label;
  final bool canAdd;

  @override
  ConsumerState<VendorField> createState() => _VendorFieldState();
}

class _VendorFieldState extends ConsumerState<VendorField> {
  bool _open = false;
  bool _adding = false;
  String? _error;

  /// Every vendor is shown when asked, or when none is marked for
  /// this service yet.
  bool _showAll = false;

  String get _want => vendorServiceOf(widget.service);

  bool _serves(VendorName v) => _want.isNotEmpty && v.services.contains(_want);

  Future<void> _add() async {
    final name = TextEditingController(text: widget.controller.text.trim());
    final city = TextEditingController();
    final phone = TextEditingController();
    final go = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
              title: Text(
                  'New ${_serviceWords[_want] ?? ''} vendor'.replaceAll('  ', ' ')),
              content: SingleChildScrollView(child: SizedBox(
                width: 380,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                      key: const ValueKey('vendor-new-name'),
                      controller: name,
                      autofocus: true,
                      decoration: const InputDecoration(
                          labelText: 'Vendor name *', isDense: true)),
                  const SizedBox(height: 10),
                  TextField(
                      controller: city,
                      decoration: const InputDecoration(
                          labelText: 'City', isDense: true)),
                  const SizedBox(height: 10),
                  TextField(
                      controller: phone,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(
                          labelText: 'Phone', isDense: true)),
                  const SizedBox(height: 10),
                  Text(
                      'Saved in the Vendor Master with its own vendor code '
                      'and account, and used everywhere a vendor is chosen. '
                      'An opening balance is entered by Accounts on the '
                      'Vendors screen.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ]),
              )),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(d, false),
                    child: const Text('Cancel')),
                FilledButton(
                    key: const ValueKey('vendor-new-save'),
                    onPressed: () => Navigator.pop(d, true),
                    child: const Text('Save vendor')),
              ],
            ));
    if (go != true || name.text.trim().length < 2) return;
    setState(() {
      _adding = true;
      _error = null;
    });
    try {
      final v = await ref.read(vendorAdderProvider)(
          name.text.trim(), widget.service,
          city: city.text.trim(), phone: phone.text.trim());
      widget.controller.text = v.name;
      widget.onPicked(v.id);
      ref.invalidate(vendorNamesProvider);
      if (mounted) setState(() => _open = false);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is StateError
            ? e.message
            : 'The vendor could not be saved. Try again.');
      }
    }
    if (mounted) setState(() => _adding = false);
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(vendorNamesProvider).value ?? const <VendorName>[];
    final q = widget.controller.text.trim().toLowerCase();
    final mayAdd =
        widget.canAdd && (ref.watch(vendorCanAddProvider).value ?? false);
    final ofService = [for (final v in all) if (_serves(v)) v];
    // Only this service's vendors, unless none is marked for it yet.
    final narrowed = _want.isNotEmpty && ofService.isNotEmpty && !_showAll;
    final matches = [
      for (final v in narrowed ? ofService : all)
        if (q.isEmpty ||
            v.name.toLowerCase().contains(q) ||
            v.code.toLowerCase().contains(q) ||
            v.city.toLowerCase().contains(q))
          v,
    ]..sort((a, b) {
        final sa = _serves(a) ? 0 : 1, sb = _serves(b) ? 0 : 1;
        return sa != sb ? sa - sb : a.name.compareTo(b.name);
      });
    final exact = all.any((v) => v.name.toLowerCase() == q);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('vendor-field'),
          controller: widget.controller,
          onTap: () => setState(() => _open = true),
          onChanged: (t) {
            // A name typed out in full is that vendor, tapped or not:
            // left unlinked, the booking saved with a name and no
            // vendor account behind it.
            final typed = all
                .where((v) =>
                    v.name.trim().toLowerCase() == t.trim().toLowerCase())
                .toList();
            widget.onPicked(typed.length == 1 ? typed.single.id : '');
            setState(() => _open = true);
          },
          decoration: InputDecoration(
              labelText: widget.label,
              isDense: true,
              hintText: 'Search by vendor name or code',
              suffixIcon: const Icon(Icons.search, size: 18)),
        ),
        if (_open)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 190),
            decoration: BoxDecoration(
                color: cc.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cc.textTertiary.withValues(alpha: .3))),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final v in matches.take(30))
                InkWell(
                  key: ValueKey('vendor-option-${v.id}'),
                  onTap: () {
                    widget.controller.text = v.name;
                    widget.onPicked(v.id);
                    setState(() => _open = false);
                  },
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    child: Text(
                        [
                          if (v.code.isNotEmpty) v.code,
                          v.name,
                          if (v.city.isNotEmpty) v.city,
                          if (v.services.isNotEmpty) v.services.join(', '),
                        ].join('  ·  '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall(color: cc.textPrimary)),
                  ),
                ),
              if (matches.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                      q.isEmpty
                          ? 'No vendor is saved yet.'
                          : 'No vendor called "${widget.controller.text.trim()}".',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              if (_want.isNotEmpty && ofService.isNotEmpty)
                TextButton(
                    key: const ValueKey('vendor-show-all'),
                    onPressed: () => setState(() => _showAll = !_showAll),
                    child: Text(_showAll
                        ? 'Show ${_serviceWords[_want]} vendors only'
                        : 'Show every vendor (${all.length})')),
              if (mayAdd && !exact)
                TextButton.icon(
                    key: const ValueKey('vendor-add-new'),
                    onPressed: _adding ? null : _add,
                    icon: const Icon(Icons.add, size: 16),
                    label: Text(_adding ? 'Saving…' : 'Add new vendor'))
              else if (!mayAdd && matches.isEmpty && q.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                  child: Text(
                      'Ask Accounts or your manager to add this vendor.',
                      style: AppType.bodySmall(color: cc.textSecondary)),
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(_error!,
                      style: AppType.bodySmall(color: cc.error)),
                ),
            ]),
          ),
      ],
    );
  }
}
