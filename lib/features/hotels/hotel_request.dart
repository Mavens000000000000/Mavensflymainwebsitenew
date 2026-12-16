import '../../core/utils/format.dart';
import 'dart:convert' show json;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../../core/design/tokens.dart';
import '../../core/design/typography.dart';
import '../../core/widgets/focus_ring.dart';
import '../../core/widgets/external_links.dart';
import '../../core/widgets/gold_button.dart';
import '../../core/widgets/responsive.dart';
import '../../core/utils/export/pdf_lazy.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/smart_image.dart';
import '../../data/api_base.dart';
import '../../data/firebase/firebase_bootstrap.dart';
import '../../data/models/hotel_procurement.dart';
import '../../data/models/procurement.dart';
import '../../data/request_number.dart';
import '../../data/submit_request.dart';

/// ─────────────────────────────────────────────────────────────────────────
/// Customer side of the hotel procurement workflow:
///  • HotelRequestSection — professional availability-request form. Every
///    submission becomes a numbered request in the Hotel Department's
///    procurement pipeline (and a WhatsApp brief as backup).
///  • HotelRequestTracker — status tracking by request number against
///    the privacy-safe public status mirror.
/// ─────────────────────────────────────────────────────────────────────────

class HotelRequestSection extends StatefulWidget {
  const HotelRequestSection({super.key});

  @override
  State<HotelRequestSection> createState() => _HotelRequestSectionState();
}

