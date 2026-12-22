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
      this.vendorId = '',
      this.service = '',
      this.label = 'Supplier / vendor',
      this.canAdd = true});

  /// Holds the vendor's name.
  final TextEditingController controller;

  /// The vendor's id; '' while what is typed is not in the master.
  final ValueChanged<String> onPicked;

  /// The id the form holds: which vendor it is, where two have one name.
  final String vendorId;

  /// hotel, flight, visa, transport…: its vendors are listed first.
  final String service;
  final String label;
  final bool canAdd;

  @override
  ConsumerState<VendorField> createState() => _VendorFieldState();
}

class _VendorFieldState extends ConsumerState<VendorField> {
  final _focus = FocusNode();
  bool _adding = false;

  /// The box was tapped and the vendors have not come yet.
  bool _waiting = false;
  String? _error;

  /// The id the form was handed last, or came with.
  late String _id = widget.vendorId;

  void _hand(String id) {
    _id = id;
    widget.onPicked(id);
  }

  bool _inBox(VendorName v) =>
      v.name.trim().toLowerCase() ==
      widget.controller.text.trim().toLowerCase();

  /// The vendor account behind the name in the box; null while there is
  /// a name only.
  VendorName? _chosen(List<VendorName> all) =>
      all.where((v) => v.id == _id && _inBox(v)).firstOrNull;

  @override
  void didUpdateWidget(VendorField old) {
    super.didUpdateWidget(old);
    if (widget.vendorId != old.vendorId) _id = widget.vendorId;
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  String get _want => vendorServiceOf(widget.service);

  bool _serves(VendorName v) => _want.isNotEmpty && v.services.contains(_want);

  /// Adds a vendor; [typed] was searched for and is its name so far.
  Future<void> _add(String typed) async {
    final name = TextEditingController(text: typed);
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
      _fill(v.name);
      _hand(v.id);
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

  /// The vendors, and whether this login may add one. Asked again after
  /// a failure. A list that does not come is a failure after a while: it
  /// goes on trying by itself, and the next tap may find it there.
  Future<(List<VendorName>, bool)> _vendors() async {
    if (ref.read(vendorNamesProvider).hasError) {
      ref.invalidate(vendorNamesProvider);
      ref.invalidate(vendorCanAddProvider);
    }
    final all = await ref
        .read(vendorNamesProvider.future)
        .timeout(const Duration(seconds: 10));
    if (!mounted || !widget.canAdd) return (all, false);
    // Both are asked for together, so this one is there by now too.
    final mayAdd = await ref
        .read(vendorCanAddProvider.future)
        .timeout(const Duration(seconds: 2))
        .catchError((_) => false);
    return (all, mayAdd);
  }

  /// Writes the vendor in the box, with the cursor at the start: a long
  /// name is read from its beginning. On a phone the cursor leaves the
  /// box, or the keyboard would come back over the form.
  void _fill(String name) {
    widget.controller.value = TextEditingValue(
        text: name, selection: const TextSelection.collapsed(offset: 0));
    if (mounted && MediaQuery.sizeOf(context).shortestSide < 500) {
      _focus.unfocus();
    }
  }

  /// The person went on while the vendors were on their way: to another
  /// box, or into another window. [from] had the cursor before. A popup
  /// would come up over it and take what is being typed there.
  bool _wentOn(FocusNode? from) {
    if (ModalRoute.of(context)?.isCurrent == false) return true;
    final now = FocusManager.instance.primaryFocus;
    return now != from &&
        now != _focus &&
        now?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  /// The big popup card (owner, 22 Dec): every vendor in clean rows
  /// under a search bar — code or name typed brings the vendor up.
  /// This service's vendors come first.
  Future<void> _browse(FocusNode? from) async {
    // One popup, however often the box is tapped.
    if (_adding || _waiting) return;
    final late = !ref.read(vendorNamesProvider).hasValue;
    setState(() {
      _waiting = true;
      _error = null;
    });
    final List<VendorName> all;
    final bool mayAdd;
    try {
      (all, mayAdd) = await _vendors();
    } catch (_) {
      if (mounted) {
        setState(() {
          _waiting = false;
          _error = 'The vendor list could not be loaded. '
              'Tap the box to try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _waiting = false);
    if (late && _wentOn(from)) return;
    // The vendor in the box is marked. A name with no vendor account
    // behind it yet goes on in the search.
    final chosen = _chosen(all);
    var typed = chosen == null ? widget.controller.text.trim() : '';
    final sorted = [...all]..sort((a, b) {
        final sa = _serves(a) ? 0 : 1, sb = _serves(b) ? 0 : 1;
        return sa != sb ? sa - sb : a.name.compareTo(b.name);
      });
    final picked = await showSearchPicker(context,
        title: widget.label,
        icon: Icons.storefront_outlined,
        searchHint: 'Type a vendor name, code or city',
        initialQuery: typed,
        selected: chosen?.id ?? '',
        onTyped: (t) => typed = t.trim(),
        addLabel: mayAdd ? 'Add new vendor…' : null,
        missing: mayAdd
            ? ''
            : 'Ask Accounts or your manager to add this vendor.',
        options: [
          for (final v in sorted)
            PickOption(v.id, v.name,
                code: v.code,
                subtitle: v.city,
                tag: _serves(v)
                    ? (_serviceWords[_want] ?? 'Vendor')
                    : 'Vendor',
                search: v.services.join(' ')),
        ]);
    if (picked == null || !mounted) return;
    if (picked == kPickerAddNew) return _add(typed);
    final v = all.where((x) => x.id == picked).firstOrNull;
    if (v == null) return;
    _fill(v.name);
    _hand(v.id);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(vendorNamesProvider).value ?? const <VendorName>[];
    // Asked for with the list, so both are there when the box is tapped.
    ref.watch(vendorCanAddProvider);
    // Two vendors of one name: the code says which one this is.
    final code =
        all.where(_inBox).length > 1 ? _chosen(all)?.code ?? '' : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('vendor-field'),
          controller: widget.controller,
          focusNode: _focus,
          onTap: () => _browse(_focus),
          onChanged: (t) {
            // A name typed out in full is that vendor, tapped or not:
            // left unlinked, the booking saved with a name and no
            // vendor account behind it.
            final typed = all.where(_inBox).toList();
            _hand(typed.length == 1 ? typed.single.id : '');
            setState(() {});
          },
          decoration: InputDecoration(
              labelText: widget.label,
              isDense: true,
              hintText: 'Search by vendor name or code',
              helperText: code.isEmpty ? null : code,
              suffixIcon: _waiting
                  ? const Padding(
                      key: ValueKey('vendor-loading'),
                      padding: EdgeInsets.all(15),
                      child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2,
                              semanticsLabel: 'Loading the vendors')))
                  : IconButton(
                      key: const ValueKey('vendor-browse'),
                      tooltip: 'Choose a vendor',
                      icon: const Icon(Icons.search, size: 18),
                      onPressed: _adding
                          ? null
                          : () => _browse(FocusManager.instance.primaryFocus),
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
