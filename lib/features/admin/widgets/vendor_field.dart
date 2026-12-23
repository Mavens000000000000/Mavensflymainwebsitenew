/// The supplier box of every form: search the one Vendor Master, see
/// the vendors of this service, or add a new vendor without leaving the
/// form. The vendor's id is kept with the name.
library;

import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../data/api_base.dart';
import '../../../core/design/console_palette.dart';
import '../../../core/design/typography.dart';
import 'search_picker.dart';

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

/// The Vendor Master by name.
Future<List<VendorName>> fetchVendorNames() async => [
      for (final v in ((await _call('/admin/vendor-names'))['vendors']
              as List? ??
          const []))
        (
          id: '${v['id'] ?? ''}',
          name: '${v['name'] ?? ''}',
          code: '${v['code'] ?? ''}',
          city: '${v['city'] ?? ''}',
          services: [for (final s in (v['services'] as List? ?? const [])) '$s'],
        ),
    ];

/// The same, watched by the forms. Tests override it. A load lost on the
/// way is tried twice more within a second; after that the box says so and
/// a tap asks again. The ten tries of the framework kept a tap waiting for
/// most of a minute.
final vendorNamesProvider = FutureProvider.autoDispose<List<VendorName>>(
    (ref) => fetchVendorNames(),
    retry: (tried, error) => tried < 2 && error is! Error
        ? const Duration(milliseconds: 400)
        : null);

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

  /// hotel, flight, visa, transport…: its vendors are the ones listed.
  final String service;
  final String label;
  final bool canAdd;

  @override
  ConsumerState<VendorField> createState() => _VendorFieldState();
}

class _VendorFieldState extends ConsumerState<VendorField> {
  bool _adding = false;
  String? _error;

  static const _notLoaded =
      'The vendor list could not be loaded. Tap the box to try again.';

  /// The row of the popup that opens the whole Vendor Master.
  static const _everyVendor = '__every__';

  /// One popup at a time: a second tap while the list still loads would
  /// put another one on top.
  bool _browsing = false;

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
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is StateError
            ? e.message
            : 'The vendor could not be saved. Try again.');
      }
    }
    if (mounted) setState(() => _adding = false);
  }

  /// The big popup card (owner, 22 Dec): every vendor in clean rows
  /// under a search bar — code or name typed brings the vendor up.
  Future<void> _browse(bool mayAdd) async {
    if (_browsing) return;
    _browsing = true;
    try {
      await _pick(mayAdd);
    } finally {
      _browsing = false;
    }
  }

  Future<void> _pick(bool mayAdd) async {
    final List<VendorName> all;
    try {
      // A list that did not load is asked for again by the tap.
      if (ref.read(vendorNamesProvider).hasError) {
        ref.invalidate(vendorNamesProvider);
      }
      all = await ref.read(vendorNamesProvider.future);
    } catch (_) {
      if (mounted) setState(() => _error = _notLoaded);
      return;
    }
    if (!mounted) return;
    setState(() => _error = null);
    final typed = widget.controller.text.trim();
    bool onForm(VendorName v) =>
        v.name.trim().toLowerCase() == typed.toLowerCase();
    // What is typed and not yet a vendor goes on in the search, and from
    // the short list into the full one.
    var sought = all.any(onForm) ? '' : typed;
    Future<String?> popup(List<VendorName> offered) {
      final ids = {for (final v in offered) v.id};
      final others = [for (final v in all) if (!ids.contains(v.id)) v];
      final sorted = [...offered]..sort((a, b) {
          final sa = _serves(a) ? 0 : 1, sb = _serves(b) ? 0 : 1;
          return sa != sb ? sa - sb : a.name.compareTo(b.name);
        });
      return showSearchPicker(context,
          title: widget.label,
          icon: Icons.storefront_outlined,
          searchHint: 'Type a vendor name, code or city',
          initialQuery: sought,
          onQuery: (q) => sought = q,
          addLabel: mayAdd ? 'Add new vendor…' : null,
          options: [
            for (final v in sorted)
              PickOption(v.id, v.name,
                  subtitle: [
                    if (v.code.isNotEmpty) v.code,
                    if (v.city.isNotEmpty) v.city,
                  ].join(' · '),
                  tag: v.services.isEmpty
                      ? 'Vendor'
                      : v.services
                          .map((x) => _serviceWords[x] ?? x)
                          .join(', '),
                  search: v.services.join(' ')),
            // Found by the name of a vendor that is not listed, too.
            if (others.isNotEmpty)
              PickOption(_everyVendor, 'Show all vendors',
                  opensMore: true,
                  subtitle: 'Only ${_serviceWords[_want]} vendors are listed',
                  search: [
                    for (final v in others) '${v.name} ${v.code} ${v.city}',
                  ].join(' ')),
          ]);
    }

    // Only this service's vendors (owner, 22 Dec), while the master has
    // one marked for it, and the vendor already on the form. Never a dead
    // end: the last row opens the whole master.
    var picked = await popup(all.any(_serves)
        ? [for (final v in all) if (_serves(v) || onForm(v)) v]
        : all);
    if (picked == _everyVendor && mounted) picked = await popup(all);
    if (picked == null || !mounted) return;
    if (picked == kPickerAddNew) return _add();
    final v = all.where((x) => x.id == picked).firstOrNull;
    if (v == null) return;
    widget.controller.text = v.name;
    widget.onPicked(v.id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final load = ref.watch(vendorNamesProvider);
    final all = load.value ?? const <VendorName>[];
    final mayAdd =
        widget.canAdd && (ref.watch(vendorCanAddProvider).value ?? false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('vendor-field'),
          controller: widget.controller,
          onTap: _adding ? null : () => _browse(mayAdd),
          onChanged: (t) {
            // A name typed out in full is that vendor, tapped or not:
            // left unlinked, the booking saved with a name and no
            // vendor account behind it. Whatever its service is; of two
            // vendors with one name, this service's is meant.
            var typed = all
                .where((v) =>
                    v.name.trim().toLowerCase() == t.trim().toLowerCase())
                .toList();
            if (typed.length > 1) typed = typed.where(_serves).toList();
            widget.onPicked(typed.length == 1 ? typed.single.id : '');
            setState(() {
              // Not linked, because there is no list to find it in.
              if (load.hasValue) {
                if (_error == _notLoaded) _error = null;
              } else if (load.hasError) {
                _error = _notLoaded;
              }
            });
          },
          decoration: InputDecoration(
              labelText: widget.label,
              isDense: true,
              hintText: 'Search by vendor name or code',
              suffixIcon: IconButton(
                key: const ValueKey('vendor-browse'),
                tooltip: 'Choose a vendor',
                icon: const Icon(Icons.search, size: 18),
                onPressed: _adding ? null : () => _browse(mayAdd),
              )),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_error!,
                style: AppType.bodySmall(color: cc.error)),
          ),
      ],
    );
  }
}