class _HotelRequestSectionState extends State<HotelRequestSection> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _hotel = TextEditingController();
  final _notes = TextEditingController();
  final _city = TextEditingController(text: 'Makkah');
  String _country = 'Saudi Arabia';
  DateTime _checkIn = DateTime.now().add(const Duration(days: 14));
  DateTime _checkOut = DateTime.now().add(const Duration(days: 21));
  int _rooms = 1;
  int _adults = 2;
  int _children = 0;
  int _stars = 0;
  String _mealPlan = 'Room only';
  bool _submitting = false;
  String? _doneNumber;

  /// Global directory seed: popular cities per country. The Hotel Desk
  /// serves ANY typed city — these chips are shortcuts, not limits, and
  /// the list grows via CMS without code changes.
  static const _countryCities = <String, List<String>>{
    'Saudi Arabia': ['Makkah', 'Madinah', 'Jeddah', 'Taif', 'Riyadh'],
    'UAE': ['Dubai', 'Abu Dhabi', 'Sharjah'],
    'Türkiye': ['Istanbul', 'Antalya', 'Bursa', 'Cappadocia'],
    'Azerbaijan': ['Baku', 'Gabala'],
    'Malaysia': ['Kuala Lumpur', 'Langkawi', 'Penang'],
    'Indonesia': ['Jakarta', 'Bali'],
    'Thailand': ['Bangkok', 'Phuket'],
    'Qatar': ['Doha'],
    'Egypt': ['Cairo', 'Alexandria'],
    'United Kingdom': ['London', 'Manchester', 'Birmingham'],
    'France': ['Paris', 'Nice'],
    'Switzerland': ['Zurich', 'Interlaken', 'Geneva'],
    'Singapore': ['Singapore'],
    'Maldives': ['Malé'],
    'Pakistan': ['Islamabad', 'Lahore', 'Karachi', 'Skardu', 'Hunza'],
  };
  static const _mealPlans = [
    'Room only', 'Breakfast', 'Half board', 'Full board'
  ];

  @override
  void initState() {
    super.initState();
    hotelPrefill.addListener(_applyPrefill);
    // Warm the counter so the submit's number transaction is nearly
    // free — part of the sub-second submission contract.
    prewarmRequestCounter();
  }

  /// Directory cards push their hotel here; the form adopts it.
  void _applyPrefill() {
    final h = hotelPrefill.value;
    if (h == null || !mounted) return;
    setState(() {
      if (_countryCities.containsKey(h.country)) _country = h.country;
      _city.text = h.city.isEmpty ? _city.text : h.city;
      _hotel.text = h.name;
      if (h.stars > 0) _stars = h.stars;
      _doneNumber = null;
    });
  }

  @override
  void dispose() {
    hotelPrefill.removeListener(_applyPrefill);
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    _hotel.dispose();
    _notes.dispose();
    _city.dispose();
    super.dispose();
  }

  String get _summary =>
      'Hotel availability request${_doneNumber == null ? '' : ' $_doneNumber'}:\n'
      '• Destination: ${_city.text.trim()}, $_country'
      '${_hotel.text.trim().isEmpty ? '' : '\n• Hotel: ${_hotel.text.trim()}'}\n'
      '• Check-in: ${DateFormat('d MMM yyyy').format(_checkIn)}\n'
      '• Check-out: ${DateFormat('d MMM yyyy').format(_checkOut)}\n'
      '• Rooms: $_rooms · Adults: $_adults'
      '${_children > 0 ? ' · Children: $_children' : ''}\n'
      '${_stars > 0 ? '• Preference: $_stars-star\n' : ''}'
      '• Meal plan: $_mealPlan\n'
      '• Name: ${_name.text.trim()}';

  Future<void> _submit() async {
    // Ten digits at least — "+92 300" is seven characters and no number.
    // The ticketing, marketing and booking forms already ask for ten.
    if (_name.text.trim().isEmpty ||
        _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length < 10) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Please add your name and WhatsApp number.')));
      return;
    }
    setState(() => _submitting = true);
    final now = DateTime.now();
    // The FAST path (shared helper): number + the one procurement
    // write awaited, the tracking mirror deferred — confirmation in
    // about a second, per the performance brief.
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    String number;
    try {
      final outcome = await submitProcurementRequest(
        now: now,
        requestDoc: (n) => HotelRequest(
          number: n,
          customerName: _name.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          country: _country,
          city: _city.text.trim().isEmpty ? _country : _city.text.trim(),
          hotelName: _hotel.text.trim(),
          checkIn: _checkIn,
          checkOut: _checkOut,
          rooms: _rooms,
          adults: _adults,
          children: _children,
          stars: _stars,
          mealPlan: _mealPlan,
          notes: _notes.text.trim(),
          timeline: [
            StatusEvent(status: RequestStatus.newRequest.id, at: now),
          ],
          createdAt: now,
        ).toMap(),
        // Public tracking mirror: status only, no personal data. The
        // phoneKey (trailing digits only) lets the owner of the phone
        // find their own request without exposing the number itself.
        statusMirror: (n) => {
          'status': RequestStatus.newRequest.id,
          'hotel': _hotel.text.trim().isEmpty
              ? _city.text.trim()
              : _hotel.text.trim(),
          'city': '${_city.text.trim()}, $_country',
          'phoneKey':
              digits.length > 9 ? digits.substring(digits.length - 9) : digits,
          'updatedAt': now.toUtc().toIso8601String(),
        },
      );
      number = outcome.number;
    } catch (_) {
      // Backend unreachable — the WhatsApp brief still files the request.
      number = offlineRequestNumber(now: now);
    }
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _doneNumber = number;
    });
  }

  Widget _dateField(String label, DateTime value,
      ValueChanged<DateTime> onPick) {
    return Expanded(
      child: FocusRing(
        radius: AppRadius.md,
        child: InkWell(
        onTap: () async {
          final picked = await showDatePicker(
            context: context,
            initialDate: value,
            firstDate: DateTime.now(),
            lastDate: DateTime.now().add(const Duration(days: 540)),
          );
          if (picked != null) onPick(picked);
        },
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InputDecorator(
          decoration: _dec(label),
          child: Row(children: [
            const Icon(Icons.event, size: 16, color: AppColors.ink500),
            const SizedBox(width: 7),
            Flexible(
              child: Text(DateFormat('d MMM yyyy').format(value),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.body(color: AppColors.ink900).copyWith(
                      fontSize: 13.5, fontWeight: FontWeight.w700)),
            ),
          ]),
        ),
        ),
      ),
    );
  }

  InputDecoration _dec(String label) => InputDecoration(
        labelText: label,
        filled: true,
        fillColor: AppColors.paper,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide:
              const BorderSide(color: AppColors.gold500, width: 1.6),
        ),
      );

  Widget _stepper(String label, int value, int min, int max,
      ValueChanged<int> onChange) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label,
            style: AppType.bodySmall().copyWith(
                fontSize: 12, fontWeight: FontWeight.w700)),
        IconButton(
          onPressed:
              value > min ? () => onChange(value - 1) : null,
          tooltip: 'Remove one ${label.toLowerCase()}',
          icon: const Icon(Icons.remove, size: 15),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
        ),
        Semantics(
          label: '$value ${label.toLowerCase()}',
          excludeSemantics: true,
          child: Text('$value', style: AppType.h3().copyWith(fontSize: 14)),
        ),
        IconButton(
          onPressed:
              value < max ? () => onChange(value + 1) : null,
          tooltip: 'Add one ${label.toLowerCase()}',
          icon: const Icon(Icons.add, size: 15),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 52, minHeight: 52),
        ),
      ]),
    );
  }

  Widget _chips<T>(List<T> options, T selected, String Function(T) label,
      ValueChanged<T> onTap) {
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final o in options)
        FocusRing(
          child: InkWell(
          onTap: () => setState(() => onTap(o)),
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: Container(
            padding: const EdgeInsets.symmetric(
                horizontal: 14, vertical: 9),
            decoration: BoxDecoration(
              gradient: o == selected ? AppColors.inkGradient : null,
              color: o == selected ? null : AppColors.paper,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                  color: o == selected
                      ? AppColors.ink800
                      : AppColors.line),
            ),
            child: Text(label(o),
                style: AppType.button().copyWith(
                    fontSize: 12.5,
                    color: o == selected
                        ? Colors.white
                        : AppColors.ink700)),
          ),
          ),
        ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    if (_doneNumber != null) return _success();
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg + 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              eyebrow: 'Availability request',
              title: 'Tell Us Your Dates, We Do the Rest',
              subtitle: 'Your request goes to our whole hotel supplier '
                  'network at once. We compare every offer and confirm '
                  'the best one with you — usually the same day.',
            ),
            const SizedBox(height: AppSpace.lg),
            // Global directory flow: country → city → hotel.
            Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _country,
                    isExpanded: true,
                    decoration: _dec('Country'),
                    items: [
                      for (final c in _countryCities.keys)
                        DropdownMenuItem(
                            value: c,
                            child: Text(c,
                                overflow: TextOverflow.ellipsis,
                                style: AppType.body(
                                        color: AppColors.ink900)
                                    .copyWith(
                                        fontSize: 13.5,
                                        fontWeight:
                                            FontWeight.w700))),
                    ],
                    onChanged: (v) => setState(() {
                      _country = v ?? 'Saudi Arabia';
                      _city.text =
                          _countryCities[_country]!.first;
                    }),
                  ),
                ),
                SizedBox(
                  width: 200,
                  child: TextField(
                    controller: _city,
                    decoration: _dec('City'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: TextField(
                    controller: _hotel,
                    decoration:
                        _dec('Hotel name (optional, or "best available")'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Popular-city shortcuts for the selected country.
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in _countryCities[_country] ?? const <String>[])
                ActionChip(
                  label: Text(c,
                      style: const TextStyle(fontSize: 11.5)),
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      setState(() => _city.text = c),
                ),
            ]),
            const SizedBox(height: AppSpace.sm + 4),
            Row(children: [
              _dateField('Check-in', _checkIn, (d) {
                setState(() {
                  _checkIn = d;
                  if (!_checkOut.isAfter(d)) {
                    _checkOut = d.add(const Duration(days: 7));
                  }
                });
              }),
              const SizedBox(width: AppSpace.sm + 4),
              _dateField('Check-out', _checkOut,
                  (d) => setState(() => _checkOut = d)),
            ]),
            const SizedBox(height: AppSpace.sm + 4),
            Wrap(
              spacing: AppSpace.sm,
              runSpacing: AppSpace.sm,
              children: [
                _stepper('Rooms', _rooms, 1, 20,
                    (v) => setState(() => _rooms = v)),
                _stepper('Adults', _adults, 1, 40,
                    (v) => setState(() => _adults = v)),
                _stepper('Children', _children, 0, 20,
                    (v) => setState(() => _children = v)),
              ],
            ),
            const SizedBox(height: AppSpace.md),
            Text('Hotel class',
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 8),
            _chips<int>([0, 3, 4, 5], _stars,
                (s) => s == 0 ? 'Any' : '$s-star', (s) => _stars = s),
            const SizedBox(height: AppSpace.md),
            Text('Meal plan',
                style: AppType.h3().copyWith(fontSize: 14)),
            const SizedBox(height: 8),
            _chips<String>(
                _mealPlans, _mealPlan, (m) => m, (m) => _mealPlan = m),
            const SizedBox(height: AppSpace.md),
            Wrap(
              spacing: AppSpace.sm + 4,
              runSpacing: AppSpace.sm + 4,
              children: [
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _name,
                    decoration: _dec('Your name'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 220,
                  child: TextField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: _dec('WhatsApp number'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration:
                        _dec('Email (for written confirmation)'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
                SizedBox(
                  width: 300,
                  child: TextField(
                    controller: _notes,
                    decoration: _dec('Notes (optional)'),
                    style: AppType.body(color: AppColors.ink900)
                        .copyWith(fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpace.lg),
            // Button and caption stack vertically — a side-by-side Row
            // squeezed the caption into a 1-char-wide vertical strip on
            // phones (the giant-blank-card bug).
            if (_submitting)
              const Padding(
                padding: EdgeInsets.all(8),
                child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 3)),
              )
            else
              GoldButton(
                label: 'Request Availability',
                icon: Icons.hotel_outlined,
                onPressed: _submit,
              ),
            const SizedBox(height: AppSpace.sm + 2),
            Text(
              'No payment now. You get a request number instantly '
              'and our best confirmed rate on WhatsApp.',
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _success() {
    return ContentContainer(
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.xl),
        child: Column(children: [
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.success.withValues(alpha: 0.12),
              border: Border.all(
                  color: AppColors.success.withValues(alpha: 0.5)),
            ),
            child: const Icon(Icons.check_rounded,
                size: 34, color: AppColors.success),
          ),
          const SizedBox(height: AppSpace.md),
          Text('Request received', style: AppType.h2()),
          const SizedBox(height: 6),
          SelectableText('Your request number: $_doneNumber',
              style: AppType.h3(color: AppColors.gold700)
                  .copyWith(fontSize: 16)),
          const SizedBox(height: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Text(
              'Our hotel desk is collecting offers from every supplier '
              'now. Expect your confirmed best rate on WhatsApp, '
              'usually within a few hours. Track anytime with your '
              'request number below.',
              textAlign: TextAlign.center,
              style: AppType.body(),
            ),
          ),
          const SizedBox(height: AppSpace.lg),
          Wrap(
            spacing: AppSpace.sm + 4,
            runSpacing: AppSpace.sm + 4,
            alignment: WrapAlignment.center,
            children: [
              GoldButton(
                label: 'Share on WhatsApp',
                icon: Icons.chat,
                onPressed: () => openWhatsApp(service: 'hotel',
                    message: 'Assalam o Alaikum!\n$_summary'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  Clipboard.setData(
                      ClipboardData(text: _doneNumber!));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content:
                              Text('Request ID copied.')));
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copy Request ID'),
              ),
              OutlinedButton.icon(
                onPressed: () => LazyPdf.exportPdf(
                  context,
                  'Hotel Availability Request $_doneNumber',
                  const ['Field', 'Detail'],
                  [
                    ['Request ID', _doneNumber!],
                    ['Destination', '${_city.text.trim()}, $_country'],
                    if (_hotel.text.trim().isNotEmpty)
                      ['Hotel', _hotel.text.trim()],
                    [
                      'Check-in',
                      DateFormat('d MMM yyyy').format(_checkIn)
                    ],
                    [
                      'Check-out',
                      DateFormat('d MMM yyyy').format(_checkOut)
                    ],
                    ['Rooms', '$_rooms'],
                    [
                      'Guests',
                      '$_adults adults'
                          '${_children > 0 ? ', $_children children' : ''}'
                    ],
                    ['Meal plan', _mealPlan],
                    ['Name', _name.text.trim()],
                  ],
                  note: 'Availability request received — our hotel desk '
                      'is collecting offers from the partner network. '
                      'Track with your Request ID at '
                      'mavensfly.web.app/hotels.',
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.download_outlined, size: 16),
                label: const Text('Download Receipt (PDF)'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    setState(() => _doneNumber = null),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.ink800,
                  side: const BorderSide(color: AppColors.ink200),
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                icon: const Icon(Icons.travel_explore, size: 16),
                label: const Text('Continue Browsing'),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.sm + 4),
          Text(
              'Track anytime below with your Request ID or WhatsApp '
              'number.',
              style: AppType.bodySmall(color: AppColors.textTertiary)
                  .copyWith(fontSize: 12)),
        ]),
      ),
    );
  }
}

/// Track a request by number against the public status mirror.
class HotelRequestTracker extends StatefulWidget {
  const HotelRequestTracker({super.key});

  @override
  State<HotelRequestTracker> createState() => _HotelRequestTrackerState();
}

class _HotelRequestTrackerState extends State<HotelRequestTracker> {
  final _number = TextEditingController();
  bool _loading = false;
  String? _error;
  Map<String, dynamic>? _result;

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  /// Looks a request up by phone number, through the backend API on the
  /// agency's own server (kApiBase — see lib/data/api_base.dart).
  ///
  /// Returns null when there is no match — and also when the API is not
  /// reachable yet, which is the state until api.mavensflytravel.com is
  /// live on Coolify. That degrades to "no request found", and the
  /// tracker's message already points at WhatsApp, which is where this
  /// audience would go anyway.
  /// Marks a throttled lookup so it is not reported as "not found".
  /// A key no server payload carries, so it cannot collide with one.
  static const _kThrottled = r'$throttled';

  Future<Map<String, dynamic>?> _trackByPhone(String digits) =>
      _lookup(Uri.parse('$kApiBase/trackRequest?phone=$digits'));

  /// By reference, on the server too. This used to `get` the mirror
  /// document straight from Firestore — "the reference is the id, so
  /// having it is the permission" — but the document carries the phone
  /// key, and references are sequential (`MF-REQ-<day>-0001`, 0002, …):
  /// two hundred gets a day, by number, read every customer's phone off
  /// a public collection. The server answers through the same allowlist
  /// and the same per-connection ceiling as the phone lookup.
  Future<Map<String, dynamic>?> _trackByRef(String reference) =>
      _lookup(Uri.parse(
          '$kApiBase/trackRequest?ref=${Uri.encodeQueryComponent(reference)}'));

  Future<Map<String, dynamic>?> _lookup(Uri uri) async {
    try {
      final r = await http
          .get(uri)
          .timeout(const Duration(seconds: 12));
      // The lookup is rate-limited per connection (see the route). A
      // throttled customer fell into the `!= 200` branch and was told
      // "No request found" — their booking, reported as missing,
      // because somebody else on the same carrier address had been
      // busy. Returned as a marker rather than thrown: this method's
      // own `catch (_)` would swallow an exception on the way out.
      if (r.statusCode == 429) return const {_kThrottled: true};
      if (r.statusCode != 200) return null;
      final body = json.decode(r.body);
      if (body is! Map || body['found'] != true) return null;
      return Map<String, dynamic>.from(body);
    } catch (_) {
      return null;
    }
  }

  Future<void> _track() async {
    final input = _number.text.trim();
    if (input.isEmpty) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      if (!FirebaseBootstrap.initialized) {
        throw Exception('offline');
      }
      Map<String, dynamic>? data;
      final digits = input.replaceAll(RegExp(r'[^0-9]'), '');
      final upper = input.toUpperCase();
      // A reference is anything with a letter in it. It used to be
      // `startsWith('HR'|'TR'|'FR')`, which stopped matching the moment
      // references became MF-REQ- — so every new customer typing the
      // reference they had just been given fell through to the phone
      // branch, which read "2608104821" out of MF-REQ-260810-4821, found
      // nothing, and told them no such request existed.
      //
      // Phone numbers have no letters, so this covers both formats and
      // anything the desk issues next.
      if (RegExp(r'[A-Z]').hasMatch(upper)) {
        // Reference lookup, on the server — see _trackByRef for why
        // this no longer reads the mirror document directly.
        data = await _trackByRef(upper);
      } else if (digits.length >= 7) {
        // Phone lookup runs on the server now.
        //
        // It used to be a `where('phoneKey', ...)` query from the
        // browser, which needed the collection to be publicly LISTABLE —
        // and a listable collection of trailing phone digits, hotels and
        // dates is the agency's customer book with the lock left off.
        data = await _trackByPhone(digits);
      }
      if (data != null && data[_kThrottled] == true) {
        setState(() => _error =
            'Too many lookups from your connection just now. Wait a '
            'minute and try again — or message us on WhatsApp and we '
            'will look it up for you.');
      } else if (data == null) {
        setState(() => _error =
            'No request found. Check the reference (it looks like '
            'MF-REQ-260810-4821) or the WhatsApp number you used, or '
            'ask us on WhatsApp.');
      } else {
        setState(() => _result = data);
      }
    } catch (_) {
      setState(() => _error =
          'Tracking is unavailable right now — message us on WhatsApp '
          'with your request number.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// What the customer is shown, in order. Deliberately six plain
  /// steps: no vendor stage is representable here.
  static const _customerStages = <(int, String)>[
    (1, 'Inquiry Under Review'),
    (2, 'Processing Your Request'),
    (3, 'Quotation Ready'),
    (4, 'Quotation Sent'),
    (5, 'Awaiting Your Payment'),
    (6, 'Booking Confirmed'),
  ];

  /// The server's customer-facing stage. Falls back to "processing"
  /// rather than to anything derived from the internal status.
  int get _stage => (_result?['customerStage'] as num?)?.toInt() ?? 2;

  @override
  Widget build(BuildContext context) {
    // The tracker no longer receives an internal status — "sent to
    // vendors" is procurement vocabulary and the customer must never
    // see it. All it needs to know is whether the request stopped,
    // which the server states plainly.
    final cancelled = _result?['cancelled'] == true;
    return ContentContainer(
      maxWidth: 760,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.ink200, width: 1.2),
          boxShadow: AppShadows.rest,
        ),
        padding: const EdgeInsets.all(AppSpace.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Track your request',
                style: AppType.h3().copyWith(fontSize: 17)),
            const SizedBox(height: 4),
            Text(
                'Enter the MF-REQ- reference from your confirmation, or '
                'your WhatsApp number.',
                style: AppType.bodySmall(color: AppColors.textTertiary)),
            const SizedBox(height: AppSpace.md),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _number,
                  onSubmitted: (_) => _track(),
                  decoration: InputDecoration(
                    hintText: 'e.g. MF-REQ-260810-4821',
                    filled: true,
                    fillColor: AppColors.paper,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.line),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: AppColors.line),
                    ),
                  ),
                  style: AppType.body(color: AppColors.ink900)
                      .copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: AppSpace.sm + 4),
              FilledButton(
                onPressed: _loading ? null : _track,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.ink800,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 22, vertical: 16),
                ),
                child: _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.5, color: Colors.white))
                    : const Text('Track'),
              ),
            ]),
            if (_error != null) ...[
              const SizedBox(height: AppSpace.md),
              Text(_error!,
                  style:
                      AppType.bodySmall(color: AppColors.error)),
            ],
            if (_result != null) ...[
              const SizedBox(height: AppSpace.lg),
              Text(
                  '${_result!['hotel'] ?? ''} · '
                  '${_result!['city'] ?? ''}',
                  style: AppType.h3().copyWith(fontSize: 15)),
              // A cancelled request shows the cancellation and nothing
              // else. It has no rate to accept and no progress to draw —
              // see the timeline note below for what that used to look
              // like.
              if (cancelled) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: const Color(0x14B3442E),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.error),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.cancel_outlined,
                            size: 18, color: AppColors.error),
                        const SizedBox(width: 8),
                        Text('This request was cancelled',
                            style: AppType.h3(color: AppColors.error)
                                .copyWith(fontSize: 14)),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          'Nothing is booked and no payment is due. If '
                          'this is not what you expected, message us and '
                          'we will reopen it.',
                          style: AppType.bodySmall()
                              .copyWith(fontSize: 12)),
                      const SizedBox(height: AppSpace.sm + 4),
                      OutlinedButton.icon(
                        onPressed: () => openWhatsApp(
                            service: 'hotel',
                            message: 'Assalam o Alaikum! My request '
                                '${_number.text.trim().toUpperCase()} '
                                'shows as cancelled — can you check?'),
                        icon: const Icon(Icons.chat_outlined, size: 16),
                        label: const Text('Ask us about it'),
                      ),
                    ],
                  ),
                ),
              ],
              // The approved flight details — the same reviewed fields
              // the quotation email carries, mirrored server-side on
              // approval. Safe by construction: the ticket vocabulary
              // has no field for vendor identity, cost, or margin.
              // Standalone (not part of the cancelled/rate chain): the
              // flight card and the price card complement each other.
              if (!cancelled &&
                  _result!['ticket'] is Map &&
                  (_result!['ticket'] as Map).values
                      .any((v) => v != null && '$v'.isNotEmpty)) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: AppColors.paper,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('YOUR FLIGHT',
                          style: AppType.eyebrow(color: AppColors.gold700)
                              .copyWith(fontSize: 9, letterSpacing: 1.8)),
                      const SizedBox(height: 6),
                      for (final (label, key) in const <(String, String)>[
                        ('Airline', 'airline'),
                        ('Flight', 'flightNumber'),
                        ('Departure', 'departDate'),
                        ('Time', 'departTime'),
                        ('Duration', 'duration'),
                        ('Cabin', 'cabin'),
                        ('Baggage', 'baggage'),
                      ])
                        if ('${(_result!['ticket'] as Map)[key] ?? ''}'
                                .isNotEmpty &&
                            '${(_result!['ticket'] as Map)[key]}' != 'null')
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(children: [
                              SizedBox(
                                  width: 90,
                                  child: Text(label,
                                      style: AppType.bodySmall(
                                              color:
                                                  AppColors.textTertiary)
                                          .copyWith(fontSize: 11.5))),
                              Expanded(
                                child: Text(
                                    '${(_result!['ticket'] as Map)[key]}',
                                    style: AppType.bodySmall().copyWith(
                                        fontWeight: FontWeight.w600)),
                              ),
                            ]),
                          ),
                      if ('${(_result!['ticket'] as Map)['fromAirport'] ?? ''}'
                              .isNotEmpty &&
                          '${(_result!['ticket'] as Map)['toAirport'] ?? ''}'
                              .isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                              '${(_result!['ticket'] as Map)['fromAirport']}'
                              ' › '
                              '${(_result!['ticket'] as Map)['toAirport']}',
                              style: AppType.body().copyWith(
                                  fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ),
              ],
              // Two-stage rates: tentative while vendors compete, then
              // the confirmed rate that unlocks booking.
              if (!cancelled &&
                  (_result!['confirmedRatePkr'] as num?) != null &&
                  (_result!['confirmedRatePkr'] as num) > 0) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    gradient: AppColors.inkGradient,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('FINAL CONFIRMED RATE',
                          style: AppType.eyebrow(
                                  color: AppColors.gold300)
                              .copyWith(
                                  fontSize: 9,
                                  letterSpacing: 1.8)),
                      Text(
                          'PKR ${MoneyFormat().format(_result!['confirmedRatePkr'])}',
                          style: AppType.price(color: Colors.white)
                              .copyWith(fontSize: 24)),
                      const SizedBox(height: AppSpace.sm + 4),
                      GoldButton(
                        label: 'Book Now',
                        icon: Icons.check_circle_outline,
                        onPressed: () => openWhatsApp(service: 'hotel',
                            message:
                                'Assalam o Alaikum! I accept the '
                                'confirmed rate for my hotel request '
                                '${_number.text.trim().toUpperCase()} '
                                'and want to proceed to payment.'),
                      ),
                    ],
                  ),
                ),
              ] else if ((_result!['tentativeRatePkr'] as num?) !=
                      null &&
                  (_result!['tentativeRatePkr'] as num) > 0) ...[
                const SizedBox(height: AppSpace.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpace.md),
                  decoration: BoxDecoration(
                    color: AppColors.gold100,
                    borderRadius:
                        BorderRadius.circular(AppRadius.md),
                    border:
                        Border.all(color: AppColors.gold400),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('TENTATIVE RATE — being finalized',
                          style: AppType.eyebrow(
                                  color: AppColors.gold700)
                              .copyWith(
                                  fontSize: 9,
                                  letterSpacing: 1.6)),
                      Text(
                          'PKR ${MoneyFormat().format(_result!['tentativeRatePkr'])}',
                          style: AppType.price()
                              .copyWith(fontSize: 22)),
                      Text(
                          'Our hotel desk is confirming this with '
                          'the supplier. Booking opens once the '
                          'final rate is locked.',
                          style: AppType.bodySmall()
                              .copyWith(fontSize: 11.5)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AppSpace.md),
              // Progress is measured by RequestStatus.step, never by the
              // enum's declaration index.
              //
              // It used to be the index, and cancelled was declared last,
              // so a pilgrim whose Makkah request had been cancelled
              // opened this page and saw every step ticked green through
              // "Voucher Issued" — with a live Book Now button under it.
              // They would either stop chasing us or pay against a
              // booking that did not exist. `cancelled` now carries
              // step -1 and is drawn by the banner above instead.
              // CUSTOMER stages, not the procurement pipeline.
              //
              // This timeline used to draw RequestStatus.track, so a
              // customer tracking their trip read "Sent to Vendors",
              // "Waiting for Response" and "Quotations Received" — our
              // internal supplier workflow, exposed to the person it is
              // least relevant to. Which vendors we asked, how many
              // replied and where we are in comparing them is our
              // business; theirs is whether their trip is moving. The
              // server decides the stage (functions/track.js) so the two
              // sides can never disagree.
              if (!cancelled)
                for (final (step, label) in _customerStages)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(children: [
                      Icon(
                        step < _stage
                            ? Icons.check_circle
                            : step == _stage
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                        size: 16,
                        color: step <= _stage
                            ? AppColors.gold600
                            : AppColors.ink200,
                      ),
                      const SizedBox(width: 10),
                      Text(label,
                          style: AppType.bodySmall(
                                  color: step <= _stage
                                      ? AppColors.textPrimary
                                      : AppColors.textTertiary)
                              .copyWith(
                                  fontWeight: step == _stage
                                      ? FontWeight.w800
                                      : FontWeight.w600)),
                    ]),
                  ),
            ],
          ],
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────────────────
/// Public hotel directory — admin-published hotel profiles with imagery,
/// stars, facilities and landmarks. "Request Availability" prefills the
/// request form above, so browsing flows straight into procurement.
/// ─────────────────────────────────────────────────────────────────────────

/// Prefill channel between directory cards and the request form.
final ValueNotifier<HotelProfile?> hotelPrefill = ValueNotifier(null);

final hotelProfilesProvider = StreamProvider<List<HotelProfile>>((ref) {
  if (!FirebaseBootstrap.initialized) return Stream.value(const []);
  return FirebaseFirestore.instance
      .collection('hotels')
      .orderBy('order')
      .snapshots()
      .map((s) => [
            for (final d in s.docs)
              if (d.data()['enabled'] != false)
                HotelProfile.fromMap(d.id, d.data())
          ]);
});

class HotelDirectorySection extends ConsumerWidget {
  const HotelDirectorySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hotels = ref.watch(hotelProfilesProvider).value ?? const [];
    if (hotels.isEmpty) return const SizedBox.shrink();
    return ContentContainer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(
            eyebrow: 'Hotel directory',
            title: 'Hotels Our Travelers Love',
            subtitle: 'Curated by our hotel desk, updated by our team. '
                'Pick one and request availability in a tap.',
          ),
          const SizedBox(height: AppSpace.xl),
          LayoutBuilder(builder: (context, constraints) {
            final columns = constraints.maxWidth >= 1024
                ? 3
                : constraints.maxWidth >= 680
                    ? 2
                    : 1;
            final width =
                ((constraints.maxWidth - (columns - 1) * AppSpace.lg) /
                        columns)
                    .clamp(0.0, double.infinity);
            return Wrap(
              spacing: AppSpace.lg,
              runSpacing: AppSpace.lg,
              children: [
                for (final h in hotels)
                  SizedBox(
                      width: width, child: _HotelCard(hotel: h)),
              ],
            );
          }),
        ],
      ),
    );
  }
}

class _HotelCard extends StatelessWidget {
  const _HotelCard({required this.hotel});
  final HotelProfile hotel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.ink200, width: 1.2),
        boxShadow: AppShadows.rest,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 150,
            child: Stack(fit: StackFit.expand, children: [
              if (hotel.imageUrl != null &&
                  hotel.imageUrl!.isNotEmpty)
                SmartImage(url: hotel.imageUrl!)
              else
                const DecoratedBox(
                    decoration:
                        BoxDecoration(gradient: AppColors.inkGradient),
                    child: Center(
                        child: Icon(Icons.hotel_outlined,
                            size: 40, color: AppColors.gold300))),
              if (hotel.category.isNotEmpty)
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .94),
                      borderRadius:
                          BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(hotel.category.toUpperCase(),
                        style: AppType.eyebrow(
                                color: AppColors.ink700)
                            .copyWith(
                                fontSize: 8.5, letterSpacing: 1.4)),
                  ),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpace.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(hotel.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppType.h3().copyWith(fontSize: 16)),
                const SizedBox(height: 3),
                Row(children: [
                  for (var i = 0; i < hotel.stars; i++)
                    const Icon(Icons.star_rounded,
                        size: 14, color: AppColors.gold500),
                  if (hotel.stars > 0) const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                        '${hotel.city}'
                        '${hotel.area.isEmpty ? '' : ' · ${hotel.area}'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.bodySmall()
                            .copyWith(fontSize: 12)),
                  ),
                ]),
                if (hotel.distance.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(children: [
                    const Icon(Icons.place_outlined,
                        size: 13, color: AppColors.gold600),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(hotel.distance,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppType.bodySmall(
                                  color: AppColors.textSecondary)
                              .copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ],
                if (hotel.facilities.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Wrap(spacing: 5, runSpacing: 5, children: [
                    for (final f in hotel.facilities.take(4))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.ink50,
                          borderRadius:
                              BorderRadius.circular(AppRadius.pill),
                        ),
                        child: Text(f,
                            style: AppType.bodySmall(
                                    color: AppColors.ink700)
                                .copyWith(fontSize: 10.5)),
                      ),
                  ]),
                ],
                if (hotel.description.isNotEmpty) ...[
                  const SizedBox(height: AppSpace.sm),
                  Text(hotel.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.bodySmall()
                          .copyWith(fontSize: 12)),
                ],
                const SizedBox(height: AppSpace.sm + 4),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      hotelPrefill.value = hotel;
                      ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  '${hotel.name} filled into the '
                                  'request form above — add your '
                                  'dates and send.')));
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.ink800,
                      foregroundColor: Colors.white,
                      padding:
                          const EdgeInsets.symmetric(vertical: 13),
                    ),
                    icon: const Icon(Icons.event_available_outlined,
                        size: 16),
                    label: const Text('Request Availability',
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
